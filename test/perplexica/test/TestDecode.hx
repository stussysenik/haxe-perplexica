package perplexica.test;

import perplexica.protocol.Decode;
import perplexica.protocol.Wire;
import utest.Assert;
import utest.Test;

/**
 * Decoder suite, run against the recorded transcripts rather than hand-written
 * JSON — the fixtures are the contract.
 */
class TestDecode extends Test {
    /** Nothing in any recorded transcript may decode to an unknown variant. */
    function testEveryRecordedEventDecodesToAModelledVariant() {
        for (name in Fixtures.names) {
            for (e in Fixtures.events(name)) {
                final decoded = Decode.event(e.name, e.data);
                switch decoded {
                    case UnknownEvent(n):
                        Assert.fail('$name: unmodelled event "$n"');
                    case BlockAdded(UnknownBlock(_, kind)):
                        Assert.fail('$name: unmodelled block type "$kind"');
                    case BlockUpdated(_, patch):
                        for (op in patch) switch op {
                            case UnsupportedOp(o, p): Assert.fail('$name: unmodelled patch $o $p');
                            case ReplaceSubSteps(steps):
                                for (s in steps) switch s {
                                    case UnknownSubStep(k): Assert.fail('$name: unmodelled substep "$k"');
                                    case _:
                                }
                            case _:
                        }
                    case _:
                }
            }
        }
        Assert.pass();
    }

    /** Every transcript opens with `connected` and closes with a terminal event. */
    function testTranscriptsAreWellFormedSessions() {
        for (name in Fixtures.names) {
            final decoded = Fixtures.events(name).map(e -> Decode.event(e.name, e.data));
            Assert.isTrue(decoded.length > 0, '$name: empty transcript');

            switch decoded[0] {
                case Connected(sessionId): Assert.isTrue(sessionId.length > 0, '$name: blank session id');
                case other: Assert.fail('$name: opened with $other, expected Connected');
            }

            switch decoded[decoded.length - 1] {
                case MessageEnd | Failed(_):
                case other: Assert.fail('$name: ended with $other, expected a terminal event');
            }
        }
    }

    function testResearchBlockCarriesItsSubStepsThroughPatches() {
        final substeps = [];
        for (e in Fixtures.events("quality-think")) {
            switch Decode.event(e.name, e.data) {
                case BlockUpdated(blockId, patch):
                    Assert.isTrue(blockId.length > 0, "patch arrived without a block_id");
                    for (op in patch) switch op {
                        case ReplaceSubSteps(steps): substeps.push(steps);
                        case _:
                    }
                case _:
            }
        }
        Assert.isTrue(substeps.length > 0, "quality-think recorded no substep patches");

        // Patches carry the full array, so each one is at least as long as the
        // last — this is the property that makes replace-not-append correct.
        var previous = 0;
        for (steps in substeps) {
            Assert.isTrue(steps.length >= previous, "substep patch shrank; not a full-value replace");
            previous = steps.length;
        }
    }

    function testSourcesDecodeWithMetadataFlattened() {
        var found = 0;
        for (e in Fixtures.events("balanced-cited")) {
            switch Decode.event(e.name, e.data) {
                case BlockAdded(Sources(_, sources)):
                    Assert.isTrue(sources.length > 0, "source block carried no sources");
                    for (s in sources) {
                        Assert.isTrue(s.url.length > 0, "source missing url");
                        Assert.isTrue(s.title.length > 0, "source missing title");
                        found++;
                    }
                case _:
            }
        }
        Assert.isTrue(found > 0, "balanced-cited recorded no source block");
    }

    function testTerminalErrorCarriesItsReason() {
        final last = Fixtures.events("error-upstream-failure")
            .map(e -> Decode.event(e.name, e.data))
            .pop();
        switch last {
            case Failed(message): Assert.equals("Failed to generate answer", message);
            case other: Assert.fail('expected Failed, got $other');
        }
    }

    /** Tolerance: unmodelled input degrades to an Unknown variant, never an exception. */
    function testUnknownInputDegradesInsteadOfThrowing() {
        Assert.same(UnknownEvent("wat"), Decode.event("wat", "{}"));

        switch Decode.event("block", '{"block":{"id":"x","type":"hologram"}}') {
            case BlockAdded(UnknownBlock(id, kind)):
                Assert.equals("x", id);
                Assert.equals("hologram", kind);
            case other: Assert.fail('expected UnknownBlock, got $other');
        }

        switch Decode.event("update_block", '{"block_id":"b","patch":[{"op":"add","path":"/nope","value":1}]}') {
            case BlockUpdated("b", [UnsupportedOp("add", "/nope")]):
            case other: Assert.fail('expected UnsupportedOp, got $other');
        }
    }

    /** Malformed JSON is a decode failure, not a crash. */
    function testMalformedPayloadDegrades() {
        Assert.same(UnknownEvent("block"), Decode.event("block", "{not json"));
    }
}
