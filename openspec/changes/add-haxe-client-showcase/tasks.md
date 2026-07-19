# Tasks: add-haxe-client-showcase

Ordered; each task ends terminal-verified before the next starts. Backend for live steps = Perplexica Phoenix run locally from `~/Desktop/perplexica` with `AUTH_BYPASS` (never edited).

## 1. Toolchain & contract capture
- [x] 1.1 Pin Haxe 4.3.x (lix), install haxelibs (haxeui-core/html5/openfl, openfl, lime, hxcpp, utest); `build/{web,ios,gallery,test}.hxml` + Makefile (`web ios gallery test check`); hello-world compiles for web + gallery, utest wired under `--interp`. Proof: `make test web gallery` exit 0.
- [x] 1.2 Record wire fixtures from the live backend: run 2–3 searches (speed + quality; one with think content and suggestions), capture raw SSE transcripts and GraphQL request/response pairs into `test/fixtures/`. Proof: fixture files committed with a capture script.

## 2. Shared core (capability: haxe-client-core)
- [x] 2.1 Protocol types + decoders for search events and blocks; tolerant `Unknown` variant. Red/green against fixtures. Proof: decode suite green on `--interp`.
- [x] 2.2 RFC-6902 subset applier; reduced-substeps-equal-final-recorded-state fixture test; invalid-pointer typed error.
- [x] 2.3 Incremental SSE parser (chunk-split, CRLF/LF, keepalives, id/retry).
- [x] 2.4 GraphQL client: typed builders/decoders for startSearch, library queries, chat delete/archive/trash/restore, mode-config mutations, providers; GraphQL-errors vs transport-errors distinction. Captured `test/fixtures/graphql/` (24 pairs) first — every operation family is wire-verified, not schema-derived. Proof: `make check` exit 0.
- [x] 2.5 Store: app-state model (`state/State.hx`) + pure reducer (`state/Store.hx`) over `Action = User(Intent) | Stream(SearchEvent)`; block-add deduped on server id, patches idempotent by construction, diagnostics deduped on identity so whole-state equality holds under replay. 25 tests; 5 mutants (dedup removed, redelivery-overwrites, problem-dedup removed, terminal guard removed, history unfiltered) each verified red. Proof: `make check` exit 0.
- [x] 2.6 Markdown/citation AST parser: `markdown/Ast.hx` (shapes; no raw-HTML node, so markup is unrepresentable rather than filtered) + `markdown/Markdown.hx` (CommonMark subset — paragraphs, ATX headings, fenced code, flat lists, emphasis, code spans, links, citations). Citations parse the **grouped** form the wire actually uses (`[5, 8]` → `Citation(5), Citation(8)`), not just the spec's `[n]`. Unrecognized markup literalizes; link hrefs pass a scheme allowlist or literalize whole. 24 tests incl. a corpus oracle cross-check against an independent citation scan; 7 mutants (citation groups unsplit, href allowlist removed, both intraword-underscore guards, nested-emphasis run binding, balanced-delimiter matching, citation-before-link ordering) each verified red. Added `make typegate`: `Dynamic` barred from public signatures in `shared/` and confined to `Decode`/`Gql`; gate verified to fail on an injected violation. Proof: `make check` exit 0, 433 assertions.

## 3. Design system (capability: design-system)
- [x] 3.1 `design/Tokens.hx` (20 semantic color roles light+dark, type scale, spacing, radii, border widths, elevation, motion) + `Stylesheet.hx`, a pure emitter, + `Theme.hx`, the only design module importing `haxe.ui`. **One** emitted sheet, not two: haxeui-core resolves `Style` and each backend applies it (`haxeui-html5/backend/ComponentImpl.hx:357`, `haxeui-openfl/…:179`), so a per-backend theme would emit identical values twice — spec amended. Values emitted fully resolved, not as `$vars`, because `styles/Parser.hx:27-55` substitutes vars at parse time so re-pointing one restyles nothing; a switch re-emits and re-parses under `invalidateAll`. Orphan values caught by two nets: suite oracles scanning the emitted sheet for colors/lengths/durations against the token lists, and `make tokengate` over sources (comment lines filtered, so documenting a hex is not a violation). 10 tests; 6 mutants (mode ignored, hand-typed color/length/duration, hex zero-pad dropped, role dropped from `colorRoles`) each verified red, and the gate verified to bite on three injected violations. Two findings: the length oracle caught raw `1px`/`2px` border widths with no token behind them (now `borderThin`/`borderThick`), and a surviving mutant exposed that `num()`'s integral-float normalization guarded a hazard that does not exist — probed on interp, js, and cpp, all print `999` — so it was deleted rather than kept unfalsifiable. Proof: `make check` exit 0, 597 assertions.
- [ ] 3.2 Core components: Button, Chip, Card, ModeSelector, EmptyState, Skeleton (XML + code-behind, stateless).
- [ ] 3.3 Product components: MessageInput (Enter/Shift+Enter), SourceCard + grid, ProgressSteps, ThinkBox, SuggestionChips.
- [ ] 3.4 AnswerView: AST renderer, tappable citations, append-in-place streaming (DOM-identity flicker test on web).
- [ ] 3.5 Gallery build: every component × states × both themes; runtime theme toggle. Proof: `make gallery` opens complete gallery; component behavior tests green.

## 4. Web app (capability: haxe-client-web)
- [ ] 4.1 App shell + routing (chat, library, settings) wired to Store; dev serving strategy documented (same-origin or CORS_ORIGINS entry).
- [ ] 4.2 Chat flow: startSearch → EventSource SSE → live blocks → follow-ups with history; optimistic pre-event progress (<300 ms feedback).
- [ ] 4.3 Resilience: reconnect indicator, restart-on-disconnect (partial answer cleared; backend has no `id:`/replay buffer); verify against a forced 5 s disconnect.
- [ ] 4.4 Library: list/open persisted chats (render stored blocks), delete/archive.
- [ ] 4.5 Auth: whoami bootstrap, OAuth redirect flow, sign-out; AUTH_BYPASS path.
- [ ] 4.6 Settings: theme, default mode, mode-config tuning, provider health. Proof for milestone: live E2E against local backend — cited streamed answer, follow-up, reopen from library; reducer/core suites cover the logic.

## 5. iOS app (capability: haxe-client-ios)
- [ ] 5.1 OpenFL/Lime iOS target builds and launches the gallery on the simulator (HaxeUI-OpenFL fidelity check per component; fix or file divergences now).
- [ ] 5.2 Native transport: cURL-write-callback byte stream → shared SSE parser (NSURLSession extern as documented fallback); UI-thread marshalling; backoff + restart-on-disconnect.
- [ ] 5.3 Full app on simulator against local backend with AUTH_BYPASS: live search E2E, background/foreground resume.
- [ ] 5.4 Platform conformance: safe areas, keyboard avoidance, appearance-driven theme, 44 pt touch targets; verify on two iPhone sizes.
- [ ] 5.5 OAuth via ASWebAuthenticationSession + shared cookie jar (HTTP + SSE). Proof: whoami succeeds on device build without AUTH_BYPASS.

## 6. Finish
- [ ] 6.1 `make check` = interp suites + web/gallery/iOS compiles + grep gates; README: setup, backend run instructions, architecture diagram, transport/auth decisions; retire root `SPEC.md` (note superseded by this change).
- [ ] 6.2 Validation pass: every scenario in the four spec deltas walked and checked off with its proof command/observation logged in the PR description.

Dependencies: 2.x requires 1.2 fixtures; 3.x requires only 1.1; 4.x requires 2.x+3.x; 5.x requires 4.x complete (shared views proven on web first). Parallelizable: 2.x and 3.1–3.2.
