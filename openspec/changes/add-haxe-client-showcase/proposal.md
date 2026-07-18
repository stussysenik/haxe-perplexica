# Proposal: Haxe UI Client Showcase (Web + iOS) for the Perplexica Backend

## Why

Prove that Haxe + HaxeUI is a serious, underrated option for real product UI by shipping the Perplexica client experience — streaming AI search with live research progress, citations, library, and settings — from **one Haxe codebase** that runs as a Web app and a native iOS app.

The full stack already exists and stays untouched: the Elixir/Phoenix backend at `~/Desktop/perplexica` (`apps/phoenix`) provides GraphQL (Absinthe), an SSE streaming fallback carrying the complete search-event set, GitHub OAuth (+ `AUTH_BYPASS` for dev), and all provider/search credentials (Cerebras/NIM/GLM, Brave, Exa). This change is a **client-only** effort: Haxe consumes the existing API exactly as the RedwoodJS web app does. No backend modifications.

This supersedes the earlier standalone `SPEC.md` (which specced a Haxe-only backend + desktop client); that document is retired by this change.

## What Changes

- **New capability `haxe-client-core`** — target-agnostic Haxe: typed wire protocol for the backend's search events, RFC-6902 patch application, SSE parser, GraphQL-over-HTTP client, chat/session state reducer (UI = f(state)), markdown/citation AST.
- **New capability `design-system`** — the showcase centerpiece: design tokens (color, type, spacing, radius, motion) defined once in Haxe and projected into HaxeUI themes; a reusable component library (message input, source cards, progress steps, think box, suggestion chips, mode selector); runtime light/dark theming. Visual parity in spirit with `packages/design-system` in the Perplexica repo.
- **New capability `haxe-client-web`** — HaxeUI (html5 backend) web app: chat with live streaming, library, settings; cookie auth via the existing GitHub OAuth flow; served as static files.
- **New capability `haxe-client-ios`** — the same views compiled via hxcpp to a real iOS app (HaxeUI on OpenFL/Lime), streaming over SSE, dev auth via `AUTH_BYPASS`, production OAuth via in-app web authentication session.

Out of scope: any backend change; file uploads; share links; Discover page; Android (nothing precludes it — Lime targets it — but it is not part of this change); desktop targets.

## Capabilities

- `haxe-client-core`: protocol, transport, and state logic shared by every target.
- `design-system`: tokens, components, theming — the "product-grade UI in Haxe" proof.
- `haxe-client-web`: the browser build.
- `haxe-client-ios`: the iOS build.

## Impact

- New code only, all inside this repo (`shared/`, `client/`, `design/`, build files). The Perplexica backend is a runtime dependency (run locally via its own repo) and an API contract dependency (GraphQL schema + SSE event shape); it is read, never edited.
- Risk concentrates in iOS streaming (SSE over Lime/cURL) and HaxeUI-on-OpenFL fidelity — both isolated behind the transport and design-system seams and addressed in `design.md`.
