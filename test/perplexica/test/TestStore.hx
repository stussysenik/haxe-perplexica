package perplexica.test;

import haxe.Serializer;
import perplexica.protocol.Decode;
import perplexica.protocol.Wire;
import perplexica.state.State;
import perplexica.state.Store;
import utest.Assert;
import utest.Test;

/**
 * Task 2.5 — the app-state model and its pure reducer.
 *
 * Two claims carry this suite.
 *
 * The first is that a recorded session reduces to something renderable: the
 * transcripts are replayed through the real decoder and the real reducer, and
 * the result is checked against what the recording itself says, never against
 * a hand-written expectation.
 *
 * The second is idempotence. That one is easy to test badly: replaying a whole
 * finished transcript proves almost nothing, because the terminal-event guard
 * ignores the entire second pass. The load-bearing test is
 * `testDoublingEveryEventInPlaceChangesNothing`, which duplicates each event
 * *at the point it arrives*, while the exchange is still live — that is the
 * shape a real overlapping redelivery takes, and it is what a naive
 * append-on-block reducer fails.
 */
class TestStore extends Test {
    // ── Reducing a recorded session ────────────────────────────────

    /**
     * The headline scenario: every successful recording must land on ordered
     * blocks, a non-empty answer, its sources, and `Done`.
     */
    function testARecordedSessionReducesToARenderableAnswer() {
        for (name in ["speed-basic", "quality-think", "balanced-cited"]) {
            final state = replay(name);
            final exchange = state.exchanges[0];

            Assert.equals(1, state.exchanges.length, 'one exchange for $name');
            Assert.same(Done, exchange.phase, 'terminal phase for $name');
            Assert.isTrue(exchange.researchComplete, 'research completed for $name');
            Assert.isTrue(Store.answer(exchange).length > 0, 'answer text for $name');
            Assert.isTrue(Store.sources(exchange).length > 0, 'sources for $name');
            Assert.equals(0, state.problems.length, 'no divergences for $name');
        }
    }

    /**
     * Block order is arrival order, and arrival order is render order. Pinned
     * against the transcript's own `block` events rather than a literal list,
     * so a re-capture that reorders them updates both sides together.
     */
    function testBlocksKeepTheOrderTheBackendSentThem() {
        for (name in ["speed-basic", "quality-think", "balanced-cited"]) {
            final expected = [];
            for (event in decoded(name)) switch event {
                case BlockAdded(block): expected.push(perplexica.protocol.Patch.idOf(block));
                case _:
            }

            final actual = replay(name).exchanges[0].blocks.map(perplexica.protocol.Patch.idOf);
            Assert.same(expected, actual, 'block order for $name');
        }
    }

    /**
     * The reduced answer must equal the text the recording ends holding — the
     * point where a patch applied in the wrong order, or dropped, would show.
     */
    function testTheReducedAnswerMatchesTheFinalRecordedText() {
        for (name in ["speed-basic", "quality-think", "balanced-cited"]) {
            // Independently track the last text this transcript put on any block.
            var expected = "";
            for (event in decoded(name)) switch event {
                case BlockAdded(Text(_, text)) if (text != ""): expected = text;
                case BlockUpdated(_, ops):
                    for (op in ops) switch op {
                        case ReplaceText(text): expected = text;
                        case _:
                    }
                case _:
            }

            Assert.equals(expected, Store.answer(replay(name).exchanges[0]), 'answer for $name');
        }
    }

    /**
     * `research_complete` is not success. The recorded upstream failure emits
     * it and *then* fails, so the two must be independent fields.
     */
    function testAFailedSessionKeepsItsProgressAndCarriesTheReason() {
        final exchange = replay("error-upstream-failure").exchanges[0];

        Assert.isTrue(exchange.researchComplete);
        switch exchange.phase {
            case Failed(reason): Assert.isTrue(reason.length > 0, "failure carries a reason");
            case other: Assert.fail('expected Failed, got $other');
        }
    }

    // ── Idempotence under redelivery ───────────────────────────────

    /**
     * The real test of the idempotency key.
     *
     * Each event is applied twice back-to-back, so the duplicate lands while
     * the exchange is still live and the terminal guard cannot mask it. A
     * reducer that appends blocks unconditionally doubles every block here.
     */
    function testDoublingEveryEventInPlaceChangesNothing() {
        for (name in Fixtures.names) {
            final once = replay(name);

            var doubled = submitted();
            for (event in decoded(name)) {
                doubled = Store.reduce(doubled, Stream(event));
                doubled = Store.reduce(doubled, Stream(event));
            }

            Assert.equals(frozen(once), frozen(doubled), 'doubled events for $name');
        }
    }

    /** The whole transcript redelivered after it finished — a reconnect that replays. */
    function testReplayingTheWholeTranscriptChangesNothing() {
        for (name in Fixtures.names) {
            final once = replay(name);

            var twice = once;
            for (event in decoded(name)) twice = Store.reduce(twice, Stream(event));

            Assert.equals(frozen(once), frozen(twice), 'replayed transcript for $name');
        }
    }

    /**
     * Why a redelivered block is ignored rather than re-added.
     *
     * Overwriting would reset the block to its empty arrival shape and discard
     * every patch since. That loss is unrecoverable when the block event is
     * redelivered on its own — which is precisely the case redelivery means.
     */
    function testARedeliveredBlockDoesNotDiscardThePatchesAppliedSinceIt() {
        final filled = Store.reduce(
            Store.reduce(streaming(), Stream(BlockAdded(Research("r1", [])))),
            Stream(BlockUpdated("r1", [ReplaceSubSteps([Reasoning("thinking")])]))
        );

        final after = Store.reduce(filled, Stream(BlockAdded(Research("r1", []))));

        Assert.equals(1, after.exchanges[0].blocks.length, "no duplicate block");
        Assert.equals(frozen(filled), frozen(after), "substeps survive the redelivery");
    }

    /** Two distinct blocks must not collapse into one — dedupe keys on id, not on kind. */
    function testDistinctBlockIdsAreBothKept() {
        var state = streaming();
        state = Store.reduce(state, Stream(BlockAdded(Text("t1", "first"))));
        state = Store.reduce(state, Stream(BlockAdded(Text("t2", "second"))));

        Assert.equals(2, state.exchanges[0].blocks.length);
    }

    // ── Terminal states are closed ─────────────────────────────────

    /** Nothing reopens a finished exchange. */
    function testEventsArrivingAfterMessageEndAreIgnored() {
        final done = Store.reduce(streaming(), Stream(MessageEnd));
        final after = Store.reduce(done, Stream(BlockAdded(Text("late", "should not appear"))));

        Assert.equals(frozen(done), frozen(after));
    }

    /** A dropped connection is a distinct failure from a backend error, and equally terminal. */
    function testDisconnectionEndsTheExchangeAndLaterEventsCannotReviveIt() {
        final dropped = Store.reduce(streaming(), User(Disconnected));
        final after = Store.reduce(dropped, Stream(MessageEnd));

        switch dropped.exchanges[0].phase {
            case Failed(reason): Assert.equals("connection lost", reason);
            case other: Assert.fail('expected Failed, got $other');
        }
        Assert.equals(frozen(dropped), frozen(after), "message_end cannot undo a disconnect");
    }

    // ── Divergences are recorded, not swallowed ────────────────────

    /** A patch naming a block that never arrived leaves state alone and says so. */
    function testAPatchForAnUnseenBlockIsRecordedRatherThanDropped() {
        final state = Store.reduce(streaming(), Stream(BlockUpdated("ghost", [ReplaceText("x")])));

        Assert.equals(0, state.exchanges[0].blocks.length);
        Assert.same([PatchRejected("ghost", NoSuchBlock("ghost"))], state.problems);
    }

    /** A pointer aimed at the wrong kind of block is a divergence, not a silent no-op. */
    function testAPointerAimedAtTheWrongBlockKindIsRecorded() {
        var state = Store.reduce(streaming(), Stream(BlockAdded(Text("t1", "answer"))));
        state = Store.reduce(state, Stream(BlockUpdated("t1", [ReplaceSubSteps([])])));

        Assert.same([PatchRejected("t1", PointerTypeMismatch("/subSteps", "text"))], state.problems);
    }

    /**
     * Diagnostics obey the same idempotence rule as everything else. Without
     * the dedupe, replay would leave the rendered state identical and the
     * whole-state comparison would still fail — so this is what lets the
     * replay tests assert on the entire value.
     */
    function testARepeatedDivergenceIsRecordedOnlyOnce() {
        var state = streaming();
        for (_ in 0...3) state = Store.reduce(state, Stream(UnknownEvent("heartbeat")));

        Assert.same([UnmodelledEvent("heartbeat")], state.problems);
    }

    /** Distinct divergences are distinct entries — dedupe must not collapse unrelated problems. */
    function testDifferentDivergencesAreKeptApart() {
        var state = streaming();
        state = Store.reduce(state, Stream(UnknownEvent("alpha")));
        state = Store.reduce(state, Stream(UnknownEvent("beta")));

        Assert.equals(2, state.problems.length);
    }

    /** An unmodelled event is worth recording even with nothing in flight. */
    function testAnUnmodelledEventIsRecordedEvenWhenIdle() {
        final state = Store.reduce(Store.initial("chat-1", Balanced), Stream(UnknownEvent("ping")));

        Assert.same([UnmodelledEvent("ping")], state.problems);
    }

    /** With nothing in flight, an ordinary event has nowhere to go and must not create an exchange. */
    function testStreamEventsWithNothingInFlightAreIgnored() {
        final idle = Store.initial("chat-1", Balanced);
        final after = Store.reduce(idle, Stream(BlockAdded(Text("t1", "orphan"))));

        Assert.equals(frozen(idle), frozen(after));
    }

    // ── User intents ───────────────────────────────────────────────

    /** Submission moves the draft into the exchange and empties the composer. */
    function testSubmittingMovesTheDraftIntoANewExchange() {
        final state = submitted();

        Assert.equals("", state.draft);
        Assert.equals(1, state.exchanges.length);
        Assert.equals("what is haxe?", state.exchanges[0].query);
        Assert.same(Starting, state.exchanges[0].phase);
    }

    /** A blank or whitespace-only draft is not a question. */
    function testABlankDraftDoesNotSubmit() {
        for (draft in ["", "   ", "\n\t "]) {
            var state = Store.reduce(Store.initial("chat-1", Speed), User(DraftChanged(draft)));
            final after = Store.reduce(state, User(Submitted("m1")));

            Assert.equals(0, after.exchanges.length, 'draft ${haxe.Json.stringify(draft)}');
        }
    }

    /** The query is stored trimmed — leading whitespace is composer noise, not content. */
    function testTheSubmittedQueryIsTrimmed() {
        var state = Store.reduce(Store.initial("chat-1", Speed), User(DraftChanged("  spaced  ")));
        state = Store.reduce(state, User(Submitted("m1")));

        Assert.equals("spaced", state.exchanges[0].query);
    }

    /** The mutation's session id is recorded before the stream confirms it. */
    function testAcceptanceRecordsTheSessionAheadOfTheStreamConfirmingIt() {
        final accepted = Store.reduce(submitted(), User(SearchAccepted("sess-9")));
        Assert.same(Connecting("sess-9"), accepted.exchanges[0].phase);

        final connected = Store.reduce(accepted, Stream(Connected("sess-9")));
        Assert.same(Streaming("sess-9"), connected.exchanges[0].phase);
    }

    /** A refused mutation fails the exchange without any stream ever opening. */
    function testARefusedMutationFailsTheExchangeImmediately() {
        final state = Store.reduce(submitted(), User(SearchRejected("chat not found")));

        Assert.same(Failed("chat not found"), state.exchanges[0].phase);
    }

    /** Mode is state, not a parameter threaded through calls. */
    function testChoosingAModeLeavesEverythingElseAlone() {
        final before = submitted();
        final after = Store.reduce(before, User(ModeChosen(Quality)));

        Assert.equals((Quality : String), (after.mode : String));
        Assert.same(before.exchanges, after.exchanges);
    }

    // ── Follow-up history ──────────────────────────────────────────

    /** A finished exchange contributes both halves, in the shape the mutation wants. */
    function testHistoryCarriesFinishedExchangesAsRolePairs() {
        final state = replay("speed-basic");
        final history = Store.history(state);

        Assert.equals(2, history.length);
        Assert.equals("user", history[0].role);
        Assert.equals("assistant", history[1].role);
        Assert.equals(Store.answer(state.exchanges[0]), history[1].content);
    }

    /**
     * A follow-up asked mid-stream must not carry a half-written answer as
     * context, so only finished exchanges contribute.
     */
    function testAnUnfinishedExchangeContributesNoHistory() {
        var state = Store.reduce(streaming(), Stream(BlockAdded(Text("t1", "partial answer"))));

        Assert.equals(0, Store.history(state).length);
    }

    /** A failed exchange is not history either — there is no answer to carry. */
    function testAFailedExchangeContributesNoHistory() {
        Assert.equals(0, Store.history(replay("error-upstream-failure")).length);
    }

    // ── Helpers ────────────────────────────────────────────────────

    /** The recorded transcript, decoded by the real decoder. */
    function decoded(name:String):Array<SearchEvent> {
        return Fixtures.events(name).map(event -> Decode.event(event.name, event.data));
    }

    /** A submitted-then-fully-reduced recording, from the initial state. */
    function replay(name:String):State {
        var state = submitted();
        for (event in decoded(name)) state = Store.reduce(state, Stream(event));
        return state;
    }

    /** One exchange, submitted and awaiting its mutation. */
    function submitted():State {
        final drafted = Store.reduce(Store.initial("chat-1", Speed), User(DraftChanged("what is haxe?")));
        return Store.reduce(drafted, User(Submitted("msg-1")));
    }

    /** One exchange, live and connected — the state most stream events assume. */
    function streaming():State {
        return Store.reduce(submitted(), Stream(Connected("sess-1")));
    }

    /**
     * A comparable snapshot of a whole state value.
     *
     * `Assert.same` walks structures but reports poorly on deep mismatches, and
     * `==` on anonymous structures is reference equality. Serializing gives one
     * string per state, so the replay tests compare *everything* — blocks,
     * phase, draft, problems — in a single assertion that cannot silently skip
     * a field added later.
     */
    function frozen(state:State):String {
        return Serializer.run(state);
    }
}
