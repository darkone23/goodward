# A didactic wishlist

Written 25 December 2026, for whoever picks up the teaching side next.
The Guide (`/guide`, `src/Web/Guide.hs`) is the first finished example of
the kind of thing on this list: a small, checked, type-in surface where
the lesson and the real evaluator are one place. These are more pieces in
that spirit. Much of this list has since been built (headings marked);
the forward view that grows from it — pedagogy and computation together —
lives in `docs/roadmap.md`.

Most of this original list is built now — the headings say what has
landed, and `docs/handoff.md` has the record. The next iteration's
prioritized, checkable forward view is `docs/roadmap.md`; the short
next-wishlist below picks the wishes it carries. Each original entry still
says what it is, why it helps, a shape it could take, the files and checks
it would touch, and a rough size.
Sizes are small (an evening), medium (a day or two), large (a week or a
design conversation first).

## Ground rules

The project's habits apply to anything built from this list:

- **Every quoted value is a claim.** A line of code or a number shown on a
  page is run in WebSpec before it ships (the Guide frames and chapter map
  already do this).
- **The evaluator is the judge.** No mocked checks; answers compare by
  value and shape with `matchValue`.
- **No new build step.** Pages are server-rendered Lucid + htmx, with
  `assets/app.js` served as it is; no new web dependencies were added for
  the existing console or Guide.
- **A scratch surface never pollutes the console session.** The Guide's
  `/guide/check` and `/guide/preview` run in a fresh `baseEnv`; reuse that
  pattern for anything that runs example code.
- **One evaluation at a time.** Anything reading the store holds the
  session lock (`locked` in `src/Web/Server.hs`).

## Current wishlist (31 December 2026, iteration 3 — after the gap review)

The fresh review in [`docs/gap-review.md`](gap-review.md) ranks what is
still missing after the combinator, undo/under, cells and valences waves.
The ordered forward view with checks and sizes is in
[`docs/roadmap.md`](roadmap.md) under **Language gap review and next stack**.
G2 structural Under and the inverse extension landed on 31 December
(`docs/structural-under-design.md`, 45-check companion), and G1 rank/depth
landed on 1 January (`docs/rank-design.md`, bounded `atdepth`, 24-check
companion), leaving:

1. **Trains and tacit syntax (G3)** — parser/role design note first, then
   a minimal checked train form that leaves ordinary `f g` application
   untouched.
2. **Lexical-only scope and namespaces/modules (G4)** — design and
   migration note before code; protect existing lessons and the Primer
   "name trap", then add a small checked namespace form.
3. **Target stack and planner (G5)** — one measured C5 chapter at a time;
   one more measured planner pushdown shape at a time; keep exact-chain
   and severance audits current.
4. **Literate source map and language-companion links (G6)** — small
   documentation win: `docs/reading-source.md` plus checked links to the
   language companions without pretending they are book chapters.
5. **Small vocabulary only with a consumer (G7)** — select-cells
   `⊏`/non-Boolean masks, character affine arithmetic, `sign`/not-match,
   optional-left-argument lambdas, error values, complex value shape.

Everything in the older iterations below is kept as record; the
learned values (every quoted value checked, no new runtime dependency,
one evaluation at a time) still apply to every item above.

## What already exists (so we don't rebuild it)

- **Console** (`/console`): right-to-left language, live preview, scrubbable
  numbers, steps that play, charts, examples list, glyph table, Words
  panel, error coaching, history, first-step invitation, shareable line.
- **Quick start** (`/start`): static walkthrough of one program, pieces
  open in the console.
- **Primer and Recursion guide** (`/primer`, `/recursion`): the grammar and
  corner cases, and the SICP/Scheme-to-Goodward loop translation; every
  example a console link and checked by WebSpec.
- **Guide** (`/guide`): seventeen lessons, all text files in `examples/guide/`,
  editable code, live preview, value checks, hints, what-to-notice, next
  links, fresh-session runs, progress ticks and reset — ending in complex
  numbers by pairs, the Mandelbrot set by escape time, a chapter of The
  Little Learner as frames with its companion section linked, reading a
  chart, and groups and joins.
- **Books** (`/books`): chapter map from TLL / d2l chapters to companion
  file sections and runnable lines, plus `/companion/<file>/<section>`
  live section pages with prose, ordered definitions and check cells;
  the two Fashion-MNIST companions show the fetch recipe until the table
  is present.
- **Learn** (`/learn`): 51 checked puzzles in seven chapters, gated per
  chapter, progress persisted in `_progress`; second-hint ladder, chapter
  recap and variation, reset, and `?teacher=1` mode.
- **Explore** (`/explore`): experiments with named knobs, and a worksheet
  whose sheet is one shared session.
- **Tables** (`/tables`): sample `trades`, `syms`, `auctions`, plus the
  `sequences` table seeded by the language's own one-liners.
- **Author's tool**: `goodward lesson FILE` checks a lesson file without
  the test suite.
- **Companion files** (`examples/*.txt`): learner, linear, softmax,
  softmax-wide, mlp, iris, exact, gann, boas — all run under `goodward check`
  and in ScriptSpec.

## Next wishlist (iteration 2)

The next iteration's order, sizes and checks live in `docs/roadmap.md`;
these are the learner-facing wishes it carries:

- **The printed workbook** (P6, landed 26 December) — a printable lesson
  or companion section with room to write, student and lector copies, and
  a clean printed reference booklet.
- **The lector's page** (P8, landed 26 December) — one local, single-user
  view of puzzle progress, guide ticks and recent console history, with
  separate resets and links to print the day's material.
- **Your own data, as a lesson** (P9 — landed 26 December) — lesson 11 loads
  `examples/your-own-data.csv` with a file-capable lesson checker, then
  counts, averages, selects and asks a what-if.
- **The series sequel lesson** (P9 — landed 26 December) — lesson 12 covers
  squares and pyramidal numbers, the golden ratio as a checked limit,
  perfect numbers and Collatz stopping times, querying the `sequences`
  table where it helps.
- **A worksheet that keeps its cells** (C3, landed 26 December) — reload
  or come back and the cells and order are still there; a clearly-labelled
  forget for that sheet only.
- **Complex numbers, by pairs first** (C2 — phases 1–3 landed 26 December) —
  the pair-arithmetic lessons, escape-time Mandelbrot lesson, Explore
  experiment and Boas chapter 1 are in; the conversation decided to stay
  with pairs and defer a value shape until a second concrete demand.
- **Steps that explain themselves** (W15 — landed 26 December) —
  clicking a step lights up the source and names the rule that fired;
  play walks the highlight and values.
- **The data companions in the reader** (P3 follow-up — landed 26
  December) — the two Fashion-MNIST files join the reader, show the
  `just fetch-fashion` recipe when the table is absent, and run their
  checked sections when it is present.

## Latest wishlist (1 January 2027, after G1 rank/depth)

**G1 landed:** `docs/rank-design.md` keeps the nested-list model (no shape
metadata, fills or rank-N syntax; take still cycles) and records the
migration list; `atdepth[n;f;x]` is the bounded traversal over vectors,
lists and dictionaries with ragged branches unchanged, tables refused
below depth 0, constants, checked errors and dual severance. The 24-check
companion is `examples/rank-depth.txt`. `just verify` is green at **553
tests** (0 failures; the 3 optional Fashion-MNIST tests pass with data),
**483** conformance, 22 example, 17 Euler; `just browser-test` stays
**13 passed**. Next: G3 trains/tacit design, G4 lexical-only
scope/namespaces, G5 target stack and planner, G6 literate source map,
G7 parked vocabulary.

## Latest wishlist (31 December, after G2 structural Under)

**G2 landed:** `docs/structural-under-design.md` and the 45-check
`examples/structural-under.txt` add structural Under selection/placement
(`first`/`@`, `last`, `after[@;i]`, index vectors and masks, take/drop
slices, table columns and rows) plus the unambiguous fixed-rotation,
translation, scaling and fixed-base `xexp`/`xlog` inverses. Shape, type,
range, duplicate and cycling-take checks are explicit, and duals still
sever under `under`. `just verify` is green at **548 tests** (3 pending
without Fashion-MNIST), **460** conformance, 22 example, 17 Euler;
`just browser-test` stays **13 passed**. G1 followed (above); next are G3
trains/tacit, G4 lexical-only scope/namespaces, G5 target stack and
planner, G6 literate source map, G7 parked vocabulary.

## Latest wishlist (31 December, after combinators, undo/under, cells and valences)

Landed since the parity round: the combinator core from
[`combinator-wishlist.md`](combinator-wishlist.md) — **K1** first-class
combinator values with both valences (`atop`, `over`, `before`, `after`,
`constant`, `swap`, `valences`), **K3** prelude helpers (`identity`, `left`,
`right`, `twice`, `twiceF`) and the 48-check
`examples/combinators.txt`, **K4** `choose`, **K7** explicit unary inverses
plus computational `under` (`docs/undo-under-design.md`,
`examples/undo-under.txt`, 36 checks), **K5**'s monadic `cells` word
(`docs/cells-design.md`, `examples/cells.txt`, 18 checks), and **K2**
two-body lambda syntax `{mono || dyad}` (`docs/valences-design.md`,
`examples/valences.txt`, 14 checks) — with Primer, Words panel,
conformance, EvalSpec and dual-severing coverage.
`just verify` is green at **548 tests** (3 pending without Fashion-MNIST)
and `just browser-test` at **13 passed**. Structural Under landed in G2
(above); general rank/depth/fills stay deferred; the next larger wishlist
steps are K6 trains/tacit and K8 lexical-only scope/namespaces. Near next
also: a short literate reading map of the source.

## Latest wishlist (29 December, after the explanation and textbook wave)

Landed: the expression explainer under every result (phrase cards with
meanings, values and spans, vendored offline MathJax TeX→SVG with aligned
journal-style multi-line layout and folded TeX source, click-to-highlight),
chart tooltips
that name their axes and show the index/point order, and `/textbook`, which
turns the checked console examples into chapters with mathematics and a
fresh-session *Run & explain*. `just verify` is green at **506 tests** (3
pending without Fashion-MNIST) and `just browser-test` at **13 passed**.

## Latest wishlist (27 December, after C4b and the motion/audit/tooling wave)

The interface/audit/tooling lane landed: result swaps with living charts
and numeric motion, touch-friendly scrub/knob controls, view transitions
with reduced-motion opt-out, the project-wide Ponytail audit fixes,
Impeccable setup (`PRODUCT.md`, `docs/impeccable.md`) and 12 Playwright
browser tests (`just browser-test`). C4b also landed: group-aggregate
pushdown (flagship grouped queries 5–10 ms) and the `MatVec × MatRows`
dual-gradient fix. The forward list is now the target stack plus a small
supporting lane.

**Target stack (in order):**

- **C4b — performance foundation (landed).** Group-aggregate pushdown for
  high-cardinality/repeated keys and the `MatVec × MatRows` dual-gradient
  fix are in; text reads are measured (58–83 ms per million rows).
  *Checks:* recorded benchmark before/after numbers, unchanged semantics,
  `just verify` green.
- **T2 — Gann-style trading exploration (landed).** The seeded Explore
  shelf now has `x-gann-trend` and `x-gann-retrace` with trend window,
  retracement, position size and seed knobs, causal prior-day signals with
  honest random-control bar comparisons over twelve seeded walks, and
  worksheet-cell coverage.
  *Why:* target exploration should be hands-on, not only reading checked
  rules. *Checks:* every default/alternate runs; knobs rewrite the line;
  results chart outside the console session.
- **C5 — Deep-learning fundamentals (next target pillar).** Widen
  real-pixel d2l runs and add chapters once `mm`/group pushdown unlock them;
  keep `examples/iris.txt` as the Little Learner capstone. *Checks:* companion/
  section runs under WebSpec and ScriptSpec within stated time, honest
  tolerances.

**Supporting lane (incremental, below the pillars):**

- **Design pass with Impeccable.** `PRODUCT.md` exists and Impeccable's
  `doctor` is clean; run `/impeccable critique` / `document` on Console
  and Explore, and decide whether to add a root visual `DESIGN.md` (keeping
  `docs/design.md` as the language/product design record).
- **Keep Playwright in sync.** The 12 tests in `test/browser/` cover
  charts, scrubs, focus, previews, knobs, worksheet, mobile, reduced
  motion and view transitions; extend them as new UI lands and keep them
  green alongside `just verify`.
- **Re-run the Ponytail audit** after the next pillar lands; preserve the
  quoted-value, offline/no-build-step and honest-limits rules while doing
  so.

**Parked with reasons:** complex value shape (no second concrete demand
after Fourier/Kayser pairs), accounts/multi-user, a new runtime build
step/CDN/dependency, a full generated-practice machine, new chart kinds,
and C5's convolutional frontier until C4 measures the gate.

## Target-stack wishlist (27 December)

The target is fixed: Gann-style trading exploration, Kayser-style harmonic
analysis, Little Learner/d2l fundamentals, and a fast array+store base to
churn large data. The wishes in that order:

- **C4 — Performance foundation for the target stack (C4a and C4b landed).**
  C4a landed reproducible target workloads in `just bench` and sped up
  `mm`/`reshape` dramatically: 784×128×10 fell from ~214 ms to **3–5 ms**,
  128×128 to ~1 ms, with differential/exact tests. C4b landed group-aggregate
  pushdown for high-cardinality/repeated keys and the noted
  `MatVec × MatRows` dual-gradient fix; text reads are measured in
  StoreSpec. *Why:* every target domain gets better when the array/store
  base gets faster; it is the foundation, not a side quest. *Checks:*
  benchmark numbers recorded, semantics unchanged, full `just verify`
  green.
- **Fourier companion by pairs (P16 — landed 27 December).**
  `examples/fourier.txt` develops the real DFT with cos/sin sums and the
  existing pair convention, checked end-to-end in `goodward check` and the
  companion reader (34 checks across four sections). *Checks:* every `=>`
  line holds; direct/inverse transforms agree and energy is preserved;
  `/companion/fourier/<n>` works.
- **Kayser harmonic companion (P17 — landed 27 December).**
  `examples/kayser.txt` (43 checks, four sections) covers the overtone
  series and cents, Kayser's Lambdoma (reciprocal symmetry and octave
  folding), harmonic proportions/combination tones, and just scales,
  tempering and beats; the `x-lambdoma` Explore experiment exposes the
  Lambdoma with a size knob. *Checks:* every `=>` line holds in the real
  evaluator; every section lands in the companion reader; default and
  alternate experiment values run; no new value shape.
- **Gann-style trading exploration (T2 — landed 27 December).** The Explore
  shelf has seeded trend and retracement strategy experiments with knobs
  (trend window, retracement, position size, seed) and honest random-control
  bar comparisons, usable in worksheet cells. *Why:* the target is
  exploring trading algorithms, not only reading static checked rules.
  *Checks:* every experiment default/alternate runs; knobs rewrite the
  line; results chart and stay out of the console session.
- **Deep-learning fundamentals (C5 — after C4).** Widen the real-pixel d2l
  runs and add the next chapters once `mm`/group pushdown unlock them;
  keep `iris.txt` as the Little Learner capstone. *Checks:* every new
  companion/section runs under WebSpec and ScriptSpec within the stated
  time, with tolerances stated honestly.

**Supporting:** P14 seeded practice variations (landed as supporting
infrastructure) is useful but below the target pillars; UI/authoring upkeep
stays incremental. **Parked:**
complex value shape (until a second demand survives P16/P17), accounts,
new build step, full generated-practice machine, new chart kinds, and C5's
convolutional frontier until C4 measures the gate.

## A fresh wishlist (26 December, after living in the code)

This is my own list after working across the evaluator, charts, lesson
files, companion reader and test suite. The project is unusually healthy:
the evaluator is the judge everywhere, lessons are files and every quoted
value is checked, and the no-build-step web surface has stayed small. What
I would protect next is coherence and portability rather than more surfaces.
The detailed order, sizes and checks are in `docs/roadmap.md` under **A
fresh pair of eyes**.

- **Boas chapter 1, still by pairs (C2b — landed 26 December).** The
  missing opening chapter is now at the top of `examples/boas.txt` with the
  pair words already proved in Guide lesson 13: addition, multiplication,
  `i` squared, powers, conjugate, modulus, division, polar form, Euler's
  identity, De Moivre and the cube roots of unity, all checked at 1e-9.
  The decision is recorded: stay with pairs; revisit a complex value shape
  only when a second concrete demand appears. *Why:* the value shape would
  touch `Value`, tables, parsing, printing, charts, `grad` and the exact
  audit; the pairs convention now carries two lessons, a picture and the
  opening chapter without it. *Checks:* the chapter's 15 checks run under
  `goodward check` and ScriptSpec (39 in the file); no evaluator syntax
  added.
- **A way in: the room's map (P10 — landed 26 December).** One calm
  orientation block now sits on the console empty state and at the top of
  Quick start: three routes — learn the language (Guide), practise
  (Learn), use it on a book (Books) — each with a one-line promise,
  current progress from the existing tables (`0 of 91 checked`, `0 of 51
  solved`), and a next step. The nav is left as it is; the map is the
  orientation. *Why:* there is more to find than a newcomer can see from
  the nav. *Checks:* WebSpec follows every route, checks the progress and
  next links on both surfaces, and proves the console session survives
  untouched; no accounts, no console pollution.
- **One book chapter walked as Guide frames (P11 — landed 26 December).**
  Lesson 15, **The loss, beside The Little Learner**, walks that book's
  loss chapter in six frames — line guesses, residuals, squared errors, the
  loss `0.71`, the zero guess `33.21`, and a task lowering it to `0.27` —
  with a lesson-level `companion: learner.txt §3` field linking to the long
  companion section in the Guide (and named on the printed sheet). *Why:*
  bridges the books' primary text and the interactive machine, and tests
  the frame format on book material before copying more of it. *Checks:*
  every frame by the every-frame loop; WebSpec resolves and follows every
  lesson's companion link; `goodward lesson FILE` passes.
- **Reading a chart (P12 — landed 26 December).** Lesson 16,
  `examples/guide/reading-a-chart.txt`, is seven checked frames: named
  axes, labelled bars from zero, a zero guide on a crossing line, a
  descent path with one unit and marked ends, a turtle square, square
  zero-labelled grid cells with a colour scale, and stacked waves, with
  tasks on the descent, turtle, grid and waves. *Why:* the charts now have
  rules (`docs/design.md`); they should be taught, not only obeyed.
  *Checks:* every frame and its want checked by the evaluator; WebSpec
  checks each chart kind and axis name against the claims.
- **Groups and joins (P12 — landed 26 December).** Lesson 17,
  `examples/guide/groups-and-joins.txt`, is six checked frames: `group`
  and `count'group`, `select ... by` on `syms`, filtered grouped
  aggregates on one day of `auctions`, `lj` adding `sector`, a left join
  keeping unmatched rows as nulls, and a mayfail task joining `trades` to
  `syms` for sector totals. *Why:* the query teaching stops just before
  the surface a business user reaches for next. *Checks:* frame values
  checked against the sample tables; `goodward lesson` seeds those tables
  now.
- **Work without the network (T1 — landed 26 December).** All four browser
  libraries (litewind CSS, htmx, Alpine, ECharts: 2.45 MB with licences and
  provenance in `assets/vendor/`) are embedded in the binary and served
  locally at `/assets/vendor/...` with their sha384 pins; the CSP names no
  CDN host. *Why:* a tailnet/classroom promise should not depend on public
  internet, and charts were the newest dependency to fail this way.
  *Checks:* sizes, versions, licences and hashes recorded; WebSpec pins
  local paths, pins, bytes, headers, no CDN and cookie access; a headless
  browser with non-local requests blocked still loaded the page and drew a
  chart.
- **Keep Explore light (P13 — landed 26 December).** `/explore` now renders
  experiment shells only: each card carries a scoped
  `hx-get="/explore/experiment/<id>"` panel that fetches its own default in
  a fresh session under the one lock. The page request fell from ~255 ms
  (160 KB shell+results) to ~1.4 ms (19 KB), with per-card defaults
  milliseconds except the auction what-if (~243 ms) loading independently;
  a knob move aborts a waiting default and late defaults are dropped.
  *Why:* every new card had added to every `/explore` page request.
  *Checks:* WebSpec pins shells without precomputed scopes/charts, every
  default endpoint's scoped result/chart/render call, 404, default and
  alternate evaluation, lazy-default retry/race hooks, and all worksheet
  saves/tests unchanged.
- **Seeded practice variations (P14 — first slice next; full machine later).**
  Start with generated variations of an existing puzzle or lesson concept,
  checking any expression by value. *Why:* the evaluator makes unlimited
  practice cheap; the room and its map are settled, so the first slice is
  now the top item of the fourth wishlist above. *Checks:* seed visible,
  answer accepted by value, no new persistent progress shape.
- **A one-page state (H1 — landed 27 December).** `docs/state.md` is the
  one-screen current state, linked from README and prefaced in
  `docs/handoff.md`; every fact points at its detailed record. The handoff
  keeps history and learnables and no longer duplicates a pending
  checklist; roadmap and wishlist stay the forward view. *Why:* the handoff
  had become longer than the beginner material. *Checks:* the state links
  every claim; `just verify` stays green.

## Fresh from using the console (26 December)

Two wishes raised while actually living in the room:

- **Readable formatting, newlines included (P15 — scripts landed 26 December; check files and lesson fields landed 27 December).**
  The parser already treats newlines and any whitespace as separators, so
  ```
  (
   (1 2 3);
   (4 5 6)
  )+10
  ```
  runs in the console and `goodward -e`. The script splitter was the gap:
  it continued indented lines but split an unindented closing line into a
  new statement. `Array.Script.statements` now tracks unclosed `()`, `[]`,
  `{}` and double-quoted strings, joining the lines of a multiline
  expression whatever their indentation (delimiters inside strings are
  ignored, blank/comment lines inside the open delimiter are skipped, and
  diagnostics keep the statement's first line). *Follow-up landed 27
  December:* a shared `Array.Script.logicalLines` helper applies the same
  continuation rule to check files (`goodward check`, `spec/conformance.txt`
  and companion files) and to lesson fields (`open:`, `want:`, `answer:`),
  so a long expression can wrap there too, with the first line kept for
  diagnostics and prose/gates preserved. *Checks:* the exact example,
  nested and quoted delimiters, failure line numbers, and wrapped
  conformance/companion/lesson cases in ScriptSpec; `just verify` stays
  green.
- **The console as a HUD, with examples one at a time (U1 — first slice
  landed 26 December).** The owner's direction after using the console:
  stop letting result data flow over a huge HTML page, make the examples a
  focused one-at-a-time experience, and move toward a compact console/HUD
  system. The first slice is in: the console form is a compact panel, the
  result sits in a bounded `.result-hud` whose `.hud-body` scrolls
  internally (charts keep their heights), and the side column is a sticky
  tabbed dock — **Examples / History / Glyphs / Words** — with one panel at
  a time. The Examples panel picks a subject, steps previous/next through
  one active example (`data-expr` still fills and runs the console), and
  keeps the full catalogue as JSON; history stays out-of-band-swappable
  inside its tab. *Follow-up landed 26 December:* the tabbed dock became a visible stack of
  Examples / History / Glyphs / Words panels, Examples shows every subject
  as chips, the room map and header expose Explore and every surface, and
  the tool pages share `Web.UI` components and `gw-*` tokens. *HUD controls
  landed 27 December:* the result header has Focus (viewport-inset, Escape
  exits) and Compact (tighter table rows) buttons, small screens tighten
  dock bounds/spacing and wrap the header controls, and print resets focus
  mode and hides the controls. *Why:* a console should keep
  the question and answer in view together; a wall of full-height tables
  and every example group at once made the room feel like a document
  instead of an instrument. *Checks:* WebSpec pins the bounded HUD, four
  tabs and one active example/picker; every example still runs; htmx
  preview, charts, steps, scrubs and session isolation stay intact.

## Suggested order

The first iteration's suggested order — all four landed — was:

1. **The word panel** (small) — make the language explorable from inside the
   console.
2. **Error coaching** (medium) — turn short errors into teaching moments.
3. **The console's empty state and share a line** (small) — make first
   contact and keeping a result easy.
4. **A worksheet / notebook console** (medium–large) — the clearest path to
   "a console for educational exploration".

Then, once those settled: Guide progress, book sections as live frames, and
the rest below. The next order is the one in `docs/roadmap.md`.

---

## Near the console

### 1. The word panel — a searchable vocabulary beside the console (landed 26 December)

**What.** A small reference panel (or drawer) on `/console` listing every
word and glyph the language has: its kind, what it does in one line, its
arity, one runnable example, and a link that inserts that example into the
console. A search box filters as you type.

**Why.** Today a learner sees the glyph table and the Examples list, but
not the full vocabulary (`grad`, `lsq`, `trans`, `dropout`, `value`, the
trig words...) in a form they can interrogate. When a Guide frame mentions
`where`, the learner needs a place to ask "what else can I do with this?".
This is the reference book beside the console.

**Shape.**

- A card under the Glyphs card, or a toggleable panel with a text filter.
- Each entry: name, kind (verb / adverb / prelude word / query word),
  one-line meaning, a minimal example, maybe "see also".
- Clicking an example loads it into `#expr` and runs it (reuse `data-expr`
  and the existing click handler).
- A "Word of the moment" hint could optionally echo the last word typed,
  but keep the first version simple.

**Build.** A curated `words` list in a new `Web.Glossary` module (or in
`Web.Pages`) is enough; do not try to derive prose from `Prim`. Deriving the
names from `prims` / `prelude` can be a check: a WebSpec test asserts every
word in the panel exists in the evaluator, and every example runs and gives
the quoted value. Search filtering can be a few lines in `app.js` (input
hides non-matching rows) or server-side.

**Checks.** Every entry's example runs without error and matches its quoted
value; every named word is actually defined (`prims`, `prelude`, or query
syntax); the page lists a representative set and opens from the console.

**Size.** Small. Low risk. Good first task for a friend who wants to touch
UI and data without the evaluator.

### 2. Error coaching — errors that point at the next move (landed 26 December)

**What.** Keep the short error messages, and add a short, honest coaching
line with a link or example when the error is a common one:

- `name foo is not defined` → "Did you mean `floor`?" (closest known name)
  or "A name is defined with `name: expression`."
- `rank {}: takes 2 arguments, given 1` → "A lambda takes its parameters
  from the names x, y, z it mentions; name locals anything else."
- `length *: 3 against 2` → "These shapes do not agree; an atom extends
  to a vector, but two vectors must have the same length."
- `type @: ... indexed by ...` → "Indexes are whole numbers; `where` turns
  booleans into positions."
- `parse` errors → show the caret (already) and a one-line rule reminder
  when the position is near a known trap (`a*b,c`, a minus after a word).

**Why.** The first hour already says "read errors aloud"; a coaching line
turns a dead end into a lesson without removing the error's honesty. It is
the most reusable teaching surface because every page produces errors.

**Shape.** Could live in `Web.Render` as a pure `coach :: Text -> Text -> EvalError -> Maybe (Text, Maybe Example)`
(expression + error in, one or two sentences out). Keep it small and
deliberately conservative: only add a line for error shapes we are sure
about, and never change the existing kind/verb prefix. Render the line
under the error card with a link to the guide frame / glossary entry.

**Build.** Start with `Web.Render` and `src/Array/Error.hs` (or a
`Web.Coach` module). For did-you-mean, a tiny edit-distance over the known
names (`prims`, `prelude`, `baseEnv` keys, session names if available) is
enough; do not add a dependency. Tests in WebSpec/EvalSpec: a handful of
representative failures each produce the intended coaching text, and the
original error text still appears unchanged.

**Checks.** Tests for every coaching branch; ensure no false advice for
valid-but-unusual errors; existing error tests still pass unchanged.

**Size.** Medium. Good task for someone who likes prose and error paths.

### 3. The console's empty state and a shareable line (landed 26 December)

**What.** Two small console comforts:

- **Empty state**: when the result panel is empty, instead of only "Results
  appear here...", show a three-step invitation with one-click starter
  lines: `2*3+4` (right to left), `1 2 3+10` (whole arrays), and a link to
  the Guide. Keep it quiet once there is history.
- **Share / keep a line**: a small "Copy link" button under the input or
  result that copies `/console?expr=...` for the current text, and a
  "Download as script" link that saves the current text as a `.txt` file
  (the script format is already one statement a line). Maybe also "Copy
  result as text".

**Why.** First-time visitors need a first successful action in one click;
and an explored line is worth keeping or sending to a friend. The Share
link works because `/console?expr=` already prefills the input.

**Shape.** `consoleView` changes in `Web.Pages`; a tiny `app.js` helper
for copying the URL. No server state needed. The script download can be a
Blob URL client-side or a small GET; client-side is simplest and keeps the
CSP happy.

**Checks.** WebSpec: the console shows the starter invitation on a fresh
page; the prefill route still works; the share URL encodes newlines and
special characters correctly (test the rendered link).

**Size.** Small. Very low risk.

### 4. A worksheet / notebook console — several cells, kept side by side (landed 26 December, the sheet one shared session)

**What.** A second console mode (or a new page, say `/workspace`) that is
a worksheet instead of a single result panel. Each cell has an expression,
a Run button, a result (table/chart/steps), and stays on the page so a
learner can compare several attempts. Cells can be added, removed,
re-run, and the whole sheet can be saved as a script or session.

**Why.** This is the biggest step toward "a console a user could use for
educational exploration". The current console replaces the previous answer
on every Run; history helps recall the text but not the values or charts.
An exploration is usually three questions side by side: "what if alpha is
0.1? what if the window is 50? what if I only keep wins?"

**Shape.** Keep the current `/console` untouched for one-line quick use.
On `/workspace`:

- A list of cells, each with an editable `textarea[name=expr]`, a Run
  button posting to `/workspace/run` (or htmx targeting that cell's result
  div), and a delete/new-cell control.
- A session model: to make definitions travel between cells, either keep
  one fresh `Env` per worksheet on the server (a new `App` field or a
  `_workspace` key; note the single-evaluation lock) or, simpler for a first
  cut, each cell runs its own setup lines like the Guide and the worksheet
  is a stack of independent explorations. The first cut is much smaller and
  already useful; persistent shared names are a second step. (Both steps
  landed the same day: the sheet's env is kept in the session record — one
  MVar stays the one lock — keyed by an id the page mints, at most four
  sheets kept; cells post to `/explore/cell`, experiments keep
  `/explore/run`.)
- "Save as script" downloads the cell sources as one `.txt` (one statement
  a line; definitions and expressions are already the script format).
- Charts and steps render as they do in the console; keep the single
  `result`/`guide-result`-style panel IDs unique per cell or adjust the
  scripts in `app.js`.

**Build.** New `Web.Workspace` (view + cells), routes in `Web.Server`, a
small amount of Alpine or `app.js` state for adding/removing cells (or
server round-trips with htmx). Watch the CSP (self + inline allowed) and
the one-evaluation lock. No new dependencies.

**Checks.** WebSpec: adding/running/removing a cell; a cell with a chart;
a cell whose error leaves other results intact; save-as-script output is
the concatenated sources in order; every starter example runs.

**Size.** Medium–large. Best split into a two-person task: server/session
model and UI/htmx.

### 5. Curated experiments with named knobs (landed 26 December, on /explore)

**What.** A small "Experiments" group (on the console or the Guide) where
a small program has named knobs (not just every number as a scrub chip):
alpha, steps, window length, dropout rate, threshold. Each knob is a
labelled slider or stepper; moving it rewrites the line and updates the
result/chart live.

**Why.** Scrubbing numbers already does this anonymously. Named knobs make
the what-if legible: "watch the loss fall as alpha moves from 0.001 to 0.5",
"watch the moving average smooth as the window grows". This is the
Bret Victor / manim move made self-serve.

**Shape.** Each experiment is a small declarative record: name, template
with placeholders, parameter definitions (label, min, max, step, default),
and a runnable line. Render controls with native `<input type=range>` and
an output value; an `app.js` input handler rewrites the textarea and posts
the existing preview/check endpoint (or a guide-style preview). Start with
3–4 experiments on toy data (descent, moving average, dropout, win curve),
no table dependencies first.

**Checks.** WebSpec runs each experiment's default and one alternate value;
the rendered controls carry the documented defaults; the page quotes no
value that is not computed in the test.

**Size.** Medium. Good after the word panel and empty state.

---

## Near the Guide and Learn

### 6. Guide progress and a reset (landed 26 December)

**What.** Persist which frames a learner has checked correctly (and maybe
"seen") in a new `_guide_progress` table, show a small check mark on
lesson/frame links and a "next unfinished frame" link on `/guide`. Add a
"reset progress" control, clearly labelled (the current reset-data resets
the sample tables; progress should be separate).

**Why.** A primer with twenty-one frames is a journey; today refreshing or
leaving loses the thread. A light progress trace makes it feel like a
course without turning it into a gated puzzle game.

**Shape.** Follow `Array.Puzzles`' `_progress` table and `recordTry` /
`loadProgress` pattern. When `/guide/check` returns a yes, record the frame
id. `guideView` receives a set of solved frame ids and renders ticks; the
lesson tabs show `2/6`. Keep `nextFrame` navigation; optionally add a
"continue where you left off" link on `/guide` and the console invitation.

**Checks.** WebSpec: solving a frame records it; a fresh `webApp` starts
clean; reset clears only guide progress; progress survives reopening the
app over the same store handle; a miss does not mark it solved.

**Size.** Small. Good for a friend who wants a complete vertical slice
(DB + server + page + tests).

### 7. More Guide lessons, especially the data and what-if ones

**What.** Additional lessons in `Web/Guide.hs` (same frame shape):

- **Reading a chart**: a line that draws a wave/turtle and a frame asking
  to change one parameter; checking a value and pointing at the chart.
- **Your own data**: `load "file.csv"` → `meta` / `count` / `select` on a
  small local CSV; prepare a tiny CSV fixture in the repo so this is
  checked.
- **What-if with a query**: the `shade` function from Quick start, cut 10%
  vs 25%.
- **A book chapter**: one frame per section of `learner.txt` (the loss,
  the slope, a step downhill) with links to `/books` and the full file.
- **Common mistakes**: a frame that deliberately starts wrong (e.g.
  `exp -x` vs `exp neg x`, `0|u mm p@2` parenthesization) and asks the
  learner to fix it by value, not by text.

**Why.** Content is now cheap to add and every frame is automatically
checked. The first five lessons cover syntax; the next gaps are data,
charts, books, and traps.

**Build.** Only `src/Web/Guide.hs` plus WebSpec automatically covers every
frame. Add a frame id and keep the existing numbering/`nextFrame` logic.

**Checks.** Existing Guide loop test already runs every frame's prefill
and reference answer — no extra test needed beyond what the data requires
(and maybe a count sanity check if desired).

**Size.** Small per lesson. Very friendly contribution path.

### 8. Lesson as a checked file — authoring without Haskell (landed 26 December, with the first lesson written in it)

**What.** Move Guide content out of Haskell records into small checked
files (for example `examples/guide/*.txt` or `.md`-like files) with a tiny
parser for frame headers, prose, setup, expression, expected value, hint,
notice, and lesson boundaries. The Guide page renders from those files;
ScriptSpec or WebSpec checks every file.

**Why.** Today adding a frame means editing `Web/Guide.hs` and rebuilding.
A friend with teaching ideas but no Haskell should be able to write a
lesson as text, the same way companion files are written, and run
`goodward check` on it. This also makes the book chapters easier to turn
into live frames.

As built: the format lives in `Web.LessonFile` and its files in
`examples/guide/` — `# 7: A title` starts a lesson, `## 1: A frame` a
frame, `> ` prose, and `blurb/given/open/task/want/answer/hint/notice/
mayfail` the fields; every line has one role, and anything else fails the
parse at its line. Files are embedded like the page's assets and parsed
at startup; a mistake stops the program naming the file, the line and the
reason. The shipped lesson and every frame it carries are checked by the
same WebSpec loop that checks every Haskell frame.

**Shape.** The existing check-file culture is close: `/` notes, `#` sections,
`expr => expected` lines. A guide frame needs a little more (title, setup,
hint, notice, which expression is the task), so design a tiny format with
obvious markers and parse it at startup (or embed it with `file-embed` as
the assets are). Keep the Haskell data type as the target and have the
parser produce `Lesson`/`Frame`; keep the existing representation in tests.
Start with a single lesson file to prove the format, then migrate.

**Checks.** A parser test on the file format; the existing "every frame
runs and checks" test remains the safety net; a malformed guide file fails
loudly with line and reason, not silently.

**Size.** Medium. Best done after one or two more Guide lessons settle what
a frame actually needs.

### 9. Learn page polish: hint ladder, chapter recaps, a teacher toggle (landed 26 December)

**As built.** `pzHint2` gives every puzzle a concrete second hint shown on
the second miss; solving a chapter's last puzzle shows a recap with
`chapterWords` and an ungraded `chapterVariation` console link; `Reset
progress` clears only `_progress`; and `?teacher=1` stays across Learn
navigation, hides the automatic third-miss answer, and offers an explicit
`Reveal answer` button. See `docs/handoff.md`. The original brief:

**What.** Small improvements to the puzzle machine:

- **Hint ladder**: a second, more concrete hint after a wrong try (today
  there is one hint and the answer after three misses).
- **Chapter recap**: at the end of a chapter, list the words used and offer
  one ungraded "try your own variation" line.
- **Progress reset**: clear `_progress` from the Learn page (or a just
  recipe) without touching tables.
- **Teacher view**: a query flag or localStorage switch that keeps the
  current puzzle's reference answer hidden until asked (today the answer
  reveals after three misses automatically — helpful for a solo learner,
  awkward for a lector).

**Why.** Learn is already a solid teaching machine. These are the rough
edges a real session hits: the learner who is close needs a nudge, not the
answer; the lector wants to hold the answer back; finishing a chapter
deserves a bow.

**Build.** `Array.Puzzles` (fields for hints/recap), `Web.Pages`
(`puzzleView`, `learnView`, `checkCard`), WebSpec. Keep puzzle ids stable
so existing progress survives.

**Checks.** WebSpec: hint progression, answer still hidden before the
threshold in teacher mode, reset only clears `_progress`, chapter recap
renders at completion.

**Size.** Small–medium.

### 10. Book sections as live frames — the companion reader (landed 26 December)

**As built.** `/companion/<file>/<section>` (`src/Web/Companion.hs`) parses
the nine companion files into prose blocks and `#` gates; each `=>` line is
an editable check cell with the definitions before it in order, checked
against the file's own want, with `/companion/<file>` section lists and
links from every Books-page chapter-map row. See `docs/handoff.md` and
`docs/teaching.md`. The original brief follows.

**What.** A reader for a companion file section that puts the prose and the
runnable lines side by side, the book's own section rendered as a live
Guide-like page: `/companion/learner/3` or `/books/learner#3`. Each `=>`
line becomes an editable cell with a check; the value is the file's own
expected value. Navigation follows the chapter map from `Web.Pages`.

**Why.** The Books page now maps chapters to file sections and opens
single lines in the console. The natural next step is to read the whole
section at the page, with the definitions and checks inline, without
copying lines into the console one at a time. This is the parallel text
made actually live — the pedagogy review's first finding taken one step
further.

**Shape.** Parse the chosen companion section (split on `/ ` headers or
`#` sections; keep lines and `=>` expectations; note the check-file rule
that `#` starts a fresh session and definitions do not cross sections).
Run a cell's setup as the previous definitions in that section, or exactly
as the file runs it, so the value matches the file's `=>` line. Reuse
`guideResult` / `runInFresh`; add routes `/companion/:file/:section` or
similar. Start with `learner.txt`, whose numbered sections are already
regular, then the others.

**Checks.** For every rendered section, the page's quoted values equal the
file's `=>` lines and every cell runs; the map's file/section claims match
the parser; a round trip "open from Books → run the first check" works.

**Size.** Medium–large. Best after the lesson-file format (item 8), since
they can share a parser shape.

---

## Larger, or parked until a decision

### 11. Wrong-turn gallery — the catalogue as a lesson (landed 26 December, as Guide lesson 6)

**What.** Turn `docs/teaching.md`'s catalogue of wrong turns into an
interactive "spot the mistake" lesson: a wrong line, a prompt "what do you
think it gives?", a runnable cell, then the corrected line and the rule
behind it.

**Why.** The wrong turns are the most vivid teaching material in the repo
and are currently only prose for the lector. Making them a Guide lesson
lets a learner meet the traps deliberately.

**Size.** Small–medium, and mostly content in `Web/Guide.hs` (or guide
files after item 8). A nice companion to item 7.

### 12. A teaching dashboard / classroom mode (the print stylesheet, its first slice, landed 26 December; iteration 2: printed workbook P6 and lector's page P8)

**What.** A local, single-user "teacher" view that lists current puzzle
progress, guide progress, and recent console history, with a reset; or a
printable worksheet export of a lesson/section.

**Why.** A lector with a learner wants to see where they are without
asking, and paper still works in a room without screens.

**Caveat.** The project's stated non-goal is multi-user/network sessions.
Keep this local, one-session, and honest about it. A print stylesheet for
Guide/Quick start is probably the best first slice.

**Size.** Medium; avoid turning it into accounts.

### 13. Complex numbers (Boas chapter 1) — iteration 2: pairs experiment C2 phase 1 and Boas chapter 1 landed 26 December

**What.** A value shape for complex numbers (or a two-column convention
with words over it), enough to write Boas chapter 1's arithmetic and
`boas.txt`'s missing opening.

**Why.** Named as the one real hump for the Boas companion in
`docs/pedagogy-review.md`; it is a language design decision first (value
shape vs convention, literal syntax, real/imag accessors, conjugate,
magnitude, `grad` through complex?) before it is code.

**As built.** Lessons 13 and 14 carry complex arithmetic as pairs of reals
and draw the Mandelbrot set by escape time, `/explore` has the Mandelbrot
experiment, and `examples/boas.txt` now opens with chapter 1 in the same
pairs (15 checks: arithmetic, conjugate, modulus, division, polar form,
Euler's identity, De Moivre powers, cube roots of unity, product modulus,
at 1e-9). All are checked by the evaluator, with no new value shape or
literal syntax. The Phase 2 conversation is decided: stay with pairs and
defer a complex value shape until a second concrete demand appears; the
decision is recorded in `docs/design.md` and `docs/roadmap.md`.

**Size.** Large and design-first; the pairs path has now carried the
experiment, the lessons, the picture and Boas chapter 1 without a new
shape.

### 16. A checked Fourier companion by pairs (P16 — next in the fourth wishlist above)

A companion file for the real DFT built from cos/sin sums and the existing
pairs convention, closing Boas chapter 7's noted gap without deciding a
complex value shape. The detailed scope and checks are in the fourth
wishlist above and the fourth iteration block of `docs/roadmap.md`.

### 14. Derived puzzles and generative practice

**What.** Puzzle chapters in the books' own universe (fit a line, one-hot,
one minibatch step) or a generator that makes target-value exercises from
seeded data, checked by the real evaluator.

**Why.** The strongest teaching instrument in the project is "any
expression that gives the target passes". The current 51 puzzles are
hand-written; generated/seeded practice could give unlimited reps.

**Caveat.** Parked in the pedagogy review as derived content, after the
translation use is served. A first safe slice might be a "try a variation"
seed on an existing puzzle rather than a full generator.

**Size.** Medium–large.

### 15. Steps that explain themselves (iteration 2: W15 landed 26 December)

**As built.** Each step in the Steps panel carries its own one-phrase rule
and source span; the panel shows the source line, clicking a row (or
Enter/Space) marks the subexpression, and *Play the steps* walks the
highlight, rows and per-step charts. What happens inside a function or
query is still not listed, as designed. See `docs/handoff.md` and
`docs/design.md`. The original brief follows.

**What.** Make the existing Steps table more explorable: clicking a step
highlights the corresponding subexpression in the source; dragging/playing
shows intermediate chart values (already partly there); maybe a small
"why" tooltip for the kernel rule at that step (right-to-left, scalar
extension, fold).

**Why.** Steps are the deepest teaching surface in the console — the
program seen as it runs — and are currently a static table plus a play
button. The next layer is making each line explain which verb applied and
to what.

**Build.** `src/Web/Render.hs` (steps markup), `Array/Lang.hs`
(`runTextSteps`), `assets/app.js` (highlighting/play). Careful with
performance and with the "what happens inside a function is not listed"
rule, which is deliberate.

**Size.** Medium–large. A design sketch first is wise.

---

## How to pick one

- **Want my own next step after living in the code:** use **Latest
  wishlist (27 December, after the motion/audit/tooling wave)** and
  **Target stack: priorities (27 December)** in `docs/roadmap.md` —
  **C4b** performance pushdown/dual-gradient fix and **T2** Gann-style
  trading shelf landed, now **C5** deep-learning chapters.
  The supporting lane is an Impeccable critique/document pass, keeping the
  12 Playwright tests in sync, and re-running the Ponytail audit after the
  next pillar.
- **Want a quick, visible win with a friend:** item 1 (word panel) or
  item 3 (empty state + share).
- **Want to improve the teaching voice everywhere:** item 2 (error
  coaching).
- **Want the best new exploration surface:** item 4 (worksheet console),
  split server/UI between two people.
- **Want to add content without touching the evaluator:** item 7 (more
  Guide lessons) or item 11 (wrong-turn gallery).
- **Want a foundational change that unlocks more content:** item 8
  (lesson files) then item 10 (companion reader).
- **Want a decision conversation before code:** item 13 (complex numbers).

Whatever is chosen: write the test first where it makes sense (a quoted
value is a claim), run `just verify` before handing over, and record what
landed in `docs/handoff.md` and the teaching notes.
