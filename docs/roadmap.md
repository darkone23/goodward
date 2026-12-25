# A program: pedagogy and computation

Written 26 December 2026, for whoever carries the project next. The
question this note answers: of everything that could be built, which
improvements would we defend — the ones that serve both directions the
project moves at once? Those directions are the project's two halves:

- **Pedagogy.** Mathematics is met by building, not by being told
  (Papert). The evaluator is the judge: a lesson's every value is
  checked before it ships, a learner's answer is accepted by value and
  not by text, and the wrong turn is met on purpose, because that is
  where the learning happens.
- **Computation.** The evaluator must be strong enough that nothing we
  teach is a lie — exact where it says exact, fast where it says fast,
  honest about what it severs, and honest about what it keeps.

The loop the project closes is: **read it, run it, check it, keep it.**
What has landed serves parts of that loop; the program below fills the
gaps, in the order we would reach for them. It is a forward view, not a
promise: items are named, sized and checkable, and the checks say what
"done" means.

## What is already here (pointers, not prose)

- `docs/handoff.md` — the state, brought current, with the learnables.
- `docs/wishlist.md` — the original didactic list; much of it is built
  now, and its headings say so.
- `docs/teaching.md` — how to teach with it (lector and doctor, the
  puzzle curriculum, the wrong-turn catalogue).
- `docs/microworld.md` — the design note behind `/explore`.

In one breath: the console with its word panel, coaching and scrub
chips; the Guide (eight lessons, progress and reset, lessons as text
files); the Learn puzzle machine (45 checked puzzles, gated chapters);
`/explore` (eight experiments with named knobs, a worksheet whose sheet
is one shared session); the books page as a chapter map; exact `grad`
with the hump over the top; a store over DuckDB; and a lesson-file
format that takes authoring out of Haskell.

## The pedagogy program

### P1. A lesson library, ten deep (small per lesson)

The lesson-file format exists; content is the work now. Each lesson is a
text file in `examples/guide/`, the every-frame loop checks it for free,
and the Guide's ticks make it a course. The candidates, named:

- **Your own data** — `load` a small CSV fixture kept in the repo
  (`load` returns the table; dates and floats are inferred): count it,
  average it, select the days that matter, and a what-if. The lesson the
  wishlist's item 7 wanted, now cheap.
- **Derivatives, hand and machine** — the slope of a line by the books'
  algebra and by `grad` at the same point; the power rule felt as a
  table; the chain rule met through `grad` of a composition, where the
  machine does exactly what the algebra says.
- **Build sin from nothing** — the Taylor terms as a scan, the partial
  sums watched on the chart, and the final sum checked against the
  built-in `sin` at the project's 1e-9: the series idea the books
  assume, built and verified in the environment itself.
- **Escape time** — the Mandelbrot set by a fold over pairs, drawn on
  the grid view: a set drawn by a function, the most vivid argument that
  simple rules make astonishing things. Needs the pairs arithmetic first
  (see C2 below); the lesson proves the demand.
- **A book chapter as frames** — one section of a companion file walked
  as live frames, the prose beside the boxes.
- **The sequel to A series of integers** — the squares and the
  pyramidal numbers, the golden ratio as a checked limit (Fibonacci
  ratios against 1e-9), the perfect numbers by the divisor sum, the
  Collatz stopping times: a series made from a series.

**Checks.** The every-frame loop runs and checks each frame; the page's
quoted values are the file's own `=>`-equivalents; the lesson's number is
explicit and unique (the startup guard holds).

### P2. The series table: an encyclopedia in the store (small)

The store is the project's database; the series are its friendliest
data. Seed a `sequences` table — name, idx, value for twenty famous
series — **seeded by the language's own one-liners**, so the table's
values are checked against the functions that generate them. Then the
sequences become queryable like any table: `select value from sequences
where name="fib"`, and the cross-series questions (`sum value by name`,
the longest hailstone walk under 100) become queries. A small chapter of
puzzles rides on it, and the integer-series teaching stops being a
webpage and becomes part of the database the console opens on.

**Checks.** The seeding is a checked run (the table's values match the
one-liners); `just reset-data` regenerates it; a puzzle chapter reads it.

### P3. The companion reader (medium–large)

Wishlist item 10, now unblocked: a companion file's section rendered as
a live page — the prose beside the runnable lines, each `=>` value the
file's own, the definitions run in order so a cell sees what the file
saw. The lesson-file parser's shape is the start; the books page links
each section to its reader.

**Checks.** For every rendered section, the page's quoted values equal
the file's `=>` lines; a round trip from the books page runs the first
check.

### P4. The author's tool: check a lesson without the test suite (small)

`goodward lesson examples/guide/my.txt` — parse the file, run every
frame's opening line and reference answer, compare every `want`. A
lesson author with teaching ideas and no Haskell gets the same loud
judgement the test suite gives, in one command, without building the
test suite.

**Checks.** A good file passes; each malformed shape fails naming file,
line and reason; a wrong `want` is caught.

### P5. Learn page polish (small–medium)

Wishlist item 9: the hint ladder (a second, more concrete hint before
the answer), a chapter recap with an ungraded variation, a progress
reset that touches only `_progress`, and a teacher toggle that holds the
answer back.

### P6. Paper, second slice (small)

Wishlist item 12's next slice: a printable worksheet export of a lesson
or a series section — the print stylesheet exists; the export is the
form that turns it into something a room without screens can work from.

### P7. Migrate the in-code lessons (small, per lesson)

Lessons 1–6 still live in `Web.Guide.hs`. Move them into files one at a
time once a few more file lessons have settled what a frame needs — the
frame record is the contract, and the startup guard holds the line
numbers stable.

## The computation program

### C1. The exact-chain audit (small–medium; the highest leverage)

`grad` is exact where the chain holds and falls back to the nudge where
it severs — and the fallback is fine under a few hundred parameters.
The audit: walk every verb the books differentiate, and for each one
either carry its share or make the sever counted and coached. The
deliverable is a table in `docs/design.md` — verb by verb, exact or
severed, with the reason — so a lesson that says "the machine checks the
algebra" says it about every verb it touches.

**Checks.** The companion files' hand-formula cross-checks stay at
1e-9; every severance is counted and, where a learner can meet it,
coached.

### C2. Complex numbers, by pairs first (the experiment, then the conversation)

Wishlist item 13, resequenced. The pairs convention now exists on the
chart side; the arithmetic side can be words over pairs — add, multiply,
conjugate, modulus as small lambdas — and the escape-time lesson (P1)
runs on exactly that. The experiment proves the demand and sharpens the
design conversation (a value shape vs a convention, literal syntax,
`grad` through complex) before the code; the conversation decides, and
`boas.txt`'s missing chapter gets its opening.

### C3. Resume the worksheet (small–medium)

The sheet's session already survives a history-restored page; its
*sources* do not survive anything. Save the cells' text against the
sheet id in a `_`-hidden store table — capped like the sheet envs — so
a reload resumes instead of erasing, with the same clearly-labelled
forget-me the Guide's reset established. Read it, run it, check it —
and now keep it.

**Checks.** A reload resumes the cells and their order; the cap holds;
the reset clears only the sheet; a second sheet id is untouched.

### C4. The perf list (measured, unchanged)

Group-aggregate pushdown for high-cardinality keys; text-read
micro-optimizations. Measured first, as always: the flagship is ~150 ms
against a 500 ms target, so this is the tail, not the fire.

### C5. Wider d2l chapters (measured)

The real-pixel files cover chapters 3–4 at 600 pictures. Fuller runs and
the convolutional chapters wait on the pushdown and on `mm`'s next
step — measured, then widened.

## Deliberately not

- **Accounts and multi-user.** The stated non-goal stands; the token
  gate and the tailnet are the whole of the story.
- **A new build step or web dependency.** Server-rendered, one JS file,
  no framework — the CSP says so in writing.
- **Generated puzzles before the translation use is served** (item 14).
- **A complex value shape before the pairs experiment proves demand**
  (item 13's conversation comes after C2's experiment, not before).
- **A smarter chat about errors** — the coach grows by lesson-proven
  branches only, one honest sentence each; it is not a chatbot.

## How to pick

- Want the biggest teaching win for an hour: another lesson file (P1) —
  the checks are free.
- Want the learner's data to feel real: P2 (the series table) or the
  CSV lesson.
- Want to unblock the books: P3 (the reader) or C2 (complex, by pairs).
- Want the mathematics to stay honest at scale: C1 (the audit).
- Want a friend to author without any of this toolchain: P4 (the
  author's tool).

## Ground rules (unchanged)

Every quoted value is a claim, run before it ships. The evaluator is the
judge; no mocked checks. No new build step. A scratch surface never
pollutes the console session. One evaluation at a time. And whatever
lands: probe at the prompt before it ships, `just verify` before handing
over, and record it in `docs/handoff.md`.
