package perplexica.state;

import perplexica.protocol.Patch;
import perplexica.protocol.Wire;
import perplexica.state.State;

/**
 * What the user did. The reducer's other half is `SearchEvent`.
 *
 * `Submitted` carries the message id rather than minting one, because a uuid is
 * a side effect and this reducer is pure. Likewise `SearchAccepted` /
 * `SearchRejected` are the *results* of the `startSearch` mutation handed back
 * as intents — the reducer never performs the call, it only records how it went.
 */
enum Intent {
    DraftChanged(text:String);
    ModeChosen(mode:Mode);

    /** Turns the current draft into a live exchange. No-op on a blank draft. */
    Submitted(messageId:String);

    /** `startSearch` returned; the stream can be opened on this session. */
    SearchAccepted(sessionId:String);

    /** `startSearch` refused, or its transport failed. Terminal. */
    SearchRejected(reason:String);

    /** The byte source died before a terminal event. Terminal, and distinguishable from a backend error. */
    Disconnected;
}

/** The one thing a dispatch loop passes to `Store.reduce`. */
enum Action {
    User(intent:Intent);
    Stream(event:SearchEvent);
}

/**
 * The pure reducer. `State -> Action -> State`, no I/O, no clock, no ids.
 *
 * **Idempotence is the property this module exists to guarantee.** Every
 * mutation is keyed and last-write-wins, so applying an event twice — whether
 * from an overlapping reconnect or a doubled dispatch — lands on exactly the
 * state one application would:
 *
 * - **Patches** are inherently idempotent: the backend emits only whole-value
 *   replaces (see `PatchOp`), never deltas, so `(block_id, path)` LWW
 *   needs no sequence number and re-applying is a no-op.
 * - **Block additions are not**, and are the real duplication risk — a naive
 *   append turns one redelivered `block` event into two rendered blocks. An
 *   id already present is therefore ignored rather than re-added *or*
 *   overwritten. Ignoring is the load-bearing choice: overwriting would reset
 *   a block to its empty arrival shape and discard every patch applied since,
 *   which is unrecoverable if the patches are not themselves redelivered.
 * - **Problems** dedupe on identity, so diagnostics cannot grow under replay
 *   either. Without this the idempotence property would hold for the rendered
 *   state and quietly fail for the whole state value.
 *
 * Events are only accepted while the last exchange is live, so anything
 * arriving after `message_end` or an `error` is ignored rather than reopening a
 * finished exchange.
 */
class Store {
    public static function initial(chatId:String, mode:Mode):State {
        return {chatId: chatId, mode: mode, draft: "", exchanges: [], problems: []};
    }

    public static function reduce(state:State, action:Action):State {
        return switch action {
            case User(intent): user(state, intent);
            case Stream(event): stream(state, event);
        }
    }

    /**
     * The conversation so far, in the shape `Gql.startSearch` wants.
     *
     * Only finished exchanges contribute: a follow-up asked mid-stream must not
     * carry a half-written answer as context. An exchange that failed
     * contributes its question but no answer.
     */
    public static function history(state:State):Array<{role:String, content:String}> {
        final out = [];
        for (exchange in state.exchanges) {
            if (exchange.phase != Done) continue;
            out.push({role: "user", content: exchange.query});
            final text = answer(exchange);
            if (text != "") out.push({role: "assistant", content: text});
        }
        return out;
    }

    /** The answer text, or `""` while none has arrived. */
    public static function answer(exchange:Exchange):String {
        for (block in exchange.blocks) switch block {
            case Text(_, text): return text;
            case _:
        }
        return "";
    }

    /** Every source the backend cited, in arrival order. */
    public static function sources(exchange:Exchange):Array<Source> {
        final out = [];
        for (block in exchange.blocks) switch block {
            case Sources(_, found): for (source in found) out.push(source);
            case _:
        }
        return out;
    }

    /** The live exchange, or null when nothing is in flight. */
    public static function pending(state:State):Null<Exchange> {
        final last = state.exchanges[state.exchanges.length - 1];
        return last != null && isLive(last.phase) ? last : null;
    }

    // -- user intents ------------------------------------------------------

    static function user(state:State, intent:Intent):State {
        return switch intent {
            case DraftChanged(text):
                withDraft(state, text);

            case ModeChosen(mode):
                {chatId: state.chatId, mode: mode, draft: state.draft,
                 exchanges: state.exchanges, problems: state.problems};

            case Submitted(messageId):
                final query = StringTools.trim(state.draft);
                if (query == "") return state;
                final started:Exchange = {
                    query: query, messageId: messageId, blocks: [],
                    phase: Starting, researchComplete: false
                };
                {chatId: state.chatId, mode: state.mode, draft: "",
                 exchanges: state.exchanges.concat([started]), problems: state.problems};

            case SearchAccepted(sessionId):
                withLive(state, exchange -> phased(exchange, Connecting(sessionId)));

            case SearchRejected(reason):
                withLive(state, exchange -> phased(exchange, Failed(reason)));

            case Disconnected:
                withLive(state, exchange -> phased(exchange, Failed("connection lost")));
        }
    }

    // -- search events -----------------------------------------------------

    static function stream(state:State, event:SearchEvent):State {
        // Unmodelled events are recorded even with nothing in flight: the drift
        // is worth knowing about regardless of what the stream was doing.
        switch event {
            case UnknownEvent(name): return note(state, UnmodelledEvent(name));
            case _:
        }

        final live = pending(state);
        if (live == null) return state;

        return switch event {
            case Connected(sessionId):
                withLive(state, exchange -> phased(exchange, Streaming(sessionId)));

            case BlockAdded(block):
                // Keyed on the server-assigned id: a block already present keeps
                // whatever patches have since been applied to it.
                if (has(live.blocks, Patch.idOf(block))) return state;
                withLive(state, exchange -> blocked(exchange, exchange.blocks.concat([block])));

            case BlockUpdated(blockId, ops):
                switch Patch.apply(live.blocks, blockId, ops) {
                    case Patched(blocks): withLive(state, exchange -> blocked(exchange, blocks));
                    case Rejected(error): note(state, PatchRejected(blockId, error));
                }

            case ResearchComplete:
                withLive(state, exchange -> ({
                    query: exchange.query, messageId: exchange.messageId,
                    blocks: exchange.blocks, phase: exchange.phase, researchComplete: true
                } : Exchange));

            case MessageEnd:
                withLive(state, exchange -> phased(exchange, Done));

            case Failed(message):
                withLive(state, exchange -> phased(exchange, Failed(message)));

            case UnknownEvent(_):
                state; // handled above
        }
    }

    // -- immutable updates -------------------------------------------------

    static function isLive(phase:Phase):Bool {
        return switch phase {
            case Starting | Connecting(_) | Streaming(_): true;
            case Done | Failed(_): false;
        }
    }

    static function has(blocks:Array<Block>, id:String):Bool {
        for (block in blocks) if (Patch.idOf(block) == id) return true;
        return false;
    }

    /** Replaces the live exchange. A no-op when nothing is in flight. */
    static function withLive(state:State, f:Exchange->Exchange):State {
        final index = state.exchanges.length - 1;
        final last = state.exchanges[index];
        if (last == null || !isLive(last.phase)) return state;

        final exchanges = state.exchanges.copy();
        exchanges[index] = f(last);
        return {chatId: state.chatId, mode: state.mode, draft: state.draft,
                exchanges: exchanges, problems: state.problems};
    }

    static function withDraft(state:State, draft:String):State {
        return {chatId: state.chatId, mode: state.mode, draft: draft,
                exchanges: state.exchanges, problems: state.problems};
    }

    static function phased(exchange:Exchange, phase:Phase):Exchange {
        return {query: exchange.query, messageId: exchange.messageId, blocks: exchange.blocks,
                phase: phase, researchComplete: exchange.researchComplete};
    }

    static function blocked(exchange:Exchange, blocks:Array<Block>):Exchange {
        return {query: exchange.query, messageId: exchange.messageId, blocks: blocks,
                phase: exchange.phase, researchComplete: exchange.researchComplete};
    }

    /** Appends a problem unless an identical one is already recorded. */
    static function note(state:State, problem:Problem):State {
        final key = keyOf(problem);
        for (existing in state.problems) if (keyOf(existing) == key) return state;

        return {chatId: state.chatId, mode: state.mode, draft: state.draft,
                exchanges: state.exchanges, problems: state.problems.concat([problem])};
    }

    /** Identity of a problem, for the dedupe that keeps replay idempotent. */
    static function keyOf(problem:Problem):String {
        return switch problem {
            case UnmodelledEvent(name): 'event:$name';
            case PatchRejected(blockId, error): 'patch:$blockId:' + switch error {
                case NoSuchBlock(id): 'missing:$id';
                case UnsupportedPointer(op, path): 'pointer:$op:$path';
                case PointerTypeMismatch(path, kind): 'mismatch:$path:$kind';
            };
        }
    }
}
