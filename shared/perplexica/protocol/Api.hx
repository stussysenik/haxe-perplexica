package perplexica.protocol;

/**
 * Typed model of the backend's GraphQL surface.
 *
 * Shapes mirror the recorded pairs in `test/fixtures/graphql/`, captured from a
 * live backend. Field names are camelCase here because Absinthe's default
 * adapter camelises the snake_case schema on the way out — `field :session_id`
 * is `sessionId` on the wire.
 *
 * That adapter is why this module and `Wire` disagree about casing: SSE is
 * written by a hand-rolled controller that serialises JSON directly and never
 * passes through Absinthe, so it emits `block_id`. Same backend, two naming
 * regimes, one mechanical rule — GraphQL is camel, SSE is snake.
 */

/**
 * One operation, ready to POST. `variables` is already-encoded JSON rather than
 * a structure, so that building the body is a concatenation and the escaping
 * happens exactly once, at the point the values are known.
 */
typedef Request = {
    final query:String;
    final variables:String;
}

/** Timestamps arrive as `"2026-07-18 23:22:21.899825Z"` — space-separated, not ISO-8601's `T`. Kept as the string the server sent; parsing is the caller's problem and its format is not ours to assume. */
typedef Timestamp = String;

/**
 * A conversation. The three lifecycle timestamps are the state machine: each is
 * null unless the chat is in that state, and they compose (a chat can be
 * bookmarked *and* archived).
 */
typedef Chat = {
    final id:String;
    final title:String;
    final createdAt:Null<Timestamp>;
    final bookmarkedAt:Null<Timestamp>;
    final archivedAt:Null<Timestamp>;
    final trashedAt:Null<Timestamp>;

    /**
     * When the background purger will hard-delete this chat: exactly
     * `trashedAt + 30 days`, derived server-side at read time rather than
     * stored. Non-null only while `trashedAt` is.
     */
    final purgesAt:Null<Timestamp>;
}

/** A recorded exchange. `responseBlocks` is the stored block array, decoded by `Decode.block`. */
typedef Message = {
    final id:String;
    final messageId:String;
    final chatId:String;
    final query:String;
    final status:String;
    final createdAt:Null<Timestamp>;
    final blocks:Array<Wire.Block>;
}

/**
 * Per-mode research configuration.
 *
 * `budgetMs` is the operator-set soft cap on the research loop. `measuredEtaMs`
 * is a separate, telemetry-derived total estimate that stays null until the
 * backend has observed enough runs of that mode — every recorded fixture has it
 * null, so the client must have a static fallback.
 */
typedef ModeConfig = {
    final mode:String;
    final maxIterations:Int;
    final budgetMs:Int;
    final measuredEtaMs:Null<Int>;
}

typedef ModelInfo = {
    final key:String;
    final name:String;
}

/**
 * Circuit-breaker state of a model provider. The backend's registry only ever
 * produces `:healthy`, `:degraded` or `:down`; every recorded fixture shows
 * `healthy`, so the other two are source-derived rather than fixture-backed.
 */
enum ProviderHealth {
    Healthy;
    Degraded;
    Down;
    UnknownHealth(raw:String);
}

typedef Provider = {
    final key:String;
    final health:ProviderHealth;
    final chatModels:Array<ModelInfo>;

    /** Empty for chat-only providers — two of the three recorded ones. */
    final embeddingModels:Array<ModelInfo>;
}

/** What `startSearch` returns. The session id is the SSE subscription topic. */
typedef SearchStart = {
    final sessionId:String;
    final status:String;
}

/**
 * One entry of the response's `errors` array.
 *
 * The recorded fixtures show three populations, told apart by which optional
 * parts are present:
 *
 * - **Validation** — `path` empty. The document never reached a resolver, so
 *   there is no `data` key at all. One malformed query can yield several.
 * - **Resolver** — `path` set, no `code`. Prose only, e.g. "Chat not found".
 * - **Domain** — `path` and `code` set, `fields` populated. The only
 *   machine-readable channel; `message` degrades to a bare "validation failed".
 *
 * Branch on `code` and `fields`, never on `message` — it is prose meant for a
 * human and the backend rewords it freely.
 */
typedef GqlError = {
    final message:String;

    /** Response path to the field that failed; empty for validation errors. */
    final path:Array<String>;

    /** `extensions.code`, e.g. `"validation_failed"`. Null unless the backend classified the failure. */
    final code:Null<String>;

    /** `extensions.fields` flattened: which input field was bad, and why. */
    final fields:Array<{final field:String; final problem:String;}>;
}

/**
 * The result of one GraphQL call.
 *
 * The split that matters is `Rejected` vs `Transport`. A rejected operation
 * reached the GraphQL layer and came back with a structured explanation the UI
 * can act on; a transport failure never got there, and its body is not a
 * GraphQL envelope — retrying may help, parsing it will not.
 *
 * That distinction is not theoretical here. An unknown path on this backend
 * answers **302 to a different origin** (the Redwood dev server on :8910), not
 * 404 — so a client that follows redirects gets HTML from another process. See
 * `Gql`'s note on redirect handling.
 */
enum Reply<T> {
    Ok(value:T);

    /** The server ran the request and refused it. Always at least one error. */
    Refused(errors:Array<GqlError>);

    /** The response was not a GraphQL envelope: HTML, a redirect, truncation, a dead socket. */
    Transport(problem:String);
}
