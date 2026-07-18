# Haxe-Perplexica — Implementation Specification

**Status:** Approved for implementation
**Implementer:** Claude Opus 4.8
**Source of truth for product behavior:** `~/Desktop/perplexica` (Elixir/Phoenix + RedwoodJS rewrite of Perplexica — NOT upstream Next.js Perplexica)
**Thesis to prove:** A single Haxe codebase can deliver the entire product — AI search backend, streaming protocol, and a polished UI that ships as BOTH a web app and a true native desktop app — with less total machinery than the Elixir+React original. HaxeUI is underrated; this app is the proof.

---

## 0. Reading Order & Ground Rules

1. Read §1 (product surface) and §2 (architecture) fully before writing code.
2. Implement milestone-by-milestone (§10). Each milestone has binary acceptance criteria (§11). Do not start milestone N+1 until N's criteria pass in the terminal.
3. **Essentialist axiom applies.** Small, surgical diffs. No speculative abstraction. Every module below earns its existence by mapping 1:1 to a module in the reference implementation.
4. Data-oriented programming throughout: plain immutable data (`enum`, anonymous structures, `final` fields), pure transform functions, UI = f(state). No hidden mutable state inside class instances except at explicitly named runtime boundaries (session actor, HTTP client, DB handle).
5. All cross-boundary JSON shapes are defined once in `shared/` and used verbatim by server and both clients. There is exactly one wire protocol.

---

## 1. Product Surface (what the user sees)

Port the behavior of the reference app, feature-for-feature at the tier-1 level:

### Tier 1 — must ship
- **Chat search**: user types a query → live "research progress" stream (search steps, sources found) → streamed markdown answer with numbered inline citations `[1]`, source cards, follow-up input with conversation history.
- **Optimization modes**: `Speed | Balanced | Quality` selector (maps to research-loop iteration/budget caps).
- **Library**: persisted chat list — open, rename (auto-titled), delete, archive.
- **Settings**: provider API keys, base URLs, model selection, mode-config tuning (iterations/budget per mode), theme (light/dark).
- **Source panel**: per-answer list of cited sources (title, URL, favicon, snippet).
- **Streaming resilience**: reconnect/resume a live search after transient disconnect.

### Tier 2 — must ship, simple form
- **Suggestions**: 3–4 follow-up questions after each answer (single LLM call, emitted as a `suggestion` block).
- **Widgets**: calculation widget (classifier flag → evaluated locally, no LLM). Weather/stock widgets are **out of scope** (they require extra API accounts; leave the block types in the protocol so they can be added later).

### Out of scope (do NOT build)
- GitHub OAuth / multi-user auth (single-user local app; a static bearer token guards the HTTP API).
- File uploads + embeddings/pgvector personal search.
- Share links (`/s/:slug`), Discover page, guest mode, Sentry, Oban-style job queues.
- Answer cache, rate limiting (single user).

---

## 2. Architecture

```
haxe-perplexica/
├── haxe.json / *.hxml            # build entrypoints (see §3)
├── shared/                       # target-agnostic Haxe — compiled into EVERYTHING
│   └── src/perplexica/shared/
│       ├── Protocol.hx           # wire types: requests, SearchEvent, Block, patches
│       ├── Model.hx              # domain: Chat, Message, Source, ModeConfig, Provider
│       ├── SearchState.hx        # the search-session FSM (pure reducer)
│       ├── ChatReducer.hx        # client-side state reducer (pure)
│       └── Markdown.hx           # markdown → block AST (rendered per-target)
├── server/                       # Haxe → Node.js (hxnodejs); pure-core also runs on HashLink for tests
│   └── src/perplexica/server/
│       ├── Main.hx               # http server bootstrap, routing
│       ├── Http.hx               # thin router + SSE writer over node http
│       ├── Config.hx             # env + config.json load/save
│       ├── Db.hx                 # SQLite (better-sqlite3 via extern, or sys.db on HL)
│       ├── ai/
│       │   ├── Provider.hx       # interface: chat, streamChat, listModels
│       │   ├── OpenAiCompat.hx   # ONE impl covers Cerebras/NIM/GLM/OpenAI/Ollama/Groq
│       │   ├── Registry.hx       # failover order, circuit breaker, health
│       │   └── Prompts.hx        # system prompts (classifier, researcher, answer, suggest, title)
│       ├── search/
│       │   ├── Session.hx        # one live search: runs pipeline, emits SearchEvents
│       │   ├── Classifier.hx     # LLM structured-output query classification
│       │   ├── Researcher.hx     # agentic tool loop (bounded by ModeConfig)
│       │   ├── Tools.hx          # web_search, scrape_url, done — tool registry
│       │   └── sources/          # Brave.hx, Exa.hx (HTTP clients)
│       └── store/                # ChatStore.hx, SessionStore.hx (checkpointing)
├── client/                       # HaxeUI app — ONE codebase, two targets
│   └── src/perplexica/client/
│       ├── Main.hx               # app bootstrap, routing between views
│       ├── Store.hx              # single app-state atom + dispatch (uses shared reducers)
│       ├── Api.hx                # REST calls + SSE subscription (per-target transport, see §7)
│       ├── views/                # ChatView, LibraryView, SettingsView (XML layouts + code-behind)
│       ├── components/           # MessageBox, MessageInput, SourceCard, ProgressSteps,
│       │                         #   AnswerRenderer, ModeSelector, ThinkBox, SuggestionChips
│       └── theme/                # HaxeUI theme (light/dark), design tokens
├── assets/                       # icons, fonts, haxeui module.xml, styles
└── test/                         # utest suites (see §9)
```

### The three build artifacts

| Artifact | Haxe target | UI backend | Delivery |
|---|---|---|---|
| **Server** | `hxnodejs` (JS/Node ≥20) | — | `node build/server.js` |
| **Web client** | `js` (HTML5) | `haxeui-html5` | static `index.html` + `app.js`, served by the server at `/` |
| **Native desktop** | `hxcpp` (C++) | `haxeui-hxwidgets` (wxWidgets → real native controls on macOS/Windows/Linux) | self-contained binary |

Rationale for these choices (do not relitigate):
- **hxnodejs for the server**, not HashLink: Node gives free production-grade HTTP/1.1 + TLS + streaming with zero C dependencies, `better-sqlite3` for storage, and trivial deployment. The server's *logic* stays in pure Haxe so it is target-portable; only `Http.hx`/`Db.hx` touch Node externs. All pure modules must also compile on the `interp`/HashLink target so unit tests run without Node.
- **haxeui-hxwidgets for native**, not Kha/Heaps: the thesis is "HaxeUI handles a product app," and hxWidgets renders actual OS-native widgets — the strongest possible demonstration. The identical XML layouts and code-behind drive both backends; only `Api.hx` transport differs.
- **SQLite**, not Postgres: single-user local product. The reference's pgvector is only used by the out-of-scope uploads feature.
- **SSE only**, no WebSocket/GraphQL: the reference already ships an SSE fallback carrying the full event set; SSE is the sole transport here. `EventSource` on web; a hand-rolled chunked-HTTP SSE parser (~60 lines over `sys.Http`/libcurl extern or `hxcpp` sockets) on native. One protocol, §6.

---

## 3. Toolchain & Dependencies

- **Haxe 4.3.x** (pin exact version in `.haxerc` via lix or note in README).
- Haxelibs (pin versions in `haxe.json` / `install.hxml`):
  - `haxeui-core`, `haxeui-html5`, `haxeui-hxwidgets`
  - `hxnodejs`, `hxcpp`
  - `utest` (tests)
  - `hxWidgets` (+ system wxWidgets ≥3.2 via brew/apt)
- npm (server runtime only): `better-sqlite3`. Write a minimal extern; do not pull in an ORM.
- Build files: `server.hxml`, `client-web.hxml`, `client-native.hxml`, `test.hxml`. A top-level `Makefile` (or `build.sh`) with `make server web native test run` targets.
- `-D analyzer-optimize`, warnings-as-errors mindset; no `Dynamic` in `shared/` (use typedefs/enums; `haxe.Json` parse goes through validation functions that return typed structures or `Result` errors).

---

## 4. Shared Core (`shared/`)

### 4.1 `Model.hx` — domain data (all immutable anonymous structures / enums)

```haxe
typedef Source = { index:Int, url:String, title:String, snippet:String, ?favicon:String };
typedef ModeConfig = { maxIterations:Int, budgetMs:Int };          // per optimization mode
enum abstract OptimizationMode(String) { var Speed="speed"; var Balanced="balanced"; var Quality="quality"; }
typedef ChatSummary = { id:String, title:String, createdAt:Float, archived:Bool };
typedef Message = { id:String, chatId:String, query:String, blocks:Array<Block>, status:MessageStatus };
enum abstract MessageStatus(String) { var Streaming="streaming"; var Done="done"; var Errored="error"; }
typedef ProviderConfig = { id:String, kind:String /* "openai-compat" */, baseUrl:String,
                           apiKeyEnv:String, chatModel:String, ?embedModel:String, priority:Int };
```

### 4.2 `Protocol.hx` — the wire (mirror of the reference's search_event)

```haxe
// POST /api/search body
typedef SearchRequest = { query:String, chatId:String, messageId:String,
                          mode:OptimizationMode, history:Array<{role:String, content:String}>,
                          ?systemInstructions:String };
// server reply: { sessionId:String }

// SSE events on GET /api/sse/search/:sessionId  — event name = type field
enum Block {
  Progress(steps:Array<{label:String, state:String /* pending|active|done */}>);
  Sources(list:Array<Source>);
  Answer(markdown:String);            // grows via AppendDelta
  Think(text:String);                 // model reasoning, collapsible
  Suggestions(items:Array<String>);
  Widget(kind:String, data:String);   // "calculation" only for now; data = JSON
  Error(message:String);
}
typedef SearchEvent = {
  type:String,          // "block" | "update_block" | "append_delta" | "message_end" | "error"
  ?blockId:String,
  ?block:Block,         // for "block" (new) and "update_block" (replace)
  ?delta:String,        // for "append_delta" on the Answer block (replaces RFC-6902 — see note)
  step:Int, elapsedMs:Int
};
```

**Protocol simplification (deliberate):** the reference streams coalesced RFC-6902 `/data` replace patches. Since our only high-frequency mutation is *appending* to the answer markdown, we use `append_delta` (server coalesces to ≥24-char chunks) plus whole-block `update_block` for the low-frequency blocks (progress, sources). Same UX, ~150 fewer lines than a JSON-patch engine on 3 targets. Client must handle events idempotently keyed by `(blockId, step)` so SSE resume-with-replay is safe.

### 4.3 `SearchState.hx` — session FSM (pure)

States: `Classifying → Researching(iteration) → Answering → Suggesting → Done | Failed(reason)`.
A pure `reduce(state, event)` used by the server session to drive itself AND by tests to assert legal transitions. Impossible states are unrepresentable (e.g., no `Answering` without sources unless classifier said `skipSearch`).

### 4.4 `ChatReducer.hx` — client state (pure)

`AppState = { route, chats, activeChat:{messages, liveSession}, settings, theme }`.
`reduce(AppState, Action) -> AppState` where `Action` covers user intents (SubmitQuery, SelectChat, SetMode, …) and every inbound `SearchEvent`. Both clients render from this one state atom. utest covers: interleaved deltas, out-of-order replay after resume, error mid-stream, mode switch mid-conversation.

### 4.5 `Markdown.hx`

Minimal CommonMark-subset parser → typed AST: paragraphs, headings, bold/italic/code/code-blocks, lists, links, and **citation tokens** `[n]` → `Citation(n)` nodes. No HTML passthrough (sanitization by construction — the AST has no raw-HTML node, replacing the reference's DOMPurify). Renderers live per-client: HTML5 → DOM nodes; hxWidgets → styled `wx.TextCtrl`/rich text or a light custom-drawn view (implementer's choice; see §8.4).

---

## 5. Server (`server/`)

### 5.1 HTTP surface (`Http.hx`, `Main.hx`)

| Route | Purpose |
|---|---|
| `POST /api/search` | start a search session → `{sessionId}` |
| `GET  /api/sse/search/:sessionId` | SSE stream of `SearchEvent`s; supports `Last-Event-ID` replay; 15s `:keepalive` comments; session buffer TTL 5 min after `message_end` |
| `GET/POST/DELETE /api/chats`, `/api/chats/:id` | library CRUD (messages embedded in GET :id) |
| `GET/PUT /api/config` | settings: providers, mode configs, theme is client-local |
| `GET /api/providers/health` | registry status for the Settings screen |
| `GET /health` | liveness |
| `GET /*` | serve the built web client (static) |

All `/api/*` requests require `Authorization: Bearer <token>` where token comes from `PERPLEXICA_TOKEN` env (default: generated on first run, printed to console, stored in config.json). CORS: allow configured origin only.

### 5.2 Search pipeline (`search/Session.hx`) — port of `session.ex`

One `Session` object per live search (held in a `Map<String, Session>`; Node is single-threaded so no actor framework needed — async/await via `js.lib.Promise` + `@:async` style callbacks or `tink_core`-free hand-rolled thenables; keep it stdlib).

Stages (each timed; timings logged and included as `elapsedMs` on events):

1. **Classify** (`Classifier.hx`): one structured-output chat call (JSON mode) → `{ skipSearch:Bool, academicSearch:Bool, discussionSearch:Bool, calculationWidget:Bool, standaloneFollowUp:String }`. The standalone rewrite folds conversation history into a self-contained query. On JSON parse failure: retry once with a "return only JSON" nudge, then fall back to defaults (full web search).
2. **Research** (`Researcher.hx`): agentic tool-calling loop. Per-mode caps from `ModeConfig` (defaults mirror reference: Speed 2 iter / 7 000 ms, Balanced 6 / 16 000, Quality 25 / 35 000 — budget is *soft*: checked between iterations, never kills an in-flight call). Tools (`Tools.hx`): `web_search(query)` → Brave; `exa_search(query)` → Exa neural (only if EXA key configured); `scrape_url(url)` → fetch + strip to readable text, 8 000-char cap; `done()`. Parallel tool execution within an iteration: `Promise.all`, max 5 concurrent. Emits `Progress` block updates per iteration and a growing `Sources` block (dedup by URL).
3. **Answer** (`Session.stream_answer`): build context from top-20 sources (each truncated 2 000 chars, wrapped `<source index="n">…</source>`), answer system prompt (port `Prompts.answer_system_prompt` semantics from the reference: cite with `[n]`, markdown, no hallucinated citations), stream tokens from the registry, coalesce into ≥24-char `append_delta` events. If the model emits `<think>…</think>`, route into the `Think` block instead of the answer.
4. **Suggest**: one non-streamed call → `Suggestions` block. Failure here is non-fatal (log, skip).
5. **Title** (first message of a chat only): one cheap call → update chat title, emit nothing (client refetches library or receives it in `message_end` payload — include `{chatTitle}` in `message_end` data).

**Checkpointing:** after each stage, persist `{sessionId, state, events[]}` to `search_sessions` (SQLite). On SSE reconnect with `Last-Event-ID`, replay buffered events. On server restart, in-flight sessions resume as `Failed("server restarted")` — full crash-resume (the reference's GenServer restart) is out of scope; the *protocol* supports it, note it in README.
**Cancellation:** `DELETE /api/search/:sessionId` aborts (flag checked between stages/iterations).

### 5.3 Provider registry (`ai/Registry.hx`, `ai/OpenAiCompat.hx`) — port of `models/registry.ex`

- Single provider implementation `OpenAiCompat` (chat completions + streaming via SSE-over-fetch, `stream:true`), parameterized by `ProviderConfig`. This one class serves Cerebras, NVIDIA NIM, GLM, OpenAI, Groq, and local Ollama — configuration, not code, distinguishes them. **Do not** write per-vendor classes unless a vendor's wire format actually diverges (none of the above do).
- Registry: ordered by `priority`; on call, try providers in order. **Circuit breaker** per provider: 3 failures within 60 s → open for 60 s (skip); half-open trial after. Health endpoint reports `{id, state, lastError, latencyMs}`.
- Streaming failover: only before first token. After first token, a failure surfaces as an `Error` block appended to the partial answer (matches reference behavior).
- Default config ships with Ollama (`http://localhost:11434/v1`) so the app works with zero API keys, plus commented examples for Cerebras/NIM/GLM/OpenAI.

### 5.4 Search sources (`search/sources/`)

- `Brave.hx`: `GET https://api.search.brave.com/res/v1/web/search` (`X-Subscription-Token`), map to `Array<Source>`; capture image/video thumbnail fields into `Source` extras (render later; don't build image-tab UI now).
- `Exa.hx`: `POST https://api.exa.ai/search` with `contents:{text:true}`.
- Both: 10 s timeout, one retry on 5xx/timeout, typed errors (`SearchSourceError`), never throw raw.
- **No-key dev mode:** if no Brave key, `web_search` uses a DuckDuckGo HTML scrape fallback (`Ddg.hx`, best-effort, clearly logged as degraded) so the full pipeline is demoable without any paid keys.

### 5.5 Persistence (`Db.hx`, `store/`)

SQLite file `data/perplexica.db`. Tables (DDL run idempotently at boot; schema_version pragma for future migrations):

```sql
chats   (id TEXT PK, title TEXT, created_at REAL, archived INTEGER DEFAULT 0);
messages(id TEXT PK, chat_id TEXT REFERENCES chats ON DELETE CASCADE,
         query TEXT, blocks_json TEXT, status TEXT, created_at REAL);
search_sessions(id TEXT PK, chat_id TEXT, state TEXT, events_json TEXT, updated_at REAL);
config  (key TEXT PK, value_json TEXT);
```

`blocks_json` stores the final `Array<Block>` via the same serializer as the wire — one serialization, everywhere.

### 5.6 Config (`Config.hx`)

Precedence: env var > `data/config.json` > default. Keys: `PORT` (3620), `PERPLEXICA_TOKEN`, `BRAVE_SEARCH_API_KEY`, `EXA_AI_API_KEY`, plus per-provider key envs referenced from `ProviderConfig.apiKeyEnv`. `PUT /api/config` writes the JSON file (never writes secrets that came from env; store only which env var to read).

---

## 6. Wire Protocol Details

- SSE frames: `id: <step>\nevent: <type>\ndata: <json SearchEvent>\n\n`. Keepalive comment every 15 s. `retry: 2000`.
- JSON encoding of `Block` enum: `{ "kind": "answer", ... }` tagged unions — write explicit `toJson/fromJson` in `Protocol.hx` (no reflection/`haxe.Serializer`; wire must be stable and human-readable). Round-trip property test required (§9).
- All ids: UUIDv4 generated client-side for chatId/messageId (offline-first), server-side for sessionId.

---

## 7. Client transport (`client/Api.hx`)

`interface Transport { function post(path:String, body:String):Promise<String>; function sse(path:String, onEvent:(id:String, event:String, data:String)->Void):SseHandle; }`

- **Web:** `js.html.XMLHttpRequest`/fetch + native `EventSource` (sends `Last-Event-ID` automatically).
- **Native:** blocking `sys.Http` on a background `sys.thread.Thread` for POSTs; for SSE, raw `sys.net.Socket` (TLS via `hxssl` or plain HTTP to localhost server — document that native client assumes the server is reachable over HTTP on LAN/localhost; TLS native support is a stretch goal). Line-buffered SSE parser lives in `shared/` (pure, fully unit-tested), only the socket read loop is target-specific. Reconnect with stored last id, exponential backoff 1 s → 30 s. Marshal events onto the UI thread via HaxeUI's `Toolkit.callLater` equivalent.

The native client can also **embed the server**: since server logic is pure Haxe + Node externs only in `Http.hx`/`Db.hx`, embedding is NOT required for v1 — native app connects to a locally running Node server. `make run` starts server + opens web client; `make native` builds the desktop binary pointing at `localhost:3620`. (Full single-binary embed = documented stretch goal.)

---

## 8. Client UI (`client/`)

### 8.1 Structure
- HaxeUI **XML layouts** + `@:build` code-behind for: `AppShell` (sidebar + content), `ChatView`, `LibraryView`, `SettingsView`.
- Components (each a small `.xml` + class): `MessageInput` (textarea, mode selector, submit; Enter submits, Shift+Enter newline), `MessageBox` (query header + block stack), `ProgressSteps` (research progress with step states), `SourceCard` grid (index badge, favicon, title, domain), `AnswerRenderer` (markdown AST → target widgets; citations are tappable → highlight/scroll source card), `ThinkBox` (collapsed by default, expandable), `SuggestionChips` (click → submits as follow-up), `ModeSelector` (3-segment).
- **All state flows through `Store.hx`** (single atom + `ChatReducer`); views subscribe and re-render their subtree. No component holds domain state.

### 8.2 Design
Follow the reference app's aesthetic: clean, generous whitespace, one accent color, light/dark themes. Define tokens (colors, spacing, radii, type scale) once in `theme/Tokens.hx` and generate both the HaxeUI CSS theme (html5) and hxWidgets colors from it. Keep it restrained — this is a credibility demo; native-feeling beats flashy. Respect platform conventions on native (system font, standard scrollbars).

### 8.3 Streaming UX requirements
- First visible feedback < 300 ms after submit (optimistic "Classifying…" progress block rendered client-side before first SSE event).
- Answer text must append without flicker or full-re-layout (append to the terminal text node / rich-text buffer; do not re-render the whole message per delta).
- Auto-scroll follows the stream unless the user has scrolled up (sticky-bottom heuristic).
- Disconnect mid-stream → subtle "reconnecting…" pill; resume must not duplicate content (idempotent event application, §4.2).

### 8.4 Native markdown rendering decision
Implementer chooses ONE and documents it in an ADR: (a) `wx.RichTextCtrl`-style styled text via hxWidgets, or (b) custom-drawn HaxeUI component using the shared AST. Criteria: code blocks with monospace + background, bold/italic, links clickable, citations tappable. Pick whichever needs less code; do not build both.

---

## 9. Testing (the cheap-signal contract)

Framework: `utest`. All pure modules must run under `haxe --interp` (no Node needed): `make test` runs interp suite; `make test-server` runs Node-dependent integration tests.

Required suites (red/green — write failing first for each behavior):
1. **Protocol round-trip**: every `Block`/`SearchEvent` variant → JSON → parse → structurally equal; malformed JSON → typed error, never exception.
2. **SearchState FSM**: legal transition table; illegal transitions impossible/rejected.
3. **ChatReducer**: delta interleaving, replay idempotency, resume after gap, error mid-stream, multi-chat isolation.
4. **SSE parser** (shared): split-across-chunk frames, keepalive comments, `id:`/`retry:` handling, CRLF vs LF.
5. **Markdown**: citation extraction, code fences, nested lists, hostile input (`<script>` stays literal text).
6. **Researcher loop** (mocked Provider + mocked Tools): respects iteration cap, respects soft budget, parallel tool fan-out ≤5, dedups sources by URL, `done()` short-circuits.
7. **Registry**: failover order, circuit opens after 3 fails/60 s, half-open recovery, no failover after first streamed token.
8. **Classifier fallback**: bad JSON → retry → defaults.
9. **Server integration** (Node, real HTTP against ephemeral port, providers mocked via a local stub server): POST search → SSE replay with `Last-Event-ID` → chats persisted → library CRUD → auth 401 without token.

Lint/type gate: clean compile on ALL THREE targets with zero warnings is the "lint". CI script `./check.sh` = interp tests + 3 compiles + server integration tests.

---

## 10. Milestones (implement strictly in order)

| # | Deliverable | Proof |
|---|---|---|
| M0 | Toolchain: hxml files, Makefile, hello-world on all 3 targets, utest wired | `make server web native test` all exit 0 |
| M1 | `shared/`: Protocol, Model, FSM, ChatReducer, Markdown, SSE parser + suites 1–5 | interp tests green |
| M2 | Server core: Http, Config, Db, chats CRUD, auth, static serving | suite 9 partial green (CRUD+auth) |
| M3 | AI layer: OpenAiCompat (incl. streaming), Registry + suites 7 | live smoke vs Ollama |
| M4 | Search pipeline: Classifier, Tools, Brave/Exa/Ddg, Researcher, Session, SSE endpoint + suites 6, 8, 9 full | `curl` a search end-to-end, watch SSE stream |
| M5 | Web client: full UI, streaming chat, library, settings, themes | manual E2E on `make run`; reducer suites cover logic |
| M6 | Native client: same views on hxWidgets, transport, markdown ADR | binary launches, completes a live search against local server |
| M7 | Polish: reconnect UX, suggestions, calc widget, titles, README + ADRs, `check.sh` | §11 checklist 100% |

Each milestone = one or more commits with tests in the same commit. Keep individual changes reviewable.

## 11. Acceptance Checklist (binary — all must be terminal-verifiable)

- [ ] `./check.sh` exits 0 (interp tests, 3-target compile, integration tests).
- [ ] Fresh clone → `make setup && make run` → browser search with only Ollama running returns a cited streamed answer.
- [ ] Same query on the native binary produces the same answer stream.
- [ ] Kill `curl` SSE mid-stream, reconnect with `Last-Event-ID` → no duplicated deltas (assert in integration test).
- [ ] Provider with bad key + healthy fallback → answer still arrives; `/api/providers/health` shows opened breaker.
- [ ] Speed vs Quality mode changes observed iteration count (assert via events' `step`).
- [ ] Zero `Dynamic` in `shared/` (grep gate in check.sh).
- [ ] README documents: setup, keys, architecture diagram, the two stretch goals (crash-resume, single-binary native), and the markdown-rendering ADR.

## 12. Risks & Prescribed Mitigations

- **hxWidgets rough edges** (packaging wx, rich text): mitigate by choosing the simpler markdown path (§8.4) and pinning wxWidgets version in README. If a specific widget is broken, custom-draw inside HaxeUI rather than forking hxWidgets.
- **Native TLS for SSE**: v1 native client talks plain HTTP to localhost — acceptable and documented. Do not burn time on hxssl.
- **LLM JSON-mode flakiness**: classifier fallback path is specified (§5.2.1) and tested (suite 8).
- **Scope creep**: anything not in §1 Tier 1/2 is out. When in doubt, check the out-of-scope list.
