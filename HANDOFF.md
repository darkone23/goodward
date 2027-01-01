# Goodward — coworker pickup handoff

Written 27 December 2026; updated 31 December after the BQN/APL audit and
parity design round. Start here if you are picking the project up.

## What this is

Goodward is a small k/q-shaped array language over DuckDB, written in
Haskell, with a server-rendered web console and teaching surfaces. The
target domains are:

- **Gann-style trading algorithm exploration**
- **Kayser-style harmonic analysis**
- **Modern deep-learning fundamentals** through *The Little Learner* and
  *Dive Into Deep Learning*
- all on a fast **array + store** base that stays reliable on large data

The tree is green: `just verify` is **553 tests**, 0 failures (the 3
optional Fashion-MNIST tests pass with the data present), 483 conformance
checks, 22 example checks, 17 Euler checks; `just browser-test` adds **13 headless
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

- `just verify` is the core health command: **553 tests**, 0 failures
  (the 3 optional Fashion-MNIST tests pass when `fashion` is imported and
  stay pending otherwise), **483** conformance checks, **22** example
  checks, **17** Euler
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

## Rank/depth decision and G1 traversal (1 January 2027)

- **Design.** `docs/rank-design.md` records the G1 decision: keep the
  current typed vectors, nested lists, dictionaries and tables; no shape
  metadata, no fill elements, no rank-N syntax; take keeps cycling and
  reshape stays exact-product. The future high-rank/fill migration list is
  named in the note.
- **Word.** `atdepth[n;f;x]` applies `f` at a non-negative nesting level of
  vectors, lists and dictionaries (depth 0 is the whole value, depth 1
  direct items, dictionary keys kept); ragged/early-ending branches stay
  unchanged, tables are refused below depth 0 (use `cells`), non-function
  operands act as constants, gathering follows `mkList`, errors are rank /
  length / type, and a dual severs under `atdepth`.
- **Checks.** `examples/rank-depth.txt` is the 24-check companion;
  conformance (now 483), EvalSpec, Primer section 10, Words panel,
  `docs/design.md`, heritage prose and design/state/roadmap docs cover the
  levels, ragged branches, dictionaries, constants, errors and dual
  severing. `just verify` is green at **553 tests** (0 failures; 3 optional
  Fashion-MNIST tests included with data), 483 conformance, 22 example,
  17 Euler; `just browser-test` stays **13 passed**.

## Structural Under G2 (31 December)

- **Design.** `docs/structural-under-design.md` records the G2 slice:
  `under[f;g;x]` is structural when `g` is a selector (`first`/`@`,
  `last`, `after[@;i]`, index vectors and masks via `after[@; &mask]`,
  take/drop via `before[n;#]`/`before[n;_]`, or a table column
  `after[@;"col"]`) and places `f` applied to the selected part back with
  copy-on-write range, uniqueness, shape and type checks; take past the
  end does not cycle. Otherwise it remains computational Under.
- **Inverse extension.** `undo` adds fixed `before[n;rotate]` (opposite
  rotation), translation/scaling through `before`/`after` with `+`/`*`
  (subtract/divide; zero scale fails `nyi`), and fixed-base
  `before[b;xexp]`/`before[b;xlog]` swap for a positive base other than
  one. Ambiguous/lossy functions still fail `nyi`.
- **Checks and fix.** `examples/structural-under.txt` is the 45-check
  companion; conformance (now 460), EvalSpec, Primer section 9, Words
  panel, README and design docs pin the rules. Repeated severances now count
  every time: the Eval severing calls use IO (`severIO`) and the pure `@`
  guard uses a runtime token, so closed actions cannot be floated/shared.
  `just verify` is green at **548 tests** (3 pending without
  Fashion-MNIST), 460 conformance, 22 example, 17 Euler; `just browser-test`
  stays 13 passed.

## BQN/APL heritage audit (31 December)

- **Audit document.** `docs/audit-bqn-apl.md` compares Goodward with the
  scraped BQN documentation (syntax, types, primitives, leading axis, fills,
  trains) and the Computer History Museum's APL source article: notation,
  whole-array arithmetic, structural primitives, folds/each, high-rank
  arrays and fills, trains/tacit, scope/namespaces, error handling, store,
  interactive teaching and literate contact. The verdict is a strong k/q
  array-and-table language with a strong teaching/data layer, deliberately
  behind BQN on rank/fills/trains/namespaces; the gaps and next order are
  explicit.
- **Literate companion.** `examples/heritage.txt` is a checked, prose-first
  comparison of APL/BQN ideas with Goodward's answers (36 checks), including
  the APL prime sieve by each-closure, structure words, cycling versus
  fills, closures, tables, and the post-audit parity words; ScriptSpec runs
  it. It names the remaining gaps instead of pretending they are solved.
- **Three small structure words.** `rotate` (turns lists, vectors and table
  rows both ways), `windows` (overlapping runs with length/type/limit
  checks), and `ceiling` (prelude `{-_ -x}`, rounding up beside `floor`) are
  in the evaluator, Primer, Words panel and `spec/conformance.txt`. The
  duplicate `cor` row in the Words panel was removed. EvalSpec pins the new
  words, including empty rotation/windows and table rows.
- **Checks.** `just verify` is green at **511 tests** (3 pending without
  Fashion-MNIST), 264 conformance, 22 example, 17 Euler; `just browser-test`
  stays 13 passed. (Superseded by the parity slice counts below.)

## Parity design round (31 December)

- **Design and slice.** `docs/parity-design.md` records the design decisions
  and deferrals for the first post-audit slice toward BQN/APL expressive
  power, kept k/q-shaped and checked. The slice landed indices and
  replicate, outer product, and assert/catch.
- **Indices and replicate.** `&` on non-negative counts returns repeated
  indices (`&2 0 1` is `0 0 2`, q `where`/BQN Indices); `counts replicate x`
  repeats items by a single count or one per item (`2 0 1 replicate 10 20 30`
  is `10 10 30`), rebuilding through `gatherValue` so table rows repeat,
  with one item budget and clear length/type errors.
- **Outer product.** `outer[f;x;y]` applies a function value between every
  pair (APL `∘.f` / BQN Table), keeping atom rank on either side, refusing
  tables/dictionaries, checking the item budget and severing duals loudly.
- **Assert and catch.** `assert x` / `assert[msg;x]` returns `x` when truthy
  and raises a new `assert` error kind otherwise (`=> !assert` works in
  check files). `catch[f;x;fallback]` applies `f` to `x`, restores session
  bindings on failure, and returns fallback or calls it with the error text;
  parse errors and committed store writes stay outside rollback. Primer,
  Words panel, conformance, EvalSpec and the heritage companion all cover
  the rules.
- **Checks.** `just verify` is green at **518 tests** (3 pending without
  Fashion-MNIST), 309 conformance, 22 example, 17 Euler; `just browser-test`
  stays 13 passed.

## Combinator core (31 December)

- **K1 first-class combinator values.** `atop`, `over`, `before`, `after`,
  `constant`, `swap` and `valences` join the kernel words as function values
  with one- and two-argument meanings; explicit `Fun` constructors
  (`FAtop`, `FOver`, `FBefore`, `FAfter`, `FSwap`, `FValences`,
  `FConstant`, `FChoose`) replace any magic name map, non-function operands
  become constants (`before[0;<] 3`), rank/type errors are loud, and
  `takesOne` is false for every valenced combinator. Combinator values
  render readably (`atop[-;+]`), and `grad` severs under the combinator's
  name and falls back to nudging as the wishlist specifies.
- **K3 prelude and companion.** `identity`, `left`, `right`, `twice` and
  `twiceF` are ordinary fixed-arity prelude lambdas;
  `examples/combinators.txt` is a checked 48-check companion covering both
  valences, data operands, pipelines, filter/bind patterns, `choose` and the
  documented limits. Existing example variables named `before`, `after` and
  `right` were renamed (`startLoss`/`finalParams`, `truth`) because the new
  language words cannot be rebound.
- **K4 `choose`.** `choose[f;options]` applies a selector to the arguments,
  reads a non-negative whole-number or Boolean index, and applies that
  option (function or constant) to the same arguments; out-of-range and
  negative indices are length errors and fractional indices are type
  errors. K2 later landed two-body lambdas `{mono || dyad}` (see below).
- **Checks.** `just verify` is green at **543 tests** (3 pending without
  Fashion-MNIST), 423 conformance, 22 example, 17 Euler; `just browser-test`
  stays 13 passed. Primer (section 8), Words panel, conformance, EvalSpec,
  the combinator companion and `docs/combinator-wishlist.md` status are
  updated.

## Undo and Under K7 (31 December)

- **Design.** `docs/undo-under-design.md` records the explicit unary
  inverse table and the honest limits: no general lambda/combinator
  inversion, unary right-argument solving only, no structural Under.
- **Words.** `undo[f;x]` applies the listed inverse (`-`/`neg`, `%`,
  `exp`/`log`, `sqrt`/`{x*x}`, `|`/`reverse`, `trans`, `identity`/`{x}`);
  anything else fails `nyi`. `under[f;g;x]` is computational Under
  (`undo[g; f[g x]]`), with dyadic `under[f;g;w;x]` transforming both
  arguments through `g` before dyadic `f` and inversion. Duals sever under
  `undo`/`under` and `grad` falls back to nudging.
- **Checks.** `examples/undo-under.txt` is a 36-check companion; Primer
  section 9, Words panel, conformance, EvalSpec, README and design docs
  cover the table, round trips, errors and dual severing. `just verify` is
  green at **543 tests** (3 pending without Fashion-MNIST), 423
  conformance, 22 example, 17 Euler; `just browser-test` stays 13 passed.

## Cells K5 slice (31 December)

- **Design.** `docs/cells-design.md` fixes the major-cell definition on the
  current nested-list model: vector atoms, top-level list items (ragged
  lists included), and table rows as column-named dictionaries (the same
  shape as `t@i`). Atoms and dictionaries fail type; one argument only.
- **Word.** `cells[f]` returns a one-argument function value (`FCells`)
  applying `f` to each major cell, with a data operand treated as a constant
  function; results use `mkList`; the loop ticks the deadline every 1024
  cells. A dual (in the operand closure or argument) severs under `cells`
  and `grad` falls back to nudging.
- **Checks.** `examples/cells.txt` (18 checks), Primer section 10, Words
  panel, conformance, EvalSpec, README, heritage prose and design docs cover
  vectors, lists, ragged lists, table rows and the limits. `just verify` is
  green at **543 tests** (3 pending without Fashion-MNIST), 423 conformance,
  22 example, 17 Euler; `just browser-test` stays 13 passed.

## Two-body lambdas K2 (31 December)

- **Design.** `docs/valences-design.md` records the parser decision:
  `{mono || dyad}` is sugar for `valences[{mono};{dyad}]`, with one
  parameter on the monadic side and two on the dyadic side. `||` is only a
  delimiter at the top level of the first lambda half (`stopValence`); `;`
  statements, single `|` verbs, strings and existing fixed-arity lambdas are
  untouched.
- **Syntax.** Each half accepts implicit or explicit parameter lists and
  `;` statements; a wrong parameter count is a parse error. Desugaring to
  the existing `valences` combinator keeps closure capture, `takesOne`,
  `grad`/nudge fallback and dual severing identical.
- **Checks.** `examples/valences.txt` (14 checks), ParseSpec, EvalSpec,
  conformance, Primer section 8, Words panel, README and design docs cover
  both valences, statements, composition, arity errors and grad. `just
  verify` is green at **543 tests** (3 pending without Fashion-MNIST), 423
  conformance, 22 example, 17 Euler; `just browser-test` stays 13 passed.

## Gap review and next stack (31 December)

- **Review.** `docs/gap-review.md` records the fresh review after the
  combinator, undo/under, cells and valences waves, with the green
  baseline (543 tests, 423 conformance, 22 example, 17 Euler, 13 browser).
  Biggest remaining gaps, ordered: **G2** structural Under and fuller
  inverse coverage (next, medium), **G1** high-rank arrays/fills and
  general rank/depth design first, **G3** trains/tacit syntax design
  first, **G4** lexical-only scope and namespaces/modules design and
  migration first, **G5** C5 target chapters and measured planner shapes,
  **G6** literate source map and language-companion links, **G7** parked
  small vocabulary only with a consumer.
- **Updated forward views.** `docs/roadmap.md` has **Language gap review
  and next stack (31 December)**; `docs/wishlist.md` has **Current
  wishlist (31 December 2026, iteration 3 — after the gap review)**.
  No code changed in this review wave.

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
  and a scratch textbook run. (Superseded by the 31 December counts above.)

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
  check/companion/lesson files support wrapped expressions and quoted `=>`;
  `rotate`, `windows` and `ceiling` round out the structure words,
  `examples/heritage.txt` holds the literate BQN/APL comparison, and the
  combinator core (`atop`, `over`, `before`, `after`, `constant`, `swap`,
  `valences`, `choose` plus `identity`, `left`, `right`, `twice`,
  `twiceF`) is checked in `examples/combinators.txt`, and explicit
  computational `undo`/`under` in `examples/undo-under.txt`, and the
  monadic `cells` modifier in `examples/cells.txt`, and two-body lambda
  syntax in `examples/valences.txt`.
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
