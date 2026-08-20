package perplexica.state;

import perplexica.protocol.Patch;
import perplexica.protocol.Wire;

/**
 * The client's entire state, as data.
 *
 * This module is the `Wire` of the state layer: shapes only, no behaviour.
 * `Store` is the sole thing that advances them.
 *
 * Everything here is immutable and structurally comparable, which is what lets
 * the replay tests assert *whole-state* equality rather than spot-checking
 * fields. Any field that accumulates must therefore be idempotent under
 * redelivery — see `Problem`.
 */

/**
 * Optimization mode, as the three-segment selector offers it.
 *
 * Backed by the wire string so it can be handed to `Gql.startSearch` directly;
 * the enum exists so a typo cannot reach the wire and so the selector is total.
 */
enum abstract Mode(String) to String {
    var Speed = "speed";
    var Balanced = "balanced";
    var Quality = "quality";

    /**
     * Every mode, in selector order.
     *
     * Same self-enforcing-list idiom as `Tokens.colorRoles`: the selector builds
     * its segments from this rather than declaring three of them, so adding a
     * mode adds a segment instead of leaving one silently unreachable. The
     * ordering is the selector's, which is why it lives with the enum rather
     * than being rebuilt at each call site.
     */
    public static final all:Array<Mode> = [Speed, Balanced, Quality];
}

/**
 * Where one exchange is in its lifecycle.
 *
 * There is no `Idle`: an exchange only exists once submitted, so "nothing in
 * flight" is the absence of a live exchange rather than a state an exchange can
 * be in. The three pre-terminal variants are distinct because each is a
 * different thing on screen — `Starting` is the optimistic pre-network moment,
 * `Connecting` means the mutation returned a session but the stream has not
 * said `connected` yet, and only `Streaming` can produce blocks.
 */
enum Phase {
    /** Intent recorded, `startSearch` still in flight. Nothing has touched the network's answer yet. */
    Starting;

    /** Mutation returned a session id; the SSE stream has not yet confirmed. */
    Connecting(sessionId:String);

    Streaming(sessionId:String);

    /** Terminal, success: `message_end`. */
    Done;

    /** Terminal, failure: an `error` event or a refused mutation. */
    Failed(reason:String);
}

/**
 * A divergence between what this client models and what the backend sent.
 *
 * Recorded rather than dropped, because silently ignoring a rejected patch or
 * an unmodelled event is exactly how a contract drift stays invisible until it
 * is a rendering bug.
 *
 * Deduplicated on identity when appended (see `Store`), so that redelivering an
 * event cannot grow this list. Without that, the replay-idempotence property
 * would hold for blocks but quietly fail for diagnostics.
 */
enum Problem {
    /** A patch that `Patch` refused, kept with the block it named. */
    PatchRejected(blockId:String, error:PatchError);

    /** An `event:` name this client does not model. */
    UnmodelledEvent(name:String);
}

/**
 * One question and the answer that streamed back.
 *
 * `blocks` is kept in arrival order, which is render order — the backend emits
 * research, sources, text, suggestions in the order they should appear, and
 * nothing reorders them later.
 */
typedef Exchange = {
    final query:String;

    /** Client-generated; supplied by the caller so id generation stays out of the reducer. */
    final messageId:String;

    final blocks:Array<Block>;
    final phase:Phase;

    /**
     * The `research_complete` signal — the cue to collapse progress UI.
     *
     * Separate from `phase` because it is not terminal and does not imply
     * success: the recorded `error-upstream-failure` transcript emits
     * `research_complete` and *then* fails.
     */
    final researchComplete:Bool;
}

/**
 * The single state atom. `UI = f(State)`.
 *
 * `chatId` is carried but never read by the reducer — it is what the caller
 * needs to build the next `startSearch`, and it belongs to the state value
 * rather than to some parallel variable.
 */
typedef State = {
    final chatId:String;
    final mode:Mode;

    /** The composer's contents. Cleared by submission. */
    final draft:String;

    /** Oldest first. At most the last one is live. */
    final exchanges:Array<Exchange>;

    final problems:Array<Problem>;
}
