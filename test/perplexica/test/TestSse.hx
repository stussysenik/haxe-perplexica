package perplexica.test;

import haxe.io.Bytes;
import perplexica.protocol.Sse;
import utest.Assert;
import utest.Test;

/**
 * Task 2.3 — the incremental SSE parser.
 *
 * The claim under test is that framing is independent of chunking: the same
 * transcript must produce the same events whether it arrives whole or one
 * byte at a time. Most tests here therefore feed the *same* input two ways
 * and compare, rather than asserting against a hand-written expectation that
 * could drift with the implementation.
 */
class TestSse extends Test {
    // ── Chunk independence ─────────────────────────────────────────

    function testAFrameSplitAcrossThreeChunksYieldsOneEvent() {
        final frame = "event: block\ndata: {\"q\":\"café à Zürich\"}\n\n";
        final bytes = Bytes.ofString(frame);

        // Split points chosen to cut the two-byte "é" and "ü" sequences: the
        // first is at the byte after "caf", the second mid-"Zürich".
        final cut1 = Bytes.ofString("event: block\ndata: {\"q\":\"caf").length + 1;
        final cut2 = Bytes.ofString("event: block\ndata: {\"q\":\"café à Zü").length - 1;

        final parser = new Sse();
        final events = parser.feed(bytes.sub(0, cut1))
            .concat(parser.feed(bytes.sub(cut1, cut2 - cut1)))
            .concat(parser.feed(bytes.sub(cut2, bytes.length - cut2)));

        Assert.equals(1, events.length);
        Assert.equals("block", events[0].name);
        Assert.equals("{\"q\":\"café à Zürich\"}", events[0].data);
    }

    /**
     * A `\r\n` cut in half must not read as two line endings.
     *
     * If the parser dispatched on the trailing `\r` it would see a phantom
     * blank line and split this single frame into two events — the reason
     * `consume` holds a trailing `\r` back.
     */
    function testACrLfSplitAcrossChunksIsOneLineEnding() {
        final parser = new Sse();
        final first = parser.feed(Bytes.ofString("event: block\r"));
        final rest = parser.feed(Bytes.ofString("\ndata: one\r\n\r\n"));

        Assert.equals(0, first.length);
        Assert.equals(1, rest.length);
        Assert.equals("block", rest[0].name);
        Assert.equals("one", rest[0].data);
    }

    function testCrlfFramingMatchesLfFraming() {
        final lf = "event: a\ndata: 1\n\nevent: b\ndata: 2\n\n";
        final crlf = StringTools.replace(lf, "\n", "\r\n");

        Assert.same(feedWhole(lf), feedWhole(crlf));
    }

    // ── Fields ─────────────────────────────────────────────────────

    function testKeepaliveCommentsEmitNothingAndLeaveStateIntact() {
        final withKeepalives = ":ok\n\nevent: a\ndata: 1\n\n:ok\n:ok\n\nevent: b\ndata: 2\n\n";
        final without = "event: a\ndata: 1\n\nevent: b\ndata: 2\n\n";

        Assert.same(feedWhole(without), feedWhole(withKeepalives));
    }

    function testMultipleDataLinesJoinWithNewlines() {
        final events = feedWhole("event: a\ndata: one\ndata: two\ndata:\n\n");

        Assert.equals(1, events.length);
        Assert.equals("one\ntwo\n", events[0].data);
    }

    function testIdPersistsAcrossLaterEventsAndRetryIsCaptured() {
        final parser = new Sse();
        final events = parser.feed(Bytes.ofString("retry: 2500\nid: 7\nevent: a\ndata: 1\n\nevent: b\ndata: 2\n\n"));

        Assert.equals(2500, parser.retryMs);
        Assert.equals("7", parser.lastEventId);
        Assert.equals("7", events[0].id);
        Assert.equals("7", events[1].id);
    }

    function testNonNumericRetryIsIgnoredRatherThanZeroed() {
        final parser = new Sse();
        parser.feed(Bytes.ofString("retry: 2500\n\nretry: soon\nevent: a\ndata: 1\n\n"));

        Assert.equals(2500, parser.retryMs);
    }

    function testUnknownFieldsAndValuelessLinesAreIgnored() {
        final noisy = "unknown: x\nevent: a\nvalueless\ndata: 1\n\n";
        Assert.same(feedWhole("event: a\ndata: 1\n\n"), feedWhole(noisy));
    }

    /**
     * Only one space after the colon is part of the framing; the rest is data.
     * Getting this wrong silently trims leading indentation out of streamed
     * markdown, which no downstream test would notice.
     */
    function testOnlyOneSpaceAfterTheColonIsStripped() {
        final events = feedWhole("event: a\ndata:   padded\n\n");
        Assert.equals("  padded", events[0].data);
    }

    function testABlockWithNoDataDispatchesNothingAndResetsTheName() {
        final events = feedWhole("event: a\n\ndata: 1\n\n");

        Assert.equals(1, events.length);
        Assert.equals("message", events[0].name);
    }

    function testAnUnterminatedTrailingFrameIsNotDispatched() {
        Assert.equals(1, feedWhole("event: a\ndata: 1\n\nevent: b\ndata: 2\n").length);
    }

    // ── Against the recorded transcripts ───────────────────────────

    /**
     * Every recorded transcript, fed one byte at a time, must frame identically
     * to `Fixtures.events()` reading it whole.
     *
     * This is the chunk-independence claim proven on real backend output rather
     * than on strings written to suit the parser. The `checked > 0` guard means
     * an empty or unreadable fixture set fails loudly instead of passing having
     * compared nothing.
     */
    function testRecordedTranscriptsFrameIdenticallyOneByteAtATime() {
        var checked = 0;

        for (name in Fixtures.names) {
            final bytes = Bytes.ofString(Fixtures.raw(name));
            final parser = new Sse();
            final events = [];
            for (i in 0...bytes.length) {
                for (event in parser.feed(bytes.sub(i, 1))) events.push(event);
            }

            final expected = Fixtures.events(name);
            Assert.equals(expected.length, events.length, 'event count for $name');
            for (i => want in expected) {
                Assert.equals(want.name, events[i].name, 'event $i name in $name');
                Assert.equals(want.data, events[i].data, 'event $i data in $name');
            }
            checked += expected.length;
        }

        Assert.isTrue(checked > 0);
    }

    static function feedWhole(text:String):Array<SseEvent> {
        return new Sse().feed(Bytes.ofString(text));
    }
}
