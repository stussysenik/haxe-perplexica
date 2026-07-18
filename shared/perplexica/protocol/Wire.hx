package perplexica.protocol;

/**
 * Typed model of the backend's SSE wire format.
 *
 * Shapes here mirror what the recorded fixtures in `test/fixtures/` actually
 * contain, not what the backend's docstrings claim. Notably `block_id` is
 * snake_case on the wire even though the Elixir moduledoc says `blockId`.
 *
 * Every sum type carries an `Unknown*` variant: a backend that grows a new
 * block kind must degrade to "render nothing for this one", never to a decode
 * failure that drops the rest of the stream.
 */

/** A retrieved web result, as carried by `source` blocks and `searchResults` substeps. */
typedef Source = {
    final title:String;
    final url:String;
    final content:String;
}

/** One step of the research block's visible progress. */
enum SubStep {
    /** Queries the backend issued to the search provider. */
    Searching(queries:Array<String>);

    /** Results those queries returned. */
    SearchResults(sources:Array<Source>);

    /** Model reasoning text shown in the think box. */
    Reasoning(text:String);

    UnknownSubStep(kind:String);
}

/** A unit of message content. Blocks are identified by a server-assigned uuid. */
enum Block {
    /** Progress container; its `subSteps` are replaced wholesale by patches. */
    Research(id:String, subSteps:Array<SubStep>);

    Sources(id:String, sources:Array<Source>);

    /**
     * The answer. Delivered complete in one event when the backend's streaming
     * flag is off (as in every recorded fixture); when on, this arrives empty
     * and is filled by successive whole-value `/data` replaces.
     */
    Text(id:String, text:String);

    /** Follow-up chips. Empty in every recorded run so far. */
    Suggestions(id:String, suggestions:Array<String>);

    UnknownBlock(id:String, kind:String);
}

/**
 * The JSON-Patch subset the backend emits. Both variants are whole-value
 * replaces, never deltas — so applying one twice is a no-op, which is what
 * makes `(block_id, path)` last-write-wins a sound idempotency key.
 *
 * Only `/subSteps` appears in the recorded fixtures, which were captured with
 * `Perplexica.Search.Features.streaming?/0` off. With the flag on, the backend
 * emits `/data` replaces carrying the *whole accumulated answer* every ~24
 * chars (`@stream_coalesce_chars`), and on the error/timeout paths to preserve
 * a partial answer. Never a delta — the client replaces, never appends.
 */
enum PatchOp {
    ReplaceSubSteps(subSteps:Array<SubStep>);
    ReplaceText(text:String);
    UnsupportedOp(op:String, path:String);
}

/** One decoded SSE event. The variant is chosen by the `event:` line's name. */
enum SearchEvent {
    /** Always first; echoes the session id from the `startSearch` mutation. */
    Connected(sessionId:String);

    BlockAdded(block:Block);
    BlockUpdated(blockId:String, patch:Array<PatchOp>);
    ResearchComplete;

    /** Terminal, success. */
    MessageEnd;

    /** Terminal, failure. Carries the backend's human-readable reason. */
    Failed(message:String);

    /** An event name this client does not model. Carried, not thrown. */
    UnknownEvent(name:String);
}
