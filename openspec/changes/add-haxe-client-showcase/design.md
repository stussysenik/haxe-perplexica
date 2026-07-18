# Design: Haxe Client Showcase — Tech Stack & Design System Stack

## Context

The backend is fixed: Phoenix at `apps/phoenix` in `~/Desktop/perplexica`. The client contract (verified in source):

- **GraphQL over HTTP** `POST /api/graphql` — mutations `startSearch(query, chatId, messageId, optimizationMode, sources, history, systemInstructions) → {sessionId, status}`, chat CRUD (delete/archive/trash/restore/purge/bookmark), `updateModeConfig`/`resetModeConfig`; queries `providers`, chats/library.
- **Streaming** — Absinthe WebSocket subscription `search_updated(sessionId)` **or** SSE fallback `GET /api/sse/search/:session_id`. Both carry the same `search_event`: `{type: block|update_block|research_complete|message_end|error, block, block_id (JSON), patch (RFC-6902 JSON), data, emitted_at_ms, step, elapsed_ms}`. Answer text grows via coalesced ~24-char RFC-6902 `/data` replace patches (`rfc6902` on the JS client today).
- **Auth** — GitHub OAuth (`/auth/github`, `/auth/whoami`, `DELETE /auth/session`), cookie session; `AUTH_BYPASS` env for dev. CORS via `CORS_ORIGINS`.

## Goals / Non-Goals

**Goals:** one Haxe codebase → Web + iOS; product-grade streaming UX; a design system that demonstrably scales (tokens → themes → components → two render backends); zero backend edits.
**Non-goals:** Absinthe WebSocket client, Android/desktop builds, offline mode, upload/embedding features.

## Decision 1 — Tech stack per layer

| Layer | Choice | Why |
|---|---|---|
| Language | Haxe 4.3.x (pinned via lix) | Single typed codebase, macro-powered codegen for tokens |
| Shared core | Pure Haxe, zero target conditionals, `Dynamic`-free public API | Runs under `--interp` for fast unit tests; identical logic on both targets |
| Web UI | `haxeui-core` + `haxeui-html5` | Real DOM output, CSS theming, EventSource for free |
| iOS UI | `haxeui-core` + `haxeui-openfl` on OpenFL/Lime → hxcpp → Xcode project | OpenFL's iOS pipeline is the most mature Haxe→iOS path; HaxeUI's backend abstraction means the SAME XML layouts + code-behind serve both targets |
| State | Single app-state atom + pure reducer in shared core; views subscribe | UI = f(state); impossible states unrepresentable via enums |
| Transport (queries/mutations) | Hand-rolled GraphQL-over-HTTP client (typed request builders, no codegen framework) | The operation set is ~a dozen; a GraphQL framework is not earning its weight |
| Transport (streaming) | **SSE only** on both targets | Backend's SSE fallback already carries the full event set; avoids implementing an Absinthe Phoenix-channel client in Haxe |
| Patches | Minimal RFC-6902 applier in shared core (`replace`/`add`/`remove` on JSON pointers — the subset the backend emits) | Must match backend exactly; full library unnecessary |
| Markdown | Shared CommonMark-subset parser → typed AST with `Citation(n)` nodes; per-target renderers (DOM / OpenFL TextField+containers) | Sanitization by construction (no raw-HTML node) replaces DOMPurify |
| Tests | `utest` under `--interp` (core, reducer, patches, SSE parser, markdown) + fixture tests against recorded backend SSE transcripts | Cheap signals first; recorded transcripts pin the real wire contract |

## Decision 2 — Streaming on iOS

`EventSource` exists only on web. On iOS the SSE line-parser lives in shared code (pure, fully tested); only the byte source is per-target:

- **Chosen:** Lime `HTTPRequest`-with-progress is insufficient (no chunk callbacks guaranteed) → use **libcurl via Lime's built-in curl bindings** with a write-function callback feeding the shared parser. Restart the search on disconnect, exponential backoff 1s→30s, events marshalled to the UI thread. (Recorded fixtures show the backend emits no `id:`/`retry:` lines and keeps no replay buffer, so `Last-Event-ID` resume is not available; resume-in-place would require a backend change, which this client-only change excludes.)
- **Fallback if curl streaming misbehaves on device:** a ~100-line Objective-C extern wrapping `NSURLSession` `didReceiveData`. Isolated behind the same `ByteStream` interface; switching is a one-file swap.
- Client applies events idempotently keyed by `(block_id, patch path)` with last-write-wins so redelivery never duplicates content. (`step` decorates only the Absinthe subscription payload and is dropped by the SSE re-encode; since patches carry full values rather than deltas, path-keyed last-write-wins is equivalent.)

## Decision 3 — Auth

- **Web:** the backend's cookie session as-is. App detects 401/unauthenticated from `/auth/whoami` → full-page redirect to `/auth/github`. Requires web app served on an origin listed in `CORS_ORIGINS` (dev: proxy or same-origin serving; document both).
- **iOS dev:** run backend with `AUTH_BYPASS` — no auth UI needed to demo.
- **iOS production:** `ASWebAuthenticationSession` extern completing the GitHub flow, then reuse the session cookie via a shared cookie jar in the curl handle. This is the last milestone; everything else must not depend on it.

## Decision 4 — Design system stack (the showcase)

Layered exactly like a production system, defined **once in Haxe**:

1. **Tokens** (`design/Tokens.hx`): semantic color roles (surface, surface-raised, text-primary/secondary, accent, borders, status) with light+dark values; type scale (family, sizes, weights, line-heights); spacing scale (4-based); radii; elevation; motion (durations + easing curves). Plain data structures — no rendering knowledge.
2. **Theme projection**: an init-macro/codegen step emits (a) a HaxeUI CSS theme for html5 and (b) a HaxeUI style module for the OpenFL backend from the same token values. Tokens are the single source of truth; hand-edited theme files are forbidden.
3. **Component library** (`design/components/`, each = HaxeUI XML + code-behind, stateless, props-in/events-out): `Button` (primary/ghost/danger), `Chip`, `Card`, `ModeSelector` (3-segment), `MessageInput` (multiline, Enter-submits), `SourceCard` (+ grid), `ProgressSteps`, `ThinkBox` (collapsible), `SuggestionChips`, `AnswerView` (markdown AST renderer with tappable citations), `EmptyState`, `Skeleton` (loading shimmer).
4. **Theming runtime:** light/dark switch at runtime without restart; honors `prefers-color-scheme` (web) / `UITraitCollection` (iOS) with manual override persisted in settings.
5. **Gallery target:** a `design-gallery` build (web) rendering every component in every state in both themes on one page — the design system's living proof and the visual-review surface.

Aesthetic direction: match the Perplexica app's restrained look (generous whitespace, one accent, soft radii). Streaming answer text must append without flicker (append into the live text node/TextField; never re-render the message subtree per patch).

## Decision 5 — Repo layout

```
shared/src/perplexica/{protocol,state,markdown,transport}/   # pure core
design/src/perplexica/design/{Tokens.hx,components/,theme/}  # design system
client/src/perplexica/client/{Main.hx,views/,Api.hx,Store.hx}
build/{web.hxml,ios.hxml,gallery.hxml,test.hxml}  + Makefile (web ios gallery test check)
```

## Risks / Trade-offs

- **HaxeUI-OpenFL fidelity gaps** vs html5 (focus handling, text metrics): mitigated by the gallery build compiled for BOTH targets — divergence is caught component-by-component, not app-wide at the end.
- **SSE-only** forfeits the WS path's lower overhead: acceptable; the backend maintains SSE as a first-class fallback with keepalives and 5-min session TTL.
- **iOS OAuth complexity** deferred to last; `AUTH_BYPASS` keeps the demo path unblocked.

## Rollout

Milestone order in `tasks.md`: core (with recorded-transcript fixtures) → design system + gallery → web app E2E against live backend → iOS app on simulator → iOS device + OAuth. Each milestone terminal-verifiable before the next begins.
