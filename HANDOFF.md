# Goodward — coworker pickup handoff

Written 27 December 2026; updated 29 December after the explanation,
chart-tooltip and textbook wave. Start here if you are picking the project up.

## What this is

Goodward is a small k/q-shaped array language over DuckDB, written in
Haskell, with a server-rendered web console and teaching surfaces. The
target domains are:

- **Gann-style trading algorithm exploration**
- **Kayser-style harmonic analysis**
- **Modern deep-learning fundamentals** through *The Little Learner* and
  *Dive Into Deep Learning*
- all on a fast **array + store** base that stays reliable on large data

The tree is green: `just verify` is **506 tests**, 0 failures (3 pending
Fashion-MNIST tests without the optional data), 243 conformance checks, 22
example checks, 17 Euler checks; `just browser-test` adds **13 headless
Playwright browser tests**. The one-screen state of what exists is
[`docs/state.md`](docs/state.md); the detailed history and learnables are
[`docs/handoff.md`](docs/handoff.md); the prioritized forward view is
[`docs/roadmap.md`](docs/roadmap.md) and the learner-facing wish list is
[`docs/wishlist.md`](docs/wishlist.md).

The motion/audit/Impeccable/Playwright wave and C4b are committed as
reviewed waves after verification.

## First 10 minutes

```bash
devenv shell          # GHC, cabal, HLS, fourmolu, hlint, just, DuckDB, Node, Playwright browsers
just verify           # format check, lint, build, full tests, conformance, examples, Euler
just run              # http://127.0.0.1:8080  (PORT / HOST override)
just bench            # target-domain timings on the sample data
just browser-install  # outside devenv only: npm ci + Playwright Chromium
just browser-test     # Playwright browser tests against a temporary server
```

- `just verify` is the core health command: **506 tests**, 0 failures, 3
  pending (the optional Fashion-MNIST data tests when `fashion` is not
  imported), **243** conformance checks, **22** example checks, **17** Euler
  checks.
- `just browser-test` runs the **13** Playwright tests in `test/browser/`
  against a dedicated temporary server/database (port 8092 by default), so
  it does not touch `data/goodward.duckdb`. Inside devenv,
  `PLAYWRIGHT_BROWSERS_PATH` points at nixpkgs'
  `playwright-driver.browsers-chromium` (matched to pinned
  `@playwright/test@1.65.2`), so no manual `CHROMIUM_PATH` is needed.
  Outside devenv, run `just browser-install` once; `CHROMIUM_PATH` can
  still override a system browser. Browser tests stay outside `just verify`.
- Data lives at `data/goodward.duckdb` (`GOODWARD_DATA` overrides). The web
  server and a terminal REPL cannot open the same file at once.
- Optional data: `just fetch-movies` (IMDb `titles`) and `just fetch-fashion`
  (Fashion-MNIST `fashion`/`fashion_test`). The three pending tests resolve
  after `fetch-fashion`.
- `just repl` is the terminal prompt; `just check`, `just examples`,
  `just euler`, `just check-fashion` run smaller pieces of `verify`.

## Where things live

| Area | Code | Notes |
|---|---|---|
| Language / parser / evaluator | `src/Array/{Parse,Syntax,Lang,Eval,Prim,Value}.hs` | `docs/design.md` has the language and exact-slope rules |
| Query planner + DuckDB store | `src/Array/Query.hs`, `src/Array/Store/*` | Store scans/pushes where clauses; grouping currently runs in Haskell |
| CLI / sample data | `app/Main.hs`, `src/Array/Sample.hs` | CLI I/O/SQL errors are concise and non-zero; sample schema checks names + types |
| Check / lesson authoring | `src/Array/Script.hs`, `src/Web/LessonFile.hs`, `src/Web/Companion.hs` | Multiline continuation via `Array.Script.logicalLines`; `=>` splitting is quote-aware |
| Web server + routes | `src/Web/Server.hs`, `src/Web/Pages.hs` | Console, Learn, practice, Guide, Textbook, Explore, Books, Tables, Teach |
| Explainer / textbooks | `src/Web/Explain.hs`, `src/Web/Textbook.hs` | Phrase-by-phrase meanings, values, spans, TeX→MathJax SVG; worked examples in chapters |
| Explore experiments | `src/Web/Explore.hs` | Lazy per-card defaults; presets/reset/touch range knobs; persistent worksheet |
| Shared UI system | `src/Web/UI.hs`, `assets/theme.css`, `assets/app.css`, `assets/app.js` | `gw-*` components, motion tokens, living-chart swap, scrub/knob controls, view transitions |
| Result rendering / numeric metadata | `src/Web/Render.hs` | `scrubRow` source-span panel, `data-gw-num`/`data-gw-key` metadata, scoped chart ids |
| Teaching content | `examples/*.txt`, `examples/guide/*.txt` | Every quoted value is checked by the test suite |
| Haskell tests | `test/*Spec.hs` | WebSpec drives the real web app; ScriptSpec checks shipped examples |
| Browser tests | `playwright.config.js`, `package.json`, `test/browser/*` | `server.js` owns temp server/db; fixtures fail on page/console errors |
| Design tooling | `.opencode/`, `PRODUCT.md`, `.impeccable/config.json`, `docs/impeccable.md` | Impeccable skill/command; `doctor` clean; OpenCode hook is manual detector |
| Operations / docs | `README.md`, `docs/state.md`, `docs/design.md`, `docs/teaching.md` | Keep `state.md`, `handoff.md` and roadmap/wishlist current when landing |

## Recent commits and latest wave

Committed history (newest first):

- `9fc57ff` — C4b group-aggregate pushdown and `MatVec × MatRows` gradient
  fix (flagship grouped queries 5–10 ms).
- `8268482` — motion, touch controls, audit fixes, Impeccable and Playwright
  coverage (including the review fix wave).
- `724b0b1` — coworker pickup handoff.
- `e91791e` — C4a performance foundation (`just bench`, `mm`/`reshape`
  784×128×10 ~214 ms → **3–5 ms**), visible-list Examples panel, target-stack docs.
- `c897c27` — P17 Kayser harmonic companion (`examples/kayser.txt`, 43 checks)
  + `x-lambdoma` Explore experiment.
- `9e5a80f` — P14 seeded practice variations off Learn.
- `cfc40a2` — P16 Fourier companion by pairs (`examples/fourier.txt`).
- `bf29618` — multiline authoring, HUD Focus/Compact controls, mobile polish,
  one-page state and handoff cleanup.
- `0682977` — shared `Web.UI` design system, visible console side tools,
  Explore makeover, charts before data.

Latest wave (29 December — explanations, chart tooltips, textbook):

- **Expression explainer under every result.** `Web.Explain` emits TeX and
  typesets it by default offline with vendored MathJax 4.1.3 `tex-svg.js`
  (pinned SHA-384, no CDN or external fonts); long statements, lambdas,
  calls and vectors become aligned multi-line display blocks so complex
  expressions are readable like journal equations, with TeX source folded
  inside **Explain this expression**. That disclosure walks the syntax tree
  right to left into phrase cards with plain meanings, evaluator rules,
  values, source spans and inline math; clicking a frame highlights the
  source. Chrome tooling is configured through the dev shell's Nix Playwright
  Chromium (`IMPECCABLE_BROWSER`/`CHROME_PATH`).
- **Chart tooltips name the point.** Line/bar/path tooltips now use the
  chart's axis names and show the index/order explicitly (for example
  `index 0 · value 10`), with user text escaped, instead of ECharts' bare
  series default.
- **`/textbook` worked-example shelf.** `Web.Textbook` turns the console's
  checked example catalogue into chapters with each line's mathematics;
  *Run & explain* posts to `/textbook/run`, evaluates in a fresh session
  under a plain-word scope, never touches the console session, and opens
  the result, chart, explanation and steps in place.
- **Checks.** `just verify` is green at **506 tests** (3 pending without
  Fashion-MNIST), 243 conformance, 22 example, 17 Euler; `just browser-test`
  is **13 passed** including phrase highlighting, chart tooltip formatting
  and a scratch textbook run.

Latest landed wave (motion, audit, tooling):

- **Result swaps, motion and view transitions.** One
  `swapResult`/`captureResultState`/`restoreResultState` path preserves
  living charts, active scrub rows and focus; scalar/list numbers tween,
  table cells flash, and a new result fades in. Chart-kind changes clear
  stale marks; stale resize listeners are ignored. `#view` navigation
  crossfades via htmx View Transitions; result swaps opt out and reduced
  motion disables it. Focus mode makes the background `inert` and traps Tab.
- **Touch-friendly numeric controls.** Scrub chips rewrite literals by
  exact source spans (repeated literals stay distinct), preserve tiny
  decimals/exponents verbatim on reset, and open a native slider/number/
  nudge/Fine/Reset panel. Explore knobs have a styled range track/thumb,
  endpoints, reset, presets and one-in-flight request coalescing.
- **Project-wide Ponytail audit fixes.** Backend: language words win in verb
  position over same-named columns; moving windows keep large integers in
  Int64; quoted `=>` is not a check separator; sample tables compare names
  and types; save errors propagate; `Each` ticks the deadline; CLI I/O/SQL
  errors are concise and unknown commands exit non-zero; suffixed result
  column names stay unique. Web: worksheet `hx-target` fixed to
  `#cell-result-<scope>`; companion check cells have scoped chart ids;
  preview requests abort on navigation/history; fetch failures keep the
  last answer; worksheet save failures show a notice.
- **Impeccable and Playwright.** Impeccable project skill/command and
  `PRODUCT.md` are installed; `impeccable doctor` is clean and the changed
  UI detector returned `[]`. Playwright browser tests (`test/browser/`)
  cover console charts/scurbs/focus/run/previews and Explore
  knobs/worksheet/mobile/reduced-motion/view transitions; keep
  `docs/impeccable.md` and the roadmap/wishlist current as tooling evolves.

## What is built now

- **Console:** bounded result HUD (Focus/Compact, focus trap/inert), living
  chart with animated numeric changes, chart-before-data, playing Steps,
  scrub chips with touch-friendly fine controls, visible Examples list for
  the active subject (no pager), History, Glyphs and Words panels, example
  subjects as chips, quick start/Guidance links, room map, view-transition
  navigation.
- **Explore:** twelve knob experiments (descent, turtle, moving average,
  dropout, auction what-if, fifths, Kayser Lambdoma, spiral, network,
  Mandelbrot, plus the Gann trend and retracement strategy shelf with
  honest random-control bars) with presets/reset/touch sliders, lazy
  per-card defaults and a persistent worksheet whose cells target their own
  scoped results.
- **Learn:** 51 puzzles in 7 chapters, hint ladder, recap, teacher mode,
  progress reset, and seeded `/learn/practice` variations (six concepts,
  visible deterministic seed, checked by value, no progress storage).
- **Guide:** 17 text-file lessons / 101 frames with progress ticks and
  companion links; **Books:** 13 companion files including Fourier and
  Kayser; **Primer, Recursion, Quick start, Tables, Teach**.
- **Language:** exact `grad` where the chain holds with audited fallback;
  seeded sample tables (`trades`, `syms`, `auctions`, `sequences`);
  check/companion/lesson files support wrapped expressions and quoted `=>`.
- **Offline:** litewind, htmx, Alpine and ECharts are vendored and embedded
  with SRI pins; no CDN in the CSP.

## What to do next (latest roadmap / wishlist order)

The full detail is in [`docs/roadmap.md`](docs/roadmap.md) under **Target
stack: priorities (27 December)** and the latest landed/tooling lane; the
learner-facing list is in [`docs/wishlist.md`](docs/wishlist.md). The short
version:

1. **C4b — performance foundation (landed 27 December).** Group-aggregate
   pushdown for simple keys and supported aggregates runs in DuckDB and the
   memory store (flagship grouped queries 114/20/116/118 ms → **6/5/5/10 ms**);
   the `MatVec × MatRows` `SOuter` dual-gradient shape is fixed and covered
   in `ExactSpec`. Text-read baseline is 58–83 ms per million rows in
   StoreSpec; wider chunked/statistics planner ideas stay documented in
   `docs/design.md`.
2. **T2 — Gann-style trading exploration (landed 27 December).** The checked
   `examples/gann.txt` rules now have two seeded Explore experiments
   (`x-gann-trend` and `x-gann-retrace`) with trend window, retracement,
   position size and seed knobs, honest rule-vs-random bar comparisons over
   twelve seeded walks, and worksheet-cell coverage.
3. **C5 — Deep-learning fundamentals (next target pillar).** Real-pixel d2l
   runs are in `examples/softmax-fashion.txt` and `examples/mlp-fashion.txt`
   (need `just fetch-fashion`); Little Learner/Iris `examples/iris.txt` is
   the capstone. Widen measured chapters only after C4b; keep tolerances and
   stated limits honest.
4. **Supporting lane (after/alongside the target stack; do not displace it):**
   run Impeccable critique/document passes on Console and Explore now that
   `PRODUCT.md` exists (decide whether to add a root visual `DESIGN.md`;
   `docs/design.md` is language/product design), extend Playwright coverage
   as UI changes, and re-run a project-wide Ponytail audit after the next
   pillar.
5. **Parked with reasons:** complex value shape (wait for a second concrete
   demand after Fourier/Kayser pairs), accounts/multi-user, a new runtime
   build step/CDN/dependency, a full generated-practice machine, new chart
   kinds, and C5's convolutional frontier until C4 measures the gate.

## Ground rules / things to protect

- **Every quoted value is a claim:** check-file values, lesson frames,
  companion cells, chart data and example snippets run in WebSpec or
  ScriptSpec before they ship.
- **No new runtime build step / CDN / web dependency.** Server-rendered
  Lucid + htmx + vendored assets; `assets/app.js` is served as-is.
  Playwright/Node are test tooling only, kept outside `just verify`.
- **One evaluation at a time:** store and session access hold `locked` in
  `Web.Server`; previews run in a fresh `baseEnv` and never touch the console
  session. Scratch surfaces (Guide, Explore, practice) keep apart from the
  console.
- **UI/UX:** visible surfaces over hidden clicks; shared `Web.UI` components
  and `gw-*` tokens; charts lead data; no pagers for small catalogues;
  keyboard/focus/inert/print/reduced-motion paths stay intact.
- **Before handing back:** `just verify` green, `fourmolu`/`hlint` clean,
  `just browser-test` green for UI changes, update `docs/state.md` /
  `docs/handoff.md` / relevant roadmap/wishlist entries, and commit as a
  reviewed wave. For delegated work, isolated git worktrees avoid stepping
  on the running server or another task.
- **Known operational note:** if `data/goodward.duckdb` is locked by
  `just run`, stop the server or use a separate `GOODWARD_DATA` path for
  benchmarks/queries. Browser tests own a temporary DB/port and clean up
  after themselves.
