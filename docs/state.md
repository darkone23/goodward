# Goodward — current state

One screen, brought current 27 December 2026. Detailed records:
[design](design.md), [teaching](teaching.md), [microworld](microworld.md),
[handoff](handoff.md) (history and learnables), and the forward view in
[roadmap](roadmap.md) and [wishlist](wishlist.md).

## Green line

- `just verify` is green: **470 test examples** (3 pending when the optional
  Fashion-MNIST data is absent), **243** conformance checks, **22** example
  checks and **17** Euler checks; the command and its parts are described
  under [checking the work](teaching.md#checking-the-work).
- The evaluator is exact where it says exact, with the per-verb audit in
  [the exact-chain audit](design.md#the-exact-chain-audit), and honest about
  the finite-difference fallback recorded in [the language](design.md#the-language).

## What exists

- **The tool surfaces:** `/console` (a bounded result HUD with Focus and
  Compact controls and visible Examples, History, Glyphs and Words panels),
  `/explore` (nine knob experiments with lazy defaults and a worksheet),
  `/start` (Quick start), `/guide` (17 text-file lessons, 101 frames),
  `/learn` (51 puzzles in 7 chapters), `/books` (11 companion files),
  `/primer`, `/recursion`, `/tables` and `/teach`. The page chassis, shared
  `Web.UI` components and chart rules are in [the page](design.md#the-page);
  the microworld is in [microworld](microworld.md#as-built-26-december) and
  the teaching path in [the teaching notes](teaching.md).
- **The evaluator and sample data:** a k/q-shaped array language over
  DuckDB with seeded `trades`, `syms`, `auctions` and `sequences` tables,
  described in [the language](design.md#the-language) and [sample data](design.md#sample-data).
- **Authoring formats:** scripts, check files (`expr => want`, including
  companion files), and lesson files (`open:`, `want:`, `answer:`) all
  accept wrapped expressions under the continuation rules in
  [the language](design.md#the-language); `goodward lesson FILE` and the
  companion reader are documented in [teaching](teaching.md).
- **Portability:** litewind, htmx, Alpine and ECharts are vendored and
  embedded with SRI pins, and the page's CSP names no external host, as
  recorded in [the page](design.md#the-page) and the [T1 landing](roadmap.md#t1-work-without-the-network-landed-26-december).

## Next

There is no separate pending checklist in this file or in the handoff. The
ordered forward view and parked items with their reasons are in
[the roadmap](roadmap.md#how-to-pick); the learner-facing list is in
[the wishlist](wishlist.md).
