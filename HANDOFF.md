# Goodward — coworker pickup handoff

Written 27 December 2026. Start here if you are picking the project up.

## What this is

Goodward is a small k/q-shaped array language over DuckDB, written in
Haskell, with a server-rendered web console and teaching surfaces. The
target domains are:

- **Gann-style trading algorithm exploration**
- **Kayser-style harmonic analysis**
- **Modern deep-learning fundamentals** through *The Little Learner* and
  *Dive into Deep Learning*
- all on a fast **array + store** base that stays reliable on large data

The tree is clean and green. The one-screen state of what exists is
[`docs/state.md`](docs/state.md); the detailed history and learnables are
[`docs/handoff.md`](docs/handoff.md); the prioritized forward view is
[`docs/roadmap.md`](docs/roadmap.md) and the learner-facing wish list is
[`docs/wishlist.md`](docs/wishlist.md).

## First 10 minutes

```bash
devenv shell          # GHC, cabal, HLS, fourmolu, hlint, just, DuckDB
just verify           # format check, lint, build, full tests, conformance, examples, Euler
just run              # http://127.0.0.1:8080  (PORT / HOST override)
just bench            # target-domain timings on the sample data
```

- `just verify` is the health command: currently **486 tests**, 0 failures,
  3 pending (the optional Fashion-MNIST data tests when `fashion` is not
  imported), **243** conformance checks, **22** example checks, **17** Euler
  checks.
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
| Check / lesson authoring | `src/Array/Script.hs`, `src/Web/LessonFile.hs`, `src/Web/Companion.hs` | Multiline continuation via `Array.Script.logicalLines` |
| Web server + routes | `src/Web/Server.hs`, `src/Web/Pages.hs` | Console, Learn, practice, Guide, Explore, Books, Tables, Teach |
| Explore experiments | `src/Web/Explore.hs` | Lazy per-card defaults; worksheet persistence in `Web.Explore` |
| Shared UI system | `src/Web/UI.hs`, `assets/theme.css`, `assets/app.css`, `assets/app.js` | `gw-*` components, shared buttons/cards/panels |
| Teaching content | `examples/*.txt`, `examples/guide/*.txt` | Every quoted value is checked by the test suite |
| Tests | `test/*Spec.hs` | WebSpec drives the real web app; ScriptSpec checks shipped examples |
| Operations / docs | `README.md`, `docs/state.md`, `docs/design.md`, `docs/teaching.md` | Keep `state.md` and `handoff.md` current when landing |

## Recent commits (newest first)

- `e91791e` — C4a performance foundation (`just bench` target workloads,
  `mm`/`reshape` 784×128×10 ~214 ms → **3–5 ms**), visible-list Examples
  panel (no pager), target-stack roadmap/state docs.
- `c897c27` — P17 Kayser harmonic companion (`examples/kayser.txt`, 43
  checks) + `x-lambdoma` Explore experiment.
- `9e5a80f` — P14 seeded practice variations off Learn (`/learn/practice`),
  no progress writes, supporting infrastructure.
- `cfc40a2` — P16 Fourier companion by pairs (`examples/fourier.txt`, 34
  checks, four sections).
- `bf29618` — multiline check/companion/lesson authoring, HUD Focus/Compact
  controls, mobile polish, one-page state and handoff cleanup.
- `0682977` — shared `Web.UI` design system, visible console side tools,
  Explore makeover, charts before data.

`origin/main` has not been updated with these six commits yet; push when
you are ready.

## What is built now

- **Console:** bounded result HUD (Focus/Compact controls, chart before
  data, Steps that play, scrubbable numbers), visible Examples list for the
  active subject (no pager), History, Glyphs and Words panels, example
  subjects as chips, quick start/Guidance links, room map.
- **Explore:** ten knob experiments (descent, turtle, moving average,
  dropout, auction what-if, fifths, Kayser Lambdoma, spiral, network,
  Mandelbrot) with lazy per-card defaults and a persistent worksheet.
- **Learn:** 51 puzzles in 7 chapters, hint ladder, recap, teacher mode,
  progress reset, and seeded `/learn/practice` variations (six concepts,
  visible deterministic seed, checked by value, no progress storage).
- **Guide:** 17 text-file lessons / 101 frames with progress ticks and
  companion links; **Books:** 13 companion files including Fourier and
  Kayser; **Primer, Recursion, Quick start, Tables, Teach**.
- **Language:** exact `grad` where the chain holds with audited fallback;
  seeded sample tables (`trades`, `syms`, `auctions`, `sequences`);
  check/companion/lesson files support wrapped expressions.
- **Offline:** litewind, htmx, Alpine and ECharts are vendored and embedded
  with SRI pins; no CDN in the CSP.

## What to do next (target-stack order)

The full detail is in [`docs/roadmap.md`](docs/roadmap.md) under **Target
stack: priorities (27 December)**. The short version:

1. **C4b — finish the performance foundation.** Extend `just bench` numbers
   into group-aggregate pushdown for high-cardinality/repeated keys and
   text-read micro-optimizations (`Array.Query`, `Array.Store.{Api,DuckDB,Memory}`).
   Also audit the noted `MatVec × MatRows` (row-vector mm matrix) dual
   gradient shape in `Array.Prim.matrixProduct`; matrix-vector and
   matrix-matrix exact checks already pass in `ExactSpec`.
2. **T2 — Gann-style trading exploration.** The checked rules and seeded
   backtest live in `examples/gann.txt`; add an interactive seeded Explore
   shelf (trend window/rule, range/retracement, position size) with honest
   random-control comparison and worksheet support.
3. **C5 — Deep-learning fundamentals once C4 unlocks them.** Real-pixel d2l
   runs are in `examples/softmax-fashion.txt` and `examples/mlp-fashion.txt`
   (need `just fetch-fashion`); Little Learner/Iris `examples/iris.txt` is
   the capstone. Widen measured chapters only after C4b; keep tolerances and
   stated limits honest.
4. **Parked with reasons:** complex value shape (wait for a second concrete
   demand after Fourier/Kayser pairs), accounts/multi-user, a new build
   step/dependency, a full generated-practice machine, new chart kinds.

## Ground rules / things to protect

- **Every quoted value is a claim:** check-file values, lesson frames,
  companion cells, chart data and example snippets run in WebSpec or
  ScriptSpec before they ship.
- **No new build step / CDN / web dependency.** Server-rendered Lucid +
  htmx + vendored assets; `assets/app.js` is served as-is.
- **One evaluation at a time:** store and session access hold `locked` in
  `Web.Server`; previews run in a fresh `baseEnv` and never touch the console
  session. Scratch surfaces (Guide, Explore, practice) keep apart from the
  console.
- **UI/UX:** visible surfaces over hidden clicks; shared `Web.UI` components
  and `gw-*` tokens; charts lead data; no pagers for small catalogues;
  keyboard/focus/print/reduced-motion paths stay intact.
- **Before handing back:** `just verify` green, `fourmolu`/`hlint` clean,
  update `docs/state.md` / `docs/handoff.md` / relevant roadmap entries, and
  commit as a reviewed wave. For delegated work, isolated git worktrees
  avoid stepping on the running server or another task.
- **Known operational note:** if `data/goodward.duckdb` is locked by
  `just run`, stop the server or use a separate `GOODWARD_DATA` path for
  benchmarks/queries.
