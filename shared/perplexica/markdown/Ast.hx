package perplexica.markdown;

/**
 * The answer-markdown syntax tree: shapes only, no behaviour.
 *
 * This module is the sanitization boundary, and it works by omission rather
 * than by filtering. There is no `RawHtml` node and no node carrying an
 * unconstrained string that a renderer is expected to interpret as markup, so
 * a renderer walking this tree *cannot* emit markup the parser did not choose
 * to construct. `<script>` in an answer has exactly one possible destination
 * here: `Text("<script>")`. That is what replaces DOMPurify — nothing is
 * scrubbed, because nothing dangerous is ever representable.
 *
 * The one field that survives as an uninterpreted string is `Link.href`, which
 * is the remaining injection route (`javascript:`), so `Markdown` scheme-checks
 * it at construction and literalizes the link when it fails. A `Link` in a tree
 * is therefore a link whose href is already safe to attach to a DOM node.
 */

/**
 * A span within a line.
 *
 * `Citation` is the reason this AST exists at all: the renderer needs citations
 * as tappable nodes positioned in the text, not as `[5, 8]` left in a string
 * for a regex at render time.
 */
enum Inline {
    Text(value:String);

    /** `*one asterisk*` or `_one underscore_`. */
    Emphasis(children:Array<Inline>);

    /** `**two asterisks**`. */
    Strong(children:Array<Inline>);

    /** Backtick span. Its content is literal by definition — never re-parsed. */
    CodeSpan(value:String);

    /** `href` has passed `Markdown`'s scheme check; see this module's note. */
    Link(href:String, children:Array<Inline>);

    /**
     * One source reference.
     *
     * The backend writes citations grouped — `[5, 8]` and `[2, 5, 10]` are the
     * shapes that actually occur in every recorded transcript — and a group
     * becomes one `Citation` per number, in order. The AST keeps them separate
     * because each is independently tappable and resolves to a different
     * source; presenting `[5, 8]` as one visual cluster is a rendering
     * decision, not a parsing one.
     */
    Citation(index:Int);
}

/** A block-level element. Blocks are the top level of a document; there is no nesting. */
enum Block {
    Paragraph(children:Array<Inline>);

    /** ATX only (`## Heading`). `level` is 1–6. */
    Heading(level:Int, children:Array<Inline>);

    /** Fenced only. `language` is the info string, or null when the fence was bare. */
    CodeBlock(language:Null<String>, value:String);

    /** `-`, `*`, or `+` items, flattened — the corpus has no nested lists. */
    Bullets(items:Array<Array<Inline>>);

    /** `1.` items. `start` is the first marker's number, so `3.` renders as `3.`. */
    Numbers(start:Int, items:Array<Array<Inline>>);
}

/** A parsed answer, in render order. */
typedef Doc = Array<Block>;
