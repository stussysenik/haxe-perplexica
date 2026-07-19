package perplexica.markdown;

import perplexica.markdown.Ast;

/**
 * Parses answer markdown into `Ast.Doc`.
 *
 * A CommonMark *subset*, chosen by what the backend actually emits plus what
 * the spec names: paragraphs, ATX headings, fenced code, flat lists, emphasis,
 * code spans, links, citations. Deliberately absent: raw HTML (see `Ast`),
 * indented code blocks (unparseable apart from list continuation without a
 * container stack, and absent from the corpus), setext headings, tables,
 * blockquotes, nested lists, and reference links.
 *
 * The rule for anything unrecognized is *literalization*: it becomes `Text`
 * carrying the original characters. Never dropped, never partially applied.
 * That is what makes hostile input safe without a sanitizer pass — malformed
 * markup degrades to visible text rather than to a rendering decision. It is
 * also why every "unterminated delimiter" case below returns the delimiter as
 * text instead of scanning to end-of-input for a match.
 *
 * The whole answer is re-parsed on every update. Streamed answers arrive as
 * whole-value replaces (see `Patch`), so there is no partial-input state to
 * carry between calls and no incremental parser to justify.
 */
class Markdown {
    /** Schemes a `Link.href` may carry. Anything else literalizes the link. */
    static final safeSchemes = ["http", "https", "mailto"];

    public static function parse(source:String):Doc {
        final lines = StringTools.replace(StringTools.replace(source, "\r\n", "\n"), "\r", "\n").split("\n");
        final blocks:Doc = [];

        var i = 0;
        while (i < lines.length) {
            final line = lines[i];

            if (fenceInfo(line) != null) {
                i = readFence(lines, i, blocks);
            } else if (trimLeft(line) == "") {
                i++;
            } else if (headingLevel(line) > 0) {
                final level = headingLevel(line);
                blocks.push(Heading(level, inlines(headingText(line, level))));
                i++;
            } else if (bulletContent(line) != null) {
                i = readBullets(lines, i, blocks);
            } else if (orderedContent(line) != null) {
                i = readNumbers(lines, i, blocks);
            } else {
                i = readParagraph(lines, i, blocks);
            }
        }

        return blocks;
    }

    // ---- block readers -------------------------------------------------
    // Each takes the index of its first line and returns the index just past
    // its last, so `parse` never has to reason about how far one advanced.

    /**
     * Reads a fenced block through its closing fence.
     *
     * An unclosed fence runs to end of input rather than literalizing, which is
     * the one place unterminated markup is *not* degraded to text: a partial
     * answer mid-stream ends inside its fence constantly, and flipping the
     * whole tail between code and prose on every token would flicker.
     */
    static function readFence(lines:Array<String>, start:Int, out:Doc):Int {
        final language = fenceInfo(lines[start]);
        final body = [];

        var i = start + 1;
        while (i < lines.length && fenceInfo(lines[i]) == null) {
            body.push(lines[i]);
            i++;
        }

        out.push(CodeBlock(language == "" ? null : language, body.join("\n")));
        return i < lines.length ? i + 1 : i;
    }

    static function readBullets(lines:Array<String>, start:Int, out:Doc):Int {
        final items = [];
        var i = start;
        while (i < lines.length) {
            final content = bulletContent(lines[i]);
            if (content == null) break;
            items.push(inlines(content));
            i++;
        }
        out.push(Bullets(items));
        return i;
    }

    static function readNumbers(lines:Array<String>, start:Int, out:Doc):Int {
        final items = [];
        var i = start;
        while (i < lines.length) {
            final content = orderedContent(lines[i]);
            if (content == null) break;
            items.push(inlines(content.text));
            i++;
        }
        out.push(Numbers(orderedContent(lines[start]).number, items));
        return i;
    }

    /**
     * Reads until a blank line or the start of another block.
     *
     * Continuation lines are joined with `\n` rather than a space: a soft break
     * is information the renderer may want (OpenFL wraps differently from the
     * DOM), and both targets collapse it to a space by default anyway.
     */
    static function readParagraph(lines:Array<String>, start:Int, out:Doc):Int {
        final body = [];
        var i = start;
        while (i < lines.length) {
            final line = lines[i];
            if (trimLeft(line) == "" || headingLevel(line) > 0 || fenceInfo(line) != null
                || bulletContent(line) != null || orderedContent(line) != null) break;
            body.push(line);
            i++;
        }
        out.push(Paragraph(inlines(body.join("\n"))));
        return i;
    }

    // ---- line classifiers ----------------------------------------------

    /** Info string for a fence line, or null when the line does not open/close one. */
    static function fenceInfo(line:Null<String>):Null<String> {
        if (line == null) return null;
        final trimmed = trimLeft(line);
        return StringTools.startsWith(trimmed, "```") ? StringTools.trim(trimmed.substr(3)) : null;
    }

    /** 1–6 for an ATX heading, else 0. Requires a space after the hashes, as CommonMark does. */
    static function headingLevel(line:String):Int {
        final trimmed = trimLeft(line);
        var hashes = 0;
        while (hashes < trimmed.length && trimmed.charAt(hashes) == "#") hashes++;
        if (hashes == 0 || hashes > 6) return 0;
        return trimmed.charAt(hashes) == " " ? hashes : 0;
    }

    static function headingText(line:String, level:Int):String {
        final body = trimLeft(line).substr(level + 1);
        // Strip an optional closing run of hashes (`## Title ##`).
        var end = body.length;
        while (end > 0 && body.charAt(end - 1) == "#") end--;
        return StringTools.trim(end < body.length ? body.substr(0, end) : body);
    }

    /** Item text for `- `, `* `, `+ `, or null. */
    static function bulletContent(line:String):Null<String> {
        final trimmed = trimLeft(line);
        if (trimmed.length < 2) return null;
        final marker = trimmed.charAt(0);
        if (marker != "-" && marker != "*" && marker != "+") return null;
        return trimmed.charAt(1) == " " ? StringTools.trim(trimmed.substr(2)) : null;
    }

    /** Marker number and item text for `1. ` / `1) `, or null. */
    static function orderedContent(line:String):Null<{number:Int, text:String}> {
        final trimmed = trimLeft(line);
        var digits = 0;
        while (digits < trimmed.length && isDigit(trimmed.charAt(digits))) digits++;
        if (digits == 0 || digits + 1 >= trimmed.length) return null;

        final delimiter = trimmed.charAt(digits);
        if (delimiter != "." && delimiter != ")") return null;
        if (trimmed.charAt(digits + 1) != " ") return null;

        return {
            number: Std.parseInt(trimmed.substr(0, digits)),
            text: StringTools.trim(trimmed.substr(digits + 2))
        };
    }

    // ---- inline scanner ------------------------------------------------

    /**
     * Scans one block's text into spans.
     *
     * Single pass, left to right. Anything that does not resolve into a
     * construct is flushed into `Text` verbatim, so the concatenation of every
     * `Text`/`CodeSpan` value in the result reconstructs the input minus only
     * the delimiters that were actually consumed.
     */
    static function inlines(source:String):Array<Inline> {
        final out = [];
        var pending = new StringBuf();

        function flush() {
            if (pending.length > 0) {
                out.push(Text(pending.toString()));
                pending = new StringBuf();
            }
        }

        var i = 0;
        while (i < source.length) {
            final c = source.charAt(i);

            // Backslash escape: the next character is always literal.
            if (c == "\\" && i + 1 < source.length) {
                pending.add(source.charAt(i + 1));
                i += 2;
                continue;
            }

            if (c == "`") {
                final span = codeSpan(source, i);
                if (span != null) {
                    flush();
                    out.push(CodeSpan(span.value));
                    i = span.next;
                    continue;
                }
            } else if (c == "*" || c == "_") {
                final span = emphasis(source, i);
                if (span != null) {
                    flush();
                    out.push(span.node);
                    i = span.next;
                    continue;
                }
            } else if (c == "[") {
                final span = bracket(source, i);
                if (span != null) {
                    flush();
                    for (node in span.nodes) out.push(node);
                    i = span.next;
                    continue;
                }
            }

            pending.add(c);
            i++;
        }

        flush();
        return out;
    }

    /** Backtick span with run-length matching, so `` `a`b` `` works. Null when unterminated. */
    static function codeSpan(source:String, start:Int):Null<{value:String, next:Int}> {
        var open = 0;
        while (start + open < source.length && source.charAt(start + open) == "`") open++;

        var i = start + open;
        while (i < source.length) {
            if (source.charAt(i) != "`") {
                i++;
                continue;
            }
            var close = 0;
            while (i + close < source.length && source.charAt(i + close) == "`") close++;
            if (close == open) return {value: source.substring(start + open, i), next: i + close};
            i += close;
        }
        return null;
    }

    /**
     * `**strong**`, `*emphasis*`, or `_emphasis_`. Null when unterminated.
     *
     * Underscore is rejected intraword in both directions, so `snake_case_name`
     * stays one `Text` — technical answers are full of identifiers, and this is
     * the difference between rendering `snake_case_name` and `snakecasename`
     * with the middle italicized.
     */
    static function emphasis(source:String, start:Int):Null<{node:Inline, next:Int}> {
        final marker = source.charAt(start);
        final strong = marker == "*" && source.charAt(start + 1) == "*";
        final width = strong ? 2 : 1;
        final delimiter = strong ? "**" : marker;

        if (marker == "_" && isWordChar(charAt(source, start - 1))) return null;

        // Adjacent delimiters (`**` alone, `****`) have no content to wrap.
        var i = start + width;
        if (i >= source.length || source.charAt(i) == marker) return null;

        while (i < source.length) {
            if (source.charAt(i) == "\\") {
                i += 2;
                continue;
            }
            if (source.substr(i, width) == delimiter) {
                // A closing run longer than this opener (`***` closing a `**`)
                // belongs to nested emphasis: bind the *outermost* delimiters
                // to this opener and leave the inner ones for the recursive
                // parse, so `**a *b***` nests instead of stranding a `*`.
                var run = 0;
                while (i + run < source.length && source.charAt(i + run) == marker) run++;
                final close = run > width ? i + run - width : i;

                if (marker == "_" && isWordChar(charAt(source, close + width))) {
                    i += run;
                    continue;
                }
                final children = inlines(source.substring(start + width, close));
                return {node: strong ? Strong(children) : Emphasis(children), next: close + width};
            }
            i++;
        }
        return null;
    }

    /**
     * Resolves `[`: a link, a citation group, or nothing.
     *
     * Link is tried first because `[1](https://example.com)` is a link whose
     * text happens to be a number — checking citations first would silently
     * swallow the destination.
     *
     * Returns a *list* because one citation group is several nodes: `[5, 8]`
     * yields `Citation(5), Citation(8)`.
     */
    static function bracket(source:String, start:Int):Null<{nodes:Array<Inline>, next:Int}> {
        final close = matching(source, start, "[", "]");
        if (close == -1) return null;

        final inner = source.substring(start + 1, close);

        if (source.charAt(close + 1) == "(") {
            final end = matching(source, close + 1, "(", ")");
            if (end != -1) {
                final href = StringTools.trim(source.substring(close + 2, end));
                // An unsafe or empty destination literalizes the whole link
                // rather than rendering as unlinked text: dropping the href
                // silently would leave a citation-looking span that goes
                // nowhere, which reads as a rendering bug rather than as the
                // hostile input it is.
                if (isSafeHref(href)) return {nodes: [Link(href, inlines(inner))], next: end + 1};
                return {nodes: [Text(source.substring(start, end + 1))], next: end + 1};
            }
        }

        final citations = citationGroup(inner);
        return citations == null ? null : {nodes: citations, next: close + 1};
    }

    /**
     * Parses `5` or `5, 8` or `2,5,10` into one node per number.
     *
     * Null for anything else, including `[]`, `[a]`, and `[1,]` — a bracket
     * that is not wholly a citation group is left as text.
     */
    static function citationGroup(inner:String):Null<Array<Inline>> {
        if (StringTools.trim(inner) == "") return null;

        final nodes = [];
        for (part in inner.split(",")) {
            final digits = StringTools.trim(part);
            if (digits == "") return null;
            for (index in 0...digits.length) if (!isDigit(digits.charAt(index))) return null;
            nodes.push(Citation(Std.parseInt(digits)));
        }
        return nodes;
    }

    /**
     * Scheme allowlist, not a `javascript:` denylist.
     *
     * A denylist loses to `java\tscript:` and friends; this asks what the
     * destination *is* rather than what it is not. Scheme-relative (`//host`)
     * is rejected alongside the rest — a link with no scheme must be a plain
     * relative path.
     */
    static function isSafeHref(href:String):Bool {
        if (href == "" || StringTools.startsWith(href, "//")) return false;

        final colon = href.indexOf(":");
        final slash = href.indexOf("/");
        // A colon after the first path separator is part of the path, not a scheme.
        if (colon == -1 || (slash != -1 && slash < colon)) return true;

        return safeSchemes.indexOf(href.substring(0, colon).toLowerCase()) != -1;
    }

    // ---- character helpers ---------------------------------------------

    /**
     * Index of the delimiter closing the one at `open`, or -1 if unbalanced.
     *
     * Depth-counting rather than `indexOf`, because both bracket pairs nest in
     * practice: `[[1]](url)` puts a citation in the link text, and
     * `(javascript:alert(1))` puts parens in a destination — and finding the
     * *first* `)` there truncates the href to `javascript:alert(1`, which then
     * fails the scheme check for the wrong reason and literalizes only part of
     * the span.
     */
    static function matching(source:String, open:Int, opener:String, closer:String):Int {
        var depth = 0;
        var i = open;
        while (i < source.length) {
            final c = source.charAt(i);
            if (c == "\\") {
                i += 2;
                continue;
            }
            if (c == opener) depth++;
            else if (c == closer) {
                depth--;
                if (depth == 0) return i;
            }
            i++;
        }
        return -1;
    }

    /** `charAt` that yields "" rather than throwing for out-of-range probes. */
    static function charAt(source:String, index:Int):String {
        return index < 0 || index >= source.length ? "" : source.charAt(index);
    }

    static function isDigit(c:String):Bool {
        return c >= "0" && c <= "9";
    }

    static function isWordChar(c:String):Bool {
        return c != "" && (isDigit(c) || (c.toLowerCase() != c.toUpperCase()));
    }

    static function trimLeft(line:String):String {
        return StringTools.ltrim(line);
    }
}
