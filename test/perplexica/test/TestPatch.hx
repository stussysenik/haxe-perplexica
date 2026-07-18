package perplexica.test;

import perplexica.protocol.Decode;
import perplexica.protocol.Patch;
import perplexica.protocol.Wire;
import utest.Assert;
import utest.Test;

/**
 * Task 2.2 — the RFC-6902 subset applier.
 *
 * The `/subSteps` half is proven against the recorded transcripts: applying
 * every patch a fixture contains must land on the state that fixture's last
 * patch describes. The `/data` half is proven against synthesized
 * whole-value replaces, because the fixtures were captured with the backend's
 * streaming flag off and so contain none — see `Wire.PatchOp`. Those tests
 * move onto real transcripts once flag-on fixtures are recorded.
 */
class TestPatch extends Test {
    // ── Fixture-driven: /subSteps ──────────────────────────────────

    /**
     * Reducing a whole transcript must reproduce its final recorded state.
     *
     * Since every patch is a whole-value replace, the correct end state is by
     * construction the value of the *last* patch aimed at each block — so the
     * fixture carries its own expected answer and this cannot pass vacuously
     * against a hand-written guess.
     */
    function testReducingATranscriptLandsOnItsFinalRecordedState() {
        var checked = 0;

        for (name in Fixtures.names) {
            var blocks:Array<Block> = [];
            var lastPatchPerBlock = new Map<String, Array<SubStep>>();

            for (event in Fixtures.events(name)) {
                switch Decode.event(event.name, event.data) {
                    case BlockAdded(block):
                        blocks.push(block);

                    case BlockUpdated(blockId, ops):
                        switch Patch.apply(blocks, blockId, ops) {
                            case Patched(next): blocks = next;
                            case Rejected(error): Assert.fail('$name: patch rejected: $error');
                        }
                        for (op in ops) switch op {
                            case ReplaceSubSteps(subSteps): lastPatchPerBlock.set(blockId, subSteps);
                            case _:
                        }

                    case _:
                }
            }

            for (blockId => expected in lastPatchPerBlock) {
                final block = find(blocks, blockId);
                switch block {
                    case Research(_, subSteps):
                        Assert.same(expected, subSteps, '$name/$blockId final substeps');
                        checked++;
                    case other:
                        Assert.fail('$name: expected research block, got $other');
                }
            }
        }

        // Guards the loop itself: a fixture set that stopped containing patches
        // would otherwise let this test pass having asserted nothing.
        Assert.isTrue(checked > 0, "no patched blocks found across fixtures");
    }

    /** No fixture patch may be rejected — a rejection means the modelled subset drifted. */
    function testEveryRecordedPatchIsWithinTheModelledSubset() {
        for (name in Fixtures.names) {
            for (event in Fixtures.events(name)) {
                switch Decode.event(event.name, event.data) {
                    case BlockUpdated(_, ops):
                        for (op in ops) switch op {
                            case UnsupportedOp(rawOp, path):
                                Assert.fail('$name: unmodelled patch op "$rawOp" at "$path"');
                            case _: Assert.isTrue(true);
                        }
                    case _:
                }
            }
        }
    }

    // ── Synthesized: /data, the streaming shape ────────────────────

    /**
     * Streaming sends the whole accumulated answer each time, not a delta, so
     * the final text is the last patch's value — not a concatenation of them.
     * A client that appended would produce "TheThe qui…" here.
     */
    function testAccumulatingDataReplacesEndOnTheLastValueNotTheirConcatenation() {
        final id = "text-block";
        final accumulated = ["The", "The quick", "The quick brown fox"];

        var blocks:Array<Block> = [Text(id, "")];
        for (value in accumulated) {
            switch Patch.apply(blocks, id, [ReplaceText(value)]) {
                case Patched(next): blocks = next;
                case Rejected(error): Assert.fail('rejected: $error');
            }
        }

        Assert.same([Text(id, "The quick brown fox")], blocks);
    }

    /** Replay after a reconnect must not corrupt state — the idempotency claim. */
    function testApplyingTheSamePatchTwiceIsANoOp() {
        final id = "research-block";
        final ops = [ReplaceSubSteps([Searching(["haxe"]), Reasoning("thinking")])];

        final once = expectPatched([Research(id, [])], id, ops);
        final twice = expectPatched(once, id, ops);

        Assert.same(once, twice);
    }

    // ── Rejections ─────────────────────────────────────────────────

    function testPatchForAnUnseenBlockIsRejected() {
        switch Patch.apply([Text("known", "hi")], "unknown", [ReplaceText("x")]) {
            case Rejected(NoSuchBlock(blockId)): Assert.equals("unknown", blockId);
            case other: Assert.fail('expected NoSuchBlock, got $other');
        }
    }

    function testUnsupportedPointerIsRejectedCarryingItsOpAndPath() {
        switch Patch.apply([Text("id", "hi")], "id", [UnsupportedOp("add", "/nested/0")]) {
            case Rejected(UnsupportedPointer(op, path)):
                Assert.equals("add", op);
                Assert.equals("/nested/0", path);
            case other: Assert.fail('expected UnsupportedPointer, got $other');
        }
    }

    function testPointerAimedAtTheWrongBlockKindIsRejected() {
        switch Patch.apply([Text("id", "hi")], "id", [ReplaceSubSteps([])]) {
            case Rejected(PointerTypeMismatch(path, kind)):
                Assert.equals("/subSteps", path);
                Assert.equals("text", kind);
            case other: Assert.fail('expected PointerTypeMismatch, got $other');
        }
    }

    /** A rejected op must leave the input untouched, not apply a prefix of the batch. */
    function testABatchWithABadOpAppliesNoneOfIt() {
        final id = "research-block";
        final before:Array<Block> = [Research(id, [])];

        switch Patch.apply(before, id, [ReplaceSubSteps([Reasoning("first")]), UnsupportedOp("remove", "/x")]) {
            case Rejected(_): Assert.same([Research(id, [])], before);
            case Patched(next): Assert.fail('expected rejection, got $next');
        }
    }

    // ── Helpers ────────────────────────────────────────────────────

    function expectPatched(blocks:Array<Block>, blockId:String, ops:Array<PatchOp>):Array<Block> {
        return switch Patch.apply(blocks, blockId, ops) {
            case Patched(next): next;
            case Rejected(error): Assert.fail('unexpected rejection: $error'); blocks;
        }
    }

    function find(blocks:Array<Block>, blockId:String):Null<Block> {
        for (block in blocks) if (Patch.idOf(block) == blockId) return block;
        return null;
    }
}
