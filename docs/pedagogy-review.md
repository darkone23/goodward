# The console as a study instrument — a pedagogy review

Written 24 December 2026. The question behind it: can this console carry
someone working through *The Little Learner* and *Dive into Deep
Learning* — and can it serve two further readers, one with Mary Boas's
*Mathematical Methods in the Physical Sciences* and one who studies Gann's
trading methods — as a reliable calculator for known methods, not a
research instrument.

**The premise, corrected by the owner the same day: the books stay the
primary text, and the console is the companion beside them.** A study
session is the book open on one side and its mathematics written in this
APL-style language on the other — the same impulse that reads TLL in this
language *instead of Scheme* and d2l *instead of Python*. The companion
files are translations of a book into a second language, one Latin grammar
set beside another, not a replacement course. Making new lessons in the
books' own universe (a puzzle curriculum of derived content) is a route
we can take later; it is not the initial impulse. What follows reviews
the instrument for that use: what holds, what does not, what would fix
it. Nothing here is built yet; this file is the argument for the next
pieces.

## What was reviewed

`docs/teaching.md`, `docs/learning-path.md`, the console's pages as
written (`src/Web/Pages.hs`: the console, quick start, books, learn,
tables), the companion files a learner follows (`examples/learner.txt`,
`examples/linear.txt`), the Learn puzzle machine (`src/Array/Puzzles.hs`
via its page), the console's example groups, and the language's word
inventory (the kernel glyph table and the primitive list, verified
directly in the source).

## What holds

**The claim-checking culture reaches the learner.** Every number the
Books page quotes is a snippet WebSpec runs before it ships; every
companion file runs under `goodward check` with stated tolerances; the
conformance file is the language's own law. A learner can therefore trust
the page in a way almost no tutorial site can claim.

**The companion files are the course, and they are built for it.**
`learner.txt` follows the book chapter by chapter — thirteen sections,
each a definition, a try, and a stated expected value — with the two
honest differences (nudging against the book's exact method; the
language's names) said up front. `linear.txt` is the d2l chapter as the
learner will meet it: data, model, hand gradient checked against
`grad`, minibatch descent with a travelling seed, the closed form as the
checker, weight decay. A learner who has finished the ciphers and harmony
chapters can start either file at line one.

**The console's interactions are the what-if loop the books ask for.**
Preview while typing, numbers that scrub (drag alpha or a cut fraction
and the answer moves), steps that play one application at a time, charts
that redraw from each value — and `explain` as the honest answer to "why
is this slow". The learning-path file already names scrubbing as "the
what-if of training"; that is the right read of the instrument.

**The optimiser zoo is real.** Momentum, RMSProp and Adam are each a
checked line in `learner.txt`; the descent forms cover d2l's ninth
chapter's first sections today.

## What does not hold

**1. The parallel text is invisible from the console.** The books are
primary; the companion files are their translation into this language —
and the console cannot show them side by side. The Books page describes
`learner.txt` and the d2l files in prose and quotes one-line snippets,
but never lists a file's sections, never says *book chapter N is file
section M*, and never links a learner from a chapter to the lines that
do it, prefilled and ready to run. The single most useful artefact for a
session with the book open — the mapping table in `docs/learning-path.md`
(*book chapter → file section → the word here*) — lives in a doc the
console never shows. A learner with TLL in one hand has no page that
says: chapter 4 is about `∇`; here is `grad`; here is the file's section
4; open it in the console. The same gap closes the quick start page off
from its own saved program.

**2. A few words the books assume are missing.** Verified against the
primitive table: there is no `tan` (and no `asin`/`acos`/`atan`,
`sinh`/`cosh`) — d2l's fourth-chapter exercises use tanh, and Boas's
series work leans on the hyperbolics; and there is no complex arithmetic
at all. A translation meets the book's expressions as written, so these
are exactly the spots a translator stops. Everything else a first course
asks for is either a word (`mm`, `trans`, `lsq`, `grad`, `gauss`,
`dropout`, `cor`, `bin`, `xexp`, `xlog`) or a one-line idiom the
examples already write (dot product `sum x*y`, one-hot `(til k)=x`, He
init `reshape gauss`, argmax `first idesc x`).

**3. The Books page opens with the plumbing.** Its first sections are
about files and the check culture; the invitation — *type the book's
calculation and watch it run* — arrives several paragraphs in. For the
reader who has not yet decided to open a book, that is the wrong order.

*The later route, named and parked:* the Learn puzzle machine — any
expression giving the target passes — is the strongest teaching
instrument in the project, and no chapter yet teaches the books'
mathematics with it. Under the corrected premise that is derived content
in the books' own universe: a route we can take when the translation use
is served, not the first thing to build.

## The Boas map

Chapter by chapter against the word inventory, for the partner's book:

| Boas | The console today | Verdict |
|---|---|---|
| 1 Complex numbers | no complex type; pairs of reals with `mm` as 2×2 products is friction | **gap** — the one real hump |
| 2 Series and expansions | `xexp`, scans, iter-until-settled (`{x*2}/[f]`), `waves` to draw partial sums | works today |
| 3 Matrices and determinants | `mm`, `trans`, `lsq`; no inverse, no determinant, no eigen | partial; Gaussian elimination is itself the chapter's exercise |
| 4 Partial derivatives | `grad` is exact (the hump landed) | **works better than the book's tool** |
| 5 Multiple integrals | sums over a `reshape`d grid; quadrature (trapezoid, Simpson) as two-line idioms | works today |
| 6 Vector analysis | dot as `sum x*y`; cross and div/curl as idioms; `grad` for directional slopes | works today |
| 7 Fourier | needs complex for the book's form; a real DFT as `mm` against a sin/cos basis is writable and teachable | partial |
| 8 ODEs | Euler and RK4 as `/` iterations — Euler 1 and 2 of the Project Euler file already do this | works today |
| 12–13 Special functions | power series as one-line recursions, drawn with `waves`/`grid` | works today |
| 15 Probability | `rand`, `gauss`, `sums`, Monte Carlo (pi is a console example) | works today |

So: a Boas companion is two-thirds buildable today with no new words, one
chapter (`1`) wants complex numbers, and the hyperbolics of chapter 2
want `tanh`-family words.

## The Gann map

The friend's method is geometry and cycles on price data — this language's
home ground (`trades`, `auctions`; the q/k lineage). Every piece maps to
something that exists:

- Square of nine: the spiral is `turtle 200#89` (already in the README);
  the table itself is `grid` over `(x-1)^2+x` arithmetic; rotations are
  `xexp` and `mod`.
- Cycles and anniversaries: `circle` (one turn is one cycle), `mod` for
  day-of-year and time-of-day counting.
- Swing highs and lows, retracements: `maxs`/`mins`/`deltas`, `where`,
  `ruler` for the level display, `bin` for price bands.
- Trend lines: `lsq` over a window; `mavg` for the moving picture.
- And the honest gift: `rand`/`gauss` make a seeded backtest possible, so
  a Gann rule can be compared against random entries the way the console's
  own examples are compared against outside values.

**Verdict: no language gap at all — only content.** A `gann.txt` of
checked scripts (each rule as a function, each stated expectation) and a
console example group would put the friend inside the checking culture
on day one.

## What would fix it, in order

1. **The chapter map — the parallel text made visible.** The Books page
   reorganized by book chapter (TLL 1–13, d2l 1–9): each chapter entry
   says what the book does there, the file section that carries it, the
   words that do the work, and opens those lines in the console
   prefilled, with the expected value beside them. The mapping table
   from `docs/learning-path.md` becomes the page's spine, the
   check-culture prose moves below it, and a session becomes: book open,
   find your chapter, run its lines. This is the review's first
   recommendation; it serves the translation use directly.
2. **The trig words.** `tan tanh asin acos atan sinh cosh` as one line
   each with conformance lines and a test — the spots where a translator
   of d2l chapter 4 or Boas chapter 2 stops mid-sentence.
3. **`gann.txt` and a console example group for it.** The rules as
   checked functions, including the seeded backtest against random
   entries; zero new words. The friend works the book in this language
   the same way.
4. **A Boas companion, partial.** `boas.txt` for the chapters that work
   today (2, 4, 5, 6, 8, 12, 15), each section the book's calculation
   written here and checked; the complex-number chapter named as what
   waits.
5. **Complex numbers — parked, named.** A real design question (a value
   shape, or a two-column convention with words over it) that deserves
   its own conversation before it is built; the Boas path works without
   it until then.
6. **The derived-lessons route — parked, named.** Puzzle chapters in the
   books' own universe (fit a line; one-hot; one minibatch step) once
   the translation use is served. It is the route we can take, not the
   initial impulse.

The perf work (group-aggregate pushdown, text reads) does not reorder
itself against these findings: the study use cases above are small-data
and interpreter-bound, not group-heavy. It stays parked behind this
content work.
