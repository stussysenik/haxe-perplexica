# haxe-client-core

Target-agnostic Haxe modules shared by every client build: wire protocol, transports, state, markdown. Public API is `Dynamic`-free and compiles under `haxe --interp`.

## ADDED Requirements

### Requirement: Typed search-event protocol
The core SHALL define typed representations of the backend's `search_event` payloads (`block`, `update_block`, `research_complete`, `message_end`, `error`, including `block_id`, `patch`, `data`, `step`, `elapsed_ms`) and SHALL decode backend JSON into them, returning a typed error (never throwing) on malformed input.

#### Scenario: Decode a recorded backend event stream
- **WHEN** the decoder is fed the recorded SSE transcript fixtures captured from the live Phoenix backend
- **THEN** every event decodes into a typed value with no decode errors and unknown block kinds map to a tolerant `Unknown` variant rather than failing

#### Scenario: Malformed event
- **WHEN** an event's `data` field is not valid JSON
- **THEN** decoding returns a typed `DecodeError` and the stream continues with subsequent events

### Requirement: RFC-6902 patch application
The core SHALL apply the RFC-6902 operation subset emitted by the backend (`replace`, `add`, `remove` on JSON-pointer paths, including `/data` text growth) to block state, producing a new immutable value.

#### Scenario: Streamed answer growth
- **WHEN** a sequence of coalesced `/data` replace patches from a recorded answer stream is applied in order
- **THEN** the final answer text is byte-identical to the `message_end` block content in the same recording

#### Scenario: Invalid pointer
- **WHEN** a patch targets a non-existent path
- **THEN** application returns a typed `PatchError` identifying the path and leaves prior state unchanged

### Requirement: SSE parsing independent of byte source
The core SHALL provide an incremental SSE parser (fields `id`, `event`, `data`, `retry`, comment keepalives, LF and CRLF) that consumes arbitrary byte chunks, so each target supplies only a byte source.

#### Scenario: Frame split across chunks
- **WHEN** a single SSE frame arrives split across three chunk boundaries, including mid-UTF-8-codepoint
- **THEN** exactly one complete event is emitted with correct `id`, `event`, and `data`

#### Scenario: Keepalive comments
- **WHEN** `:keepalive` comment lines arrive between frames
- **THEN** no events are emitted for them and parsing state is unaffected

### Requirement: GraphQL operations client
The core SHALL provide typed request builders and response decoders for the backend operations the clients use: `startSearch`, chat library queries, chat delete/archive/trash/restore, `updateModeConfig`/`resetModeConfig`, and `providers`, executed over a target-supplied HTTP function.

#### Scenario: Start a search
- **WHEN** `startSearch` is invoked with query, chat id, message id, optimization mode, and history
- **THEN** the request body matches the backend's GraphQL contract and a success response decodes to `{sessionId, status}`

#### Scenario: GraphQL-level errors
- **WHEN** the response contains a GraphQL `errors` array
- **THEN** the client returns a typed operation error carrying the messages, distinct from transport failures

### Requirement: Chat state reducer
The core SHALL hold all client state in a single immutable state value advanced by a pure reducer over user intents and decoded search events, and event application SHALL be idempotent keyed by `(block_id, patch path)` with last-write-wins so redelivered events produce no duplication. The SSE re-encode drops the subscription payload's `step`/`emitted_at_ms`, so `step` is not available as a key; because every patch carries a full replacement value rather than a delta, last-write-wins on the patch path is equivalent.

#### Scenario: Live streaming reduces to renderable state
- **WHEN** a full recorded session (blocks, patches, research_complete, message_end) is reduced from the initial state
- **THEN** the resulting message contains ordered blocks, final answer text, sources, and `done` status matching the recording

#### Scenario: Redelivery replay
- **WHEN** the same event sequence is applied twice (simulating redelivered or overlapping events)
- **THEN** the resulting state is identical to applying it once

### Requirement: Markdown and citation model
The core SHALL parse answer markdown (paragraphs, headings, emphasis, inline/block code, lists, links) into a typed AST in which `[n]` citation tokens become `Citation(n)` nodes and raw HTML has no representation.

#### Scenario: Citations extracted
- **WHEN** an answer containing `claims [1] and [2]` is parsed
- **THEN** the AST contains `Citation(1)` and `Citation(2)` nodes positioned within the surrounding text

#### Scenario: Hostile input neutralized
- **WHEN** the answer contains `<script>` or other HTML
- **THEN** it appears in the AST only as literal text content

### Requirement: Interp-runnable core test suite
All core modules SHALL run their utest suites under `haxe --interp` with no JS or C++ toolchain present, and the suite SHALL include the recorded-transcript fixtures as regression tests of the live wire contract.

#### Scenario: Core tests without target toolchains
- **WHEN** `make test` runs on a machine with only Haxe installed
- **THEN** all core suites execute and exit 0
