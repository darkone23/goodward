# A program, second iteration: what we carry next

Written 26 December 2026, for whoever carries the project next. The first
iteration (`docs/handoff.md` has the record) closed most of the loop:
the Guide is seventeen lessons deep and every lesson is text, the Primer and the
recursion guide make the grammar and the loop shapes explicit, the
companion reader turns the books' files into live checked sections, the
store holds the series table, `goodward lesson` checks a lesson without
the test suite, and Learn has its hint ladder, recap, reset and teacher
mode. At the time of that note the tree was green under `just verify`
(470 tests, 243 conformance checks, 22 example checks, 17 Euler checks).
Since then the latest waves have left the tree at **553 tests** under
`just verify` (the 3 optional Fashion-MNIST tests pass with the data
present), with 483 conformance, 22 example and 17 Euler checks, plus 13
Playwright browser tests under `just browser-test`.

This note is the next forward view, not a promise. The two halves are
unchanged:

- **Pedagogy.** Mathematics is met by building, not by being told
  (Papert). The evaluator is the judge: a lesson's every value is checked
  before it ships, a learner's answer is accepted by value and not by
  text, and the wrong turn is met on purpose, because that is where the
  learning happens.
- **Computation.** The evaluator must be strong enough that nothing we
  teach is a lie — exact where it says exact, fast where it says fast,
  honest about what it severs, and honest about what it keeps.

The loop the project closes is still **read it, run it, check it, keep
it.** The first iteration built the places to read, run and check. The
second asks what lets a learner *keep* a session, a lector take a lesson
into a room without screens, and the machine stay honest everywhere a
lesson says "the machine checks the algebra."

## Language gap review and next stack (31 December)

[`docs/gap-review.md`](gap-review.md) records the fresh review after the
combinator, undo/under, cells and valences waves. The largest remaining
language gaps are structural: high-rank arrays/fills and general
rank/depth (G1), structural Under and fuller inverse coverage (G2), trains
and tacit syntax (G3), and lexical-only scope with namespaces/modules
(G4). The target stack and planner (G5), literate source map (G6) and small
vocabulary gaps (G7) follow with their own checks.

Ordered next stack, each a reviewed wave with a checked companion where
applicable:

1. **G2 — Structural Under and inverse extension (landed 31 December,
   medium).** `docs/structural-under-design.md` fixes the selection and
   placement rules and the extended inverse table; `examples/structural-under.txt`
   is the 45-check companion. See the landing section below.
2. **G1 — Rank/depth/fills design and bounded traversal (landed 1 January,
   large).** `docs/rank-design.md` keeps nested lists/cycling/no fills and
   records the migration list; `atdepth[n;f;x]` (24-check
   `examples/rank-depth.txt`) is the one bounded depth-traversal slice.
   See the landing section below.
3. **G3 — Trains/tacit syntax design first (next, large).** Write
   `docs/train-design.md` choosing a delimiter/form distinct from ordinary
   application, pin 2-train/3-train monadic/dyadic semantics and role
   rules; only then implement with a companion and untouched existing
   parser tests.
4. **G4 — Lexical-only scope and namespaces (large, migration first).**
   Write `docs/scope-design.md` choosing the namespace/module surface and
   lexical-scope migration; protect existing lessons and Primer traps,
   then add a small checked namespace form.
5. **G5 — Target stack and planner (measured).** Choose one C5 chapter
   with stated tolerance/time and one planner pushdown shape at a time,
   with `just bench` before/after numbers and StoreSpec agreement.
6. **G6 — Literate source map (small, next small win).** Add
   `docs/reading-source.md` (module invariants and pinning tests) and
   checked language-companion links without inventing book chapters.
7. **G7 — Parked small vocabulary (only with a consumer).** Select-cells
   `⊏`/non-masks, character affine arithmetic, `sign`/not-match,
   optional-left-argument lambdas, error values, complex value shape.

Current green baseline: **553 tests**, **483 conformance**, 22 example, 17
Euler; `just browser-test` 13 passed.

## Target stack: priorities (27 December)

The project's target is explicit: **Gann-style trading algorithm
exploration**, **Kayser-style harmonic analysis**, **modern deep-learning
fundamentals** through *The Little Learner* and *Dive into Deep Learning*,
on a fast **array + store** foundation that stays reliable on large data.
The third-iteration polish and interface/authoring follow-ups are landed;
what remains is growth in that target stack. Order:

1. **C4 — Performance foundation for the target stack (C4a and C4b landed).**
   C4a landed reproducible target workloads in `just bench` (grouped
   queries, high-cardinality price profile, matrix products, harmonic trig
   sums, Gann backtest over 100 seeds) and optimized `mm`/`reshape`:
   784×128×10 fell from ~214 ms to **3–5 ms** (the quadratic reshape slice
   was most of it), 128×128 to ~1 ms, with EvalSpec and ExactSpec coverage.
   C4b landed group-aggregate pushdown for supported simple keys and
   aggregates in both stores (flagship queries fell from 114/20/116/118 ms
   to **6/5/5/10 ms**), fixed the `MatVec × MatRows` `SOuter` gradient
   shape, normalized external DuckDB nulls and guarded grouped output size,
   and recorded the text-read baseline (58–83 ms per million rows); recorded
   numbers are in `docs/handoff.md`.
2. **Harmonic analysis — Fourier and Kayser (P16 and P17 landed).**
   P16 landed `examples/fourier.txt`: a checked real DFT by pairs (tone and
   transform, inverse/energy, two tones, square wave partials; 34 checks) in
   the companion reader. P17 landed `examples/kayser.txt` (43 checks): the
   overtone series and cents, Kayser's Lambdoma with reciprocal symmetry and
   octave folding, harmonic means and combination tones, just scales,
   tempering and beats, plus the `x-lambdoma` Explore experiment with a
   size knob. Both are demand tests for the pairs convention, not a new
   complex value shape.
3. **Gann-style trading exploration (T2 — landed 27 December).** The checked
   `gann.txt` rules now have two seeded Explore experiments:
   `x-gann-trend` (trend window, start seed, position size) and
   `x-gann-retrace` (retracement fraction, range window, position size).
   Each averages over twelve seeded walks, uses the prior day's signal for
   the next day's return, and charts the rule against the same-day-count
   random control as two bars; defaults and alternates run in WebSpec, the
   default bar values are pinned, and the lines run in worksheet cells.
4. **Deep-learning fundamentals (C5 — next target pillar).** The Little
   Learner and d2l chapters 1–4 and 9 are covered by checked files; once the
   performance foundation lands, widen the real-pixel d2l runs and add the
   next chapters that `mm`/group pushdown unlock (folding the measured
   limits into each companion's stated scope). `examples/iris.txt` stays the
   TLL capstone; exact AD and wider chapters follow measured bottlenecks,
   not guesses.

**Supporting / cross-cutting (latest wave landed 27 December):**
P14 seeded practice variations sits below the target pillars; UI,
motion/touch controls, view transitions, Impeccable product truth,
Playwright browser tests and the first project-wide Ponytail audit fix
wave are now landed supporting infrastructure. Remaining supporting work
stays incremental: design passes with Impeccable, keeping the browser
suite in sync, and re-running the audit after the next pillar. **Parked with
reasons:** a complex value shape (only if P16/P17 demand survives the
pairs test), accounts/multi-user (non-goal), new runtime build
step/dependencies (non-goal), a full generated-practice machine beyond
P14, new chart kinds, and C5's convolutional/wider-d2l frontier until C4
measures the gate.

## Combinator core (31 December)

- **K1/K3/K4 landed.** `docs/combinator-wishlist.md` records the order:
  **K1** first-class combinator values with both valences (`atop`, `over`,
  `before`, `after`, `constant`, `swap`, `valences`), **K3** prelude and
  companion, **K4** `choose` are now landed, with the 48-check
  `examples/combinators.txt`, Primer section 8, Words panel, conformance,
  EvalSpec and dual-severing checks. **K2** landed two-body
  lambdas `{mono || dyad}`; **K7** undo/under landed as the explicit
  inverse table plus computational Under (structural Under and fixed
  combinator inverses then landed in G2); **K5** landed its monadic `cells`
  slice (general rank/depth/fills
  deferred); **K6** trains/tacit and **K8** lexical-only scope/namespaces
  remain the larger design steps. The 31 December gap review above turns
  these into G1–G7 with a next stack.
- **Checks.** `just verify` is green at **543 tests** (3 pending without
  Fashion-MNIST), 423 conformance, 22 example, 17 Euler; `just browser-test`
  stays 13 passed.

## Rank/depth decision and G1 traversal (1 January 2027)

- **Design.** `docs/rank-design.md` keeps the nested-list model: typed
  vectors, ragged lists, dictionaries and tables; no shape metadata, fill
  elements or rank-N syntax. Cycling take and exact-product reshape stay;
  the migration list for a future high-rank/fill redesign is recorded.
- **Word.** `atdepth[n;f;x]` applies `f` at a non-negative nesting level of
  vectors, lists and dictionaries (depth 0 whole value, depth 1 direct
  items; dictionary keys fixed). Ragged/early-ending branches stay
  unchanged; tables are refused below depth 0; non-function operands are
  constants; gathering is `mkList`; errors are rank/length/type; a dual
  severs under `atdepth`.
- **Checks.** `examples/rank-depth.txt` (24 checks), conformance (483),
  EvalSpec, Primer section 10, Words panel, README, `docs/design.md`,
  heritage prose and state/roadmap docs. `just verify` is green at **553
  tests** (0 failures), 483 conformance, 22 example, 17 Euler;
  `just browser-test` stays 13 passed.

## Structural Under and inverse extension G2 (31 December)

- **Design.** `docs/structural-under-design.md` pins the two readings of
  `under` (structural selector vs computational inverse), the selector
  placement table and shape/type rules, and the extended inverse table.
- **Words.** `under` now places selected results back for `first`/`@`,
  `last`, `after[@;i]`, index vectors/masks via `after[@; &mask]`,
  take/drop slices via `before[n;#]`/`before[n;_]`, and table columns via
  `after[@;"col"]`; vectors, lists and tables check range, uniqueness,
  length and type, and take past the end is refused rather than cycling.
  `undo` gains fixed `before[n;rotate]`, translation/scaling via
  `before`/`after` with `+`/`*`, and fixed-base `before[b;xexp]`/
  `before[b;xlog]`; lossy or ambiguous forms still fail `nyi`.
- **Checks.** `examples/structural-under.txt` (45 checks), conformance,
  EvalSpec, Primer section 9, Words panel, README and design docs; dual
  severing is still named under `under`, and repeated severances now count
  each time (closed IO actions replaced shared pure ones).
- **Checks.** `just verify` is green at **548 tests** (3 pending without
  Fashion-MNIST), 460 conformance, 22 example, 17 Euler; `just browser-test`
  stays 13 passed.

## Undo/Under K7 (31 December)

- **Explicit inverses and computational Under.** `docs/undo-under-design.md`
  records the inverse table (`-`/`neg`, `%`, `exp`/`log`, `sqrt`/`{x*x}`,
  `|`/`reverse`, `trans`, `identity`/`{x}`), `undo[f;x]`, monadic/dyadic
  computational `under`, `nyi` for unlisted functions and dual severing.
  Structural Under and general inversion stay deferred. The checked
  companion is `examples/undo-under.txt` (36 checks), with Primer section 9,
  Words panel, conformance, EvalSpec, README and design docs updated.
- **Checks.** `just verify` is green at **543 tests** (3 pending without
  Fashion-MNIST), 423 conformance, 22 example, 17 Euler; `just browser-test`
  stays 13 passed.

## Cells K5 slice (31 December)

- **Major cells on nested lists.** `cell` design in `docs/cells-design.md`
  gives cells of vectors (atoms), lists (top-level items, ragged allowed) and
  tables (row dictionaries as `t@i`), with atoms/dictionaries rejected and
  one argument only. `cells[f]` is a function value (constant operands
  allowed), reaches table rows, ticks deadlines, and severs duals under
  `cells`; general rank/depth modifiers, fills and true high-rank arrays stay
  deferred. `examples/cells.txt` (18 checks), Primer section 10, Words panel,
  conformance, EvalSpec and design docs cover it.
- **Checks.** `just verify` is green at **543 tests** (3 pending without
  Fashion-MNIST), 423 conformance, 22 example, 17 Euler; `just browser-test`
  stays 13 passed.

## Two-body lambdas K2 (31 December)

- **Syntax.** `{mono || dyad}` parses to `valences[{mono};{dyad}]`, with
  one parameter required on the monadic body and two on the dyadic body;
  explicit parameter lists and `;` statements work in both halves. `||` is
  only a delimiter at the top level of the first half, leaving verbs,
  strings and fixed-arity lambdas unchanged. `docs/valences-design.md`
  records the decision; `examples/valences.txt` (14 checks), ParseSpec,
  EvalSpec, conformance, Primer section 8, Words panel and README cover it.
- **Checks.** `just verify` is green at **543 tests** (3 pending without
  Fashion-MNIST), 423 conformance, 22 example, 17 Euler; `just browser-test`
  stays 13 passed.

## Parity design round (31 December)

- **Design.** `docs/parity-design.md` chooses the first post-audit slice:
  indices/replicate, outer product, and assert/catch, kept k/q-shaped and
  checked; high-rank arrays/fills, trains, namespaces, undo/under remain
  deferred with stated reasons.
- **Landed words.** `&` on non-negative counts gives repeated indices;
  `counts replicate x` repeats items/rows (`gatherValue` path, shared
  budget, length/type errors); `outer[f;x;y]` is the APL/BQN table keeping
  atom rank and refusing tables/dicts; `assert` raises a new `assert` error
  kind (returns its argument when truthy); `catch[f;x;fallback]` restores
  session bindings on failure and returns/calls the fallback with error
  text. Primer, Words panel, `spec/conformance.txt`, EvalSpec and the
  heritage companion cover the rules.
- **Checks.** `just verify` is green at **518 tests** (3 pending without
  Fashion-MNIST), 309 conformance, 22 example, 17 Euler; `just browser-test`
  stays 13 passed.

## BQN/APL heritage audit (31 December)

- **Audit and literate companion.** `docs/audit-bqn-apl.md` compares
  Goodward with BQN's syntax/types/primitives/leading-axis/fill/train
  documentation and the Computer History Museum's APL source article, and
  ranks the gaps: high-rank arrays/fills and trains/namespaces are the
  large deferred ones; small structural words and error handling are the
  near ones. `examples/heritage.txt` (36 checks) is the checked literate
  comparison and names the gaps in prose; ScriptSpec runs it.
- **Structure words.** `rotate` turns vectors/lists/table rows both ways,
  `windows` gives overlapping runs (empty when too wide), and `ceiling`
  rounds up as the prelude `{-_ -x}`. They are taught in the Primer and
  Words panel, defined in `spec/conformance.txt`, and pinned by EvalSpec;
  the duplicate `cor` glossary row is gone.
- **Checks.** `just verify` is green at **511 tests** (3 pending without
  Fashion-MNIST), 264 conformance, 22 example, 17 Euler; `just browser-test`
  stays 13 passed. (Superseded by the parity design round counts above.)

## Latest landed wave: explanations, chart tooltips and textbook (29 December)

- **Expression explainer.** Every result now carries phrase cards and a
  vendored offline MathJax TeX→SVG rendering; long statements and nested
  expressions are formatted into aligned multi-line display blocks with a
  folded TeX source, and clicking a phrase marks the source. The vendored
  asset is pinned by SHA-384 with its licence; no CDN or runtime build step.
- **Chart tooltips.** Line, bar and path tooltips use the chart's own axis
  names and show the index/order beside the value with escaped labels.
- **The textbook.** `/textbook` arranges all checked console examples into
  chapters with mathematics and a scratch-session *Run & explain* that opens
  the result, chart, explanation and steps in place.
- **Checks.** `just verify` **506 tests** (3 pending without Fashion-MNIST),
  243 conformance, 22 example, 17 Euler; `just browser-test` **13 passed**.
  (Superseded by the 31 December heritage audit counts above.)

## Latest landed wave: T2 Gann-style trading shelf (27 December)

- **Two seeded strategy experiments on Explore.** `x-gann-trend` (trend
  window, start seed, position size) and `x-gann-retrace` (retracement
  fraction, range window, position size) turn the checked `gann.txt`
  backtest into knobs. Each averages a compounded return over twelve seeded
  walks using the prior day's signal for the next day's return (no
  lookahead), and compares the rule with a same-day-count random control on
  the same walk as a two-bar result; every line stays in the fresh
  experiment session and runs unchanged in worksheet cells.
- **Checks.** Every experiment default and the new alternates run in
  WebSpec; the worksheet bar test checks both shelf lines; `just verify`
  **504 tests** (3 pending without Fashion-MNIST), 243 conformance, 22
  example, 17 Euler; `just browser-test` 12 passed.

## Latest landed wave: C4b group pushdown and mm gradient (27 December)

- **Group-aggregate pushdown.** A `select` whose where clauses are all
  pushed, whose keys are bare columns and whose values are supported simple
  aggregates (`sum`, `avg`, `min`, `max`, `count`/`#`) now groups and
  aggregates in DuckDB (both the SQL and memory stores keep the evaluator's
  null, empty-table, type and key-order rules). Flagship grouped queries in
  `just bench` fell from 114/20/116/118 ms to **6/5/5/10 ms**; complex
  aggregates and expressions stay in Haskell, and property tests compare
  both paths nulls included. `explain` shows the pushed aggregate plan.
- **`MatVec × MatRows` dual shape.** `SOuter ... False` now puts the
  gradient on the right as a row and the other factor on the left as a
  column; row-vector `mm` matrix exact gradients and both-side dual checks
  are in `ExactSpec` (previously the shape errored with `length mm`).
- **Checks.** Text reads measured at 58–83 ms per million rows in
  StoreSpec; `just verify` **504 tests** (3 pending without Fashion-MNIST),
  243 conformance, 22 example, 17 Euler; `just browser-test` 12 passed.

## Latest landed wave: motion, audit and tooling (27 December)

This wave stayed out of the evaluator's math and strengthened the
interface, confidence and project hygiene around it:

- **Motion and touch controls.** Shared result swaps preserve living
  charts, focus and active scrub rows; numeric changes tween/flash;
  view navigation crossfades while result swaps and reduced motion opt
  out; focus mode gets `inert` and a Tab trap. Scrub chips gain span-based
  rewriting, exact resets (tiny decimals/exponents), and a slider/number/
  nudge/Fine/Reset panel; Explore knobs gain styled ranges, endpoints,
  reset, presets and one-in-flight coalescing.
- **Ponytail audit fixes.** Language words win in verb position over
  same-named columns; moving windows keep large Int64 values exact;
  conformance splits `=>` outside quoted strings; sample tables compare
  schema types; save errors propagate; slow `Each` ticks deadlines; CLI
  errors are concise and unknown commands exit non-zero; result column
  names stay unique. Web fixes: worksheet targets, scoped companion chart
  ids, chart kind/stale-listener guards, preview cancellation, focus
  restoration, focus-mode inertness, fetch status handling and worksheet
  save notices.
- **Impeccable and Playwright.** Impeccable project skill/command,
  `PRODUCT.md` and `docs/impeccable.md` are installed; `doctor` is clean
  and detector finds nothing on changed UI assets (OpenCode hook is manual
  detector). `test/browser/` has 12 Playwright tests; devenv supplies Node
  and `PLAYWRIGHT_BROWSERS_PATH` from nixpkgs' Playwright Chromium
  (`@playwright/test@1.65.2`), with `just browser-test` outside
  `just verify`.
- **Checks.** `just verify` **504 tests** (3 pending without
  Fashion-MNIST), 243 conformance, 22 example, 17 Euler; `just browser-test`
  **12 passed**.

## What landed from the first program

- **Guide, ten deep, all in text.** Lessons 1–6 migrated from `Web.Guide`
  to six files; lessons 7–10 are `series.txt`, `functions.txt`,
  `derivatives.txt`, `sine.txt`. Every frame is checked by the every-frame
  WebSpec loop; `goodward lesson FILE` checks any lesson file alone.
- **Two reference guides.** `/primer` (grammar, combining rules, traps) and
  `/recursion` (SICP/Scheme-shaped recursion translated to `/`, `\`, `?`,
  `@`, pairs and folds), every example a console link and checked by value,
  every trap tested both ways.
- **The series table.** `sequences` (name, idx, value) seeded by the
  language's own one-liners, 325 rows, `just reset-data`, and the Number
  sequences Learn chapter (puzzles 46–51).
- **The author's tool.** `goodward lesson FILE`; reusable checker in
  `Web.LessonFile`; 13 ScriptSpec examples.
- **The companion reader.** `/companion/<file>/<section>` for the nine
  chapter-map companion files; prose, ordered definitions, editable check
  cells against the file's own `=>` values; Books links every map row and
  lists all nine files. WebSpec cross-checks every cell against the files
  and runs the Books → section → check round trip.
- **Learn polish.** `pzHint2` second hint on the second miss; chapter recap
  with `chapterWords` and an ungraded variation; `Reset progress` clearing
  only `_progress`; `?teacher=1` holding the answer behind Reveal answer.
- **Charts.** Path charts name their axes `x` and `y`, add a subtle grid and
  a step-index tooltip, and mark **start** and **end** so a symmetric
  descent's diagonal reads as a walk.

Pointers: `docs/handoff.md` (state and learnables), `docs/teaching.md`
(how to teach with it), `docs/wishlist.md` (the original didactic list,
with a new next-iteration section), `docs/microworld.md` (Explore design).

## A fresh pair of eyes: what I would carry next (third iteration, 26 December)

Having spent the last landings inside the evaluator, the chart layer, the
lesson files and the test suite, here is my own read of the project. It is
not a replacement for the second iteration; it is what I would do next
with it.

**What is strong.** The core habit is right and rare: every quoted value is
a claim, every teaching surface is checked by the same evaluator, and the
lesson-file format makes content cheap without making it sloppy. The "no
new build step" discipline is holding; the page is one server-rendered
surface plus one JS file. The evaluator is honest about its slope limits,
and the charts now say what they claim (named axes, one unit per path,
square cells, zero guides, visible colour scales).

**What I would worry about.** Breadth has begun to outrun orientation.
There are nine top-level destinations, seventeen Guide lessons, fifty-one
puzzles, eleven companion files, nine experiments, reference pages and a
lector page; a newcomer has no single answer to "what do I do first?".
Second, the page still depends on five CDN assets for its styling, htmx
and every chart: a tailnet or classroom without the public internet is an
unstyled dead page. Third, `/explore` computes every experiment at its
default on every request under the session lock (~250 ms now, growing with
each card). Fourth, the temptation of C2 is to add a complex value shape
before there is a second demand for it; the pairs convention already
carried two lessons and a picture. And `docs/handoff.md` is becoming a
chronicle longer than a newcomer can read; the state should be separable
from the archaeology.

**The order I would take.**

1. **C2b — Boas chapter 1, still by pairs (landed 26 December).** The
   phase-2 conversation is decided: stay with pairs for this iteration.
   `boas.txt`'s opening chapter is written with the already-checked pair
   words plus `cpow`, `cdiv` and `euler` built from them — addition,
   multiplication, `i` squared, powers, conjugate, modulus, division,
   Euler's identity, polar form, De Moivre and the cube roots of unity,
   all checked at 1e-9. A value shape would touch `Value`, parsing, tables,
   printing, charts, `grad` and the exact-chain audit for one chapter and a
   lesson; it waits for a second concrete demand (complex tables, complex
   plotting, a Fourier companion). Writing the chapter in pairs was not
   painful enough to pay that cost.
2. **P10 — A way in: the room's map (landed 26 December).** One calm
   orientation block now sits in the places a reader actually lands (the
   console empty state and Quick start): three routes — *learn the
   language* (Guide), *practise* (Learn), *use it on a book* (Books) —
   each with its one-line promise, current progress from the existing
   tables, and the next step. The nav is left as it is; the map answers
   "where am I and what next?" without accounts. WebSpec follows every
   route, checks the progress counts and next steps on both surfaces, and
   proves the console session is untouched. Details in the P10 section
   below.
3. **P11 — One book chapter walked as Guide frames (landed 26 December).**
   Lesson 15, **The loss, beside The Little Learner**, walks that book's
   loss chapter in six frames and links to `learner.txt §3` in the
   companion reader. The lesson-file format gained an optional lesson
   `companion: file.txt §N` field; the Guide renders it as a link (and the
   printed sheet names it). Every frame is checked by the every-frame loop,
   `goodward lesson FILE` passes, and WebSpec resolves and follows every
   lesson's companion link. Details in the P11 section below.
4. **P12 — The two missing lesson subjects (landed 26 December).**
   Lesson 16, **Reading a chart**, teaches axes, bars from zero, the zero
   guide, start/end paths with one unit, the turtle path, square
   zero-labelled grid cells with a colour scale, and stacked waves;
   lesson 17, **Groups and joins**, teaches `group`, `select ... by`, and
   `lj` on the sample tables. `goodward lesson` now seeds the sample tables
   so a lesson can query them. WebSpec pins both lessons' frames and the
   chart lesson's kinds and axis names. Details in the P12 section below.
5. **T1 — Work without the network (landed 26 December).** The four pinned
   libraries are vendored under `assets/vendor/` (exact CDN bytes, licences
   and provenance recorded), embedded in the binary, served locally at
   `/assets/vendor/...` with their sha384 integrity pins, and the CSP no
   longer names any CDN host. WebSpec checks local paths, hashes, exact
   bytes/content types/cache headers, no CDN hosts and token-gated asset
   access; a headless browser with all non-local requests blocked still
   loaded styles, htmx, Alpine, ECharts and drew a chart. Details in the T1
   section below.
6. **P13 — Keep Explore light (landed 26 December).** `/explore` renders
   experiment shells only; each card loads its default from its own scoped
   `GET /explore/experiment/<id>` request. The page fell from ~255 ms to
   ~1.4 ms (160 KB to 19 KB) with per-card defaults loading independently;
   knob moves abort/drop waiting defaults, and worksheet behavior is
   unchanged. WebSpec pins the shell contract, every default endpoint and
   the lazy-load race/retry hooks. Details in the P13 section below.
7. **Then, once the room is easier to enter:** seeded practice variations
   (P14, supporting the target stack above), the
   measured perf tail (C4/C5), and a complex value shape only if
   Boas/Fourier actually asks for it. Until then I would not add another
   surface or chart kind.

**Deliberately not (third iteration).** No complex value shape or literal
syntax before a second demand; no new top-level pages for this iteration —
the room's map is the orientation; no new chart kinds — the existing ones
are now taught in lesson 16; no accounts; no generated-practice machine
yet — P14's first slice is the next item above, once its loop is proven a
full generated-practice machine still waits.

### T1. Work without the network (landed 26 December)

The four pinned browser libraries are now vendored under `assets/vendor/`
and embedded in the binary, so the page needs no public CDN:

- **Assets.** `litewind-2.0.1.css` (1,174,346 bytes, MIT/Tailwind 4.1.10),
  `htmx-2.0.4.min.js` (50,917, 0BSD), `alpine-3.14.9.min.js` (44,758, MIT),
  `echarts-6.1.0.min.js` (1,121,883, Apache-2.0): 2,451,904 bytes (~2.34
  MiB) total, downloaded verbatim from the pinned URLs and matching the
  existing sha384 pins byte-for-byte. Licences and `assets/vendor/README.md`
  record provenance, sizes, hashes and how to move a pin.
- **Serving.** `Web.Assets` holds an `Asset` record (path, version, sha384
  integrity, embedded bytes) for each; `Pages.page` links local
  `/assets/vendor/...` paths with the same `integrity` attributes (and no
  `crossorigin`, so the token cookie is sent); `Server` adds local vendor
  routes with the existing content types/cache/security headers; the CSP
  drops both CDN hosts. `goodward.cabal` lists every vendor file for Nix
  packaging.
- **Checks.** WebSpec pins the four local paths and four sha384 hashes,
  asserts no CDN host or `https://cdn.`/`crossorigin=` appears, checks the
  CSP names no CDN, smoke-tests every route's status, content type,
  `Cache-Control: no-store`, exact size/bytes and content marker, and checks
  a cookie-gated request fetches a vendored asset. A Playwright run with
  every non-local request aborted still had `htmx`, `Alpine`, `echarts` and
  a drawn chart. `just verify` is green at **457 tests** (243 conformance,
  22 example, 17 Euler).

### P13. Keep Explore light (landed 26 December)

`/explore` now paints immediately and loads each experiment's default
separately:

- **Shells first.** `Explore.exploreView` renders all nine experiment cards
  with knobs, default line and a scoped result panel
  (`result-panel-<id>`) carrying `hx-get="/explore/experiment/<id>"`,
  `hx-trigger="load"`, target itself and a quiet "loading the default…"
  note. The `/explore` server route now only reads the session's sheet id
  and saved cells under the lock — no experiment evaluation.
- **Per-card defaults.** New `GET /explore/experiment/:id` resolves the
  experiment, runs `fillKnobs` fresh under the one lock and returns the
  existing scoped result fragment (`renderResultScopedWithNotes (xId x)`);
  unknown ids are 404. The page request median fell from **~255 ms to
  ~1.4 ms** (HX body 159,795 B → 19,226 B); eight defaults are
  milliseconds and the auction what-if is ~243 ms, none blocking first
  paint.
- **No lazy/knob race.** `app.js` marks a card `_knobMoved` on knob input,
  aborts a waiting default with `htmx:abort`, and `htmx:beforeSwap` drops a
  late default swap; a failed waiting default retries quietly three times
  with backoff before the toast. Existing knob throttling, sequence guard,
  living-chart animation and reduced motion are preserved.
- **Checks.** WebSpec pins all shells, defaults/lines, scoped panel targets
  and hx attributes; asserts `/explore` contains no precomputed
  scopes/charts/chart-data; checks every default endpoint's scoped result,
  chart, render call and 404; keeps default/alternate evaluation and every
  worksheet test; pins the lazy-load JS/CSS hooks. `just verify` is green
  at **460 tests** (243 conformance, 22 example, 17 Euler).

## From using the console (26 December)

### P15. Readable formatting, multiline included (scripts landed 26 December; check files and lesson fields landed 27 December)

The parser already treats newlines as whitespace, so spread-out expressions
such as `(\n (1 2 3);\n (4 5 6)\n)+10` run in the console and
`goodward -e`; `ParseSpec` now pins that exact shape. The script splitter
was the gap: `Array.Script.statements` continued indented lines but split
an unindented closing line into a new statement. It now tracks unclosed
`()`, `[]`, `{}` and double-quoted strings (ignoring delimiters in strings
and escaped quotes), joining lines wherever indentation puts them while
keeping the statement's first line for diagnostics; blank and comment lines
inside an open delimiter are skipped. ScriptSpec adds statement and run
cases (the exact example, nested delimiters, quoted brackets, skipped
blank/comment lines and failure line numbers).

The follow-up landed 27 December: a shared `Array.Script.logicalLines` /
`LineRole` helper applies the same continuation rule to check files
(`goodward check`, `spec/conformance.txt` and the examples) and the
companion reader, preserving `#` gates, prose and notes, and keeping the
logical item's first line for failures and timings; lesson files apply it
to `open:`, `want:` and `answer:`. ScriptSpec covers wrapped conformance
lines, companion cells and lesson fields. *Checks:* exact formatting,
nested/quoted delimiters, `RunScript` output/line numbers, and the new
wrapped check/companion/lesson cases; Primer and design note the rule.

### U1. The console as a HUD, examples one at a time (first slice landed 26 December)

`Web.Pages.consoleView` now reads as a compact instrument rather than a
long document: the form is a dense panel, the result is a bounded
`.result-hud` whose `.hud-body` scrolls internally (charts keep their
height, print un-bounds the result and hides the side dock), and the side
column is a sticky tabbed dock — Examples, History, Glyphs, Words — with
one panel visible and keyboard-navigable tabs (arrow/Home/End). Examples
are a one-at-a-time picker: a subject `<select>`, previous/next buttons
with disabled ends, a count, and one active `data-expr` button showing its
label and source; the full catalogue rides in a safe JSON script and
`app.js` swaps the active example in place, so clicking still fills and
runs the console exactly as before. History stays out-of-band-swappable
inside its hidden tab. WebSpec pins the bounded HUD, four tabs/tabpanels,
three initially hidden panels, the single rendered example item and
catalogue data, the picker controls, history OOB swap and the JS/CSS hooks;
Playwright review confirmed the dock switching and example stepping/run.
Original wish/wider direction: stop the data flowing over a huge page; a
compact console/HUD system with bounded results, dense panels, and examples
one at a time. *HUD passes landed 27 December:* result Focus/Compact
controls, mobile dock polish, and print handling; see the follow-up below.
*Checks:* every example still runs; htmx preview, charts, steps, scrubs and
session isolation stay intact.

### U1 follow-up: the interface system, visible tools and HUD controls (landed 26–27 December)

The half-built HUD pass became a small reusable design system: new
`Web.UI` module and `gw-*` component styles in `app.css` / tokens in
`theme.css`, used by Console, Explore, Glossary, Learn, Guide and the
companion reader. The grouped header makes every surface visible by purpose
(Work / Learn / Reference) with `aria-current`; the room map now names
Explore alongside Guide, Learn and Books and adds tile links for Primer,
Recursion and Tables. The console side dock drops hidden tabs for a visible
stack of Examples (subject chips, one active runnable line), History,
Glyphs and Words with counts and bounded scrolls. Explore gets a page
header, experiment index, two-column cards and a worksheet toolbar/cell
patterns. WebSpec pins the components, tokens, visible panels and Explore
index. The HUD follow-up landed 27 December: the result header gained
Focus (viewport-inset, Escape exits) and Compact (tighter table rows)
buttons; small screens tighten dock bounds/spacing and wrap the header
controls; print resets focus mode and hides the controls. WebSpec pins the
markup, JS hooks, CSS classes and mobile/print rules; `just verify` is
green at 470 tests.

## The computation program

### C1. The exact-chain audit (landed 26 December; the highest leverage; first)

**Landed.** `docs/design.md`'s **The exact-chain audit** table classifies
every verb the differentiating companion files use and every slope word
(exact / detached / severed / plain, with the share named), and
`test/ExactSpec.hs` proves it against the live evaluator: it scans the
seven differentiating files to require every verb is named, runs a small
checked expression per row, compares exact slopes with known values or
the nudge, observes the per-verb sever counter, and requires the quiet
coaching note whenever `grad` falls back. The audit found and fixed two
real bugs — `xlog`'s shares had base and argument mixed up, and monadic
`@`/`first` returned a dual unchanged instead of taking its first item —
and added the fallback note naming the severing verb ("measured each
number by nudging ... finite-difference estimate") to every result
surface. The original brief follows.

`grad` is exact where the chain holds and falls back to the nudge where
it severs — and the fallback is fine under a few hundred parameters. The
audit is still the most defensible next piece of computation: every
lesson that says "the machine checks the algebra" should be able to say
it about every verb it touches.

Deliverables:

- Walk every verb the books differentiate — the arithmetic, `exp`, `log`,
  `sqrt`, the trig words, `mm`, `trans`, `sum`, `avg`, indexing, `#`, and
  the rest that appear in the companion files — and write the table in
  `docs/design.md`: **verb by verb, exact or severed, with the reason.**
  Mark where the share lives (`SMul`, `SExp`-equivalent if added, `STrans`
  and so on) or where `severR` counts it.
- A checked run that proves the table describes the live evaluator: for
  each verb a small expression whose exact slope is compared with a
  known value or with the nudge, and the count of severances is observed
  (not just asserted in prose).
- Where a learner can meet a severance, a coach line says what happened
  honestly and what the nudge measured; the error/advice stays one honest
  sentence, not a warning banner.
- Keep the companion files' hand-formula cross-checks at 1e-9; keep
  `examples/exact.txt` and the book files green.

**Checks.** The table names every verb used in the differentiating files
(`exact.txt`, `learner.txt`, `linear.txt`, `softmax.txt`, `softmax-wide.txt`,
`mlp.txt`, `iris.txt`); each severance is counted; every learner-facing
severance is coached; hand-formula cross-checks stay at 1e-9.

### C4/C5. The measured tail (unchanged)

- **C4. The perf list (measured).** Group-aggregate pushdown for
  high-cardinality keys; text-read micro-optimizations. The flagship query
  is ~150 ms against a 500 ms target — this is the tail, not the fire.
  Measure before touching.
- **C5. Wider d2l chapters (measured).** The real-pixel files cover
  chapters 3–4 at 600 pictures. Fuller Fashion-MNIST runs and the
  convolutional chapters wait on the pushdown and on `mm`'s next step —
  measured, then widened.

## The pedagogy program

### P6. Paper, second slice: the printed workbook (landed 26 December)

**Landed.** `Web.Print` renders a Guide lesson or companion section from
the same parsed source: a student copy with writing space (no answers)
and an answer key that differs only by revealing each check's value,
routed at `/print/guide/:lesson[/answers]` and
`/print/companion/:file/:section[/answers]` and linked from the live
pages; printed reference booklets at `/print/primer` and
`/print/recursion`, with `@media print` hiding links and making the
writing space deliberate. WebSpec checks every printed frame/cell value
against its source and the student/key difference. Original brief:

The print stylesheet exists and the prose pages print; the export is the
form that turns it into something a room without screens can work from.

Deliverables:

- A printable view of a Guide lesson or a companion section: prose beside
  space to write, each check line with its blank (not its answer) on the
  student copy, and an answer key variant for the lector. Route it from
  the Guide and the companion section page (`Print this lesson` /
  `Print this section`), and use the same source text so a printed value
  cannot drift from the checked file.
- A one-page lector's guide can follow if a teacher asks for it; keep it
  server-rendered with no new dependency and no JS required to print.
- A printed reference primer / recursion guide booklet (they are already
  prose pages; check they print cleanly and look deliberate on paper).

**Checks.** The printed page's quoted values are exactly the frame/cell
values in the source (WebSpec checks every one); student and answer-key
variants differ only by the revealed answers; the print view works with
JavaScript off; `just verify` stays green.

### P8. The lector's page (landed 26 December; wishlist item 12's next slice)

**Landed.** `/teach` (`Web.Teach`), linked quietly from the footer, shows
puzzle solved/tried/tries counts, Guide checkable frames checked, saved
worksheet sheets with cell counts and the current sheet id, and recent
console history, with separate forms calling `resetProgress`,
`resetGuideProgress` and `resetAllSheets` (clearing only their own area,
never the sample tables) and links to the printed reference booklet and
companion index. WebSpec checks the counts, each reset in isolation, and
that the page leaves the console session untouched. Original brief:

A local, single-user page for the person teaching: one place to see where
the learner is and to start a clean session, without turning the project
into accounts.

Deliverables:

- A new page (say `/teach`, linked quietly from Learn or the footer)
  showing: puzzle progress (`_progress`: solved, tries), Guide progress
  (`_guide_progress`: solved frames), worksheet sheets (once C3 is in;
  before that the number of kept sheets and the note that sources do not
  yet survive), and the current console session's recent history.
- Separate, clearly-labelled reset controls that call the existing
  `resetProgress`, `resetGuideProgress`, and the future sheet reset —
  each clearing only its own state. The sample tables are never touched.
- Links to the printed workbook (P6) and the companion index, so a lector
  can assemble a session on paper or screen. No accounts, no network
  sessions, no password; the token gate and tailnet rule are unchanged.

**Checks.** WebSpec creates progress in each area, calls each reset in
isolation, and asserts every other area and the sample tables survive;
the page lists solved counts accurately; `Run` state on the page does not
pollute the console session.

### P12. Reading a chart and groups and joins (landed 26 December)

**Landed.** Two new Guide lessons, both checked by the every-frame loop and
`goodward lesson FILE`:

- **Lesson 16, Reading a chart** (`examples/guide/reading-a-chart.txt`,
  7 frames) teaches the chart grammar: named `index`/`value` axes and
  labelled `day`/`sales` bars from zero; a line crossing zero with its
  dashed zero guide; a descent path with one unit and marked start/end
  (task: 10 steps to 40); a turtle square (task from a triangle); square
  zero-labelled grid cells with a colour legend (task: 2x3 grid); and
  stacked waves (task: 2 harmonics to 3). WebSpec checks every frame's
  answer and the chart kinds and axis names the lesson claims.
- **Lesson 17, Groups and joins** (`examples/guide/groups-and-joins.txt`,
  6 frames) teaches `group` and `count'group` on a vector; `select ... by`
  on `syms`; filtered grouped aggregates (`wins`, `n`) on one day of
  `auctions`; `lj` adding `sector` from `syms` to a day of ALFA `trades`;
  a left join keeping all 20 `syms` rows with 18 null `sold` cells; and a
  mayfail task where adding `lj syms` turns a missing-column failure into
  the five sector totals.
- **`goodward lesson` seeds the sample tables.** The author's tool now
  seeds `trades`, `syms`, `auctions` and `sequences` in its in-memory
  store so lesson files can query them; ScriptSpec checks both new files
  through `checkLessons` and the every-frame loop runs them on `sampleApp`.
  The room's map now reads `0 of 91 checked` (was 78), and the Guide
  holds 17 lessons and 101 frames. `just verify` is green at **443 tests**
  (243 conformance, 22 example, 17 Euler). Original brief:

**Reading a chart** (what an axis says, units, zero/origin, start and end,
square cells, colour scale — now that the charts have a stated grammar)
and **groups and joins** (the query surface after the filtered select).
Both are gaps a learner meets immediately after the existing six
introductory lessons; the format and checks are free. *Checks:* every
frame and its want checked by the evaluator; every chart claim matches the
spec; frame values checked against the sample tables.

### P11. One book chapter walked as Guide frames (landed 26 December)

**Landed.** Lesson 15, `examples/guide/the-loss.txt`, **The loss, beside
The Little Learner**, walks *The Little Learner*'s loss chapter in six
frames: a line's guesses (`2.5 1.5 4.5 3.5`), the errors it makes
(`-0.7 -0.3 -0.3 -0.2`), their squares (`0.49 0.09 0.09 0.04`), the loss
in one number (`obj 1.0 0.5` = 0.71), a worse guess (`obj 0 0.0` =
33.21), and a task lowering the height to 0.3 so the loss falls to 0.27.
The lesson-file format gained an optional lesson-level
`companion: file.txt §N` field parsed into `RawLesson.rlCompanion` /
`Lesson.leCompanion`; the Guide renders it as a link to the companion
reader section, and the
printed sheet names the section. WebSpec pins the shipped lesson files
(17 lessons after P12), the every-frame loop and `goodward lesson FILE`
check every frame, and a new WebSpec example resolves every lesson's
companion field through `companionSectionFor`, finds the link on the Guide
frame page and follows it to 200. The room's map now counts `0 of 91
checked` (was 72 at P10). Original brief:

Take one short chapter — TLL's loss/slope or d2l's linear-regression
chapter — and make a Guide lesson that walks its ideas as frames, linking
to the companion reader for the long file. This is the real bridge between
the books' primary text and the interactive machine, and it tests whether
the frame format fits book material before copying more of it.

**Checks.** Every frame checked by the every-frame loop; companion links
resolve; `goodward lesson FILE` passes.

### P10. A way in: the room's map (landed 26 December)

**Landed.** `Web.Pages` gains one `waysIn` block shown in the console's
empty state and at the top of Quick start. Its three routes each carry a
promise, progress and a next step: **Learn the language / Guide** (`0 of
91 checked`, the first unsolved checkable frame, start or pick up), **Practise
/ Learn** (`0 of 51 solved`, the first open unsolved puzzle whose chapter's
tables are present, start or continue, with an open-the-chapters
fallback), and **Use it on a book / Books** (2 books · 20 chapters, open
the chapter map). `/console` and `/start` read `_progress`,
`_guide_progress` and the store's table names under the session lock; they
do not touch the console's environment or history. The nav is deliberately
left as it is — the map is the orientation. WebSpec checks the fresh map on
both surfaces, follows `/guide/1/1`, `/learn/1` and `/books`, then solves
Guide frame 1/1 and puzzle 1 and checks the counts, next links
(`/guide/1/2`, `/learn/2`) and that both routes answer 200; a final example
proves a console session (`keepme: 4321`) survives visits to `/start` and
`/console`. Original brief:

Put one calm orientation block in the places a reader actually lands
(console empty state and Quick start): three routes — *learn the language*
(Guide), *practise* (Learn), *use it on a book* (Books) — each with its
one-line promise, current progress if any, and the next step. Group the
nav or leave it, but let one page answer "where am I and what next?"
without accounts.

**Checks.** WebSpec follows every route, progress reads from the existing
tables, the console session is untouched, and every route exists.

### P9. The lesson library, beyond ten (three lessons landed 26 December; small per lesson)

**Landed (26 December): lessons 11, 12 and 14.** `examples/guide/your-own-data.txt`
(6 frames) loads the tiny fixture `examples/your-own-data.csv` with `load`,
counts its seven days, shows the inferred dates and float prices, averages,
selects the days above 12.0 (and turns a two-column select into a task), and
asks a 10% price-rise what-if. `examples/guide/series-sequel.txt` (9 frames)
checks squares, square pyramidal numbers against the `sequences` table,
Fibonacci ratios closing on the golden ratio against 1e-9, divisor sums and
perfect numbers under 500, and Collatz stopping times by hand and from the
table's longest start (97 at 118 steps). `examples/guide/escape-time.txt`
(5 frames) is the escape-time lesson C2's pairs experiment was waiting for:
it walks z squared plus c on pairs, counts the steps before radius 2 is
left, checks a three-by-three grid of escape times value for value, draws
the Mandelbrot set on the `grid` heat chart, and asks the learner to find a
parameter that stays inside. `goodward lesson` checks over a
DuckDB `:memory:` store (file-capable for `load`) and seeds the sample
tables before checking, so the lessons pass the every-frame loop and
`goodward lesson FILE`. The startup uniqueness guard holds (17 lessons,
101 frames); WebSpec pins the lesson titles and frame counts, checks the
heat grid, and ScriptSpec checks the shipped files through the lesson
checker on a file-capable store. The original candidates follow.

The format is settled and the checks are free; content is the next
teaching lift. The old candidates, in the order to reach for them:

- **Your own data (landed)** — `load` a small CSV fixture kept in the repo
  (dates and floats inferred), count it, average it, select the days that
  matter, and a what-if. The prerequisite is settled: `goodward lesson`
  checks over a file-capable DuckDB `:memory:` store, and the lesson checker
  tests use one for the fixture; the fixture is tiny and stays in
  `examples/your-own-data.csv`.
- **The sequel to A series of integers (landed)** — the squares and
  pyramidal numbers, the golden ratio as a checked limit (Fibonacci ratios
  against 1e-9), the perfect numbers by the divisor sum, the Collatz
  stopping times; the lesson queries the `sequences` table for the square
  pyramidal numbers and the hailstone rows instead of repeating those
  one-liners.
- **A book chapter as frames (landed as P11)** — one companion section
  walked as live frames, the prose beside the boxes. The companion reader
  already covers reading and checking; frames add practice and are a
  natural remix.
- **Escape time (landed)** — the Mandelbrot set by a fold over pairs,
  drawn on the grid view: a set drawn by a function, the most vivid
  argument that simple rules make astonishing things. It runs on C2's
  pairs convention and is the demand proof for the design conversation.

**Checks.** The every-frame loop runs and checks each frame; the page's
quoted values are the file's own `=>`-equivalents; the lesson's number is
explicit and unique (the startup guard holds); `goodward lesson FILE`
passes every new file, including any that uses `load`.

### C2. Complex numbers, by pairs first (Phases 1–3 landed 26 December; value shape deferred)

Wishlist item 13. Phase 1 landed as two Guide lessons and an Explore
experiment, with no new value shape or literal syntax:

- **Phase 1 — the experiment (landed 26 December).** The pairs convention
  now lives in `examples/guide/complex.txt` (6 frames): addition is the
  language's own vector `+`, multiplication is one explicit `mul` lambda,
  conjugate and modulus are words, `i` squared is -1 by `mul`, and four
  quarter-turns scan a square on the path chart. `examples/guide/escape-time.txt`
  (5 frames) iterates z squared plus c on exactly those pairs, checks
  escape times on a three-by-three grid, draws the Mandelbrot set through
  `grid`, and finds a point that stays inside. The Explore experiment
  `x-mandel` moves the span and step budget as knobs. Every value is
  checked by the Guide loop at the project's 1e-9 tolerance. What the
  experiment showed is awkward but clear: pair arithmetic is verbose
  (`z@0*z@0 - z@1*z@1` needs four parentheses), fixed-parameter iteration
  needs a nested closure, and a grid of pairs needs `trans` plus nested
  `each`; nothing needed a new value shape, and the lesson stays honest
  about that while the conversation remains open.
- **Phase 2 — the conversation (decided 26 December).** Stay with the
  pairs convention for this iteration: no complex value shape, literal
  syntax, real/imag accessors or `grad` through complex until a second
  concrete demand appears (complex tables, complex plotting, a Fourier
  companion). The decision is recorded in `docs/design.md`; writing Boas
  chapter 1 in pairs was the test and it did not ask for a new shape. No
  evaluator change was made.
- **Phase 3 — the opening (landed 26 December).** `examples/boas.txt` now
  opens with chapter 1, **Complex numbers, by pairs**: addition,
  multiplication, `i` squared, powers, conjugate, modulus, division,
  Euler's identity, polar form, De Moivre's theorem and the cube roots of
  unity, all checked at 1e-9 with the pair words plus small `cpow`, `cdiv`
  and `euler` definitions. The file is now 39 checks and runs under
  `goodward check` and ScriptSpec; the console's Boas example group gains
  a complex-numbers line.

**Checks.** Pair arithmetic identities hold; the escape-time picture's
values match the naive formula; the lesson/file loop runs the experiment;
no new value shape or literal syntax ships before the conversation.

### C3. Resume the worksheet (landed 26 December)

**Landed.** `Web.Explore` persists cells in the hidden store table
`_sheet_cells(sheet, pos, src, touched)`, capped to the newest
`maxSheetCount` (four) sheets, written only under the session lock. The
session record holds one stable sheet id (`sSheet`) minted once at
startup; `GET /explore` loads saved cells and renders them in order.
`POST /explore/sheet` saves edits/add/remove; a successful
`POST /explore/cell` (carrying the sheet's cells) saves under the same
lock and a failing cell saves nothing; `POST /explore/reset` clears only
that sheet's cells and env. The page gained **Forget this sheet** and
the JS autosaves edits/order and attaches the cells to a run. WebSpec
checks reload order, cap, isolation, failing cell and console
untouched. Original brief:

The sheet's session already survives a history-restored page; its
*sources* do not survive anything. Last iteration made the sheet one
shared session and explicitly reset it on reload; this is the deliberate
change of contract.

Deliverables:

- Persist the cells' text against the sheet id in a `_`-hidden store
  table, capped like the sheet envs (at most four sheets; newest kept),
  written only under the one lock. A reload or a return to the sheet
  resumes the cells and their order instead of erasing them.
- A stable sheet identity for the session (a plain cookie or the existing
  session record — keep it small, no accounts); a clearly-labelled
  **Forget this sheet** control clears only that sheet's saved cells and
  env, in the pattern the Guide's reset established.
- Keep the console untouched and the experiment route fresh: a knob move
  still keeps nothing, a sheet cell still runs in the sheet session.

**Checks.** A reload resumes cells and their order; the cap holds; the
reset clears only that sheet; a second sheet id is untouched; a failing
cell leaves the saved sheet as it was; the console session sees none of
it.

### W15. Steps that explain themselves (landed 26 December)

**Landed.** `Array.Syntax.Step` carries each step's text, value, one-phrase
rule, source statement and token-matched character span (whitespace and
grouping parentheses ignored; duplicate subexpressions take the rightmost
unused occurrence). `stepRuleFor` names monadic whole-right-side, dyadic
right-to-left/item-by-item, scalar extension, overhang, fold, scan, each,
call and index; the rule that functions and queries expose no inner steps
stands. The Steps panel shows the source line; clicking a row or
Enter/Space marks the subexpression (`<mark class="step-mark">`) and lights
the row; *Play the steps* walks the source highlight and values, redraws
the chart per step, and a click stops playback. A chart-rendering fix rode
along: redraws `clear()` the living ECharts instance instead of disposing
and reusing it, stale render timers are cancelled, and charts wait for
ECharts and a non-zero box before drawing. Design in `docs/design.md`
under **Steps that explain themselves**. The original brief:

Steps are the deepest teaching surface in the console — the program seen
as it runs — and today they are a static table plus a play button.

- Clicking a step highlights the corresponding subexpression in the
  source; playing walks the highlight with the values; each step names
  the kernel rule that just fired (right to left, a whole right side,
  scalar extension, a fold's step) in one honest phrase.
- Keep the deliberate rule that what happens inside a function is not
  listed; no new dependency; the existing `renderResult`/`renderChart`
  contract stays.

**Checks.** EvalSpec pins rules and spans for representative expressions;
WebSpec pins the step markup, rule names, source highlight hooks and the
chart-lifecycle fix; reduced motion still yields through the chart path.

### Grid axes (landed 26 December): physical coordinates for `grid`

`grid` still shades a list of rows with zero-based index labels, and now
also accepts `("data";"x";"y";"xName";"yName")!(rows;xs;ys;"re";"im")`.
`chartFor` validates the coordinate vector lengths, attaches `labels` and
`yLabels` plus the axis names, and the square-cell heat chart labels its
axes and tooltips with the physical values. The escape-time picture and
the `x-mandel` experiment carry `re`/`im` rather than row and column
indices. WebSpec pins the plain fallback and the axis-bearing grid.

### P3 follow-up (landed 26 December): the data companions in the reader

**Landed.** The two Fashion-MNIST companions (`softmax-fashion.txt`,
`mlp-fashion.txt`) join the reader's file list. Each knows it needs the
`fashion` store table: when the table is absent the index and section
pages show the `just fetch-fashion` recipe, check cells render as static
code with their `=>` values (no forms to trip over), and a stale check
post returns the same recipe instead of an error; when the table is
present the ordinary editable checking cells appear. WebSpec checks the
recipe and static rendering on the sample store; ScriptSpec checks a real
section's sample cell against the store when `fashion` is imported
(pending when it is not), and the reader's cross-check loops every
companion file, the two new ones included.

### H1. A one-page current state (landed 27 December)

`docs/state.md` is the one-screen current state, linked from README and
prefaced in `docs/handoff.md`; every claim points at its detailed record.
The handoff no longer duplicates a pending checklist, and roadmap/wishlist
remain the forward view and parked-items list with reasons. Docs were
brought current for the UI and multiline-authoring rules; `just verify` is
green at 470 tests.

## Deliberately not

- **Accounts and multi-user.** The stated non-goal stands; the token gate
  and the tailnet are the whole of the story.
- **A new build step or web dependency.** Server-rendered, one JS file, no
  framework — the CSP says so in writing.
- **Generated puzzles before the translation use is served** (item 14).
- **A complex value shape before a second concrete demand** — the pairs
  experiment and Boas chapter 1 have carried the teaching without one;
  the decision is recorded in `docs/design.md`.
- **A smarter chat about errors** — the coach grows by lesson-proven
  branches only, one honest sentence each; it is not a chatbot.
- **One grand reset that empties tables and progress together.** Resets
  stay separate and named — puzzle progress, guide ticks, sheet cells,
  sample tables — and a test proves each touches only its own state.
- **Persisted worksheet environments across restarts.** C3 keeps the
  cells' *sources*; environments are rebuilt by running them, in the
  session, under the one lock.

## How to pick

- **Want my own order after living in the tree:** use **Target stack:
  priorities (27 December)** at the top — C4a/C4b and T2 landed, then C5
  deep-learning chapters; the earlier
  UI/teaching/offline/HUD/focus waves are landed, and the latest
  motion/audit/Impeccable/Playwright wave is recorded above. Supporting
  lane: Impeccable critique/document passes, Playwright upkeep, audit
  re-run after the next pillar.
- **Want the mathematics to stay honest at scale:** C1 (the audit) —
  highest leverage, one clear table and checked severances.
- **Want a classroom use tomorrow:** P6 (printed workbook) and P8 (the
  lector's page).
- **Want a learner to keep a session:** C3 (resume the worksheet).
- **Want new teaching content:** P9 (Your own data or the series sequel)
  — the format and checks are free; P11 (The loss, beside The Little
  Learner) for a book chapter walked as frames; P12 (Reading a chart;
  Groups and joins); or C2 (complex numbers by pairs, including Boas
  chapter 1).
- **Want the console's deepest surface to teach more:** W15 (steps that
  explain themselves) is landed; U1's HUD passes landed 26–27 December.
- **Want formatting/authoring comfort:** P15 (scripts, check files,
  companion reader and lesson expression fields) is landed.
- **Want the tail:** C4/C5, measured first.
- **Want the next content step:** P14 (seeded practice variations) stays
  parked until chosen; P9's lesson library can grow one checked file at a
  time.

## Ground rules (unchanged)

Every quoted value is a claim, run before it ships. The evaluator is the
judge; no mocked checks. No new build step. A scratch surface never
pollutes the console session. One evaluation at a time. And whatever
lands: probe at the prompt before it ships, `just verify` before handing
over, and record it in `docs/handoff.md`.
