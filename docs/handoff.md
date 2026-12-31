# Handoff

Written 23 December 2026; brought current 31 December 2026. **The current
state in one screen is [docs/state.md](state.md).** This file keeps the
detailed record and learnables for whoever picks the work up; the forward
view and parked items live in [docs/roadmap.md](roadmap.md) and
[docs/wishlist.md](wishlist.md).

## BQN/APL heritage audit (31 December)

- **Audit.** `docs/audit-bqn-apl.md` compares Goodward against BQN's
  documentation and the Computer History Museum's APL source article across
  notation, arrays, structure, folds, rank/fills, trains/combinators,
  scope/namespaces, errors, the store and teaching/literacy. The verdict:
  strong k/q array-and-table language and teaching/data layer; deliberately
  behind BQN on high-rank arrays/fills, trains/tacit, namespaces and
  catch/undo/under. Those gaps are named rather than implied.
- **Literate companion.** `examples/heritage.txt` (36 checks, run by
  ScriptSpec) puts prose around checked lines for the APL sieve, structure
  words, cycling versus fills, closures, folds/each, tables and the parity
  slice, and names the gaps in prose.
- **Structure words.** `rotate` and `windows` join `Array.Prim` (with
  length/type/limit checks and table-aware gather), and `ceiling` is a
  prelude `{-_ -x}`. They are in the Primer, Glossary (duplicate `cor` row
  removed), `README.md`, `docs/design.md`, `spec/conformance.txt` and
  EvalSpec.
- **Parity design round (31 December).** `docs/parity-design.md` records
  the design; the slice adds `&` on non-negative counts, `replicate`,
  `outer[f;x;y]`, `assert` (new `assert` error kind) and
  `catch[f;x;fallback]` with session rollback. All are in the Primer,
  Glossary, conformance and EvalSpec. `just verify` is green at **518
  tests** (3 pending without Fashion-MNIST), 309 conformance, 22 example,
  17 Euler; `just browser-test` stays 13 passed.

## Harmonic companions, performance, visible examples, and target-stack priorities (27 December)

- **P16 Fourier companion by pairs.** New `examples/fourier.txt` (34 checks,
  four sections) builds the real DFT from cos/sin basis matrices and pairs:
  a tone and its transform, inverse and Parseval energy, two tones/beating,
  and a square-wave partial sum with a checked Gibbs bound. It is in
  `Web.Companion.companionSources`, the companion reader (`/companion/fourier`),
  ScriptSpec and WebSpec; no new value shape or evaluator words were added.
- **P17 Kayser harmonic companion and Lambdoma experiment.**
  `examples/kayser.txt` (43 checks, four sections) turns Kayser's
  *Textbook of Harmonics* into checked lines: overtone series and cents,
  the Lambdoma (reciprocal symmetry and octave folding), harmonic means and
  combination tones, and just scales, tempering and beats. It joins the
  companion reader (`/companion/kayser`), ScriptSpec and WebSpec; the
  Explore shelf gained `x-lambdoma` with a size knob and checked default and
  alternate values.
- **C4a performance foundation.** `just bench` now measures target-domain
  workloads (flagship grouped queries, high-cardinality price profile,
  784×128×10 and 128×128 `mm`, 128-bin harmonic trig sum, and the Gann
  ten-day trend backtest over 100 seeds). `Array.Prim` parses matrices once,
  uses a strict unboxed dot loop and a single-pass `reshape`/`slice` view
  path: 784×128×10 fell from ~214–231 ms to **3–5 ms**, 128×128 from ~6 ms to
  ~1 ms; grouped query timings are unchanged/noisy as expected. EvalSpec adds
  non-square matrix/vector/reshape checks and ExactSpec now covers
  matrix-vector and matrix-matrix `mm` gradients. Follow-up noted for C4b:
  C4b group-aggregate pushdown/text reads, plus auditing the `MatVec ×
  MatRows` dual-gradient shape.
- **Examples without a pager.** Following UI/UX feedback and Smashing
  Magazine's pagination research (pagers make users browse far fewer items;
  growing/visible lists preserve discoverability and comparison), the
  console Examples panel now shows every example in the selected subject as
  a visible, bounded-scroll list of runnable `data-expr` buttons. Subject
  chips remain visible; previous/next and the `1 / N` count are gone; JS
  rebuilds the list with `textContent`/DOM nodes.
- **Target-stack roadmap.** Re-centered `docs/roadmap.md`,
  `docs/wishlist.md` and `docs/state.md` on the user's target domains:
  performance/data scale (C4), harmonic analysis (Fourier landed, Kayser
  next), Gann-style trading exploration (T2), and d2l/Little Learner
  fundamentals (C5 after C4). P14 seeded practice variations landed as
  supporting infrastructure; complex value shape/accounts/new build steps
  remain parked with reasons.
- **Checks.** Full suite is green at **504 tests** (3 expected pending when
  Fashion-MNIST data is absent), 243 conformance checks, 22 example checks
  and 17 Euler checks, with `fourmolu` and `hlint` clean.

## T2 Gann-style trading shelf on Explore (27 December)

- **Two seeded strategy experiments.** `x-gann-trend` ("The trend rule,
  honestly": start seed, trend window, position size) and `x-gann-retrace`
  ("Buying the retracement": retracement fraction, range window, position
  size) join `/explore`, now twelve knob experiments. Each builds a seeded
  Box-Muller walk, computes a compounded return with position sizing, and
  compares it against a same-day-count random control on the same seeded
  walk, averaged over twelve walks, as a two-bar labelled chart.
- **Causal signals and worksheet use.** Both templates use the prior day's
  signal for the next day's return (the first 119 positions line up with
  the 119 returns), so there is no lookahead; `examples/gann.txt`'s checked
  backtest was aligned the same way. WebSpec pins the default bar values
  and runs both shelf lines in worksheet cells (a two-bar result). The
  strategy lines stay in fresh experiment sessions and expose presets/reset
  through the existing knob system; defaults and alternates run for every
  experiment.
- **Checks.** Full suite is green at **504 tests** (3 pending without
  Fashion-MNIST), 243 conformance, 22 example, 17 Euler; `just browser-test`
  passes 12.

## C4b group-aggregate pushdown and mm gradient (27 December)

- **Group-aggregate pushdown.** Simple grouped selects (all filters pushed,
  bare-column keys, supported simple aggregates `sum`/`avg`/`min`/`max`/
  `count`/`#`) now run inside DuckDB and the memory store, keeping the
  evaluator's null-skipping, empty-table, type and ascending-key-order
  rules; DuckDB normalizes SQL NULL, empty text, NaN floats and null bools
  like the filter path, and the grouped output is still held to the cell
  limit. Complex expressions and unsupported aggregates (including bool
  min/max and first/last) stay in Haskell. Flagship `just bench` grouped
  queries fell from 114/20/116/118 ms to **6/5/5/10 ms**; `explain` reports
  `group in DuckDB`. Text reads measured 58–83 ms per million rows in
  StoreSpec.
- **`MatVec × MatRows` dual gradient.** `SOuter ... False` now builds a
  left column and right row, fixing row-vector `mm` matrix exact gradients
  (`grad[{[p] sum (1.0 2.0 mm p)}; ...]` previously failed with `length
  mm`); `ExactSpec` covers both the matrix side and the vector side.
- **Checks.** Property tests compare store and evaluator grouped answers
  (nulls, empty tables, repeated keys included) and `just verify` is green
  at **504 tests** (3 pending without Fashion-MNIST), 243 conformance, 22
  example, 17 Euler; `just browser-test` 12 passed.

## Motion, touch controls, audit, Impeccable and Playwright (27 December)

- **Shared result swap and numeric motion.** `assets/app.js` now has one
  `swapResult`/`captureResultState`/`restoreResultState` path used by
  previews, htmx swaps and Explore knob moves. A living chart keeps its
  canvas (clearing stale ECharts marks on a kind change and ignoring stale
  resize listeners), an active scrub row keeps its focus/pointer, scalar
  and list numbers tween for 170ms, table cells flash, and a new result
  fades in. `Render.hs` emits stable `data-gw-num`/`data-gw-key` metadata;
  reduced motion jumps straight to the final state.
- **Touch-friendly numeric controls.** Scrub chips keep drag and arrow-key
  stepping, rewrite by exact source spans (repeated literals stay
  distinct), preserve tiny decimals and exponent text on reset, and open a
  panel with a native range, number field, nudge buttons, Fine step and
  Reset. Explore knobs gained a styled range track/thumb, visible min/max
  endpoints, reset, named presets from experiment prose, and a one-in-flight
  request queue so stale knob moves cannot pile up behind the session lock;
  busy states appear after 160ms instead of dimming panels.
- **View transitions and focus.** `#view` navigation crossfades through
  htmx's `globalViewTransitions` hook; `htmx:beforeTransition` opts result
  swaps out and reduced motion opts everything out. Focus mode marks the
  page behind the HUD `inert`, traps Tab inside it, and restores the page on
  Escape. Worksheet cell forms target `#cell-result-<scope>` (fixing the
  sibling `find` target); companion check cells get scoped chart/data ids;
  stale previews abort on navigation/history.
- **Project-wide Ponytail audit fixes.** Backend: table columns no longer
  shadow language words in verb position (`evalVerb`/`resolveWord`); moving
  windows keep large integers exact in Int64; conformance splits `=>`
  outside quoted strings; sample-table repair compares column types as well
  as names; sample save errors propagate; slow `Each` loops tick the
  deadline; CLI I/O/SQL errors are concise and unknown commands exit
  non-zero; suffixed result column names stay unique. Web: chart kind/
  resize lifecycle, verbatim scrub resets and exponent-safe nudges,
  companion chart scoping, worksheet targeting, preview cancellation,
  focus restoration, focus-mode inert/Tab trap, fetch status handling and
  worksheet save failure notice.
- **Impeccable and product truth.** The project skill/command live under
  `.opencode/`, `.impeccable/config.json` records the shared design-hook
  config, and `.impeccable/config.local.json` is local/ignored. `PRODUCT.md`
  records the interview answers (learners exploring locally; learnable
  programming microworld; checked values, no build step/offline, accessible
  gentle defaults, honest computation). `docs/impeccable.md` records setup
  and the OpenCode manual-detector limitation; `impeccable doctor` is clean
  and the detector returned no findings on changed UI assets.
- **Playwright browser tests.** `package.json`, `playwright.config.js`,
  `test/browser/*.spec.js` and `test/browser/server.js` run 12 headless
  browser tests through `just browser-test` against a dedicated temporary
  server/database (or `BASE_URL` for an existing server). `devenv.nix`
  supplies Node and `PLAYWRIGHT_BROWSERS_PATH` from nixpkgs'
  `playwright-driver.browsers-chromium` (matched to pinned
  `@playwright/test@1.65.2`); `CHROMIUM_PATH` can override a system browser;
  outside devenv `just browser-install` runs `npm ci` and installs Chromium.
  Browser tests stay outside `just verify`; a fixture fails any test with a
  page/console error.
- **Review fix wave.** An isolated review of the pending diff found and
  fixed user-visible edge cases before the commit: the scrub number field
  keeps typed precision, floating moving windows skip nulls like the
  integer path, history restore clears a stale focus lock/inert state and
  re-inits controls, negative literals keep their sign in scrub spans and
  browser spans count UTF-16 units, explicit `+` exponents and near-max
  slider bounds stay finite, Escape/pointercancel revert a scrub drag, and
  browser-added worksheet cells are htmx-processed.
- **Checks.** WebSpec pins the new scrub/knob markup, motion tokens, swap,
  coalescing, focus, view-transition and audit hooks; ParseSpec pins source
  spans; full suite is **504 tests** (3 pending without Fashion-MNIST),
  plus 243 conformance, 22 example and 17 Euler checks; `just browser-test`
  passes **12** browser tests. `fourmolu`/`hlint` clean.

## Multiline authoring, HUD controls, and a one-page state (27 December)

Three roadmap/wishlist follow-ups landed together, with no evaluator change:

- **P15 follow-up — multiline check files and lesson fields.** A shared
  `Array.Script.logicalLines` helper (with `LineRole`) now joins physical
  lines by the same rules as scripts: an indented line continues the one
  above, and unclosed `()`, `[]`, `{}` or a double-quoted string continues
  across indentation (delimiters in strings and escapes ignored). Check
  files (`goodward check`, `spec/conformance.txt` and the examples) and the
  companion parser use it for `expr => want` lines, preserving `#` gates,
  prose and notes, and keeping each logical item's first line number for
  diagnostics/timings. Lesson files apply it to `open:`, `want:` and
  `answer:`, so a long expression can wrap in a lesson too. ScriptSpec adds
  wrapped conformance, companion-cell and lesson-field cases.
- **U1 follow-up — result focus, compact density and mobile polish.** The
  console result HUD header now carries **Focus** and **Compact** buttons
  (`data-result-focus`, `data-result-density`, `aria-pressed`). Focus makes
  the HUD a fixed viewport-inset panel with an internally scrolling body,
  locks background scroll, exits with Escape and returns focus to the
  button; Compact tightens result table rows and header padding. Small
  screens get tighter dock bounds/spacing and wrapping HUD controls, while
  print resets focus mode and hides the controls. WebSpec pins the markup,
  JS hooks, CSS classes and mobile/print rules.
- **H1 — one-page current state and handoff cleanup.** Added
  `docs/state.md` as the one-screen state (linked from README and this
  handoff); every fact there points at its detailed record. This handoff
  keeps history and learnables and no longer duplicates a pending checklist;
  roadmap and wishlist stay the single forward view. `docs/design.md`,
  `docs/teaching.md` and README were brought current with the UI and
  authoring rules.
- **Checks.** `fourmolu`, `hlint`, build, full test suite (**470 tests**, 3
  pending when Fashion-MNIST is absent), 243 conformance, 22 example and 17
  Euler checks all pass under `just verify`.

## A shared interface layer and visible tools (26 December)

A UI/UX pass over the tool surfaces, keeping the no-build-step stack:

- **Reusable components.** New `Web.UI` module holds the page header
  (`pageHead`), section heading, card, panel heading, badges, button classes
  and wrappers, view-link attributes and tool tile; `theme.css` gained named
  surface/border/text/radius/shadow/focus tokens and `app.css` the matching
  `gw-*` component rules with one `:focus-visible` ring. Console, Explore,
  Glossary, Learn, Guide and the companion reader now use these instead of
  copying utility strings; the written style guide lives in
  `docs/design.md` under **One interface layer**.
- **Navigation and discoverability.** The header groups links as Work
  (Console, Explore), Learn (Quick start, Guide, Learn, Books) and Reference
  (Primer, Recursion, Tables), wraps on narrow screens, and marks the active
  page with `aria-current="page"` (synced in `app.js`). The room's map now
  has four ways in — Guide, Learn, Explore and Books — plus visible tool
  tiles for Primer, Recursion and Tables. The console header offers Explore
  experiments and Quick start directly.
- **Less hidden in the console.** The side dock's four tabs (three hidden
  panels) were replaced with a visible stack of Examples, History, Glyphs
  and Words panels, each with a count/note and its own bounded scroll.
  Examples expose all subjects as visible chips (no picker click to see
  what exists), keeping one active runnable line, previous/next, and the
  safe catalogue JSON. History stays OOB-swappable in place.
- **Explore gets the makeover.** `/explore` now uses the shared page header,
  an experiment index that links to every card, two-column experiment cards
  with numbered headings, knobs and a labelled line beside the scoped
  result, and a worksheet with a toolbar (Add a cell / Save as script /
  Forget this sheet), cell labels and a labelled disclosure for the sheet
  rules.
- **Charts lead the result.** `Web.Render.renderResultScopedWithNotes` now
  draws the chart before the value whenever a chart fits, so data cannot
  push the visualization down on the console, Guide, Explore or worksheet
  cells. Collection shapes (table, dictionary, vector, list) all share the
  bounded `.result-scroll` preview and the 200-item cap; tests pin the
  chart-before-data order.
- **Checks.** WebSpec now pins grouped nav and `aria-current`, the shared
  `gw-*` classes/tokens, all four visible console panels with no hidden
  attributes, visible example subject chips, the Explore index and
  components, chart-before-data ordering and the updated JS hooks; the
  full suite is **465 tests**
  (243 conformance, 22 example, 17 Euler). No evaluator, route or session
  behaviour changed.

## Explore loads its experiments light (26 December)

P13 landed: `/explore` paints experiment shells immediately and loads each
default in its own scoped request.

- **Page vs cards.** `Explore.exploreView` renders the nine shells (knobs,
  default line, scoped `result-panel-<id>` with
  `hx-get="/explore/experiment/<id>"`, `hx-trigger="load"` and a quiet
  waiting note); the `/explore` route only reads sheet id and saved cells
  under the lock. New `GET /explore/experiment/:id` runs one experiment in
  a fresh session under the lock and returns its scoped result fragment;
  unknown ids 404. Measured median (10 HX GETs, warmed, curl): **~255 ms →
  ~1.4 ms**, body **159,795 B → 19,226 B**; eight defaults are milliseconds
  and the auction what-if ~243 ms, now off first paint.
- **Race handling.** On knob input a card marks `_knobMoved`, aborts a
  waiting default (`htmx:abort`) and `htmx:beforeSwap` drops any late
  default swap; a failed waiting default retries three times with backoff
  before the existing toast. Knob throttle/sequence guard, living-chart
  animation, reduced motion and all worksheet behavior (shared sheet
  session, saves, Forget, console isolation) are unchanged.
- **Checks.** WebSpec pins shells without precomputed scopes/charts, every
  experiment's default endpoint's scoped output/chart/render call, 404,
  default/alternate evaluation, worksheet tests and the lazy-load JS/CSS
  hooks. `just verify` is green at **460 tests** (243 conformance, 22
  example, 17 Euler).
- **Docs updated:** README, `docs/teaching.md`, `docs/microworld.md`,
  `docs/roadmap.md` (P13 section and item landed), `docs/wishlist.md`, this
  handoff.

## Work without the network (26 December)

T1 landed: the page's four browser libraries are vendored, embedded and
served locally, so a tailnet/classroom without public internet still gets
the styled console and charts.

- **Vendored assets.** `assets/vendor/` holds the exact pinned files:
  `litewind-2.0.1.css` (1,174,346 bytes, MIT/Tailwind 4.1.10),
  `htmx-2.0.4.min.js` (50,917, 0BSD), `alpine-3.14.9.min.js` (44,758, MIT)
  and `echarts-6.1.0.min.js` (1,121,883, Apache-2.0) — 2,451,904 bytes
  (~2.34 MiB) — with their licences, notices and a provenance/README file.
  Every file matched the previous sha384 pin byte-for-byte.
- **Local serving.** `Web.Assets` now carries `Asset` records (path,
  version, integrity, embedded bytes); `Pages.page` loads
  `/assets/vendor/...` with the same SRI attributes and no `crossorigin`
  (so the token cookie is sent); `Server` adds the four local vendor routes
  with the existing content types and `Cache-Control: no-store`; the CSP
  drops both CDN hosts. `goodward.cabal` lists all vendor files for
  packaging.
- **Checks.** WebSpec pins the four local paths and four sha384 hashes,
  asserts no CDN host/`https://cdn.`/`crossorigin=` appears, checks the CSP
  names no CDN, smoke-tests each vendor route's status, content type,
  cache header, exact size/bytes and marker, and checks cookie-gated
  access. A headless Playwright pass with every non-local request aborted
  still loaded htmx, Alpine and ECharts and drew a chart (`blocked []`,
  `errors []`). `just verify` is green at **457 tests** (243 conformance,
  22 example, 17 Euler).
- **Docs updated:** README (offline bullet and licence note),
  `docs/design.md` (stack rules, chart retry note, offline decision),
  `docs/roadmap.md` (T1 section and step marked landed), `docs/wishlist.md`,
  `assets/vendor/README.md`, this handoff.

## Readable multiline scripts and a console HUD (26 December)

Two follow-ups from living in the console landed together:

- **Multiline formatting in scripts (P15 first slice).** The parser already
  treated newlines as whitespace, so `(\n (1 2 3);\n (4 5 6)\n)+10`
  worked in the console and `goodward -e`; the script splitter was the gap.
  `Array.Script.statements` now tracks unclosed `()`, `[]`, `{}` and
  double-quoted strings (delimiters in strings ignored, escapes handled),
  joining lines whatever their indentation while keeping blank/comment
  handling and the first line number for diagnostics. ScriptSpec gained
  statement and run tests for the exact example, nested delimiters,
  brackets/escaped quotes in strings, skipped blank/comment lines, and
  failure line numbers; ParseSpec pins the exact expression. Primer and
  `docs/design.md` state the newline rule. (Check files and lesson fields
  followed on 27 December; see the top entry.)
- **The console as a HUD (U1 first slice).** `Web.Pages.consoleView` now
  has a compact expression panel with share/download in its header, a
  bounded `result-hud` whose `hud-body` scrolls internally (charts keep
  their height, print un-bounds the result and hides the dock), and a
  sticky side dock with **Examples / History / Glyphs / Words** tabs
  (accessible roles, keyboard arrow/Home/End, one panel at a time).
  Examples are one-at-a-time: subject `<select>`, previous/next with
  disabled ends, count, and one active `data-expr` button showing its label
  and source; the full catalogue rides as safe JSON in `#examples-data` and
  `app.js` swaps the active entry, so clicking still fills and runs the
  console. History stays out-of-band-swappable inside its tab. `Glossary`
  tightened the Words panel; `app.css` adds the HUD/dock/bounded-scroll
  rules and print handling. WebSpec pins the bounded HUD, four tab/tabpanel
  roles with three initially hidden, one rendered example item plus the
  catalogue data/picker controls, history OOB swap and the JS/CSS hooks.
  A headless-browser review confirmed tab switching, subject stepping, and
  running the selected example into a bounded result. `just verify` is
  green at **455 tests** (243 conformance, 22 example, 17 Euler).
- **Docs updated:** README, `docs/design.md`, `docs/teaching.md`,
  `docs/wishlist.md`, `docs/roadmap.md` (P15/U1 sections), the Primer and
  this handoff.

## Reading a chart and groups and joins (26 December)

P12, the fourth item of the third-iteration order, landed as two new
checked Guide lessons:

- **Lesson 16, Reading a chart** (`examples/guide/reading-a-chart.txt`,
  7 frames): a vector's `index`/`value` axes; a labelled table's `day`/
  `sales` bars starting at zero; a line crossing zero with its dashed zero
  guide; a descent path with one unit and marked start and end (task from
  10 steps to 40); a turtle square (task from a triangle); a 2x3 grid with
  square zero-labelled cells and a 1-to-6 colour scale; and three stacked
  waves (task from 2 harmonics). WebSpec checks every frame's answer and
  the chart kinds and axis names each frame claims.
- **Lesson 17, Groups and joins** (`examples/guide/groups-and-joins.txt`,
  6 frames): `group`/`count'group` on a vector; `select ... by` counting
  `syms` by sector; one day of `auctions` filtered then grouped with named
  `wins` and `n` aggregates; `lj` adding `sector` to ALFA `trades`; all 20
  `syms` left-joined to a two-row summary so 18 `sold` cells are null; and
  a mayfail task where `trades` without `sector` fails, then `lj syms`
  makes the five sector totals.
- **The author's tool seeds the sample tables.** `goodward lesson` now
  calls `ensureSampleData` on its in-memory store (not just
  `ensureSequencesData`), so lesson files can query `trades`, `syms`,
  `auctions` and `sequences`; ScriptSpec checks both new files through
  `checkLessons` and keeps a sequences-only check. WebSpec pins 17 lessons
  and the 7/6 frame counts and titles, the room's map now reads `0 of 91
  checked` (was 78), and the Guide holds 101 frames. `just verify` is green
  at **443 tests** (243 conformance, 22 example, 17 Euler).
- **Docs updated:** README, `docs/teaching.md`, `docs/roadmap.md` (P12
  section and item marked landed), `docs/wishlist.md`, this handoff.

## A run takes over from a preview (26 December)

The reported "six waves appear briefly, then a single line graph replaces
them" was a preview race:

- **What happened.** The console's live preview is debounced (350 ms) and
  async. The sequence guard only kept one preview from overwriting another;
  it did not invalidate a preview when a run was submitted. Clicking the
  Harmony example **The ways a string can vibrate** while a preview from an
  earlier line was still pending or in flight could let that older line's
  answer land after the waves result and replace it with its single line
  graph. Reproduced with a delayed `/preview` response while clicking the
  example: the waves chart (6 grids, 6 series) became the line chart (1
  grid, 1 series).
- **The fix.** A capture-phase `submit` listener in `assets/app.js` clears
  the preview timer and bumps `previewSeq` for forms holding `#expr` or
  `#guide-expr`; an in-flight preview response is ignored from then on and
  the run keeps its result. WebSpec pins the handler and both actions.
- **Checked.** Re-running the delayed-preview reproduction shows the waves
  chart still there after the old preview arrives (6 grids / 6 series).
  `just verify` is green at **441 tests** (243 conformance, 22 example, 17
  Euler). `docs/design.md` states the rule beside the console description.

## A book chapter as Guide frames (26 December)

P11, the third item of the third-iteration order, landed: lesson 15 walks
a chapter of *The Little Learner* as Guide frames, linked to its companion
reader section.

- **Lesson 15, The loss, beside The Little Learner.**
  `examples/guide/the-loss.txt` has six frames: the line's guesses
  (`2.5 1.5 4.5 3.5`), the errors (`-0.7 -0.3 -0.3 -0.2`), their squares
  (`0.49 0.09 0.09 0.04`), the loss in one number (`obj 1.0 0.5` = 0.71),
  a worse guess (`obj 0 0.0` = 33.21), and a task lowering the height to
  0.3 so the loss falls to 0.27. Every frame checks by the every-frame loop
  and `goodward lesson examples/guide/the-loss.txt` reports 6 frames in 1
  lesson hold.
- **Lesson files can point to the long companion section.** The format now
  accepts an optional lesson-level `companion: file.txt §N` field
  (`RawLesson.rlCompanion`, `Lesson.leCompanion`). The Guide renders it as
  a link to `/companion/<file>/<section>` on every frame page; the printed
  sheet names the companion section; WebSpec resolves every shipped
  lesson's companion field through `companionSectionFor`, finds the link
  on the frame page and follows it to 200.
- **Counts and checks.** The Guide is 15 lessons and 88 frames at this landing (now 17 and 101, 91
  checkable after P12); WebSpec pins lesson 15's 6 frames and title, ScriptSpec
  checks the file through `checkLessons`, and the room's map now reads
  `0 of 91 checked` (was 72). `just verify` is green at **440 tests** (243
  conformance, 22 example, 17 Euler).
- **Docs updated:** README, `docs/teaching.md`, `docs/roadmap.md` (P11
  section and item marked landed), `docs/wishlist.md`, this handoff.

## The room's map (26 December)

P10, the second item of the third-iteration order, landed: one calm
orientation block in the console's empty state and at the top of Quick
start.

- **Three ways in.** `Web.Pages.waysIn` renders the map with a one-line
  promise, progress and a next step for each route:
  - **Learn the language / Guide** — `0 of 91 checked` (solved checkable
    frames from `_guide_progress`), next is the first unsolved checkable
    frame via `firstUnsolved`: start at `/guide/1/1`, then e.g. pick up at
    `/guide/1/2`; when all are checked it points back to `/guide`.
  - **Practise / Learn** — `0 of 51 solved` (solved puzzles from
    `_progress`), next is the first open unsolved puzzle whose chapter's
    tables are present: start at `/learn/1`, then continue at `/learn/2`;
    with no playable next it opens the chapters.
  - **Use it on a book / Books** — `2 books · 20 chapters`, opening the
    chapter map at `/books`.
- **Reads existing state, pollutes nothing.** `/console` and `/start` load
  `_guide_progress`, `_progress` and the store's table names under the one
  session lock; rendering the map never changes the console's environment
  or history, and there are no accounts or new stored progress.
- **Nav left as it is.** The nine nav items stay ungrouped; the map is the
  orientation on the two surfaces where a newcomer lands.
- **Checks.** Four new WebSpec examples: a fresh console carries the map
  with the three routes, counts (`0 of 91 checked`, `0 of 51 solved`), next
  links and follows `/guide/1/1`, `/learn/1`, `/books` (all 200); Quick
  start shows the same map; after solving Guide frame 1/1 and puzzle 1 the
  counts become `1 of 91` and `1 of 51` and the next links point at
  `/guide/1/2` and `/learn/2` (followed to 200); a console session
  (`keepme: 4321`) survives visits to `/start` and `/console`.
  `just verify` is green at **439 tests** (243 conformance, 22 example, 17
  Euler).
- **Docs updated:** README, `docs/teaching.md`, `docs/roadmap.md` (P10
  section and item marked landed), `docs/wishlist.md`, this handoff.

## Boas chapter 1, by pairs (26 December)

The first item of the third-iteration order landed, with no evaluator
change:

- **Chapter 1 is at the top of `examples/boas.txt`.** It carries complex
  numbers as two-number pairs using the convention Guide lesson 13 proved:
  addition and subtraction are the vector words, and `mul`, `conj`,
  `modulus`, `cpow`, `cdiv` and `euler` are ordinary definitions over the
  pair. Fifteen checks at the files' 1e-9 tolerance cover (3+4i)+(1-2i),
  (1+2i)(3+4i), `i` squared, (1+i)^2 and (1+i)^4, conjugate/modulus/z
  conjugate, division and the quotient-times-divisor identity, Euler's
  identity at pi and zero, polar form of 1+i, De Moivre at pi/3, the three
  cube roots of unity (sum zero, each cubed one), and |zw| = |z||w|.
- **The decision is recorded.** Stay with pairs for this iteration; a
  complex value shape, literal syntax, real/imag accessors or `grad`
  through complex waits for a second concrete demand (complex tables,
  complex plotting, a Fourier companion). `docs/design.md` has the
  decision, `docs/roadmap.md` marks C2 phases 1–3 landed and the
  conversation decided, and the Boas header no longer says chapter 1 is
  parked.
- **Checks and surface.** ScriptSpec now pins the Boas file at 39 checks
  (up from 24), the console's Boas example group gains a complex-numbers
  line, and the companion reader cross-check covers the new opening
  section like any other. `goodward check examples/boas.txt` is 39 of 39;
  `just verify` is green at **435 tests** (243 conformance, 22 example, 17
  Euler).
- **Docs updated:** README, `docs/teaching.md`, `docs/design.md`,
  `docs/roadmap.md`, `docs/wishlist.md`, this handoff.

## A fresh pair of eyes (26 December)

Having spent the last landings inside the evaluator, the chart layer, the
lesson files and the test suite, my own forward view is now written down
in `docs/roadmap.md` (**A fresh pair of eyes: what I would carry next**) and
`docs/wishlist.md` (**A fresh wishlist**). The short version:

- The core habits are strong: the evaluator is the judge, lessons are
  checked files, the no-build-step web surface holds, and charts now state
  their scales and origins honestly.
- The main risks now are coherence and portability rather than missing
  pieces: nine top-level destinations with no single "where do I start?",
  five CDN assets the page needs for style/htmx/charts, `/explore`
  computing every experiment on every request under the lock, and a
  handoff that has grown longer than a newcomer can read.
- My order: (1) **C2b — Boas chapter 1 by the pairs convention**, recording
  the recommendation to defer a complex value shape until a second demand;
  (2) **P10 — a way in: the room's map**; (3) **P11 — one book chapter
  walked as Guide frames**; (4) **P12 — reading a chart and groups/joins
  lessons**; (5) **T1 — work without the network**; (6) **P13 — keep
  Explore light**; then seeded practice and the measured perf tail only
  after that.
- Deliberately not yet: a complex value shape or literal syntax, more
  top-level pages, more chart kinds, accounts, or a generated-practice
  machine before one book bridge lesson exists.

## Complex numbers by pairs, escape time, and the data companions in the reader (26 December)

Three open pieces from the second program landed together, with no evaluator
value shape or new syntax:

- **C2 phase 1 — complex numbers, by pairs.** `examples/guide/complex.txt`
  (lesson 13, 6 frames) carries a+bi as a two-number vector: addition is
  the language's own `+`, `mul` writes (ac-bd)+(ad+bc)i, `conj` and
  `modulus` are words, i squared is -1 by `mul`, four quarter-turns scan
  the square path around the origin, and a task multiplies another pair.
  `examples/guide/escape-time.txt` (lesson 14, 5 frames) iterates z
  squared plus c through the same `mul`, counts orbit terms within radius
  2 capped at the step budget, checks the three-by-three escape-time grid
  value for value, draws the Mandelbrot set through `grid` (17 x 17,
  12 steps), and asks for a parameter that stays inside (c = -1). Every
  frame is checked by the every-frame loop and `goodward lesson FILE`;
  identities use the project's 1e-9 match. The Explore experiment
  `x-mandel` gives span and step-budget knobs (19 x 19 grid, ~31 ms at
  its default). What the experiment showed is awkward but finite: pair
  arithmetic is parenthesis-heavy, fixed-c iteration needs a nested
  closure, and a grid of pairs needs `trans` plus nested `each`; the
  Phase 2 value-shape/literal-syntax conversation remains open, and
  `boas.txt` chapter 1 stays parked with it.
- **P9 — Escape time.** Lesson 14 is the escape-time lesson the roadmap
  listed as waiting on C2's pairs experiment; it landed together with it.
  The startup uniqueness guard holds 17 lessons and 101 frames now; WebSpec
  pins titles and counts (6 and 5) and checks that the picture frame is a
  heat grid; `docs/roadmap.md` marks P9 and C2 phase 1 landed.
- **P3 follow-up — the data companions in the reader.** `softmax-fashion.txt`
  and `mlp-fashion.txt` now join `companionDocs` (eleven files). Each
  carries `cfNeedsTable = Just "fashion"`: without the table, index and
  section pages show the `just fetch-fashion` recipe, check cells render as
  static code with their `=>` values (no form to trip over), and a stale
  check post returns the same note rather than an error; with the table
  present the ordinary editable cells appear. WebSpec checks the recipe and
  static rendering on the sample store and pins the new section counts (5
  and 7); ScriptSpec checks a real section's sample cell against the store
  when `fashion` is imported (pending when absent), and the companion
  cross-check loops all eleven files.
- **Docs.** README, `docs/teaching.md`, `docs/wishlist.md` (item 13 phase 1
  and P3 follow-up marked), `docs/roadmap.md` (C2 phase 1, P9 escape time,
  P3 follow-up marked), this handoff. `just verify` green at 431 tests
  (243 conformance, 22 example, 17 Euler).

## A principled look at the visualizations (26 December)

A pass over the charts with Tufte's graphical-integrity/data-ink questions
and the Little Learner's prompt — *does an arrow at both ends claim an
infinite line, and what is the origin?* What was wrong and what changed:

- **No arrowheads; a plotted line is finite data.** No axis or path carries
  an arrowhead claiming infinite extension; a path marks `start` and `end`,
  and zero guides (dashed, quiet) mark the origin whenever 0 is in view.
  The rules are now written in `docs/design.md` under **How a chart tells
  the truth**, and `docs/teaching.md` says them beside the chart notes.
- **Axes had no names and values were hard to place.** `Chart` now carries
  `xName`/`yName`: vector series name their zero-based `index` and `value`,
  table/dict series take the label column's name, paths say `x`/`y`, grids
  say `column`/`row`. The default line/bar chart shows subtle horizontal
  gridlines, a named y axis at its top, a named x axis below, a dashed
  zero line when a line crosses zero, and point marks when a series has
  twelve or fewer values. Bars still start at zero; lines that scale away
  from zero show their tick labels.
- **Paths distorted geometry.** ECharts scaled x and y independently, so a
  square turn unevenly stretched and a diagonal walk was not 45 degrees.
  The path chart now computes an equal-unit plot rectangle (`equalGrid`)
  inside the box, centres it, keeps the start/end labels, and redraws on
  resize. The parabola stays truthful even if it is tall; geometry is not
  a function of window shape.
- **Heat grids stretched images and hid their scale.** Cells were wide
  rectangles (a square Mandelbrot grid became a rectangle), row/column
  labels started at 1 while the language indexes from 0, and `visualMap`
  was hidden. Grid cells are now square (`squareGrid`), axes and tooltips
  are zero-based (`row 0, column 0`), and a small horizontal colour legend
  states the numeric min/max the shading covers; missing values stay blank.
- **Turtle origin.** The turtle path marks its starting point (`start`),
  still hides the axes it does not need, and keeps its equal-scale square
  frame.
- **A chart for a reader who cannot see it.** Every chart box carries
  `role="img"` and an `aria-label` with its kind, counts and axis names;
  thinning notes remain under the chart and reduced motion still yields.
- **Checks.** WebSpec pins the axis names for vector/table/grid charts,
  the accessible label, and the JS rules (`squareGrid`, `equalGrid`,
  zero-based tooltip text, visible `visualMap`, dashed zero guides,
  resize redraw). Known limit recorded for the next pass: a `grid` view
  labels sample indices, not physical axis coordinates (the Mandelbrot
  lesson states re/im in prose; optional grid axis values would make the
  picture carry them itself).

## Steps that explain themselves, and charts that stay drawn (26 December)

W15 landed and the chart-rendering flakiness the owner saw ("appears and
disappears, a lot of the time") was found and fixed:

- **W15, steps that explain themselves.** `Array.Syntax.Step` now carries
  each step's text, value, one-phrase kernel rule, source statement and a
  token-matched source span (whitespace and grouping parentheses ignored;
  duplicate subexpressions choose the rightmost unused occurrence because
  evaluation runs right to left; no match leaves the span empty rather than
  pointing at the wrong text). `stepRuleFor` names monadic whole-right-side,
  dyadic right-to-left/item-by-item, scalar extension, overhang, fold,
  scan, each, call and index; the deliberate rule that functions and queries
  expose no inner steps stands. The Steps panel shows the source line with
  the matching subexpression marked on click/Enter/Space, lights the row,
  and *Play the steps* walks rows, source highlight and per-step charts, with
  a click stopping playback. `docs/design.md` records the design.
- **The chart bug.** `drawSpec` used to do `if (existing && !animate)
  existing.dispose(); const chart = existing || echarts.init(el);` — after
  disposing it still used the disposed instance object, so any second
  non-animated draw (a resize, a duplicate 60 ms `renderChart` timer after a
  swap, or a preview swap) tore out the canvas and left it blank: the graph
  appeared, then vanished. Redraws now `clear()` the living ECharts
  instance without disposing it, `renderChart` cancels a pending render
  timer per chart id, waits for ECharts and a non-zero chart box (retrying
  via `requestAnimationFrame`), and `drawSpec` keeps a late-arriving
  ECharts spec and retries. WebSpec pins the lifecycle hooks and rules.
- **Checks.** EvalSpec pins the rules and spans for representative
  expressions (`2*3+4`, scalar extension, monadic whole right side, fold,
  scan, each); WebSpec pins the step markup/rule/span JSON and JS hooks,
  and the chart-lifecycle hooks. `just verify` green at **435 tests**
  (243 conformance, 22 example, 17 Euler).

## Grid views carry physical axes (26 December)

The optional grid-axis follow-up landed: `grid` still takes a plain list of
rows (zero-based index labels), and now also accepts a dictionary with
`data`, `x`, `y` and optional `xName`/`yName`. `chartFor` validates axis
vectors against the row and column counts, attaches `labels`/`yLabels` and
the axis names to the heat spec, and the JS heat chart draws those
coordinate labels on its square cells and uses them in tooltips. The
escape-time lesson (frame 4) and the `x-mandel` Explore experiment now pass
`re` and `im` as the axes, so the Mandelbrot picture names its real and
imaginary spans instead of row/column samples. WebSpec checks both the
plain fallback labels and the physical-axis dictionary, plus the lesson's
rendered heat spec; docs (design, teaching, README) updated.
`just verify` green at **435 tests**.

## The minus rule checked against q (26 December)

A review of whitespace sensitivity kept the established q rule rather than
inventing a new dialect:

- **The rule is q's.** A minus immediately before digits is part of a
  negative constant, except directly after a name, a constant, `)` or `]`
  with no space between, when it is subtraction. So `3.5 -1` is a list,
  `x -1` applies `x` to `-1`, and `3.5-1`, `x-1`, `x - 1`, `(a+b)- 1`
  subtract; `- 5` is monadic negate (same value as `-5`); there is no
  signed plus and `+` alone has no meaning, so `+5` and `+ 5` both say
  `nyi`. `ParseSpec`, `EvalSpec` and `spec/conformance.txt` now pin every
  canonical q example, and `docs/design.md`, `README.md`,
  `docs/teaching.md` and `/primer` state the rule precisely.
- **The real whitespace bug fixed was tangential:** `literalRun` separated
  vector literals only with the space character, so `1\t2\t3` fell through
  to application and silently gave `1`. It now accepts any whitespace, like
  `sc`, pinned by `ParseSpec` and `EvalSpec`.
- **The coach explains `+`.** `+5` gets one sentence: `+` is the add verb,
  not a sign; positive numbers need no sign, while `-` before digits makes
  a negative number.

## The printed workbook, the lector's page, and a sheet that keeps its cells (26 December)

Three more of iteration 2's items landed together:

- **P6, the printed workbook.** `Web.Print` renders printable views from
  the same parsed sources: `/print/guide/:lesson[/answers]` and
  `/print/companion/:file/:section[/answers]`, plus `/print/primer` and
  `/print/recursion` for the reference booklets. Student copies keep every
  frame's prose, setup, task, line, hint and notice with a writing blank;
  answer keys are the same sheet with each `want`/answer revealed, so the
  variants differ only by the answers. Links sit on the Guide and
  companion pages, `@media print` hides chrome and links and sizes the
  writing space deliberately. `WebSpec` iterates every Guide frame and
  every companion check and checks the student blank / key value against
  the source text.
- **P8, the lector's page.** `/teach` (`Web.Teach`), linked quietly from
  the footer, shows puzzle solved/tried/tries counts, Guide checkable
  frames checked, saved worksheet sheets with cell counts and current
  sheet id, and recent console history. Separate reset forms call
  `resetProgress`, `resetGuideProgress` and `resetAllSheets`, each clearing
  only its own area (never the sample tables); links lead to the printed
  reference booklet and companion index. WebSpec checks the counts, each
  reset in isolation, and that the page does not disturb the console
  session.
- **C3, resume the worksheet.** `Web.Explore` now persists cells in the
  hidden `_sheet_cells(sheet, pos, src, touched)` table, capped to four
  newest sheets; `Session.sSheet` holds one stable sheet id minted at
  startup. `GET /explore` resumes the saved cells in order; `POST
  /explore/sheet` saves edits/add/remove; a successful `POST /explore/cell`
  (carrying the sheet's cells) saves under the one lock while a failing
  cell saves nothing; `POST /explore/reset` forgets only that sheet's cells
  and env. The page has **Forget this sheet**, and `assets/app.js`
  autosaves edits/order and attaches the cells to a cell run. Existing
  "fresh page mints a fresh sheet" test is replaced by the new contract:
  one stable id across reloads, saved order, cap, per-sheet isolation,
  failing cell and console untouched.
- Docs: README, `docs/roadmap.md` (P6, P8, C3 marked landed),
  `docs/wishlist.md` headings, this handoff. `just verify` is green at
  **426 tests** (243 conformance, 22 example, 17 Euler).

## The exact-chain audit (26 December, iteration 2's C1)

`docs/roadmap.md`'s second iteration opened with C1, the exact-chain
audit, and it landed:

- **The table** is now in `docs/design.md` under **The exact-chain
  audit** — every verb the seven differentiating companion files use,
  plus the rest of the slope vocabulary (the trig words, `xexp`, `xlog`,
  `neg`), classified **exact** with its share, **detached** (masks,
  counts, comparisons), **severed** (where `severR` counts the verb), or
  **plain** (seeded/index data). Every severing word is named with its
  reason; the guard's remaining-word rule is stated beside the table.
- **The checked run** is `test/ExactSpec.hs`: it reads the seven files
  and fails unless the table names every verb they use; for every table
  row it runs a small boolean check asserting the exact slope against a
  known value (or the nudge for severed rows), reads the per-verb
  `severCounts` before and after to observe exactly the expected
  severing verbs, and requires one coaching note on a severed row and
  none otherwise. `fourmolu`/`hlint` clean.
- **Two real bugs it caught and fixed.** `xlog`'s shares had its base
  and argument derivatives mixed up (`grad[{2.0 xlog x};8.0]` gave
  −0.0417 instead of 0.1803); and monadic `@`/`first` returned a whole
  dual unchanged instead of taking its first item, so every `first`
  gradient silently fell back to the nudge (now `dualAt` with `SRow`).
- **The coach line.** `grad` now records severed verb names; when it
  falls back, every surface (console, Guide, companion reader, Explore)
  renders one quiet `coach-note` under the value: which verb broke the
  chain (or that a shape-only word detached it / the answer does not
  depend on the point), that each number was measured by nudging, and
  that the value is a finite-difference estimate good to about eight
  figures for smooth functions. `WebSpec` checks the console shows it
  and stays quiet when the chain holds. `Array.Lang.runTextTraced` and
  `Web.Render.renderResultWithNotes` carry the notes; existing APIs keep
  their signatures.
- **Parser note.** `docs/design.md` now states plainly that
  `src/Array/Parse.hs` is megaparsec parser combinators following
  ksimple, not a PEG, and stays so (no `typed-peg` dependency).
- Docs updated: `examples/exact.txt`'s stale "distinct" note corrected
  to `|p`, `examples/learner.txt`'s slopes note brought current,
  `docs/design.md`, `docs/roadmap.md` (C1 marked landed), this handoff.
  `just verify` was green at that landing at 407 tests (3 ExactSpec + 2
  WebSpec examples added; later landings take the tree to 422).

## The lesson library beyond ten (26 December, iteration 2's P9)

P9's first two lessons landed, bringing the Guide to twelve lessons and 71
frames:

- **Lesson 11, Your own data** (`examples/guide/your-own-data.txt`, 6 frames)
  loads the tiny fixture `examples/your-own-data.csv` (seven days of dates,
  float prices and whole-number units) with `load`, counts the rows, shows
  the inferred dates, averages the price to 12.0, selects the days above
  12.0 (all columns, checked against a row gather; then a two-column select
  as a task), and asks the week's revenue, 8400.0, as a what-if if every
  price rises 10% — 9240.0. Every frame has an exact `want`/`answer` checked
  by the every-frame loop and by `goodward lesson`.
- **Lesson 12, The sequel to A series of integers**
  (`examples/guide/series-sequel.txt`, 9 frames) covers the squares, square
  pyramidal numbers (checked against the stored `sequences` table), Fibonacci
  ratios closing on the golden ratio — 30 steps within 6.46e-13, and a task
  where 20 steps fail the 1e-9 limit and 30 pass — perfect numbers from
  divisor sums (6, 28, 496 below 500), and Collatz stopping times by walk
  and from the table's `hailstone` rows (the longest start under 100 is 97,
  at 118 steps). Queries against `sequences` are used where they carry the
  table's own seeded values.
- **The prerequisite.** `goodward lesson` already opened a DuckDB
  `:memory:` store — file-capable for `load` — and now seeds the sample
  tables first via `Array.Sample.ensureSampleData`, so lessons can query
  `trades`, `syms`, `auctions` and `sequences` and pass both
  `goodward lesson FILE` and the every-frame WebSpec loop on `sampleApp`.
  The CSV fixture is listed in `extra-source-files`.
  WebSpec pins twelve lessons, the two new titles and their frame counts (6
  and 9); ScriptSpec checks both shipped files through `checkLessons` on a
  file-capable store, one over DuckDB `:memory:` with `load` and one with
  `sequences` seeded. Docs updated: `docs/roadmap.md` (P9 marked landed for
  the two lessons), `docs/teaching.md`, `docs/wishlist.md`, `README.md`, this
  handoff.

## The roadmap's first lessons, and the chart's axes (26 December)

Two items from `docs/roadmap.md`'s pedagogy program landed, bringing the
library to ten deep (P1):

- **Lesson 9, Derivatives, hand and machine** (`examples/guide/derivatives.txt`).
  The slope of a line and of `x*x` by `grad`, the power rule mapped into a
  table over 1..5, a task on the slope of the cube, the chain rule met
  through two compositions (`f` square, `g` add one; then `g` multiply by
  three), and `grad[{log x};1.0e-7]` giving 10000000.0 exactly — the scale
  where a finite difference would lose it. Every line probed at the prompt
  before the file was written.
- **Lesson 10, Build sin from nothing** (`examples/guide/sine.txt`). The
  factorial by product fold; the Taylor terms built two ways and found
  equal — a ratio scan `x**\(1.0,r)` and the direct formula; the partial
  sums on the line chart; the claim `1.0e-9>abs (last sums t)-sin x` at
  1b (the actual gap 7.6e-13); the error trail shrinking by roughly a
  factor of twenty a step; and a task at x = 2 where three terms fail and
  nine pass at 4.27e-12.

Both files are embedded in `Web.LessonFile.lessonSources`, the startup
uniqueness guard still holds, and the every-frame loop checks all 56 guide
frames. WebSpec pins the two lessons' frame counts and their titles on the
Guide.

The maths friend's remark that the chart axes were often odd — "walk
downhill has an up and to the right graph" — was the descent's symmetric
walk living on y = x: with auto-scaled unlabeled axes, no points, and no
direction, the phase plot read as a line climbing away. Path charts now
name their axes `x` and `y`, draw a subtle grid, mention the step in the
tooltip, and mark the **start** and **end** points, so the diagonal walk
shows where it began and where it went; the value axes stay y against x.

## The language and syntax primer (26 December)

A learner-facing reference page, `/primer` (`src/Web/Primer.hs`), added
because the rules and especially the corner cases were spread across the
Guide and the learnables and assumed too much prior jargon. It is written
for a reader with no trading, music, or data-science background. Nine
sections:

1. **Read from the right** — right to left, no precedence, a verb takes
   its whole right side, parentheses are the only grouping.
2. **Nouns** — numbers, floats (dot before an exponent), Booleans, text,
   dates, vector/comma/semicolon/parenthesis list grammar, atom vs
   one-item vector, the empty list.
3. **A verb's meaning depends on its left** — the monadic/dyadic glyph
   table and examples of the same glyph doing both jobs.
4. **Adverbs** — `/` fold and repeat, `\` scan, `'` each and pairwise,
   `[n;seed]` and `[test;seed]`.
5. **Functions and names** — `name: expression`, words of the language
   cannot be redefined, the x/y/z parameter rule (including nested and
   local names), explicit `{[a;b] ...}`, locals and free names, brackets
   for a lambda's arguments, last statement is the result.
6. **Indexes, Booleans, choices, shapes** — zero-based `@`, comparisons,
   `where`, `?[test;a;b]`, `shape`/`trans`/`reshape`.
7. **How shapes meet** — scalar extension, equal-length vectors, and the
   two matrix-with-vector broadcasts, with the length error named.
8. **Corner cases worth knowing** — a wrong/right/why table of ten traps
   (swallowed joins and comparisons, vector lengths, lambda arity and the
   y-trap, minus after a word, atom vs one-item vector, `count ,/x`,
   `1e-7`).
9. **Where a line runs makes a difference** — console scripts, Guide
   frames' fresh sessions, Explore's shared sheet vs fresh experiments,
   and script/check/lesson file rules.

Every example carries optional setup lines and a value written as an
expression; WebSpec runs each and compares by value (the same rule as the
Guide loop). The trap table is tested both ways: the right column runs,
and the wrong column either errors or gives a value that does not match
the right column. The page joins the nav beside Quick start and Guide;
the Guide and Quick start both link to it. Test suite: 374 examples.

## The series table in the store (26 December)

P2 landed: the sample data the console opens on now has a `sequences`
table — columns `name`, `idx`, `value` — holding twenty famous integer
series and the hailstone stopping times.

- **Seeded by the language's own one-liners.** `Array.Sample.sequenceSeeds`
  pairs each series' name with an index one-liner and a value one-liner
  (for example `fib` with `{x,sum -2#x}/[11;0 1]`, `primes` with the trial
  division one-liner from the series lesson, `catalan` from factorials,
  `hailstone` with the Collatz walk counted for starts 1 to 100). The table
  is built by evaluating both one-liners in the language's own evaluator
  over an in-memory store; a failed expression, a non-integer vector, or
  mismatched index/value lengths stops startup naming the series.
- **What is in it.** 325 rows across `counting`, `squares`, `cubes`,
  `triangles`, `tetrahedral`, `square_pyramidal`, `powers2`, `powers3`,
  `factorials`, `fib`, `lucas`, `tribonacci`, `catalan`, `primes`,
  `pentagonal`, `hexagonal`, `oblong`, `mersenne`, `repunit`, and
  `hailstone`. For the first nineteen `idx` counts from zero; for
  `hailstone`, `idx` is the starting number 1–100 and `value` its steps to
  1 (97 takes 118 steps, the longest under 100).
- **Queries like any table.** `select value from sequences where
  name="fib"`, `select n: count value by name from sequences`, `select
  total: sum value by name from sequences`, and the longest hailstone
  query all work. `ensureSampleData` rebuilds `sequences` if it is missing
  or has the wrong schema; `just reset-data` regenerates it (and now
  prints it in the list of sample tables); `sampleTables` includes it so
  `/tables` lists it.
- **The Number sequences Learn chapter** (puzzles 46–51) rides on it:
  selecting fib, counting terms, totalling each series, the longest
  hailstone walk, the series with the most terms, and powers above 100.
  `PuzzlesSpec` now pins 51 puzzles in seven chapters; `SampleSpec` checks
  every one of the 20 series' stored index and value columns against its
  one-liners, the cross-series queries, and regeneration after reset;
  `WebSpec` checks the chapter is listed and puzzle 46 solves against the
  table.
- Docs updated: README sample data, `docs/teaching.md` (chapter 46–51),
  `docs/design.md`, `docs/wishlist.md`, `docs/roadmap.md` (P2 marked
  landed). Test suite: 376 examples.

## The recursion guide (26 December)

A side item raised while reading *The Little Learner*'s early pages: its
recursion is Scheme-shaped (a function calling itself under a lazy `if`),
while Goodward is k/q-shaped — recursion is a step plus an adverb, and the
syntax (`?`, `{`, `@`, `/`, `\`) is unfamiliar. A dedicated learner-facing
page, `/recursion` (`src/Web/Recursion.hs`), now makes the translation
explicit. It joins the nav beside Primer, and Primer and the Guide link to
it.

The page has nine sections:

1. **The pieces, named plainly** — `{...}` as the step, `;` inside braces
   vs parentheses, `?[test;a;b]` as an eager value chooser (not `if`),
   `@` indexing with its whole-right-side rule, and a table of every `/`
   and `\` form (count, test, fixed-point, fold, scan, map) with what the
   step receives.
2. **The Rosetta stone** — a table and runnable examples of the five
   shapes: do it n times, countdown trail, tail recursion while a test
   holds, watching its states, fold with accumulator, map, and repeat
   until settled.
3. **Shape 1 — do a step n times** — `f/[n;seed]`; building a list by
   growing the state (`{x,count x}/[5;()]` → `0 1 2 3 4`); factorial with a
   pair state `(n;acc)` and its `\` trail as the call stack written down;
   Fibonacci growing a list; the shorter built-in alternatives named.
4. **Shape 2 — repeat while a test holds (tail recursion)** — the test is
   the continuation condition (negation of the base case); remainder
   `{[n;d] {x-d}/[{d<=x};n]}`; Euclid gcd with pair state; Collatz with
   `?` inside the step used correctly.
5. **Shape 3 — repeat until it settles** — `f/seed` and `f\seed`, Newton's
   method settling at `sqrt 2`, integer halving settling at 0, the
   matchValue rule and the 100,000-round cap.
6. **Shape 4 — recursion over a list is fold or map** — `'` for map,
   `f/[seed;items]` for accumulator folds, `{y,x}` prepend vs `{x,y}`
   append, sum of squares, reverse, fold-filter, scan running total, and
   the built-in words that replace hand recursion.
7. **Shape 5 — non-tail recursion: accumulate or keep the trail** —
   building on the way back out becomes growing the state or using `\`.
8. **Which word already does it?** — a table mapping intentions (`+/`,
   `+\`, `'`, `where`, count/test/fixed-point/fold) to the loop or word.
9. **Corner cases worth knowing** — a wrong/right/why trap table: eager
   `?` branches, count-vs-seed bracket order, base-case test polarity,
   `>` vs `>=` boundaries, `x@0-1` as `x@(0-1)`, right-to-left arithmetic
   in the step, and `[seed;items]` vs `[items;seed]` fold order.

The page reuses the Primer's checked-section renderer (`sectionsView`);
every example is a console link and WebSpec checks every quoted value by
value, and checks every trap row both ways (right column runs, wrong
column errors or differs). `sectionsView` was factored out of
`Web.Primer` so the two pedagogy pages share one renderer. WebSpec adds
three tests for the recursion guide.

## The author's tool (26 December)

P4 landed: `goodward lesson FILE` checks a lesson file without building the
test suite. The reusable logic lives in `Web.LessonFile`:

- `checkLessons :: StoreApi -> FilePath -> Text -> IO LessonSummary`
  parses with `parseLessons`, then for each frame runs its `given:` lines
  in a fresh session, evaluates `open:`, `want:` and `answer:` by the
  same `matchValue` rule as the Guide, and collects every failure.
- A parse error becomes `FILE:LINE: reason`. A frame failure reads
  `FILE: lesson L frame F (title): reason` and names the offending line,
  what it gave and what was wanted. A `mayfail: 1b` opening error is
  forgiven (still checking the answer); a frame with `want:` and no
  `answer:` compares the opening line against the want; an `answer:` with
  no `want:` is reported as uncheckable; failures in several frames are
  all reported.
- `app/Main.hs`: `goodward lesson FILE` reads the file (clear error if it
  cannot), uses an in-memory store so the data file is never touched, and
  prints the line above or `FILE: N frames in M lessons hold` (singular
  wordings for 1) with exit 0. Missing/extra arguments and the usage line
  are handled; the usage list names the command.
- `test/ScriptSpec.hs`: 13 examples cover a good lesson, a shipped lesson
  file, malformed shape with file/line/reason, missing `open:`, wrong
  want, task frame (open differs, answer matches), wrong answer, mayfail
  forgiven, non-mayfail opening error, want without answer, answer without
  want, given scope, and multiple failures reported.
- `fourmolu` and `hlint` clean; verified by `just verify` (392 examples,
  0 failures; 232 conformance; 22 example checks; 17 Euler checks).

## The companion reader (26 December)

P3 landed: the companion files now have a live section reader,
`/companion/<file>/<section>` (`src/Web/Companion.hs`, embedded at build
time from `examples/*.txt`).

- **Parsing.** Each of the nine companion files the chapter map walks is
  split into sections at prose blocks (`/ N.` numbered blocks in
  `learner.txt`; ordinary prose blocks in the other files), with `# Title`
  gates resetting definitions exactly as the check file does. Every code
  line is kept in order; a line with ` => ` becomes a check cell carrying
  the statements before it in its gate as its setup, so a cell in
  `learner.txt` §3 sees `line` from §1 and a cell after a `#` chapter heading
  starts from the prelude. Section titles are short forms of the first
  prose line; `companionSectionFor` resolves `file.txt §loc` map fields
  (`§3` by number, or `§Title` by substring) to a section.
- **Reader pages.** `/companion/<file>` lists the sections;
  `/companion/<file>/<section>` shows the title, chapter, prose, and each
  definition/statement as code, with every check an editable textarea,
  `Run & check` posting to `/companion/<file>/<section>/check`, the file's
  own `=>` want shown beside it, and `Open in the console ↗` carrying the
  setup lines. Checks run the setup lines plus the edited expression via
  `freshRun` under the session lock, evaluate the want under the same
  setup, and render through the Guide's result card (`guideResult`) so the
  verdict, value, chart and steps match the rest of the teaching surfaces.
  Prev/next section links and a Books breadcrumb surround the page.
- **Books page.** Every chapter-map row now has `Read this section ↗` when
  `companionSectionFor` resolves its `meFile`, and a new "Read a companion
  section" strip lists all nine files with their section counts, linking to
  their indexes.
- **Tests.** WebSpec parses every file from disk and asserts the parsed
  sections equal the embedded ones, the list of every cell's `(code, want)`
  equals the file's own non-comment `=>` lines in order, section/cell
  numbering is complete, and every chapter-map entry resolves. Route tests
  fetch the learner index/section, check the prose/code/want appear, run the
  Books → learner §1 → check round trip (right and wrong answers), run
  learner §3's `obj 0 0.0 => 33.21` to prove earlier definitions reached the
  cell, and check 404s for unknown file/section/cell.
- Docs updated: README page list, `docs/teaching.md`,
  `docs/roadmap.md` (P3 marked landed), `docs/wishlist.md` (item 10 marked
  landed), this handoff. Test suite: 395 examples (2 pending — the
  real-pixel files yield when their data is not present).

## The last in-code lessons moved to files (26 December)

P7 landed. The six Guide lessons that still lived as Haskell records in
`Web.Guide.hs` are now faithful text files in `examples/guide/`:

- lesson 1, **The rule of the room** — `rule-of-the-room.txt` (3 frames)
- lesson 2, **Whole arrays at a time** — `whole-arrays.txt` (6 frames)
- lesson 3, **Your own words, and repetition** — `your-own-words.txt` (4)
- lesson 4, **Questions to a table** — `questions-to-a-table.txt` (5)
- lesson 5, **Slopes and a first model** — `slopes-and-a-model.txt` (3)
- lesson 6, **Wrong turns, met on purpose** — `wrong-turns.txt` (5, all
  `mayfail: 1b`)

Every frame's prose, setup, opening line, task, want, answer, hint, notice
and mayfail flag was preserved; `Web.LessonFile.lessonSources` lists the
files in lesson order 1–10. `Web.Guide` no longer has `codeLessons` or the
old `blank` helper: `lessons` is simply the parsed files, still guarded by
the unique lesson/frame check. The every-frame WebSpec loop, the wrong-turn
test, the hint test and the `goodward lesson FILE` checks all cover the
migrated files; there is now no Haskell in the Guide's lessons at all.

Docs updated: `README.md`, `docs/teaching.md`, `docs/roadmap.md` (P7 marked
landed), this handoff.

## The Learn page polished (26 December)

P5 / wishlist item 9 landed:

- **Hint ladder.** `Puzzle` gained `pzHint2` (a concrete second hint for all
  51 puzzles, ids unchanged). A first miss shows `pzHint`; a second miss
  shows `A stronger hint: <pzHint2>`; the third miss in learner mode reveals
  the existing `Show an answer` card. The Hint button still returns the
  first hint.
- **Chapter recap.** `chapterWords :: Chapter -> [Text]` and
  `chapterVariation :: Chapter -> Text` live in `Array.Puzzles`. Solving the
  last puzzle of a chapter renders a recap card: words-used pills, an
  ungraded "Try your own variation" link opening the console prefilled, and
  the way back to chapters. PuzzlesSpec checks every variation line
  evaluates; WebSpec confirms opening it leaves progress alone.
- **Progress reset.** `resetProgress :: StoreHandle -> IO ()` deletes only
  `_progress`; a `Reset progress` form posts `/learn/reset` and redirects.
  WebSpec checks sample tables and `_guide_progress` are untouched.
- **Teacher mode.** `?teacher=1` is read on `/learn` and `/learn/:id`,
  preserved on Learn/puzzle/next/recap/reset/locked links and in check hidden
  fields, and surfaced with a clear indicator/toggle. In teacher mode misses
  still climb the hint ladder but never auto-reveal; a `Reveal answer`
  button posts `/learn/:id/reveal` to show the reference answer on request.
  Normal mode is unchanged. (Teacher mode is a query parameter carried
  through Learn navigation, not a cookie; the reveal endpoint itself trusts
  the UI button.)
- Tests: PuzzlesSpec 9 examples, WebSpec Learn/game 35 examples; fourmolu and
  hlint clean.

## The study companion (25 December)

The premise, corrected by the owner: **the books stay the primary text,
and the console is the companion beside them.** A study session is the
book open on one side and its mathematics written here on the other —
TLL in this language instead of Scheme, d2l instead of Python. Making
new lessons in the books' own universe is a route for later, not the
first thing to build. `docs/pedagogy-review.md` is the argument;
`docs/superpowers/plans/2026-12-25-study-companion.md` was the plan, and
all five of its tasks landed:

- **The Books page is a chapter map** (`chapterMap` in `src/Web/Pages.hs`):
  each book chapter beside the companion-file section that carries it,
  a line from the file, the value its own `=>` line checks, and a link
  that opens it in the console prefilled with what it needs. WebSpec
  cross-checks every entry against the file it names — the `=>` value is
  in the file, the section header is in the file, and the line runs and
  matches the value by shape — so the map cannot lie about the file.
- **The trig words** — `tan tanh asin acos atan sinh cosh`, one stanza
  beside `sin`/`cos` in `src/Array/Prim.hs`, with exact derivative shares
  (the chain keeps), conformance lines (232 checks now), an EvalSpec test,
  and the README words line.
- **`examples/gann.txt`** — Gann's geometry and cycles as checked lines:
  the square of nine (`turtle 200#89`), the wheel, cycles and day-of-year,
  swing highs and lows, retracements, bands, the trend line, and an honest
  backtest (a ten-day trend rule against random entries with the same
  number of days in the market, across five seeds). No new words; a "Gann"
  console example group; ScriptSpec runs the file.
- **`examples/boas.txt`** — a partial companion to Mary Boas: series
  (ch 2), partials via `grad` (4), quadrature (5), vectors (6), Euler and
  RK4 (8), special functions — Legendre, Bessel J0 (12–13) — and Monte
  Carlo probability (15). Chapter 1 (complex numbers) is parked and the
  file's header says so. A "Boas" console example group; ScriptSpec runs it.

Parked, with reasons: **complex numbers** (chapter 1 of Boas; a real
design question — a value shape, or a two-column convention — before it is
built); **derived puzzle chapters** (the Learn puzzle machine teaching the
books' mathematics: a route for after the translation use is served); and
**the perf pushdown** (group-aggregate pushdown, text reads: the study use
cases are small-data and interpreter-bound, not group-heavy).

## The wishlist's first three, and paper (26 December)

Three items from `docs/wishlist.md`'s suggested order landed, checked the
way the wishlist asked, plus the first slice of item 12's print sheet:

- **The word panel** (item 1). The console's side column gained **Words**
  (`src/Web/Glossary.hs`): every glyph, verb, adverb, prelude word and
  query form — 110 entries, one line each — with its arity, a one-line
  meaning, and a runnable example. A filter narrows the list as you type
  (a few lines in `assets/app.js`); a click runs the example in the
  console. The prose is curated, not derived from `prims`; the checks are
  the wishlist's own: WebSpec asserts every name exists in the evaluator
  and every example runs and gives the value it quotes, by value and shape.
  Before the test was written, every pair was proved at the prompt through
  a check file generated from the module — 110 of 110, once three wrong
  quotes it caught were fixed: `where` takes booleans (`101b`, not
  `1 0 1`; spaced literals of mixed kinds do not parse), `not`'s answer is
  a boolean vector, and an indirect want (`rand[7;3] => 1>max rand[7;3]`)
  is a claim about the value, not the value — the panel now quotes
  `rand[7;3]~rand[7;3] => 1b`, the same seed giving the same numbers.
  `load`, `tables` and `explain` are left out with the reason written in
  the module: their answers depend on the store, or have no literal a
  check could quote.
- **Error coaching** (item 2). `src/Web/Coach.hs` is a pure
  `coach :: Text -> EvalError -> Maybe Advice` — one honest sentence about
  the rule behind the error, and sometimes a line to try — rendered under
  every error card (`Web.Render`), so the console, the Guide and Learn all
  coach. The branches are the sure ones: did-you-mean over the evaluator's
  own names (a small edit distance, no dependency), the
  define-a-name rule, a missing table after `from` (told apart by where
  the name stands in the line that failed), a lambda's arity, a verb's
  rank, shapes that do not agree (the item-by-item verbs, `each`, `mm` and
  `reshape` each with their own rule), a text used as an index, the minus
  after a word, both limits, and three parse traps (a text left open, a
  query missing its shape, a definition waiting for its expression). The
  original error is untouched; unusual errors get nothing; every try line
  the coach offers is run by a test.
- **The console's first steps and a shareable line** (item 3). A fresh
  console shows a three-step invitation — `2*3+4` to see it read right to
  left, `1 2 3+10` to see one verb work on a whole list, the Guide — one
  click each, quiet again once something has run. Under the input, **Copy
  link** copies a `/console?expr=…` address built from the live text (the
  rendered link carries the prefill when JavaScript is off), and
  **Download as script** saves the lines as a `.txt` — the script format
  is already one statement a line. WebSpec checks the invitation, its
  quieting, and the rendered link's encoding of newlines and special
  characters.
- **Paper** (item 12's first slice). `@media print` in `assets/app.css`:
  the chrome and the side panels step aside, so Quick start, the Guide and
  the Books page print as text for a room without screens.

And one fix the coach earned on the way: the `data-expr` click handler
knew only `#expr`, the console's input, so a suggestion clicked on the
Guide or a puzzle page did nothing. It now lands wherever the reader is —
`#expr`, `#guide-expr`, or a puzzle's `#answer` — and runs it. (The test
that caught it also caught the coach's own first try line: `avg: …` as an
example of defining a name is refused, because `avg` is a word of the
language; the example is `rate: …` now.)

The test suite was 344 examples at this point; `just verify` was green.

## The microworld (26 December, later the same day)

The teaching-side brief grew: a holistic learning environment in Papert's
sense. `docs/microworld.md` is the design note — Papert's object-to-think-
with, Resnick's wide walls, Victor's "start constant, then vary", distilled
against what the project already had. Four things landed from it:

- **`/explore` (`src/Web/Explore.hs`, nav: Explore)** — the microworld
  page. Five **experiments** with named knobs (descent's alpha and steps,
  the turtle's turns and angle, the moving average's window, dropout's p,
  the quick start's bid cut), each pre-run at its default so a card shows
  its picture at once, the filled line shown beside the knobs, and the
  answer redrawn as a knob moves — a fresh session under the lock, nothing
  kept. Beneath them, a **worksheet** of cells, each its own fresh session
  in the manner of a Guide frame: definitions stay in the cell, the console
  session is untouched, one cell's names are invisible to the next. Add,
  remove and save-as-script are client-side; the server holds no worksheet
  state. WebSpec runs every experiment at its default and at an alternate,
  checks the rendered slider defaults, and pins the isolation: a name
  defined in one cell is not defined in the next, and the console never
  sees any of it.
- **Guide lesson 6, "Wrong turns, met on purpose"** — five traps from the
  catalogue as frames that open on the wrong line: the swallowed join
  (`2*3,4`), the index swallowed by a comparison (`w@0<150`), the minus
  after a word, z belonging to the function, and an atom matched against a
  one-item vector. `Frame` gained `frMayFail`: the loop test forgives a
  deliberate opening failure and still checks every reference answer.
- **`renderResultScoped`** — every element id a result fragment carries is
  scoped, so a page can hold several results, each with its own chart and
  its own steps that play. The console's ids are unchanged.
- **The UX detail pass.** The scrub chips gained a keyboard path (arrow
  keys step by what the decimals say, Shift finely — the same rule the
  drag follows), a visible grip and focus ring, ARIA labels, and the
  `Run` buttons show their busy state. The turtle's reveal (and everything
  else that moves) yields to `prefers-reduced-motion`.

Debugging the descent experiment earned learnable 18: a lambda that
mentions `y` takes `x` too, and under `/` or `\` it silently takes the
dyadic path — the books' own example survives because it loops on `x`,
and the experiment's template now does the same. The same session added
the coach's boolean-index branch ("a comparison is not an index").

The test suite is 353 examples; `just verify` is green.

## The sheet is one session (26 December, still later)

The worksheet's first cut had each cell its own fresh session, and WebSpec
pinned one cell's names invisible to the next. That pin is reversed on
purpose, because the save-as-script button was promising something the
page did not do: *a script is one session, so a name a cell defines
reaches the cells after it.* The sheet runs that way now:

- **`POST /explore/cell`** — a worksheet cell runs in its **sheet's
  session**, not a fresh one. The sheet starts from the prelude, a name
  one cell defines every later run can use (in the order things actually
  ran, as in any notebook), and a cell is all or nothing: one that fails
  leaves the sheet as it was, and its error card names the line that
  failed, as the console's does. The experiments' knob moves still take
  `/explore/run` — fresh, keeps nothing — so a knob move cannot write
  into the sheet and the sheet cannot reach a knob; each route is its own
  rule, and the tests pin both directions.
- **The sheet's env lives in the `Session` record** (`sSheets`, an
  association list newest first, at most four kept), so the one MVar stays
  the one lock: the store has one connection, and a sheet evaluation holds
  it whole, exactly as the console's `evalRun` holds its own. The three
  run-loops — the console's session, a sheet, a fresh run — are now one
  helper, `runStatements`, which is why they answer alike.
- **The sheet id is minted by the page.** `GET /explore` mints an id (the
  digits of the moment it was served) and every cell — the add-cell
  template included — carries it hidden. Two visits never share a sheet; a
  reload starts the sheet over, the same way the page resets its cells; a
  page restored from history keeps its id, and its names. The id is
  trusted only as far as it is a plain word, like the scope. No reset
  button: the sheet does not outlive the page, so a reload is the reset.
- The page's prose, the starter cell's note and the save-as-script title
  say the new rule; the WebSpec pins were rewritten around it: names
  travel cell to cell, one sheet never reaches another, a failing cell
  keeps the sheet as it was, the sheet starts from the prelude, an
  experiment and a sheet keep apart in both directions, a fresh page mints
  a fresh sheet, and the cap holds.

The test suite is 361 examples; `just verify` is green.

## The teaching pass continued (26 December, in three slices)

- **Three more experiments on the explore shelf.** The Pythagorean comma
  as fifths stack and fold — the line lands at 23.46 cents on the twelfth
  — the poly-spiral as a turn sequence with legs that grow (the straight
  steps are zero turns, the corner is the angle), and the books' softmax
  network at toy scale whose loss curve falls with alpha as a knob. Each
  was proved at the prompt before it shipped; the spiral's probe caught
  `(x-1)#0,90` parsing as the take of the join — learnable 1 wearing a
  new hat, with the count of the turn list (276, not 300) giving it away.
- **The knob drag animates the chart.** The living chart element is
  transplanted into the fresh answer and the new spec is drawn onto it —
  a canvas cannot survive an innerHTML swap, but a moved DOM node keeps
  its ECharts instance — so the picture glides as the hand moves.
  `drawSpec`'s animate flag now really animates (it never did: every
  branch hardcoded `animation: false` and the trailing re-enable came too
  late to matter, so the steps play was instant all along); the drag is
  throttled with a trailing run, answers apply in the order the hand
  moved them, and reduced motion yields.
- **Guide progress and a reset.** The `_guide_progress` table follows the
  puzzles' `_progress` pattern; a check that says yes is remembered; the
  lesson tabs carry their count, solved frames tick in the frame list, a
  continue link points at the first open checkable frame after the one
  you are on, and a clearly labelled reset forgets only the guide. The
  course is counted in checkable frames — explore frames, which run
  without a check, ask for none and are never awaited.

The test suite is 366 examples; `just verify` is green.

## Read in this order

1. `README.md` — what it is, how to run it, the measured numbers.
2. `docs/design.md` — why it is built this way; decisions with reasons
   (the exact-differentiation section is now *as built*, with the two
   bugs it earned written down).
3. `docs/teaching.md` — how to teach with it (lector and doctor, the puzzle
   curriculum, the catalogue of wrong turns, the lineage).
4. `docs/microworld.md` — the design note behind `/explore`: Papert,
   Resnick and Victor distilled against what the project already had,
   and what is deliberately not built yet.
5. `docs/learning-path.md` — the plan for *The Little Learner* and *Dive
   into Deep Learning*, checked against both codebases.
6. `docs/roadmap.md` — the forward view: the pedagogy and computation
   program, named, sized and checkable, with the deliberate not-doing.
7. `spec/conformance.txt` — the language's definition: every line is the
   law.
8. `examples/exact.txt` — what exact slopes are proved, one `=>` line at
   a time.

- **The review's findings worked through (24 December).** The one
  Important finding — a blank `GOODWARD_TOKEN` making a gate anyone
  passes — is fixed three ways: the token is filtered once and the
  filtered one is the one the console uses; a token that is empty or
  carries characters a cookie value cannot is refused at startup with a
  message naming it (silence would leave the gate open); the predicate
  `usableToken` is tested. The reviewer's minors landed too: the bearer
  scheme reads without regard to case; a `HOST` that cannot bind is said
  so ("could not bind TS:8080") instead of a raw backtrace; the
  interpreter's stack is bounded at 64 MB, so runaway recursion at the
  prompt is stopped and reported in a moment (probed: seconds, Euler's
  17 checks still hold); the test matrices gained the session-unchanged
  pin, the IPv6 prefix false positive, uppercase IPv6 and leading-zero
  IPv4; the README now says "this tailnet" where the guard means the
  tailnet, and states the no-`Secure`-flag reason. A lesson the review
  earned the hard way: the exe is not rebuilt by `cabal test`, so a
  probe of `serve` behaviour can answer from a stale binary — build
  before probing (learnable 8, met again).

## What landed most recently (all verified by `just verify`)

- **Explore loads its experiments light (26 December).** P13: `/explore`
  renders shells and each card loads its default from its own scoped
  request; page median fell ~255 ms to ~1.4 ms, with lazy/knob race and
  retry handling and worksheet tests unchanged. Details above.
- **Work without the network (26 December).** T1: litewind, htmx, Alpine
  and ECharts are vendored under `assets/vendor/`, embedded in the binary,
  served locally with SRI pins and no CDN hosts in the CSP; verified offline
  in a headless browser. Details above.
- **Readable multiline scripts and a console HUD (26 December).** P15:
  script splitting is delimiter/string-aware so multiline expressions work
  in `goodward run`; U1: the console has a bounded result HUD, tabbed side
  dock and one-at-a-time example picker. Details above.
- **Reading a chart and groups and joins (26 December).** P12: lesson 16
  teaches the chart grammar in seven frames with WebSpec checking every
  chart kind and axis name; lesson 17 teaches `group`, `select ... by` and
  `lj` on the sample tables in six frames; `goodward lesson` now seeds the
  sample tables. Details above.
- **A run takes over from a preview (26 December).** A pending or in-flight
  console preview could land after a run and replace its answer; a
  capture-phase submit listener now clears the preview timer and bumps the
  sequence guard, so the waves example keeps its six-wave chart instead of
  being replaced by an older single-line preview. Details above.
- **A book chapter as Guide frames (26 December).** P11: lesson 15,
  **The loss, beside The Little Learner**, walks the loss chapter in six
  frames and links to `learner.txt §3`; lesson files gained an optional
  `companion:` field, the Guide renders the link and the printed sheet
  names it; WebSpec resolves and follows every shipped companion link.
  Details above.
- **The room's map (26 December).** P10: the console empty state and Quick
  start carry one orientation block with three ways in — Guide, Learn and
  Books — each with a promise, progress from the existing tables and a next
  step; the console session is untouched; WebSpec follows all three routes
  and checks the progress and next links. Details above.
- **Boas chapter 1, by pairs (26 December).** `examples/boas.txt` opens
  with 15 checks for complex numbers as two-number vectors (arithmetic,
  powers, conjugate, modulus, division, Euler's identity, polar form, De
  Moivre, cube roots of unity, product modulus at 1e-9); the value shape
  is deferred until a second demand, recorded in `docs/design.md`; the
  file is 39 checks and ScriptSpec pins it. Details above.
- **Grid views carry physical axes (26 December).** `grid` accepts a
  dictionary of data, x, y and optional axis names; the Mandelbrot lesson
  and Explore experiment now label the heat chart re/im instead of sample
  indices; plain grids keep zero-based index labels. Details above.
- **Steps that explain themselves, and charts that stay drawn (26
  December).** W15: each step now names its rule, carries its source span,
  highlights the source subexpression on click/Enter/Space, and plays the
  highlight, row and chart; the chart `dispose()`-then-reuse bug that made
  graphs appear and disappear was fixed with living-instance `clear()`,
  per-chart timer cancellation, and waiting/retrying for ECharts and box
  size. Details above.
- **Complex numbers, escape time and the data companions (26 December).**
  C2 phase 1: lessons 13–14 build complex arithmetic from pairs and draw
  the Mandelbrot set by escape time, with the `x-mandel` Explore
  experiment; P9's escape-time lesson landed with it. P3 follow-up: the
  two Fashion-MNIST companions join the reader and show the
  `just fetch-fashion` recipe until `fashion` is in the store. Details
  above.
- **A principled look at the visualizations (26 December).** Named axes,
  equal-unit path charts, zero/origin guides, square heat cells labelled
  from zero, a visible colour legend, start/end/turtle-start marks, point
  markers on short series, accessible chart labels, and no arrowheads
  claiming infinite lines; rules in `docs/design.md`. Details above.
- **The lesson library beyond ten (26 December).** P9's first two lessons:
  lesson 11 **Your own data** loads `examples/your-own-data.csv` with
  `load`; lesson 12 **The sequel to A series of integers** covers squares,
  pyramidal numbers, the golden ratio at 1e-9, perfect numbers and Collatz
  stopping times, querying `sequences` where helpful. `goodward lesson`
  seeds `sequences` over its file-capable DuckDB `:memory:` store. Details
  above.
- **The Learn page polished (26 December).** P5: second-hint ladder,
  chapter recap with ungraded variation, reset that clears only `_progress`,
  and a `?teacher=1` mode that holds the answer back behind Reveal answer.
  Details above.
- **The last in-code lessons moved to files (26 December).** P7: lessons
  1–6 migrated from `Web.Guide` to six `examples/guide/*.txt` files in
  lesson order 1–10; all frames preserved, `codeLessons` removed, startup
  uniqueness guard unchanged. Details above.
- **The companion reader (26 December).** P3: `/companion/<file>/<section>`
  renders each companion-file section as a live page, with prose, ordered
  definitions, and editable check cells against the file's own `=>` value;
  the Books page links every map row and lists all nine files. WebSpec
  cross-checks every section's cells against the files and runs the
  Books → reader → check round trip. Details above.
- **The author's tool (26 December).** P4: `goodward lesson FILE` parses a
  lesson file, runs every frame's given/open/want/answer in a fresh
  session and reports passing counts or every failure naming file, frame
  and reason; tested by 13 ScriptSpec examples. Details above.
- **The recursion guide (26 December).** `/recursion` in the nav: nine
  sections translating recursive habits and the special syntax (`?`, `{`,
  `@`, `/`, `\`) into Goodward's step-plus-adverb shapes, every example
  run by WebSpec and every trap tested both ways. Details above.
- **The series table in the store (26 December).** P2: a `sequences` table
  of twenty famous integer series plus hailstone stopping times, seeded
  by the language's own one-liners and checked against them, regenerated
  by `just reset-data`, with the Number sequences Learn chapter (puzzles
  46–51) querying it. Details above.
- **The language and syntax primer (26 December).** `/primer`
  (`src/Web/Primer.hs`): nine sections on grammar, combining rules and
  corner cases for a learner with no prior domain background, every
  example a console link and every value checked by WebSpec; the trap
  table is tested both ways. Nav entry, links from Guide and Quick
  start. Details above.
- **Two more lesson files — the library ten deep — and path axes that
  show their ends (26 December).** `derivatives.txt` (lesson 9) and
  `sine.txt` (lesson 10) are checked by the every-frame loop; the path
  chart names x and y, explains the step in its tooltip, and marks its
  start and end so the descent's diagonal reads as a walk. Details in
  "The roadmap's first lessons, and the chart's axes" above.
- **Functions, inside and out — the second standalone lesson (26
  December).** Written as text in `examples/guide/functions.txt`, lesson
  8: the parameters a lambda takes from the names it mentions (arity is
  the highest of x, y, z mentioned — nested braces included, which is
  precisely the ambiguity a reader asked about: `{g: {y*y}; g x}` demands
  two arguments because the inner `y` counts), the explicit
  `{[y] ...}` form that settles it, locals kept private, free names found
  where the call happens, a function arriving as an argument and applied
  (`{[f;v] f v}[{x*x};5]`), and two lists paired under `'`. Every rule
  was proved in a probe file first — and three teaching lines failed on
  the way, which is how the rules were learned: a lambda does not apply
  infix (`3 {x+y} 4` is a rank error), the nested `y` leaks into the
  outer arity, and `{sq y}` takes two. The failures are in the lesson as
  the y-trap frame, mayfail on purpose. The test suite is 371 examples;
  the every-frame loop checks the new lesson like all the rest.
- **The chart's axes learned their place (26 December, after a maths
  friend read the page).** Two remarks, both right: the x axis carried
  ordinals where a function's inputs belong, and the descent's answer
  `0.3641697 0.3641697` drew as a horizontal line — nothing like a walk.
  The answer is a convention and a pair of frames: a **list of
  two-number vectors is a list of points**, drawn as a path, y against x
  on real value axes (`Web.Render`'s chartFor, the JS `path` branch); the
  Guide's descent frames now teach fold-against-scan — the fold gives
  where the walk ended, the scan `{...}\\[50;1.0 1.0]` keeps every step
  and the chart draws the walk from 1 1 toward 0 0; and the series
  lesson gained *A function, drawn*, the parabola `{x,x*x}'x` plotted
  through its own inputs, its want built the other way round through
  reshape and trans (proved in a probe file first — which also caught
  `{y,y*y}'x` taking two arguments, learnable 18 again). And the
  real-pixel checks now **yield to a running console's lock** instead of
  failing: `verify` runs while the console serves. The test suite is 371
  examples.
- **Lessons as text files, and the first standalone lesson (26
  December).** `Web.LessonFile` parses `examples/guide/*.txt` into the
  Guide's own frames: a lesson is `# 7: A title`, a frame is
  `## 1: A frame`, prose is `> `, and the fields are `blurb`, `given`,
  `open`, `task`, `want`, `answer`, `hint`, `notice`, `mayfail`. Every
  line has one role; anything else fails at its line, and a broken file
  stops the program naming the file, the line and the reason. The first
  lesson written in it, **A series of integers**, is the integer-series
  zoo — counting, doubling, the triangle numbers, the factorials,
  Fibonacci, the primes by trial division, the hailstone walk and the
  harmonic trail — every want proved at the prompt in a check file before
  it shipped (the probe caught `2 mod x` standing where `x mod 2` belongs,
  and `%` floating the hailstone trail where `div` keeps it whole). The
  every-frame loop checks the file lesson like all the rest. The test
  suite is 369 examples.
- **The teaching pass continued (26 December, in three slices).** Three
  new experiments on the explore shelf (the comma, the poly-spiral, the
  network's alpha); the knob drag animating the chart it moves, with
  `drawSpec`'s animate flag finally real; and the Guide's progress and a
  reset — ticks, counts, a continue link, `_guide_progress` in the
  puzzles' pattern. The test suite is 366 examples; details in "The
  teaching pass continued" above.
- **The worksheet's sheet is one session (26 December, still later).** A
  name one cell defines, the cells after it can use — the page now runs
  the way the script it saves does; `POST /explore/cell`, the sheet env
  kept in the session record, `runStatements` shared by the three
  run-loops. The test suite is 361 examples; details in "The sheet is one
  session" above.
- **The microworld `/explore` and the teaching pass (26 December).** The
  word panel, error coaching, the console's first steps and the print
  sheet — details in "The wishlist's first three, and paper" above — and
  then `/explore`, Guide lesson 6, the scoped results and the UX detail
  pass: details in "The microworld" above. The test suite is 353
  examples; `docs/microworld.md` is the design note; the wishlist's
  header and headings say what is now built.
- **The study companion (25 December).** The Books page rebuilt around
  `chapterMap`; the trig words `tan tanh asin acos atan sinh cosh` (with
  exact shares, 232 conformance checks); `examples/gann.txt` (24 checks)
  and `examples/boas.txt` (24 checks), each with a console example group
  and a ScriptSpec run. The test suite is 315 examples; `just verify` is
  green. Details in "The study companion" above.
- **The Guide (25 December).** A primer you can type in (`/guide`,
  `src/Web/Guide.hs`): five lessons, twenty-one frames in the
  teaching-machine form. Each frame has editable code, live preview while
  typing (`/guide/preview`), a check against the frame's value
  (`/guide/check`), a hint on a miss, what to notice on a hit, and a next
  frame; all run in a fresh session and leave the console untouched. Every
  frame's prefill and reference answer are tested in WebSpec; the console
  page links to it ("New here? Try the Guide").
- **The foundation shored up (24 December).** The build is warning-clean
  and stays that way: `-Werror` moved into the cabal file's shared
  options, so the library fails on warnings the way the tests always did
  (three had crept in: two shadowed locals, in `reshapeValue` and
  `applyOps`, and one unused import). The console answers its tailnet
  names: `HOST` picks the bind address — `HOST=ts` asks the `tailscale`
  CLI, because network-3.2 dropped interface enumeration — `just
  serve-ts` serves on the tailnet, and the page-only guard admits
  Tailscale's own ranges (`100.64.0.0/10`, the IPv6 ULA
  `fd7a:115c:a1e0::/48`) and `*.ts.net` names, keeping its rule: a
  request must be addressed to this machine. Probes showed it: `HOST=ts`
  bound `http://100.x.y.z:8080`, curl over the tailnet address and a
  `.ts.net` host both answered 200, and `evil.example` still got 403.
  For a tailnet that is not yours alone, `GOODWARD_TOKEN` gates
  everything: the cookie the page keeps after one `?token=` visit, or
  `Authorization: Bearer` for curl; a POST with only `?token=` is
  redirected, never evaluated — and the comparison is not constant-time,
  which the README says. A body declaring more than a mebibyte is
  refused; a chunked body is not capped, and the evaluator's limits
  still apply. And an unexpected exception — a stack overflow from
  runaway recursion, say — ends the statement, not the session: the
  repl printed `unexpected stack overflow` and carried its names
  forward (it used to kill the process), the web console reports it as
  a statement failure, and Ctrl-C and warp's thread stopping still pass
  through. `PORT=abc` says so instead of dying in `Prelude.read`. The
  design and the plan live in `docs/superpowers/`. The perf list and
  the d2l chapters below were deliberately left for after this.
- **Real-pixel d2l chapters (`softmax-fashion.txt`, `mlp-fashion.txt`).**
  Both read 600 real Fashion-MNIST pictures from the store's `fashion`
  table (500 train, 100 held back) at full 784 width with
  `goodward check --data`; `just fetch-fashion` supplies the table.
  Softmax regression (7,850 parameters) checks its exact gradient
  against the hand formula to 1e-9, falls 2.30 → 0.15 and names 0.78 of
  the held-back pictures correctly (whole file 2.2 s). The 784-16-10
  relu MLP with dropout 0.2 and momentum checks its exact gradient
  against the hand pass at 12,730 parameters to 1e-9, falls 2.31 →
  0.37 and names 0.74 (whole file 3.4 s). The real-pixel examples are
  optional in `ScriptSpec`: they run when `data/goodward.duckdb` has
  `fashion`, otherwise pending. Found and fixed on the way: `count` on
  a dual was severing (dropout's per-row length check went through
  `count`); `#` is shape-only and now detaches silently, pinned by an
  `exact.txt` check at 1e-7 (18 checks now).
- **Chapter 4 has its checked file (`examples/mlp.txt`, 13 checks).** A
  2-8-3 relu MLP on seeded three-class data: exact gradient through the
  hidden layer and dropout checked against the nudge to a thousandth;
  minibatch descent with momentum and dropout (0.2) reaching 0.93 on the
  held-back points; weight decay (0.01) shrinking the weight norm while
  still naming 0.8 or better. Whole file 0.6 s.
- **The book files train on `grad`, and `trans` keeps the chain.** All four
  check files (`linear`, `softmax`, `iris`, `softmax-wide`) now drive their
  training loops with `grad`; their hand-derived formulas remain as the
  cross-check. Measured whole-file timings before → after on this machine:
  linear 0.04 → 0.05 s, softmax 0.06 → 0.11 s, iris 3.8 → 6.1 s,
  softmax-wide 0.8 → 1.0 s. The exact walk is slower than a hand-tuned
  67-parameter backward pass at toy scale; its claim is independence of
  parameter count, not beating hand algebra at 67. `trans` on a dual now
  carries an `STrans` share instead of severing, and conformance pins it
  (222 checks).
- **The exact-vs-hand question is settled.** `examples/exact.txt`'s loss
  had `0|u mm p@2`, which parses right-to-left as `0|(u mm p@2)` — relu
  after the second product, not before. Parenthesized `(0|u) mm p@2`, it
  is the iris network; the fresh hand pass agrees with the exact walk to
  ~1e-13 (four checks at `1.0e-9`). `exact.txt` is now 18 checks.
- **`grad` is exact.** The hump is over the top: each part of the point
  is a dual, the function runs forward once, and the graph it made is
  walked backward with the language's own kernels applying the shares —
  one pass, whatever the parameter count. The design note in
  `docs/design.md` is now *as built*. The shares are data (SMul, SDiv,
  SNeg, SRow, STake, SOuter, SMm, STrans, SSumDown), not closures, so
  `Value` stays derivable and the walk is itself an evaluation. `mm`'s dual
  branch IS the hand backward pass the iris file writes; a batch
  meeting it routes through one node. Aggregates, indexing and taking
  keep chains; anything else severs (counted) and `grad` falls back to
  the nudge — the same call, one honest rule. Proved in
  `examples/exact.txt` (18 checks): the exact gradient of a small
  network's loss against the nudged one, four parts to a thousandth,
  and against a fresh hand pass, four parts to `1.0e-9` (measured
  ~1e-13; the earlier ~900 gap was `0|u mm p@2` parsing as
  `0|(u mm p@2)` — relu after the product, not before; parentheses
  fixed); the words the books differentiate; `log` at 1e-7 exact (a
  hundred million) where the nudge is garbage. Every book file's
  hand-gradient cross-check now runs against the exact walk and holds.
  Two bugs it earned are learnables 14 and 15 below — read them before
  touching the walk.
- **The console's examples gained a group, "The books"**: twelve one-liners
  of what is proven, each run before it shipped — the nudge (exactly 6.0
  on a quadratic), the descent to 0.0176, `mm`, `gauss`'s average and
  spread, a softmax that will not overflow (0 1 0 at a score of 1200),
  `trans`, a table is its columns, the overhang bias, the lambda bias,
  and `dropout` on items and on rows. The books page points at it.
- **`examples/softmax-wide.txt`** — d2l chapter 3 at the width of
  Fashion-MNIST, checked 7/7 in ~3 s: 360 points, 784 features, three
  seeded classes (forty informative features, the rest noise), 2352
  parameters trained by the derived gradient of 3.1. The gradient is
  checked against the nudge at a tame width (27 parameters — at the
  wide random-init the loss is 15.2 and the nudge's error grows with
  the square of the score scale), then used as written at the full
  width: derive once, apply at any width. Accuracy 1.0 on all 360
  points; loss 15.2 → 0.00002.
- **`dropout`** — d2l 4.6 as one prelude word:
  `dropout[x;p;seed]` zeroes each item with probability p and scales
  what survives by 1/(1-p), so the average stays; a batch's rows drop
  whole. Seven conformance lines and an EvalSpec test.
- **The columnar fast path for `each`, and the q-style overhang.** A body
  whose parameters sit only inside pointwise verbs (the arithmetic and
  the comparisons) now runs ONCE over the whole column; the check is
  static (`fastSafe`), and anything that indexes, counts, takes or
  sorts its parameter falls back to the item at a time. A sampling
  guard (first and last must agree) was tried first and a property test
  killed it — first and last can agree while the middle disagrees. The
  overhang lands q's rule: a column meets rows of exactly its width
  when the counts differ; equal counts still pair item by item, a row
  against a scalar (an 8-wide batch meeting an 8-wide bias is that
  trap — the lambda remains the bias there); non-nesting widths keep
  the length error. Conformance: 214 checks (two new sections); two
  hedgehog laws pin fast==direct and the soundness fallback.
- **Real Fashion-MNIST, validated end to end.** `just fetch-fashion`
  fetches the IDX files (byte counts match the spec exactly; a GitHub
  mirror backs the project's bucket up) and imports them; the import of
  60000 + 10000 takes seconds (64 MB store); labels arrive 6000 to a
  class; 100 pictures extract and pass through a 784×10 scores layer in
  under a second; the full 60000×784 extraction, transpose and
  60000×784 by 784×10 product run end to end in ~15 s.
- **The instructionals audited against the interpreter.** Every number
  quoted on `/start` and `/books` was run: the quick start's 200000,
  0.75 and the pick proportions (689/233/78 against 77/231/692) hold.
  Three books-page claims were wrong and are fixed: the gradient line
  stands at 0.36 0.36 after 50 steps (not "close to 0 0"); "a thousand"
  gauss numbers are ten thousand; the importer "waits" — it landed.
  The no-broadcasting prose everywhere now states the actual rule.
- **The runtime flags** `-N1 -A64m`: one evaluation at a time, so parallel
  garbage collection only cost time — about fifteen times on queries that
  read text columns. The flagship query now runs in ~150 ms (target: 500).
- **`gauss n`** — seeded standard normals (Box-Muller over the seeded
  `rand`), the construct both books assume everywhere.
- **`mm` and `reshape`** — the matrix product (dot, matrix-times-vector and
  matrix-times-matrix in one word; a bare vector is a row on the left and a
  column on the right) and shape folding. Native over unboxed columns: a
  784×128 by 128×10 product runs in ~175 ms. Differentially tested against
  the hand-written product.
- **`lsq`** now fits around the means, so a line far from the origin fits
  exactly (it used to drown in rounding).
- **`examples/linear.txt`** — d2l chapter 2 as a checked file: synthetic
  data, the hand gradient checked against the nudged one (the book's own
  2.3 move), minibatch SGD over a seeded shuffle, agreement with `lsq`,
  weight decay shrinking the weights.
- **`examples/softmax.txt`** — d2l chapter 3 at toy scale: three clusters,
  a stable softmax, cross-entropy, the derived gradient of 3.1 checked
  against the exact one (formerly the nudged one, to 1e-9), accuracy 1.0
  checked.
- **`examples/exact.txt`** — the exact slope, proved: 18 checks listed
  under "What landed most recently". The exact-vs-hand question is
  settled (it was the loss line's right-to-left parsing, not a bug in
  the walk or the hand pass).
- **The live console** — a preview while typing (a scratch session, a
  shorter clock, nothing kept), scrubbable numbers under each result, the
  steps of an evaluation played one application at a time, and `turtle`,
  Logo's turtle as a fifth way of looking.
- **`examples/iris.txt`** — the TLL capstone (chapter 13), checked 8/8:
  the 150 flowers, a 4→8→3 relu stack, the l2 loss written *unscaled*
  (the sum of squared errors, so alpha 0.0002 bites), the gradient
  derived by hand per d2l 4.3 and checked against the exact one on a
  batch, and 2000 revisions — a revision read as a pass over the data
  (17 batches of 8) — reaching **15/15** on the held-back flowers in
  ~8 s. The hidden biases start at 0.5: a relu unit born below zero
  passes nothing on and never learns to. Data is embedded as one
  600-number line (a check file runs one statement a line — no
  indented continuations).
- **The books page** — `/books` in the console (nav: Books): the path
  through TLL and d2l as the web experience of `docs/learning-path.md`.
  Every code piece on it is one click from the console, every snippet
  is run in a WebSpec test before it ships, and the page teaches the
  shapes the files use (the bias through a lambda, `{x+b}'(x mm w)`,
  nudge then derive).
- **`import-images`** — `goodward import-images DIR` reads Fashion-MNIST's
  IDX files into the store (`fashion`, 60000; `fashion_test`, 10000),
  one row a picture: `idx`, `label`, `p0` … `p783` (a gray level 0–255).
  `just fetch-fashion` downloads and unpacks them (MIT licence). Two new
  language words make the extraction one line: `value` on a table gives
  its columns (k's rule: a table *is* its columns), and **`trans`** turns
  a list of rows into its columns — what flip is to a dictionary, trans
  is to a matrix. The idiom, now in the README:
  `x: trans (784#2 _ value (select from fashion where idx<1000))`.
  The three book files lost their local `trans:` definitions to the new
  word; every check still holds (222 conformance, 5 linear, 6 softmax,
  8 iris).
- **The conformance file grew to 222 checks**; the check-file culture now
  covers the runtime behaviour too (the web tests, the timeouts, the parse
  caret), plus whole sections for the columnar `each`, the overhang, and
  dropout.

## How to work here

    devenv shell          # everything needed, nothing installed by hand;
                          # pass commands positionally — `devenv shell -c
                          # "cmd"` runs NOTHING and still exits 0
    just verify           # THE health gate: fmt, lint, build, tests,
                          # conformance, examples, euler — one command
    just repl             # probe the language directly; \s shows steps

The checking culture is the project's spine: every claim becomes a `=>`
line; anything trained or nudged states its tolerance; the differential
pattern (same answer with and without the fast path) is how the planner and
now `mm` are tested.

## The learnables — traps I fell into, so you don't

Every one of these produced a real bug or a wasted hour. They are all the
same few rules wearing different hats.

1. **Everything to the right belongs to the verb.** No precedence, right to
   left. The corollaries that actually bit:
   - `w@0<105` is `w@(0<105)` — a comparison swallowed by an index.
   - `(x-1)#0,90` is `(x-1)#(0,90)` — a take swallowing a join, the same
     rule in a poly-spiral's clothing; the count of the turn list (276,
     not 300) gave it away.
   - `a*b,c` is `a*(b,c)` — a join swallowed by a product.
   - `0|u mm p@2` is `0|(u mm p@2)` — a relu swallowed by a matrix
     product (this was the exact-vs-hand ~900 gap: the loss was a
     different network from the hand pass; parenthesize `(0|u)`).
   - `count t*rand[s;n]` is `count (t*rand)` — a multiplication swallowed
     by `count`. Use `n: count t` first.
   - `count ,/x` is the VALUE `count` joined with the raze of x — `count`
     is itself a lambda and after a noun the `,` takes over. Write
     `count (,/x)`.
   - In a list written with commas, parenthesize anything that is not a
     plain number: `(4%3)` inside `2,4%3,5` or the `4` distributes.
    - After a *word* (itself a lambda value), a comma is dyadic join:
      `max abs ,/x` joins the VALUE `abs` with the raze of x. Bind the
      raze first: `flat: ,/x` then `max abs flat` (this bit during
      iris's gradient cross-check, one hour after being written down
      for `count ,/x`).
    - Broadcasting follows q: a column meets rows of exactly its width
      when the counts differ (`(1 2 3;4 5 6)+(10 20 30)`); when the
      counts are equal the pairs go item by item - a row against a
      scalar - which is NOT what a bias means. An 8-row batch of 8-wide
      rows plus an 8-wide bias is that trap: add a bias through a
      lambda, `{x+b}'rows`. Widths that do not nest keep the length
      error.
2. **`(A,B)` joins; `(A;B)` makes a list.** The reshape-based data assembly
   needs `((2 60) reshape (x-block,y-block))` transposed — the block order
   is row-major, so a flat `[x(60), y(60)]` reshaped (60 2) pairs
   CONSECUTIVE x values and shreds the clusters.
3. **A lambda's value is its LAST statement.** `(...);1+st@1` without
   enclosing parens returns just the seed. Build the state as one
   expression: `((next-th);next-seed)`.
4. **x, y and z belong to the function.** A lambda whose body mentions `z`
   takes three arguments — even when `z` was meant as a local name.
5. **The minus.** After a noun-word, a minus before anything at all
   subtracts: `exp -x` is `exp` less `x` (`type -: function against ints`);
   negate with `exp neg x`. And `1e-12` is not a literal — floats need the
   dot: `1.0e-12`.
6. **Check files: a `#` line is a chapter gate, not a comment.** Definitions
   do not cross it; write running notes with `/ `. A check file also runs
   **one statement a line** — the indented continuation of a script does
   not exist there (the 150×4 iris data had to become one 600-number
   line). And in RUN mode (`goodward run`) `#` lines are code — a check
   file's header will not parse as a script, and `expr => want` lines do
   not parse either.
7. **`#` takes a count on the left; `@` gathers.** `60#x` takes 60; the
   index list goes through `@`: `x@60+til 60`.
8. **Stale-binary discipline.** If a build fails, the old binary still runs
   — and its missing words produce errors that look like language bugs. If
   a probe surprises you, check that the build succeeded BEFORE theorizing.
   (Twice I theorized for ten minutes around a binary that lacked the word
   I was probing.)
9. **Edit-and-build in one message is a race.** The build can read the file
   mid-edit and report errors from a half-applied state. Land the edits,
   then build.
10. **mm's inner dimension is the RIGHT side's ROW COUNT** (`A m×n mm B n×p`
    — check `n` against B's row count, not B's row length). My first
    conformance lines passed because they were square.
11. **Two probes are not a proof.** The first `each` fast path kept the
    whole-column answer when the first and last items agreed; a property
    test found a body where first and last agree and the middle does
    not. A guard that admits a case needs a reason, not a sample: the
    shipped rule is static (what the body may syntactically do to its
    parameter), and the property stays in the suite.
12. **In RUN mode (`goodward run`) a `#` line is code** — it bit twice
    from the same sentence (see 6). Notes in scripts start with `/ `.
13. **A dollar is a dollar in `just`, not a Makefile.** `$$f` in a
    recipe reaches the shell as `$$f`, and bash expands `$$` as its own
    PID: `just fetch-fashion` asked S3 for `…/222125f.gz` and reported
    four 404s that looked like a dead bucket. One dollar: `$f`. (The
    recipe shipped before it was ever run — the 404s the first user
    run produced were the PID, not the network. Run the recipe.)
14. **A serial is assigned on first demand, not at call.** The dual
    counter ticks inside `unsafePerformIO` when the dual's fields are
    first read. A dual the forward pass consumes gets its serial in
    creation order; the routing node of a batched `mm` is only HELD in
    a back edge, so it took its serial at walk time, became the newest
    node in the graph, and was walked first with no gradient — the
    walk's descending-serial order silently trusted demand order. Force
    at birth: `rd \`seq\``. The same trap wears a smaller hat: a debug
    trace written `let _ = unsafePerformIO (hPutStrLn …)` never fires —
    `let _ =` is lazy; force it (`trace \`seq\` result`) or put the print
    in the IO you already run. (That one bit three times in one day.)
15. **Composed verbs carry their shares twice.** `x-y` runs as
    `x+(neg y)`: the `neg` dual carries SNeg and the right side of
    minus carries another; they cancel and gradients flip sign —
    conformance's own descent line climbed instead of falling. With a
    dual present, minus takes its shares directly. The general rule:
    when a verb is *implemented by composing* other verbs, its dual
    path must not also run the composition.
16. **Run mode buffers, and a dead script tells you nothing.** A
    `goodward run` script that fails prints only the error — every
    value it computed is lost. When you need the numbers, check mode
    with deliberately wrong expectations (`expr => 99`) reports what it
    actually gave; or cut the script down until it cannot fail. (I
    stared at empty output three times before learning this.)
17. **Hand derivations are code too — check them the way you check
    code.** In one day the hand backward pass was wrong three ways:
    row sums where column sums were meant (`+/'g` vs `+/'(trans g)`),
    `(A,B)` bundling a bias after matrix rows so `hb@1` was matrix row
    1, and `d/dx(1-x)²` mis-signed as −6 (it is 2x−2 = +6 at 4; the
    walk was right). Every hand formula gets its own probe line the
    moment it is written, and the probe is written by DIFFERENTIATING
    THE TEXT, not by trusting yesterday's derivation.
18. **A lambda that mentions y takes x as well — even when y is the only
    name it means to use.** The parameters are x, y and z up to the
    highest one mentioned, named locals included: `{y-0.01*grad[o;y]}` is
    a function of TWO arguments, and under `/` or `\` it silently took
    the dyadic path and answered nonsense that looked like sense
    (`0.9604 0.9604` — one step, twice). The books' own descent line
    survives because it loops on `x`. The explicit form
    `{[y] y-0.01*grad[o;y]}` is the way out when the loop variable wants
    to be y. Found while writing the Explore page's first experiment;
    the count of a scan is the quickest probe (`count f\\[50;…]`).
19. **Scripts in the head run before `document.body` exists.** `app.js`
    loads in `<head>`; attaching a new `htmx:configRequest` listener with
    `document.body.addEventListener(...)` at top level threw on null and
    stopped the whole file, so every later handler — the `/explore`
    sliders among them — silently never registered. Body listeners belong
    in the existing `DOMContentLoaded` block. WebSpec pins the rule: no
    `document.body.addEventListener` before `DOMContentLoaded`.
20. **A disposed chart instance is still a truthy handle.** `echarts.dispose()`
    tears the canvas out but leaves the old instance object in hand; reusing
    it in `existing || echarts.init(el)` silently blanks the chart. Redraws
    should `resize()`/`clear()` the living instance; if a library instance
    is ever disposed, null it before re-init. Pair that with cancelling old
    render timers per chart id, waiting for the library and a non-zero box,
    and retrying late arrivals — a chart is a race as much as a drawing.
21. **Trace-to-source matching is a separate honest problem.** A step's
    rendered expression is not the source text (spacing and grouping change);
    match token sequences ignoring whitespace and parentheses, prefer the
    rightmost unused occurrence because evaluation runs right to left, and
    leave the span empty rather than pointing at the wrong character.
22. **Charts are claims about geometry and indexing.** Equal units for a
    coordinate path, square cells for a matrix, zero guides for the origin
    when it is in view, and 0-based labels matching the language are not
    polish — they are what makes the picture true. When adding a plot kind,
    write its rules in `docs/design.md` first.
23. **A debounced preview races every run unless the run cancels it.** The
    console's sequence guard was preview-vs-preview only; a slow `/preview`
    from an earlier line could land after a submitted run and replace its
    chart (the six-wave example turning into a single line graph). Cancel
    the timer and bump the sequence on submit too — a run owns the result
    once it is asked for.
24. **Newlines are whitespace to the parser but not to a line splitter.**
    `goodward run` split an unindented closing `)+10` into its own statement
    after joining only indented lines, refusing a formatting that the
    parser itself accepted. A script splitter has to track open `()`, `[]`,
    `{}` and quoted strings (with escapes) before deciding a line starts a
    new statement; keep the first line number for diagnostics.
25. **Signals and returns need the same timestamp.** `1_` drops the first
    element, which shifts a daily mask forward relative to returns; a
    close-known rule must use the leading positions aligned with the next
    day's return, or it quietly earns tomorrow's move from tomorrow's
    close. Review caught same-day lookahead in both Gann Explore
    experiments and the `gann.txt` backtest; WebSpec now pins the causal
    default bars and the checked file uses the leading window.

## Current work

Pending work is not duplicated in this handoff. The one-screen state is
[docs/state.md](state.md); the forward view, parked items and their reasons
are in [docs/roadmap.md](roadmap.md) under **How to pick**, and the
learner-facing list is in [docs/wishlist.md](wishlist.md).

The web learning path lives at `/books` (see above); if you extend it,
every snippet there must be run in WebSpec before it ships — the page
quotes values, and a quoted value is a claim.

## Numbers to keep honest

- Flagship grouped queries 5–10 ms with pushdown (were 114–118 ms; target
  500); text-scan 58–83 ms per million rows (was 1485).
- `/explore` renders shells in ~1.4 ms (median 10 HX requests, body ~19 KB);
  each card then fetches its default from `/explore/experiment/<id>` under
  the session lock: eight are milliseconds and the what-if reads a day of
  the sample auctions (~243 ms), none blocking first paint. Before P13 the
  page itself cost ~255 ms and shipped ~160 KB with all nine results.
- `mm`: 784×128×10 in ~175 ms; 1024-cube in ~4.4 s — the hand-written
  in-language product was ~0.1 s at 100×100, so the native word is the
  difference between "expressible" and "usable".
- Iris: 2000 revisions (17 batches of 8) — the check file (training plus
  the nudge cross-check) was 3.8 s wall before switching training to
  `grad` and is 6.1 s after (same machine, whole file). 15/15 on the
  held-back flowers; hand gradient against the nudge to 0.001. The
  unscaled l2 and the revision-as-pass reading are what make the book's
  alpha bite; with the mean-form loss the same hypers stall at 13/15.
- Softmax-wide: 360×784 by 784×3 forward passes inside a 250-step
  training run, whole check file 0.8 s wall before `grad` and 1.0 s
  after; accuracy 1.0, loss 15.2 → 0.00002. The tiny training files:
  linear 0.04 → 0.05 s, softmax 0.06 → 0.11 s. The test suite runs in
  ~2 minutes with every book file in it (504 examples, 243 conformance,
  22 example, 17 Euler checks as of 27 December). `gann.txt` is 24 checks
  and `boas.txt` is 39; both run in milliseconds.
- Real-pixel Fashion-MNIST files (with `data/goodward.duckdb` imported):
  softmax 600 pictures 2.2 s, 0.78 held-back; MLP 784-16-10 600 pictures
  3.4 s, 0.74 held-back; both check an exact full-width gradient against
  a hand formula to 1e-9.
- Exact slopes: the walk costs about 2–3 times a forward pass,
  independent of parameter count — `exact.txt`'s 67-parameter,
  16-row network gradient (both the exact pass and the severed nudge
  it is compared to) runs inside a 2 s check file. `log` at 1e-7 gives
  10000000.0 exactly.
- The exact-vs-hand question is settled: exact vs nudge holds at 0.001
  on all four parts, and exact vs the fresh hand pass holds at 1.0e-9
  on all four (measured ~1e-13). The former ~900 gap was the loss's
  `0|u mm p@2` parsing as relu-after-product; with `(0|u) mm p@2`, the
  transcription, the hand derivation and the walk agree. `iris.txt`'s
  cross-check stays at 0.001 (a nudge comparison).
- `grad` is exact where the chain holds (the hump landed); the nudge
  remains for severed chains and stays fine under ~300 parameters. The
  rule the books give — derive what they derive, measure what they
  measure — is now one word either way.
- The Euler chain problem: 4.2 s (was 21.8 before the RTS fix).

## Where the research lives

`.firecrawl/` (gitignored) caches the malt docs, the APL\1130 Primer and
the bitsavers listing — and now the microworld research too: the
Papert/Resnick/Victor searches and the two primary pages behind
`docs/microworld.md` (`search-*.json`, `scrape-resnick.json`,
`scrape-victor.json`). The distilled findings — the malt function
inventory, the d2l primitive and data-scale tables, the hand-derived
gradient list — are in `docs/learning-path.md`; the microworld principles
are in `docs/microworld.md`. The teaching material, the puzzle curriculum
and the wrong-turn catalogue are in `docs/teaching.md`.
