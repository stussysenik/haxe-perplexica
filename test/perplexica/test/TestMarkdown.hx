package perplexica.test;

import perplexica.markdown.Ast;
import perplexica.markdown.Markdown;
import perplexica.protocol.Decode;
import utest.Assert;
import utest.Test;

/**
 * Markdown/citation AST tests.
 *
 * Two kinds here, and they check different things. The construct tests pin the
 * shape of each parse; the *literalization* tests assert a property — that
 * hostile input survives into the tree as text, byte for byte — via `plain`,
 * which is deliberately a projection rather than a field lookup so a construct
 * added later cannot quietly hide characters from the assertion.
 */
class TestMarkdown extends Test {
    // ---- citations -------------------------------------------------------

    function testASingleCitationBecomesACitationNodeInPlace() {
        Assert.same(
            [Paragraph([Text("claims "), Citation(1), Text(" and "), Citation(2)])],
            Markdown.parse("claims [1] and [2]")
        );
    }

    /**
     * The form every recorded transcript actually uses. A parser written to the
     * spec's `[n]` example alone leaves all of these as literal text.
     */
    function testAGroupedCitationBecomesOneNodePerNumber() {
        Assert.same(
            [Paragraph([Text("Plataformatec "), Citation(5), Citation(8), Text(".")])],
            Markdown.parse("Plataformatec [5, 8].")
        );
        Assert.same(
            [Paragraph([Citation(2), Citation(5), Citation(10)])],
            Markdown.parse("[2,5,10]")
        );
    }

    function testABracketThatIsNotWhollyNumericStaysText() {
        for (source in ["[]", "[a]", "[1,]", "[1, ]", "[1 2]", "[v2]", "[1.5]"]) {
            Assert.same([Paragraph([Text(source)])], Markdown.parse(source), 'expected $source to stay literal');
        }
    }

    /**
     * Citations are tried only after links. Checking them first would consume
     * `[1]` and leave `(https://example.com)` as stray text with the
     * destination lost.
     */
    function testANumericLinkTextIsALinkNotACitation() {
        Assert.same(
            [Paragraph([Link("https://example.com", [Citation(1)])])],
            Markdown.parse("[[1]](https://example.com)")
        );
        Assert.same(
            [Paragraph([Link("https://example.com", [Text("1")])])],
            Markdown.parse("[1](https://example.com)")
        );
    }

    // ---- hostile input ---------------------------------------------------

    /**
     * The spec's scenario. `<script>` has no representation other than text
     * because `Ast` has no node that could hold it — this asserts the
     * consequence of that omission.
     */
    function testHtmlAppearsOnlyAsLiteralText() {
        final hostile = "<script>alert('xss')</script> and <img src=x onerror=alert(1)>";
        final doc = Markdown.parse(hostile);
        Assert.equals(hostile, plain(doc));
        Assert.same([Paragraph([Text(hostile)])], doc);
    }

    function testAJavascriptHrefLiteralizesTheWholeLink() {
        for (href in ["javascript:alert(1)", "JavaScript:alert(1)", "data:text/html,<script>", "vbscript:x", "//evil.example.com"]) {
            final source = '[click]($href)';
            Assert.same([Paragraph([Text(source)])], Markdown.parse(source), 'expected $href to be refused');
        }
    }

    function testSafeAndRelativeHrefsSurviveAsLinks() {
        Assert.same([Paragraph([Link("https://x.test/a", [Text("a")])])], Markdown.parse("[a](https://x.test/a)"));
        Assert.same([Paragraph([Link("mailto:a@x.test", [Text("a")])])], Markdown.parse("[a](mailto:a@x.test)"));
        Assert.same([Paragraph([Link("/local/path", [Text("a")])])], Markdown.parse("[a](/local/path)"));
        // A colon inside a path is not a scheme.
        Assert.same([Paragraph([Link("/a/b:c", [Text("a")])])], Markdown.parse("[a](/a/b:c)"));
    }

    /**
     * Unterminated delimiters are the other half of literalization: they must
     * degrade to visible text, not swallow the rest of the answer.
     */
    function testUnterminatedDelimitersStayLiteral() {
        for (source in ["**bold with no close", "*em with no close", "_em with no close", "`code with no close", "[link](no-close"]) {
            Assert.equals(source, plain(Markdown.parse(source)), 'expected $source to stay literal');
        }
    }

    function testEmptyEmphasisRunsStayLiteral() {
        Assert.equals("****", plain(Markdown.parse("****")));
        Assert.equals("**", plain(Markdown.parse("**")));
    }

    // ---- inline constructs ----------------------------------------------

    function testStrongAndEmphasisNest() {
        Assert.same(
            [Paragraph([Strong([Text("José "), Emphasis([Text("Valim")])])])],
            Markdown.parse("**José *Valim***")
        );
    }

    /**
     * Technical answers are full of identifiers. Without the intraword rule
     * `snake_case_name` renders as `snakecasename` with the middle italicized.
     */
    function testUnderscoresInsideAWordDoNotEmphasize() {
        Assert.same([Paragraph([Text("snake_case_name")])], Markdown.parse("snake_case_name"));
        // Opens intraword but closes at a word boundary. `snake_case_name`
        // above is killed by the closing-side guard alone, so without this the
        // opening-side guard could be deleted with every test still green.
        Assert.same([Paragraph([Text("trailing_underscore_")])], Markdown.parse("trailing_underscore_"));
        // ...and the mirror: opens at a boundary, closes intraword.
        Assert.same([Paragraph([Text("_leading_underscore")])], Markdown.parse("_leading_underscore"));
        Assert.same([Paragraph([Emphasis([Text("word")])])], Markdown.parse("_word_"));
    }

    function testCodeSpansAreNeverReparsed() {
        Assert.same(
            [Paragraph([Text("use "), CodeSpan("**not bold** [1] <b>"), Text(" here")])],
            Markdown.parse("use `**not bold** [1] <b>` here")
        );
    }

    function testBackslashEscapesTheNextCharacter() {
        Assert.same([Paragraph([Text("*not em* [1]")])], Markdown.parse("\\*not em\\* \\[1]"));
    }

    // ---- block constructs ------------------------------------------------

    function testHeadingsParseByLevelAndRequireASpace() {
        Assert.same([Heading(1, [Text("Title")])], Markdown.parse("# Title"));
        Assert.same([Heading(3, [Text("Title")])], Markdown.parse("### Title ###"));
        // Seven hashes is not a heading, and neither is a hash with no space.
        Assert.same([Paragraph([Text("####### Title")])], Markdown.parse("####### Title"));
        Assert.same([Paragraph([Text("#Title")])], Markdown.parse("#Title"));
    }

    function testFencedCodeKeepsItsBodyVerbatim() {
        Assert.same(
            [CodeBlock("haxe", "var x = **1**;\n// <b>")],
            Markdown.parse("```haxe\nvar x = **1**;\n// <b>\n```")
        );
        Assert.same([CodeBlock(null, "plain")], Markdown.parse("```\nplain\n```"));
    }

    /**
     * The one construct that does *not* literalize when unterminated: a
     * streaming answer sits inside an unclosed fence constantly, and
     * literalizing would flip the tail between code and prose on every token.
     */
    function testAnUnclosedFenceRunsToTheEnd() {
        Assert.same([CodeBlock("js", "const a = 1;")], Markdown.parse("```js\nconst a = 1;"));
    }

    function testListsParseFlatAndKeepTheirStartingNumber() {
        Assert.same(
            [Bullets([[Text("one")], [Citation(2)]])],
            Markdown.parse("- one\n* [2]")
        );
        Assert.same(
            [Numbers(3, [[Text("three")], [Text("four")]])],
            Markdown.parse("3. three\n4) four")
        );
    }

    function testBlankLinesSeparateParagraphsAndBlocksInterruptThem() {
        Assert.same(
            [Paragraph([Text("one")]), Paragraph([Text("two")]), Heading(2, [Text("h")]), Bullets([[Text("i")]])],
            Markdown.parse("one\n\ntwo\n## h\n- i")
        );
    }

    function testAParagraphKeepsItsSoftBreaks() {
        Assert.same([Paragraph([Text("one\ntwo")])], Markdown.parse("one\ntwo"));
    }

    function testEmptyInputParsesToAnEmptyDocument() {
        Assert.same([], Markdown.parse(""));
        Assert.same([], Markdown.parse("\n\n   \n"));
    }

    // ---- recorded corpus -------------------------------------------------

    /**
     * Cross-checks the parser against an independent oracle over the real
     * answers: every `[..]` group a plain scan finds must appear as the same
     * ordered `Citation` numbers in the tree. Constructed inputs can be written
     * to match whatever the parser happens to do; this cannot.
     */
    function testRecordedAnswersYieldExactlyTheCitationsTheyContain() {
        var answers = 0;
        for (name in Fixtures.names) {
            for (answer in answerTexts(name)) {
                answers++;
                Assert.same(scanCitations(answer), citationsOf(Markdown.parse(answer)), 'citations in $name');
            }
        }
        // Guards the loop itself: a fixture-reading bug would otherwise make
        // this test pass by examining nothing.
        Assert.equals(3, answers);
    }

    /**
     * The corpus is `**bold**` and citations over plain paragraphs, so a
     * correct parse contains no unresolved delimiter left in any text run.
     */
    function testRecordedAnswersParseIntoParagraphsWithNoStrayMarkup() {
        for (name in Fixtures.names) {
            for (answer in answerTexts(name)) {
                final doc = Markdown.parse(answer);
                for (block in doc) switch block {
                    case Paragraph(_):
                    case other: Assert.fail('unexpected block in $name: $other');
                }
                Assert.isFalse(plain(doc).indexOf("**") != -1, 'unresolved ** in $name');
                Assert.isTrue(doc.length > 0, 'no blocks parsed for $name');
            }
        }
    }

    // ---- helpers ---------------------------------------------------------

    /** Every literal character the tree carries, in order. Delimiters are gone; content is not. */
    static function plain(doc:Doc):String {
        final buf = new StringBuf();
        for (block in doc) switch block {
            case Paragraph(children) | Heading(_, children): buf.add(inlineText(children));
            case CodeBlock(_, value): buf.add(value);
            case Bullets(items) | Numbers(_, items): for (item in items) buf.add(inlineText(item));
        }
        return buf.toString();
    }

    static function inlineText(nodes:Array<Inline>):String {
        final buf = new StringBuf();
        for (node in nodes) switch node {
            case Text(value) | CodeSpan(value): buf.add(value);
            case Emphasis(children) | Strong(children) | Link(_, children): buf.add(inlineText(children));
            case Citation(index): buf.add('[$index]');
        }
        return buf.toString();
    }

    static function citationsOf(doc:Doc):Array<Int> {
        final out = [];
        function walk(nodes:Array<Inline>) {
            for (node in nodes) switch node {
                case Citation(index): out.push(index);
                case Emphasis(children) | Strong(children) | Link(_, children): walk(children);
                case Text(_) | CodeSpan(_):
            }
        }
        for (block in doc) switch block {
            case Paragraph(children) | Heading(_, children): walk(children);
            case Bullets(items) | Numbers(_, items): for (item in items) walk(item);
            case CodeBlock(_, _):
        }
        return out;
    }

    /** Independent of the parser: a literal scan for `[` digits/commas `]`. */
    static function scanCitations(source:String):Array<Int> {
        final out = [];
        var i = 0;
        while (i < source.length) {
            if (source.charAt(i) != "[") {
                i++;
                continue;
            }
            final close = source.indexOf("]", i + 1);
            if (close == -1) break;
            final inner = source.substring(i + 1, close);
            var numeric = inner.length > 0;
            for (index in 0...inner.length) {
                final c = inner.charAt(index);
                if (!(c >= "0" && c <= "9") && c != "," && c != " ") numeric = false;
            }
            if (numeric) for (part in inner.split(",")) {
                final digits = StringTools.trim(part);
                if (digits != "") out.push(Std.parseInt(digits));
            }
            i = close + 1;
        }
        return out;
    }

    /** The `text` blocks of a recorded transcript — the answer markdown itself. */
    static function answerTexts(name:String):Array<String> {
        final out = [];
        for (event in Fixtures.events(name)) {
            switch Decode.event(event.name, event.data) {
                case BlockAdded(Text(_, text)): out.push(text);
                case _:
            }
        }
        return out;
    }
}
