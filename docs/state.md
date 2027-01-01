# Goodward — current state

One screen, brought current 31 December 2026. New coworker pickup:
[../HANDOFF.md](../HANDOFF.md). Detailed records:
[design](design.md), [teaching](teaching.md), [microworld](microworld.md),
[handoff](handoff.md) (history and learnables), [the BQN/APL heritage
audit](audit-bqn-apl.md), [the parity design](parity-design.md),
[the combinator pickup list](combinator-wishlist.md), [the structural Under
design](structural-under-design.md), [the rank/depth design](rank-design.md),
[the gap review](gap-review.md), and the forward view in [roadmap](roadmap.md) and
[wishlist](wishlist.md).

## Green line

- `just verify` is green: **553 test examples** (the 3 optional Fashion-MNIST tests pass when
  their data is present), **483** conformance checks, **22** example
  checks and **17** Euler checks; the command and its parts are described
  under [checking the work](teaching.md#checking-the-work). `just
  browser-test` is **13 passed**.
- The BQN/APL audit, parity slice and combinator core landed:
  `docs/audit-bqn-apl.md` names where Goodward matches the open array state
  of the art and where it is deliberately behind; `docs/parity-design.md`
  records the first post-audit design round and
  `docs/combinator-wishlist.md` the ordered combinator pickup.
  `examples/heritage.txt` (36 checks), `examples/combinators.txt` (48
  checks), `examples/undo-under.txt` (36 checks), `examples/structural-under.txt`
  (45 checks), `examples/cells.txt` (18 checks), `examples/rank-depth.txt`
  (24 checks) and `examples/valences.txt` (14 checks) are the checked
  literate companions; `rotate`, `windows`, `ceiling`, `&` on counts,
  `replicate`, `outer`, `assert`, `catch`, the first-class combinators
  `atop`, `over`, `before`, `after`, `constant`, `swap`, `valences`,
  `choose` plus the prelude helpers `identity`, `left`, `right`, `twice`
  and `twiceF`, the explicit unary inverse table plus structural and computational
  `undo`/`under`, the monadic `cells` modifier, the bounded `atdepth`
  traversal, and the `{mono || dyad}`
  two-body lambda syntax joined the vocabulary.
- The evaluator is exact where it says exact, with the per-verb audit in
  [the exact-chain audit](design.md#the-exact-chain-audit), and honest about
  the finite-difference fallback recorded in [the language](design.md#the-language).

## What exists

- **The tool surfaces:** `/console` (a bounded result HUD with Focus and
  Compact controls, animated result swaps, visible Examples, History,
  Glyphs and Words panels; under each result the mathematics block is
  visible by default with vendored MathJax TeX→SVG, aligned multi-line
  layout and standard notation (`\log`, powers, `cases`, operators), and
  **Explain this expression** opens TeX source and phrase cards
  with meanings, values and source spans; chart tooltips name axes and show
  the point's index),
  `/textbook` (every console example in chapters, with mathematics and a
  scratch-session *Run & explain*),
  `/explore` (twelve knob experiments with lazy defaults, touch-sized
  presets/reset controls and a worksheet, including the Gann
  trend/retracement strategy shelf, the Lambdoma and the Fourier-linked
  harmonic experiments), `/start` (Quick start), `/guide` (17 text-file
  lessons, 101 frames), `/learn` (51 puzzles in 7 chapters), `/books`
  (13 companion files), `/primer`, `/recursion`, `/tables` and `/teach`.
  The page chassis, shared `Web.UI` components and chart rules are in
  [the page](design.md#the-page); the microworld is in
  [microworld](microworld.md#as-built-26-december) and the teaching path in
  [the teaching notes](teaching.md).
- **The evaluator and sample data:** a k/q-shaped array language over
  DuckDB with seeded `trades`, `syms`, `auctions` and `sequences` tables,
  described in [the language](design.md#the-language) and [sample data](design.md#sample-data);
  `rotate`, `windows`, `ceiling`, `replicate`, `outer`, `assert` and
  `catch` (plus `&` on counts), the first-class combinators with both
  valences, explicit structural/computational `undo`/`under`, the monadic
  `cells` modifier, and the bounded depth traversal `atdepth` sit beside the
  other words; the heritage audit keeps the BQN/APL
  comparison explicit.
- **Authoring formats:** scripts, check files (`expr => want`, including
  companion files), and lesson files (`open:`, `want:`, `answer:`) all
  accept wrapped expressions under the continuation rules in
  [the language](design.md#the-language); `goodward lesson FILE` and the
  companion reader are documented in [teaching](teaching.md).
- **Portability:** litewind, htmx, Alpine and ECharts are vendored and
  embedded with SRI pins, and the page's CSP names no external host, as
  recorded in [the page](design.md#the-page) and the [T1 landing](roadmap.md#t1-work-without-the-network-landed-26-december).
- **Design tooling:** Impeccable (`.opencode/` skill + command, `PRODUCT.md`,
  `.impeccable/config.json`) is installed for design passes; its setup,
  OpenCode manual-detector note and usage are in
  [impeccable](impeccable.md). Playwright browser tests live in
  `test/browser/` (`just browser-install` once outside devenv, then
  `just browser-test`; devenv supplies Node and the Nix Playwright Chromium
  via `PLAYWRIGHT_BROWSERS_PATH`; not part of `just verify`).

## Next

There is no separate pending checklist in this file or in the handoff. The
fresh review is [the gap review](gap-review.md), and the ordered forward
view built from it is in
[the roadmap](roadmap.md#language-gap-review-and-next-stack-31-december)
and the current [wishlist](wishlist.md#current-wishlist-31-december-2026-iteration-3--after-the-gap-review).
The combinator core (K1/K3/K4), K2 two-body lambdas, K7 undo/under, G2
structural Under/inverse extension, K5's `cells` slice and G1's
`docs/rank-design.md` plus bounded `atdepth` traversal are landed. Next
priorities are trains/tacit (G3), lexical-only scope/namespaces (G4),
target-stack/planner work (G5), and the literate source map (G6).
Current stack: **C4a and C4b performance foundation landed** (`mm`/`reshape`
784×128×10 ~214 ms → 3–5 ms; grouped queries 114–118 ms → 5–10 ms with
group-aggregate pushdown and the `MatVec × MatRows` dual shape fixed;
benchmark recipes in `just bench`); **T2 Gann-style trading exploration**
landed as the two seeded rule-vs-random Explore experiments; **P16 Fourier**
and **P17 Kayser** harmonic companions landed (with the Lambdoma
experiment); **C5 d2l/Little Learner chapters** are the next target pillar.
**P14** seeded practice variations also landed as supporting infrastructure.
The latest supporting wave — expression explainer with vendored MathJax
TeX→SVG, aligned journal-style layout, chart tooltip names and indices,
`/textbook`, plus the earlier motion/touch
controls, view transitions, project-audit fixes, Impeccable product truth
and Playwright browser tests — is landed; supporting next is Impeccable
review/document passes, Playwright upkeep and an audit re-run after the next
pillar.
