# Quick Start Guide — Haxe-Perplexica

Get the web app running in **30 seconds**.

## Prerequisites

1. **Haxe compiler**
   ```bash
   brew install haxe   # macOS
   # or download from https://haxe.org/download/
   ```

2. **Haxe libraries** (install once)
   ```bash
   haxelib install haxeui-core haxeui-html5 utest
   ```

## Run

```bash
make dev
```

That's it! The dev server starts on `http://localhost:3000`.

### What it does:
- Builds the web app from Haxe sources
- Starts a local HTTP server on port 3000
- Serves the compiled app from `out/web/`

**To rebuild after code changes:**
```bash
# Terminal 1: Dev server (stays running)
make dev

# Terminal 2: Rebuild on file changes
ls client/web/**/*.hx shared/**/*.hx | entr make web
```

## Verify Everything Works

```bash
# Run full quality gate
make check

# This runs (in order):
# 1. make test        — unit tests on Haxe interpreter
# 2. make typegate    — type safety gate (no Dynamic leakage)
# 3. make web         — web client build
# 4. make gallery     — component gallery build
# 5. make ios         — iOS type-check (catches backend divergence)
```

All should pass ✓

## Next Steps

- **Explore the code:** Start in `shared/` (data models and core logic)
- **Read the spec:** See `SPEC.md` for full architecture and milestones
- **Check out the components:** After build, open `out/gallery/index.html`
- **Modify and experiment:** Edit files in `client/web/` or `shared/` and run `make web` to rebuild

## Troubleshooting

**`haxe: command not found`** — Install Haxe: https://haxe.org/download/

**`-lib haxeui-core not found`** — Run: `haxelib install haxeui-core haxeui-html5 utest`

**Build fails** — Try: `rm -rf out && make check`

**Port 3000 already in use** — Modify `scripts/dev-server.js` to use a different port, or:
```bash
node scripts/dev-server.js 3001
```

---

**Questions?** See `README.md` for the full guide and architecture overview.
