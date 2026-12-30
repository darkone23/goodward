# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

## Users

Primary users are learners exploring locally: self-learners on a local
machine working through the Guide, Learn and Books surfaces, typing
expressions in the console, and moving knobs in Explore experiments.
They are not expected to be programmers, and they work alone at the
keyboard or on a small screen.

## Product Purpose

Goodward lets a learner meet an array language by using it on real local
compute: type an expression, see a chart and value, change a number, and
see the answer follow. Lessons, guide frames and companion checks are
proved by the same real evaluator that runs the console, so "what the page
says" and "what the language does" cannot drift apart.

Success means a learner can start from a working line, understand why it
gives its answer, vary it safely, and keep several what-ifs side by side
without needing a build step, network, or account.

## Positioning

A learnable programming microworld. The working precedent is a console
with checked lessons and a worksheet, where constants become named knobs,
steps explain themselves, and every quoted value is a checked claim. A
neighbouring calculator or notebook cannot truthfully copy the claim that
its teaching examples are certified by the same evaluator that answers
the reader.

## Operating Context

- Runs as a local web console with server-rendered pages and a small
  vendored browser stack.
- The main surfaces are `/console`, `/explore`, `/guide`, `/learn`,
  `/books`, `/primer`, `/recursion`, `/tables` and `/teach`.
- Data lives in a local DuckDB file, with optional movie/Fashion-MNIST
  imports; the sample data is generated locally.
- A learner typically moves between reading (Guide, Books), practising
  (Learn), exploring (Explore worksheet and experiments), and checking a
  line in the console.
- The repository values honest limits: exact slopes where the chain
  holds, named fallbacks where it does not, and stated thinning or
  sampling bounds on charts.

## Capabilities and Constraints

- A small k/q-shaped array language with a parser, evaluator, query
  planner and DuckDB-backed store; one evaluation at a time under a
  server lock.
- Live console previews, committed runs, steps that play, scrub controls
  for numbers, chart views, Explore knob experiments, a persistent
  worksheet, and text-file lesson/guide/companion authoring.
- Durable constraints confirmed for design work:
  - **Quoted values are claims.** Every value or example a page shows is
    run and checked by the real evaluator before it ships.
  - **No build step, works offline.** Pages are server-rendered Lucid +
    htmx + Alpine + ECharts + vendored MathJax (TeX→SVG), with browser
    assets vendored and embedded locally; no CDN or network dependency.
  - **Accessible, gentle defaults.** Keyboard and focus paths, print
    styles, reduced-motion support, touch-sized controls and readable
    data-first presentation stay intact.
  - **Honest computation.** Be exact where the language says exact, fast
    where it says fast, and explicit about severed gradients, thinning and
    other limits.
- Parked or non-goal directions in the project docs include accounts /
  multi-user sessions, a new build step or web dependency, a complex value
  shape until a second demand exists, and new chart kinds without a
  teaching need.

## Brand Commitments

- Name: Goodward.
- Calm, precise, teacherly voice; plain sentences, concrete values and
  short explanations rather than hype.
- The interface favours visible controls and data over hidden clicks or
  decorative chartjunk; the visual system lives in the code and
  `docs/design.md`, with the shared `Web.UI`/`gw-*` vocabulary.
- The project's own design note (`docs/design.md`) is a language and
  product design document; an eventual visual `DESIGN.md` should be kept
  distinct if a visual system is recorded with design tooling.

## Evidence on Hand

- Runnable product surfaces and routes in `src/Web/Server.hs`,
  `src/Web/Pages.hs`, `src/Web/Explore.hs`, `src/Web/Guide.hs`,
  `src/Web/Companion.hs`.
- Checked lesson and companion content under `examples/` and
  `examples/guide/`, with every quoted value exercised by `WebSpec` and
  `ScriptSpec`.
- Product and teaching documents: `README.md`, `HANDOFF.md`,
  `docs/state.md`, `docs/design.md`, `docs/teaching.md`,
  `docs/microworld.md`, `docs/roadmap.md`, `docs/wishlist.md`.
- Generated sample data (`trades`, `syms`, `auctions`, `sequences`) and
  optional film/Fashion-MNIST import paths; no real customer data or
  testimonials are present, and none should be invented.

## Product Principles

1. **The evaluator is the judge.** Teach by running real expressions and
   comparing real values, not by faking the answer.
2. **Start working, then vary.** Show a complete line before asking the
   learner to change it; turn constants into named knobs and scrub
   controls.
3. **Keep the loop visible.** Prefer visible tools, immediate feedback,
   legible formulas and the live result over hidden modes or ceremony.
4. **Make limits honest.** Say when a gradient was measured rather than
   derived, when a chart was thinned, or when a table is missing.
5. **Local and calm.** One local learner, no network dependency, no
   distracting ornament; motion and color earn their place by clarifying
   change and state.

## Accessibility & Inclusion

- Keyboard and focus paths are required for controls, including HUD focus
  mode, steps, sliders and scrub panels.
- Touch targets and gesture handling matter on small screens; sliders
  keep native input semantics and expose numeric entry/fine controls.
- Motion must honour `prefers-reduced-motion`; data values must not be
  conveyed by color alone.
- Print styles must keep lessons, companion sections and workbooks
  readable on paper while hiding interactive chrome.
