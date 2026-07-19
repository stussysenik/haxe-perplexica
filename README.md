# Haxe-Perplexica

> A complete AI search engine built with Haxe. One codebase, three targets: web, macOS/Windows/Linux native, and iOS. The thesis: HaxeUI can power real products.

## 1 Minute

**What is this?**

Perplexica is an open-source AI search engine — imagine Google meets ChatGPT. This project reimplements it entirely in **Haxe**, a compile-to-multiple-targets language. A single Haxe codebase compiles to:

- **Web app** (HTML5) — runs in any browser
- **Native desktop** (macOS/Windows/Linux) — real native UI via HaxeUI + wxWidgets
- **Server** (Node.js) — backend for search, LLM inference, web scraping

**Why Haxe?** Less total machinery than the original Elixir/Phoenix + React version. One codebase, type-safe across all targets, pure data-oriented architecture.

---

## 10 Minutes

### What You Can Do

**As a User:**
- **Live AI search** — type a query → watch it research in real-time with progress updates
- **Streaming answers** with inline citations and source cards
- **Conversation history** — save, rename, delete searches
- **Optimization modes** — Speed / Balanced / Quality (controls research budget)
- **Settings** — swap AI providers (OpenAI, Ollama, Cerebras, etc.), set API keys, tune model config
- **Native & web** — same experience on desktop or in your browser

**As a Developer:**
- Learn **Haxe** — a typed language targeting JS, C++, Java, C#, Python, Lua, Neko
- Explore **HaxeUI** — declarative XML layouts that work across backends
- See **data-oriented architecture** in action — immutable state, pure reducers, no hidden mutation
- Understand **cross-platform UI** design — one layout, three runtime environments
- Build with **single-wire protocol** — client and server speak one JSON schema

### Architecture at a Glance

```
haxe-perplexica/
├── shared/                    # Haxe compiled into EVERYTHING
│   ├── Protocol.hx            # Wire types (requests, events, blocks)
│   ├── Model.hx               # Domain types (Chat, Message, Source)
│   ├── SearchState.hx         # Search session state machine (pure)
│   └── Markdown.hx            # Markdown → block AST
├── server/                    # Haxe → Node.js (hxnodejs)
│   ├── Main.hx / Http.hx      # HTTP server + SSE streaming
│   ├── ai/                    # LLM provider abstraction
│   └── search/                # Agentic search loop, tool calling
├── client/                    # HaxeUI app (HTML5 + wxWidgets)
│   ├── web/                   # Web client entry point
│   ├── gallery/               # Component gallery + iOS type-check
│   └── views/                 # ChatView, SettingsView, etc.
└── build/                     # Haxe build configs (.hxml files)
```

### Quick Start

**Prerequisites:**
- Haxe compiler (`brew install haxe` on macOS)
- Node.js ≥ 20 (for server; optional for web dev)

**Build & Run:**

```bash
# Build the web app
make web

# Start dev server
node scripts/dev-server.js

# Open in browser
open http://localhost:3000
```

**Run tests:**
```bash
make test
```

**Full check (all targets):**
```bash
make check  # runs: test → typegate → web → gallery → ios
```

### The Stack

| Component | Language | Target | Backend |
|-----------|----------|--------|---------|
| **Web client** | Haxe | JavaScript | HaxeUI HTML5 |
| **Desktop client** | Haxe | C++ (via Haxe/C++) | HaxeUI + wxWidgets |
| **Server** | Haxe | JavaScript (Node.js) | hxnodejs |
| **Shared core** | Haxe | All | Pure Haxe (no externs) |

---

## Beyond: Architecture & Implementation

### Core Design Principles

1. **Data-Oriented:** All state is immutable data (`enum`, anonymous structures). No hidden mutable fields inside classes.

2. **Pure Reducers:** The entire UI state flows through pure reduction functions:
   ```haxe
   ChatReducer.reduce(oldState, action) → newState
   SearchState.advance(session, event) → newSession
   ```

3. **Single Wire Protocol:** All JSON shapes are defined once in `shared/Protocol.hx` and used verbatim by server and both clients. No divergence.

4. **Type Safety Across Boundaries:** `Dynamic` is confined to exactly two modules (`Decode.hx`, `GqlDecode.hx`) at the JSON boundary. A typegate linter enforces this.

### Server Architecture

**HTTP + SSE Streaming**
- `/api/chat/create` — POST to create a new search session
- `/api/chat/:id` — SSE stream of `SearchEvent`s (live progress)
- `/api/chats` — GET to list saved searches

**Search Pipeline**
```
User Query
    ↓ Classifier.hx
  "web_search" (extracted intent)
    ↓ Researcher.hx (agentic loop)
  Tool calls: web_search(query), scrape_url(url), done()
    ↓ AnswerGenerator.hx
  Markdown with inline citations [1], [2], ...
    ↓ SuggestionGenerator.hx
  3–4 follow-up questions
    ↓ SSE Stream
  Browser
```

**LLM Provider Abstraction**
- One implementation covers OpenAI, Ollama, Cerebras, Groq, GLM, any OpenAI-compatible API
- Failover + circuit breaker per `Provider.hx`
- Configurable models and system prompts per mode (Speed/Balanced/Quality)

### Client Architecture

**HaxeUI + Theme System**
- Single XML layout system, compiled for HTML5 and wxWidgets backends
- Theme tokens (colors, spacing, fonts) in `client/theme/`
- Components: `MessageBox`, `SourceCard`, `ProgressSteps`, `ModeSelector`, etc.

**State Management**
- Central `Store.hx` atom (single source of truth)
- Dispatch → action → reducer → new state → re-render
- Same reducer functions used on web and desktop

**Transport Layer** (`Api.hx`)
- Web: `EventSource` for SSE, `fetch` for requests
- Desktop: custom SSE parser over socket, HTTP client extern

### Testing

**Unit Tests** (`make test`)
- Pure reducer tests (SearchState, ChatReducer, Markdown AST)
- No browser, no network — runs on Haxe interpreter in ~1 second
- Coverage for state machines and edge cases

**Component Gallery** (`make web && open out/gallery/`)
- Interactive showcase of all UI components
- Same source compiles against HTML5 (gallery) and OpenFL (iOS typecheck)

### Build System

**Haxe Compiler Targets**

| Target | Purpose | Output |
|--------|---------|--------|
| `hxnodejs` | Server, backend logic | Node.js app (JavaScript) |
| `js` | Web client | Static JavaScript + HTML5 |
| `hxcpp` | Native desktop & iOS | Compiled C++ → native binary |
| `interp` | Tests | In-process interpreter (no toolchain) |

**Build Configs** (`.hxml` files)
- `web.hxml` — web client (HaxeUI HTML5 + shared)
- `gallery.hxml` — component gallery
- `ios.hxml` — type-check gate for iOS backend (OpenFL)
- `test.hxml` — run unit tests on interpreter

### Type Safety: The Typegate

```bash
make typegate
```

Enforces:
- `Dynamic` only in `shared/protocol/Decode.hx` and `shared/protocol/GqlDecode.hx`
- No `Dynamic` in public function signatures (prevents propagation)
- Ensures shared core is fully typed everywhere it escapes the JSON boundary

**Why?** Catches refactoring bugs early. If you accidentally add `Dynamic` to a public API, the gate blocks the build before it ships.

### Milestones & Acceptance Criteria

The project is implemented in phases (see `SPEC.md` § 10 for full details):

1. ✅ **Shared core** — Protocol, Model, State machines
2. ✅ **Server foundation** — HTTP, SSE, LLM provider setup
3. ✅ **Agentic search** — Classifier, Researcher, answer generation
4. ✅ **Web client** — HaxeUI views, chat flow, SSE subscription
5. **Native desktop** — hxcpp + wxWidgets build & UI polish
6. **iOS** — OpenFL + Lime build for Apple Silicon

Each milestone has binary acceptance criteria verified in the terminal (`make check`).

---

## Configuration

**Server Config** (`.env` or `config.json`)

```json
{
  "port": 3000,
  "providers": {
    "openai": {
      "apiKey": "sk-...",
      "baseUrl": "https://api.openai.com/v1"
    },
    "ollama": {
      "apiKey": "...",
      "baseUrl": "http://localhost:11434"
    }
  },
  "modes": {
    "speed": { "iterations": 3, "budget": 5000 },
    "balanced": { "iterations": 5, "budget": 10000 },
    "quality": { "iterations": 8, "budget": 20000 }
  }
}
```

---

## Development Workflow

### Watch Mode

```bash
# Terminal 1: Start dev server
node scripts/dev-server.js 3000

# Terminal 2: Watch for changes and rebuild
ls client/web/**/*.hx shared/**/*.hx | entr make web

# Terminal 3: Watch tests
ls test/**/*.hx shared/**/*.hx | entr make test
```

### Debugging

**Browser Dev Tools:**
- Inspect Network tab to see SSE events
- Console for HaxeUI logs (set `-D debug` in web.hxml)

**Server Logs:**
- Run server with `DEBUG=* node server/Main.js` for verbose logging

**Haxe Compiler:**
- Add `-D dump=pretty` to `.hxml` to dump type information
- Use `--verbose` for compilation trace

---

## Extending the App

### Add a New Component

1. Define view in `client/web/view/` (XML layout)
2. Create code-behind in `client/web/controller/`
3. Wire to `Store` for state subscription
4. Add to component gallery for QA

### Add a Search Tool

1. Implement `Tool` interface in `server/search/Tools.hx`
2. Add HTTP client (e.g., `Brave.hx`, `Exa.hx`)
3. Register in `Tools.registry`
4. Test with `make test`

### Support a New AI Provider

1. Extend `Provider.hx` interface if needed
2. Implement in `server/ai/OpenAiCompat.hx` or new file
3. Add to `Registry.hx` with failover order
4. Config in `config.json`

---

## Constraints & Out of Scope

**Must Ship (Tier 1):**
- Chat search with live progress streaming
- Conversation history and management
- Multiple optimization modes
- Settings: API keys, model selection, theme
- Source attribution and follow-up suggestions

**Simple Form (Tier 2):**
- Suggestion widget (locally evaluated)
- Calculation widget
- (Weather/stock widgets deferred; block types reserved)

**Out of Scope:**
- Multi-user auth (single-user local app with static bearer token)
- File uploads & embeddings (pgvector features removed)
- Share links, Discover page, guest mode
- Answer caching, rate limiting
- Sentry error tracking, Oban job queues

---

## Performance & Optimization

- **Lazy-loading HaxeUI layouts** — views parse XML on first use
- **DCE (Dead Code Elimination)** — compiler strips unused code; `-dce full` in web.hxml
- **SSE chunking** — batches SearchEvent to reduce message count
- **Client-side caching** — conversation history stored locally (IndexedDB on web, SQLite on desktop)

---

## Troubleshooting

**`haxe: command not found`**
- Install Haxe: `brew install haxe`
- Or download from https://haxe.org/download/

**`-lib haxeui-core: not found`**
- Install HaxeUI: `haxelib install haxeui-core haxeui-html5`
- Install other libs: `haxelib install utest` (for tests)

**Web app loads but is blank**
- Check browser console for errors
- Verify `out/web/app.js` exists and is not corrupted
- Rebuild: `make clean && make web`

**Tests fail with random errors**
- Some tests may depend on compilation order; try: `make clean && make test`

---

## Resources

- **Haxe Manual** — https://haxe.org/manual/
- **HaxeUI Docs** — https://github.com/haxeui/haxeui-core
- **Perplexica Original** — https://github.com/nakshatraraghav/perplexica
- **SPEC.md** — Full specification (architecture, milestones, acceptance criteria)

---

## License

TBD

---

## Questions?

Check `SPEC.md` for the full technical specification, architecture rationale, and milestone acceptance criteria. For bugs or questions, open an issue on GitHub.

---

**Last Updated:** 2026-07-19  
**Status:** Active development (Milestones 1–4 complete, native build in progress)
