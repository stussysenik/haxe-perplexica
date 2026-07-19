# Wire fixtures

Recorded transcripts from a live Perplexica Phoenix backend (`AUTH_BYPASS=true`,
`localhost:4000`). Regenerate with `./capture.sh [name]` — see the header there
for the backend boot sequence.

These are the contract. The shared core's decoders, patch applier and reducer
are tested against **what the backend emitted**, not against what we assumed.

| Fixture | Mode | Outcome | Covers |
|---|---|---|---|
| `speed-basic` | speed | `message_end` | shortest happy path, minimal research |
| `quality-think` | quality | `message_end` | reasoning substeps, sources, suggestions |
| `balanced-cited` | balanced | `message_end` | citation-heavy answer, full happy path |
| `error-upstream-failure` | speed | `error` | terminal error after `research_complete` — upstream LLM quota/auth failure |

Each fixture is three files: `.request.json` (GraphQL body), `.response.json`
(the `startSearch` result), `.sse` (raw transcript, bytes as received).

## Observed contract

Request sequence — the **mutation** starts the pipeline; the SSE connect only
subscribes:

1. `POST /api/graphql` → `{data:{startSearch:{sessionId, status:"started"}}}`
2. `GET /api/sse/search/<sessionId>` with `Accept: text/event-stream`

Event types: `connected`, `block`, `update_block`, `research_complete`,
`message_end`, `error`. Terminal: `message_end` or `error`.

Block types: `research` (with `subSteps`), `source`, `text`, `suggestion`.
Substep types: `searching`, `searchResults`, `reasoning`.

Exactly one JSON-Patch op is emitted, a `replace` carrying the **full new
value**, never a delta:

- `{"op":"replace","path":"/subSteps","value":[<full substep array>]}`

That is the *only* op across all four transcripts (15 `update_block` events,
zero on any other path). In particular there are **no `/data` patches** — see
divergence 6.

## GraphQL fixtures (`graphql/`)

Recorded by `capture-graphql.sh`, covering every operation family the client
calls. None of these touch an LLM — they are Postgres and model-registry reads —
so they need no provider keys and no quota spacing, and re-running is cheap.

The lifecycle family is walked in order on a **synthetic chat** with a fixed id,
seeded and purged by the script. `purgeChat` and `deleteChat` are irreversible,
so they are never pointed at a real row; real chats are only ever read.

| Group | Fixtures | Covers |
|---|---|---|
| Reads | `providers`, `mode-configs`, `health`, `chats`, `chat-single`, `messages` | list and single shapes, nested objects, the `JSON` scalar |
| Lifecycle | `lifecycle-*`, `bookmarked-chats`, `archived-chats`, `trashed-chats` | every transition plus the list it moves the chat into |
| Mode config | `mode-config-update`, `mode-config-reset` | both mutations; the script restores live values afterwards |
| Errors | `error-*` | the four distinct failure shapes below |

### Casing: two regimes, one rule

GraphQL responses are **camelCase** (`sessionId`, `maxIterations`) because
Absinthe's default adapter camelises the snake_case schema on the way out. SSE
is **snake_case** (`block_id`) because `sse_controller.ex` serialises JSON by
hand and never passes through Absinthe. Same backend, two regimes — which is the
mechanical explanation for divergence 2 below.

### Four failure shapes, not one

Told apart by which parts are present. A decoder that reads "has `errors`" as
"failed" gets three of the four wrong:

1. **Validation** (`error-unknown-field`, `error-bad-variable-type`) — `errors`
   only, **no `data` key at all**. Never reached a resolver. One malformed
   query can produce several errors.
2. **Resolver** (`error-missing-chat`) — `data` **and** `errors` together, with
   the requested field nulled and `path` naming it. Prose message only.
3. **Domain** (`error-bad-mode`) — as above plus `extensions.code` and
   `extensions.fields`. The only machine-readable channel; the `message`
   degrades to a bare `"validation failed"`, so branch on `code`, never prose.
4. **Transport** (`error-transport-404`) — not a GraphQL envelope at all.

### Divergences (GraphQL)

7. **An unknown path answers `302`, not `404`** — redirecting to the Redwood dev
   server on `:8910`. A client with redirect-following enabled (the default in
   most HTTP libraries) silently receives **HTML from a different process** and,
   trusting the `200` that follows, may try to parse it as a response. Clients
   must disable redirect-following on the API origin.

8. **Timestamps are not ISO-8601.** They arrive as
   `"2026-07-18 23:22:21.899825Z"` — a space where the `T` belongs. Most date
   parsers return an invalid date rather than throwing. Kept as the server's
   string; parsing is deliberately left to the caller.

9. **`purgesAt` is derived, not stored.** Exactly `trashedAt + 30 days`,
   computed server-side at read time, and consistent between the mutation
   result and the `trashedChats` list. Non-null only while `trashedAt` is.

10. **Persisted messages drop the research block.** `responseBlocks` holds only
    the `source` and `text` blocks; the `research` block and its substeps are
    not stored. The library therefore renders a finished answer, never a replay
    of the progress UI — relevant to task 4.4.

11. **A degraded provider still advertises its models.** `providers.response.json`
    caught `glm` mid-degrade (the registry health-checks every 60s), which makes
    `degraded` fixture-backed rather than inferred. Health gates routing, not
    the catalogue, so a client that hides models from unhealthy providers would
    empty its picker on a transient blip.

## Divergences from the change's assumptions

Recorded here because they invalidate specific spec tasks — resolve before
implementing them.

1. **No `id:` or `retry:` lines.** Zero across all fixtures; the backend never
   emits them (`sse_controller.ex` writes only `event:`/`data:` plus a
   `: keepalive` comment every 15s). There is therefore **no `Last-Event-ID`
   resume to implement** — tasks 4.3 and 5.2 assume a capability the server does
   not have, and the session has no replay buffer either. Reconnect semantics
   have to be redesigned (restart the search, or expose the existing
   `:get_blocks` call over HTTP — the latter is a backend change and this
   change is client-only).

2. **`block_id` is snake_case** in `update_block`, not `blockId`. The backend's
   own moduledoc says `blockId`; the emitted JSON says `block_id`. Decode the
   wire, not the docs.

3. **Patches carry full values, not deltas.** A consumer must replace, never
   append. Applying the same patch twice is therefore a no-op, which is what
   makes `(block_id, path)` last-write-wins a sound idempotency key.

4. **No `step` field on SSE events.** `emitted_at_ms` / `step` / `elapsed_ms`
   decorate only the Absinthe *subscription* payload. Task 2.5's idempotent
   `(block_id, step)` application key does not exist over SSE — idempotency has
   to key on `(block_id, patch path)` with last-write-wins, which the
   full-value replace semantics above make safe.

5. **`suggestion` blocks arrive with an empty `data` array** in every recorded
   run, so the suggestion-chip UI (task 3.3) has no live data to render yet.

6. **The answer text does not stream.** Each successful run emits its `text`
   block *once*, complete, in a single `block` event — there are no
   incremental answer updates on the wire at all. (Capture used `curl -N
   --no-buffer`, so this is the backend's behaviour, not a recording artifact.)
   This invalidates the premise of task 3.4's append-in-place streaming and of
   task 4.2's "answer streams incrementally": there is nothing to append to.
   Either the answer renders in one shot, or incremental delivery needs a
   backend change. Unresolved — needs a decision before 3.4 and 4.2.
