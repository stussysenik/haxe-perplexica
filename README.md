# Haxe-Perplexica

AI search engine reimplemented in Haxe across web, native desktop, and Node.

**Reviewed 2026-11-27** · 2026-07-19 → 2026-08-20 · 7 commits

- **What it is** — Perplexica rewrite with a shared Haxe protocol, SSE Node server, and HaxeUI web and wxWidgets clients
- **Focus** — Replace an Elixir/Phoenix plus React stack with one typed codebase on three targets
- **Learning outcome** — Follow a query through classifier, researcher, cited answer, and SSE events into two clients
- **Innovation** — A typegate confines `Dynamic` to two JSON decoders while a tokengate bans color and length literals outside `Tokens.hx`
- **Build** — 32 days, 7 commits

## Screenshots / evidence

Real output from the repo's own gate:

```
$ make typegate
typegate: ok
```

## Run

```bash
make web
node scripts/dev-server.js
open http://localhost:3000
make test
make check
```

## Details

One provider abstraction covers OpenAI, Ollama, Cerebras, Groq, and GLM with per-provider failover; the component gallery compiles from the same XML layouts the desktop client uses
