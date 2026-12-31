# Teaching with Goodward

Written 23 December 2026. The README says how to run it; the design says why
it is built the way it is. This file is for teaching with it.

It is written twice over, for two readers. The **lector** guides a session:
runs the console, boards the ideas, listens for the wrong turn. The
**doctor** does the work: owns the keyboard, keeps the notes, works the
puzzles. Everything here is addressed to the lector; the passages marked
*To the doctor* can be handed over as they stand.

## Before a session

    devenv shell          # everything needed, nothing installed by hand
    just run              # the console at http://127.0.0.1:8080
    just reset-data       # restores the sample tables from a fixed seed

Three surfaces, one program. The **console** is where a session happens:
type in the box, the answer comes back with a chart when one fits, and
every example on the page runs with a click. The **prompt** (`just repl`)
is the doctor's own seat: same data file, no ten-second clock, and `\s expr`
to see the steps of anything. A **script** is what a worked question becomes
when it is worth keeping: one statement a line, checked top to bottom.

Two promises to make early. `just reset-data` puts the data back, so nothing
the doctor types can break anything. And the ten-second limit in the console
is a feature: it is the moment to reach for `explain` and ask what the
database was asked to read. (The prompt and scripts have no clock.)

One practical note: the data file is opened by one program at a time. Stop
the console before starting a prompt on the same file, or set `GOODWARD_DATA`
to keep them apart.

## The first hour

The quick start page (`/start`) is written for a reader who has not
programmed and does not know what an ad auction is; every piece of it opens
in the console with the lines it needs. This is the same hour, with the
moves the lector makes.

| Minute | The lector says or does | The doctor types | What should appear |
|---|---|---|---|
| 0 | Open the console. Read the rule of the room: right to left, no precedence. | `2*3+4` | `14` |
| 3 | Ask for the same with parentheses. | `(2*3)+4` | `10` |
| 6 | Whole arrays at a time: one number meets a million. | `1 2 3+10` | `11 12 13` |
| 10 | Counting: `til 5` is `0 1 2 3 4`. | `1+til 10` | `1 2 3 4 5 6 7 8 9 10` |
| 14 | An adverb changes a verb. `+/` puts + between. | `+/1+til 100` | `5050` |
| 18 | The other stroke keeps every step. | `+\1+til 10` | the running totals, drawn |
| 25 | Open the Quick start page; work it as written, doctor typing. | the report program | the day's report, with a chart |
| 40 | Click **Steps** under a result. | any line of the report | every application, right to left, with its value |
| 45 | Errors are short and named, on purpose. Type one deliberately. | `1+"a"` | `type +: ints against texts` |
| 50 | The tables page: what is stored, how big, of what type. | click around | `trades`, `auctions`, a million rows each |
| 55 | Open the Learn page. The first chapter is tonight's work. | puzzle 1 | solved or not, their keyboard |
| 60 | Close with the promise: every answer is checked by value, not by how it is written. | — | — |

Two moves carry the whole hour. **Read errors aloud** — the message names
the kind and the verb (`type +: ints against texts`) and that is usually the
whole diagnosis. **Watch the steps** — Steps, or `\s` at the prompt, is how
an expression stops being a magic string.

## The live console

The console answers before it is asked. Three habits make it feel like the
turtle pit Logo was, and they are worth showing in the first hour rather
than describing.

**It answers as you type.** Half a second after the typing stops, the line
runs and the result appears — marked *preview*, kept by nothing, on a
shorter clock. Type `select avg price by sym from tra` and watch the name
error sit quietly; finish the word and watch the table arrive. A line that
does not parse yet says nothing at all: the console stays quiet until the
line is whole.

**Numbers can be dragged.** Under each result, the numbers the line was
written with sit as chips. Drag the `0.1` in `shade[day;0.1]` and the
report, its chart and its steps move with it; let go and the change is
kept like any run. The what-if becomes physical: the question stays on the
screen while its answer changes under the doctor's hand.

**The turtle.** `turtle` takes the turns a turtle makes, in degrees, and
walks them: `turtle 4#90` draws a square, `turtle 5#144` a five-pointed
star, and `turtle 200#89` draws the spiral that made a generation of
children look at geometry differently. The path appears in the order it
was walked.

**Every phrase, and the mathematics.** Under every result, **Explain this
result renders the line by default with vendored MathJax as TeX→SVG, with
multi-line statements laid out as aligned display math and TeX source in a
folded disclosure; **Explain this expression** walks the syntax tree right
to left into phrase
cards: what the phrase does, the evaluator's rule when it fired, the value
when known, and the span in the source; clicking a phrase marks the source.
The **Textbook** page (`/textbook`) lays every console example out in
chapters with its mathematics and a *Run & explain* button that evaluates in
a fresh session and opens the explanation beside the chart.

**The steps play and explain themselves.** Under a result with more than
one step, the Steps panel shows the source line and every application in
the order it happened, right to left. Each row names the rule that fired
in one phrase — a monadic verb taking its whole right side, a dyad on two
atoms or item by item, scalar extension, an overhang, a fold, scan or
each, a call or index. Clicking a row (or pressing Enter/Space on it)
marks the matching subexpression in the source line and lights the row;
*Play the steps* walks the rows in order, redrawing the chart from each
value along the way. The random walk `sums rand[7;500]-0.5` draws itself;
a line being fitted can be watched coming down the hill. Where Bret Victor
asks that a program be seen as it runs, and manim narrates a
transformation one frame at a time, this is the same thought at the size
of one line of arithmetic.

**The words are to hand.** Under the glyph table, the **Words** panel lists
every word and glyph of the language — kind, arity, one-line meaning, and a
runnable example a click runs in the console. When a frame mentions
`where`, the doctor can ask "what else takes a yes-and-no?" and the filter
answers. Every quoted value in the panel is checked by the test suite,
like everything else on the page.

**Errors answer back.** Under an error, one short line says the rule behind
it when the shape is a familiar one — which word was probably meant, how a
definition is written, that `where` turns booleans into positions, why two
shapes refuse to pair — and offers a line to try. It is a prompt for the
lector's own "read errors aloud" move, not a replacement for it: the error
itself is unchanged, and unusual errors get no advice at all.

**First steps, and keeping a line.** A fresh console shows two one-click
starts — `2*3+4`, `1 2 3+10` — and beneath them the room's map: four ways
in (learn the language through the Guide, practise through Learn, explore
with knobs through Explore, use it on a book through Books), each with its
one-line promise, current progress from the progress tables, and a next
step, plus visible tiles for Primer, Recursion and Tables. Quick start
opens with the same map, and it all goes quiet in the console once
something has run. The console is a compact HUD: the result scrolls inside
a bounded panel, with Focus and Compact controls in its header, and the
side column shows Examples, History, Glyphs and Words as visible panels
with bounded scrolls. Examples show every subject as a chip and every
example in the chosen subject as a visible scrollable list — pick a subject
and click any line; there is no pager hiding the rest. A line worth keeping
can be copied as a link that reopens
the console with it, or downloaded as a script file, one statement a line,
ready for `goodward run`; newlines are whitespace inside an expression, and
statements continue while delimiters are open or the next line is indented.

**On paper.** The prose pages — Quick start, Guide, Books, Primer,
Recursion — print without the chrome: the print stylesheet keeps the text
and drops the panels, so a session can be planned on paper or a lesson
left behind in a room without screens. A Guide lesson and a companion
section each offer **Print this lesson** / **Print this section**: the
student copy keeps the prose, setup and task with writing space, and the
answer key is the same sheet with the wanted values revealed.

## The Guide: a primer you can type in

The **Guide** page (`/guide`) is the walkable primer: short frames, one
idea each, with the real evaluator behind every box. A frame reads, gives a
line to try, shows the answer live while it is edited, and checks the
answer against the value the frame asks for. On a miss it says so and
offers a hint; on a hit it says *what to notice* and offers the next frame.
The frames are the teaching-machine idea in its plainest form — small
steps, an answer required, confirmation at once — without hiding the
arithmetic: the learner may change any line, follow **Open in the
console**, and keep exploring past the frame.

The course remembers where it is: a check that says yes leaves a tick on
the frame, the lesson tabs carry their count (2/3), a **Continue** link
picks up at the first frame still open, and a clearly labelled **Reset
progress** forgets only the ticks — the sample tables and the puzzles'
own progress are not its to touch. Explore frames, which run without a
check, ask for none.

And a lesson is text. Every lesson now lives in `examples/guide/` — the
files parse into the Guide's frames via `# 7: A title` for the lesson,
`## 1:` for a frame, `> ` for prose, and
`open:`/`want:`/`hint:`/`notice:`/`mayfail:` for the frame's pieces; a
lesson can also carry `companion: learner.txt §3` to link the whole chapter
to its long companion section — so a lesson can be written by someone with
teaching ideas and no Haskell, and the test suite checks it like every
other frame. Lessons 1–6 were migrated
faithfully out of `Web.Guide.hs` (`rule-of-the-room.txt`, `whole-arrays.txt`,
`your-own-words.txt`, `questions-to-a-table.txt`, `slopes-and-a-model.txt`,
`wrong-turns.txt`); the Guide no longer has in-code lessons. The first one
written in the format is **A series of integers**: the
counting numbers, the doubling scan, the triangle numbers, the
factorials, Fibonacci, the primes by trial division, the hailstone walk,
and the harmonic trail — famous sequences, one line each, every value
checked. The second is **Functions, inside and out** — whose x is whose:
the parameters a lambda takes from the names it mentions (nested braces
included), the explicit `{[y] ...}` form that settles it, the free names
a function finds where it was called, and a function riding in as a
value — every rule in it proved at the prompt first, three of them
caught wrong on the way. An author checks a lesson file without the
Haskell toolchain: `goodward lesson FILE` parses it, runs every frame's
Given lines, opening line, `want` and reference answer in a fresh session
over a file-capable in-memory DuckDB store with the sample tables seeded
(`trades`, `syms`, `auctions`, `sequences`), forgives a `mayfail` opening
error, and reports
every failing frame naming the file, lesson/frame/title and reason (parse
errors name the file, line and reason). `Web.LessonFile.checkLessons` is the
reusable checker behind it, tested by ScriptSpec. The third, **Derivatives, hand and machine**,
sets the books' algebra beside `grad` at the same point: the power rule
felt as a table, the chain rule through a composition, and `log` exact
at a scale where a finite difference would be lost. The fourth, **Build
sin from nothing**, builds the Taylor terms by a ratio scan, watches the
partial sums climb on the chart, and checks the final sum against the
built-in `sin` at 1e-9 — then asks how many terms x = 2 needs. The fifth,
**Your own data**, loads the tiny fixture `examples/your-own-data.csv` —
dates and floats inferred — counts its week, averages the price, selects
the days above 12.0 and asks what a 10% price rise would do to revenue;
`goodward lesson FILE` checks it over a file-capable in-memory DuckDB store.
The sixth, **The sequel to A series of integers**, adds squares and square
pyramidal numbers (checked against the `sequences` table), the golden ratio
as a limit that must hold to 1e-9, perfect numbers from divisor sums, and
Collatz stopping times by walk and from the stored `hailstone` rows — the
longest start under 100 is 97, at 118 steps. The seventh, **Complex
numbers, by pairs**, carries a+bi as a two-number vector and writes
addition, multiplication, conjugation, modulus and a quarter-turn as
ordinary words — `i` squared is -1 by the same `mul`, and the scan of
turns draws a square on the path chart. The eighth, **Escape time, a set
drawn by a function**, iterates z squared plus c on pairs, counts the steps
before escape, checks the three-by-three escape-time grid value for value,
and draws the Mandelbrot set on the grid view, with the grid carrying its
real and imaginary axes (a dictionary of data, x, y and axis names); the
same experiment sits on `/explore` with span and step-budget knobs. The
ninth, **The loss, beside The Little Learner**, walks the book's loss
chapter in six frames — a line's guesses, the four errors, their squares,
the single loss (`obj 1.0 0.5` = 0.71), the zero guess's 33.21, and a task
lowering the loss to 0.27 — and links at the top to `learner.txt §3` in the
companion reader. The tenth, **Reading a chart**, makes the chart grammar
readable: named axes, bars from zero, a zero guide on a line crossing it,
a path with one unit and marked ends, a turtle square, square zero-labelled
grid cells with a colour scale, and stacked waves — with tasks on the
descent, turtle, grid and waves. The eleventh, **Groups and joins**, covers
`group` and `count'group`, `select ... by` with named aggregates on `syms`
and `auctions`, and `lj` joins that add a sector, keep unmatched left rows
as nulls, and turn a failed unjoined query into sector totals. No complex
value shape or literal syntax is added: the pairs are the convention these
lessons and Boas chapter 1 all use, and a complex value shape waits for a
second concrete demand (recorded in `docs/design.md`).

Beside the Guide is the **Language and syntax primer** (`/primer`,
`src/Web/Primer.hs`): the learner's reference for how the language is put
together, written for a reader with no trading, music, or data-science
background. Thirteen short sections cover reading right to left and what a
verb swallows, the nouns and list grammar, a glyph's meaning chosen by its
left, the adverbs `/`, `\` and `'`, functions and the `x`/`y`/`z` name rule,
indexing and shapes, replicating and outer products plus assert/catch,
function-valued combinators with both valences, explicit undo and
computational Under, cells over vectors/lists/tables, how scalar extension
and the matrix-overhang rule combine, a table of traps (with a wrong line
beside the plain way to write it), and where a line's session lives
(console, Guide, Explore, files).
Every example on the page is a console link, every quoted value is checked
by WebSpec by value, and the trap table is tested both ways: the right
column runs, the wrong column does not give the right answer. The nav
carries Primer beside Quick start and Guide, and both pages link to it.

Its companion is the **Recursion guide** (`/recursion`, `src/Web/Recursion.hs`),
for a learner arriving with SICP, *The Little Schemer* or *The Little Lisper*
recursion habits — where tail recursion is a function calling itself under a
lazy `if`, and the syntax can feel special. It says plainly that Goodward is
k/q-shaped: recursion is a step plus an adverb, not a named self-call. Nine
sections cover the pieces (`{...}`, `?`, `@`, `/`, `\`, pairs in state, the
x/y/z lambda rule), a Rosetta-stone table of shapes, the three loop shapes
(count, while-test, until-settled), folding and mapping over lists, non-tail
recursion rewritten as an accumulator or trail, a table of words that already
do the work (`+/`, `+\`, `'`, `where`, folds), and a trap table (eager `?`,
count-vs-seed and fold argument order, base-case test polarity, boundary
`>`/`>=`, `x@0-1`, right-to-left step arithmetic). Every example is a console
link and checked by WebSpec by value; every trap is tested both ways.

The **companion reader** (`/companion/<file>/<section>`,
`src/Web/Companion.hs`) turns each companion file into sections: the prose
blocks (numbered `/ N.` blocks in `learner.txt`, ordinary prose blocks in the
other files) open pages, with every definition and statement shown in order
and every `=>` line an editable cell. A cell runs the statements before it in
the same check-file gate — so `learner.txt` §3 sees `line` from §1, and a
`#` chapter heading starts a clean session — compares the result with the
file's own want, and renders the ordinary Guide result card (value, chart,
steps). Companion indexes at `/companion/<file>` list every section; the
Books page links each chapter-map row to its section and lists all eleven
files — including the checked Fourier and Kayser harmonic companions, and the two Fashion-MNIST companions, which show the `just fetch-fashion`
recipe and hold their checks back as text until `fashion` is in the store. WebSpec cross-checks every section's cells against the file's own
`=>` lines, resolves every chapter-map entry to a section, and runs the
Books → section → check round trip (including a later section whose check
needs earlier definitions).

The charts keep their honesty: a flat vector draws as a series against
zero-based positions, and a list of pairs — `{x,x*x}'x` — draws y against x
on real value axes, the input axis where it belongs, with both axes named,
one unit on each axis, start and end marked, and quiet zero guides when the
origin is in view. A chart never draws arrowheads that would claim an
unending line; a grid shades square cells and labels rows and columns from
zero with a numeric colour legend. The descent frames teach the difference
in kind: the fold gives where the walk ended, the scan keeps every step and
draws the walk. `docs/design.md` states the rules.

Seventeen lessons: the rule of the room (right to left and parentheses),
whole arrays at a time, your own words and repetition, questions to a
table, slopes with a first model, **Wrong turns, met on purpose** (which
opens on the wrong line each time so the doctor meets the trap, predicts,
runs, and fixes it by value), then the text-file lessons described above —
a series of integers, functions inside and out, derivatives hand and
machine, building sin from nothing, your own data, the sequel to a series
of integers, complex numbers by pairs, escape time, the loss beside
The Little Learner, reading a chart, and groups and joins. Every frame's
reference answer and check are themselves run in the test suite; a quoted
value on the page is a claim.

Path charts draw y against x with both axes named and the start and end
points marked, so a diagonal walk — a symmetric descent has x = y — reads
as the walk it is rather than as an aimless up-right line.

## The microworld: Explore

The **Explore** page (`/explore`) is the room where the doctor stops
following and starts wandering. Two things live there.

The **experiments** are working lines with named knobs: the descent's step
size, the turtle's turning angle, the moving average's window, dropout's
probability, the quick start's bid cut, the stack of fifths folding into
the octave, the poly-spiral's growing legs, and the books' own softmax
network and its step size. Each starts as a shell whose default answer
arrives in its own request (the page itself paints in milliseconds), and
moving a knob rewrites the line and answers as the hand moves — the chart
glides between answers rather than blinking, the drag streams updates
while the server answers them in order, and everything yields to a reader
who has asked for reduced motion. The constant made into a variable a
hand can follow. *Say:* this is the question you asked twice in the quick
start, with the number turned into a hand.

The **worksheet** is a stack of cells over one shared session — the
sheet's, the way a script is one session: a name one cell defines, the
cells after it can use; a cell that fails leaves the sheet as it was; and
the console's session is untouched. The session keeps one sheet id; its
cells and their order survive a reload in a hidden store table, and
**Forget this sheet** clears only that sheet's cells and names. Run three
versions of an idea side by side and compare; add a cell, remove one, save
the sheet as a script — one statement a line, which runs the same way the
sheet does. *To the doctor:* the worksheet is where an exploration lives
between questions; the console is still the quickest seat for one line.

The **Teaching** page (`/teach`, linked from the footer) is the lector's
local view: puzzle solved/tried/tries counts, Guide frames checked, saved
worksheet sheets and recent console history, with separate resets for
puzzles, Guide ticks and sheets that never touch each other or the sample
tables.

The scrub chips learned the keyboard too: a chip is a focusable control,
the arrow keys step it by what its decimals say, Shift steps finely, and
the preview follows every step — the same rule the drag follows, for a
hand that is already on the keys.

## The order of the ideas

Nothing here needs the ideas in a different order, but each unlocks the
next:

whole-vector arithmetic → reading right to left → reduce and scan →
booleans, where and sort → tables and `select … by … from … where` →
aggregates and nulls → joins with `lj` → functions and closures →
repetition and simulation (`/` over a count, a test, or until it settles) →
text as vectors → slopes and learning (`grad`, `lsq`, the descent forms).

The Learn page now carries a hint ladder (a second, more concrete hint on
the second miss before the answer), a chapter-completion recap with the
words used and an ungraded variation, a clearly labelled **Reset progress**
that touches only `_progress`, and a `?teacher=1` mode that keeps hints but
holds the answer back behind an explicit Reveal answer button. The page
header and puzzle navigation keep teacher mode on across clicks.

The seven puzzle chapters follow that order, except that ciphers and
harmony come late on purpose: they are the same few words doing quite
different work, which is the argument for the small vocabulary. Number
sequences closes the set by querying the stored `sequences` table.

## The puzzles, chapter by chapter

Fifty-one puzzles in seven chapters. Every answer is checked by value and
shape; any expression that gives the target passes. Each entry gives the
purpose, a reference answer, the wrong turns to expect, and an extension.

### Arrays (1–10)

The whole vocabulary of the first sitting: vectors, right-to-left reading,
the three adverbs, the first table words.

1. **Add to every item.** `1 2 3+10`. They may write `10+1 2 3` — the same
   answer; say why (addition does not care which side is which).
   *Extension:* `2*1 2 3+10`, and what it means.
2. **Right to left.** `(2*3)+4`. They will write `2*(3+4)`, which also
   gives 10, for the wrong reason. *Ask for* `2*3+4*5` to break the
   coincidence.
3. **Count up.** `1+til 10`. They will write `til 10` and get 0 to 9 — the
   fencepost, met early on purpose.
4. **Fold.** `+/1+til 100`. They will write `+/til 100` (4950). Say what
   `/` is: the verb put between every item.
5. **Scan.** `+\1+til 10`. They will type `/` — one stroke apart; the chart
   under the result makes the difference visible.
6. **Average.** `avg x`. They will write `sum x%count x`, which is
   `sum (x%count x)`: no precedence, so the `sum` takes everything to its
   right. The fix is parentheses or the word. *This is the first sighting
   of the reading rule doing real damage; slow down here.*
7. **Keep some.** `x@where x>3`. They will write `x>3` (booleans, not
   items) and `x@x>3` (`type @`: index with whole numbers). `where` turns
   trues into positions.
8. **Sort.** `desc x`. They will write `reverse x`, which only turns it
   round. `desc` is `reverse` of `asc`, and the prelude says so.
9. **Your own function.** `{x*x}'1+til 5`. They will write `{x*x}1+til 5`
   and get the same answer — by scalar extension, not by accident. *Ask:
   when do the two disagree?* (`{max x}`: one number against one each.)
10. **Group and count.** `count'group x`. They will write
    `count group x` and get one number — the number of keys. The `'` is the
    whole lesson: count each.

### A trading day (11–18)

The `trades` table, a million rows; the questions these tools were built
for. Watch the milliseconds in the corner of every result.

11. **Volume by symbol.** `select sum size by sym from trades`. They will
    write `select size by sym` and meet
    `rank select: price gives a vector for a group; use an aggregate` —
    for each group a column is many values, so say what to do with them.
12. **One day only.** The same, `where date=2026.01.05`. *Extension:* run
    `explain` on it and see the clause go to DuckDB.
13. **Volume-weighted price.**
    `select vwap: (sum price*size)%sum size by sym from trades`. They will
    write `avg price*size` — the average of products, which is not the
    volume-weighted average — and `...%count size`, which weights by trade,
    not by size.
14. **Open, high, low, close.** `first price`, `max price`, `min price`,
    `last price` by sym. Rows are in time order; say that out loud, since
    `first` and `last` lean on it.
15. **The biggest trades.** `5#"size" xdesc select from trades where
    date=2026.01.09`. They will write `5#trades` — the first five rows,
    not the biggest five. The column name is quoted because it names a
    column, not a value.
16. **The biggest jump.** `max 1_deltas price`. The `1_` drops the first
    delta, which is the first price itself; the puzzle says so, and the
    ones who read it twice get it.
17. **The worst drawdown.** `min (price-maxs price)%maxs price`. They will
    use `max price` — the global high — where the running high belongs.
    `maxs` is the word the chapter exists to teach.
18. **Volume by sector.** `select sum size by sector from trades lj syms`.
    `lj` keeps every row on the left; run it the other way round and count
    what survived.

### An ad exchange day (19–26)

The `auctions` table: booleans as numbers, nulls that skip, computed keys,
a select reading from a select. This is the language's home ground.

19. **Win rate.** `select rate: avg won by exchange from auctions`. The
    average of a boolean is the share of trues — say it twice; it carries
    the next three puzzles.
20. **Spend.** `(sum paid)%1000`. `paid` is null when lost and `sum` skips
    nulls, which is why the arithmetic is honest.
21. **Click-through rate.** `(sum clicked)%sum won`. The denominator is
    wins, not rows; the ones who write `count won` have half of it.
22. **Cost per click.** `((sum paid)%1000)%sum clicked`. Two divisions;
    `a%b%c` is `a%(b%c)`, which is not this.
23. **Pacing.** `select hour, spent: sums spend from select spend: (sum
    paid)%1000 by hour from auctions where date=2026.01.05`. A select can
    read from a select; and `sums` runs *after* the grouping, not before —
    the ordering mistake is the puzzle.
24. **Left on the table.** `avg bid-minwin … where won`. Without
    `where won` the losses drag the average; the nulls in `paid` would not
    have saved them, because `bid` and `minwin` are never null.
25. **The win curve.** `by bid: 0.5*_bid%0.5`. Read the key aloud: `_`
    reaches over everything on its right, so `_bid%0.5` is floor of
    (bid÷0.5), and `0.5*` that is the bid rounded down to a half. *This is
    the puzzle that teaches the reading rule best, because the wrong
    reading (`floor` of the bid, then over 0.5) gives whole steps — and the
    answer's first column shows halves.*
26. **Bid ten per cent less.** `avg minwin<=0.9*bid … where won`. The whole
    what-if is one clause; call it with a different number and it is a
    different question.

### The movie database (27–32)

Needs `just fetch-movies` first; the page shows a card saying so. About
ten million titles: too big to read whole, so the plan is part of the
answer.

27. **A year of films.** `count select id from titles where kind="movie",
    year=1999`.
28. **Films per decade.** `by decade: 10*year div 10`, with `where year>0`
    to leave the nulls out — any comparison with a null is false, so a
    null year would otherwise vanish silently and they will not notice.
29. **Best rated.** `10#"rating" xdesc select title, year, rating from
    titles where kind="movie", votes>100000`. The vote floor is the
    lesson: best-rated *of what?*
30. **Running times.** The decade query with `avg minutes` and one more
    where.
31. **A genre.** `genres like "*Horror*"`. `like` is a word between two
    nouns, with `*` for any run and `?` for any one character.
32. **Read the plan.** `explain select title from titles where …` — only
    the *leading* clauses that compare a column with a constant go to the
    database. Reorder so both do. The `like` clause, wherever it sits,
    stays with the evaluator.

### Ciphers (33–38)

Text as a vector of numbers; the same arithmetic doing new work. No tables
at all, which is part of the point.

33. **Letters.** `"" vs "HELLO"`. An empty separator splits into letters.
34. **Letters as numbers.** `ord "" vs "HELLO"`. A is 65, Z is 90.
35. **A Caesar cipher.** The one-liner. *Do not show it whole.* Build it at
    the prompt a verb at a time — codes, minus 65, plus the shift, `mod
    26`, plus 65, `chr`, join — and run `\s` on it at the end.
36. **Try every shift.** Define `caesar` as a function of two arguments,
    then `'til 26`. `"KHOOR" in …` finds the plain text; `in` is the word
    they met in the arrays chapter, doing what it does.
37. **Count the letters.** `select n: count c by c from flip (,"c")!,"" vs
    msg`. The `flip` of a one-column dictionary makes a table so the query
    form can group it. E is probably the commonest — check.
38. **A Vigenere cipher.** The shifts come from a key word repeated:
    `(count "" vs msg)#(ord "" vs kw)-65`. Taking more than a vector has
    starts it again from the front — say so once, and it is theirs.

### Pythagoras and harmony (39–45)

No data, no queries: only division. The chapter that convinces people the
arithmetic is the point, and the one that uses the four ways of looking
(`waves`, `circle`, `grid`, `ruler`) as part of the answer.

39. **Harmonics.** `110*1+til 8`, drawn as waves.
40. **Intervals are ratios.** `(1_h)%-1_h` — drop one from each end and
    divide. The first three are the octave, the fifth and the fourth.
41. **Stacking fifths.** `1.5 xexp til 5`. `xexp` is a word between two
    nouns; power without precedence.
42. **A scale from fifths.** Fold each ratio into an octave: work in logs
    to base 2 and drop the whole part, or divide by the right power of 2.
    The result is the major scale, from nothing but 3 over 2.
43. **The comma.** `(1.5 xexp 12)%2 xexp 7` — twelve fifths miss seven
    octaves by 531441 over 524288, about 23.46 cents. *To the doctor: you
    have now computed, from one ratio, why a piano is out of tune.*
44. **Two notes, one wave.** `(sin t)+sin 1.5*t`. The regularity in the
    chart is what the ear hears as harmony; compare `sin 1.06*t` and watch
    it swell and fade.
45. **The Lambdoma.** `{n%x}'n`. Every cell on the diagonal is 1: the same
    note, reached in different ways.

### Number sequences (46–51)

The `sequences` table stores twenty famous integer series as rows of
name, idx, value — seeded by the language's own one-liners and regenerated
by `just reset-data` — plus the hailstone stopping times for starting
numbers 1 to 100 (idx is the start, value the steps to 1). The chapter
turns the table into questions.

46. **The table of series.** `select value from sequences where name="fib"`.
47. **Count the terms.** `select n: count value by name from sequences`.
48. **Total each series.** `select total: sum value by name from sequences`.
49. **The longest hailstone walk.** `1#"value" xdesc select idx, value from
    sequences where name="hailstone"` — the start 97 takes 118 steps.
50. **The series with the most terms.** `1#"n" xdesc select n: count value
    by name from sequences` — hailstone has 100 rows.
51. **Powers above 100.** `select idx, value from sequences where
    name="powers2", value>100` — two where clauses both have to hold.

## A catalogue of wrong turns

Every one of these was made, and caught, the day this guide was written;
each says what the doctor sees and what to say.

1. **Everything to the right belongs to the verb.** `2*3+4` is 14. A
   monadic verb reaches over everything on its right: `_bid%0.5` is floor
   of (bid÷0.5). A dyadic verb's right operand is everything on its right:
   `a%b%c` is `a%(b%c)`; `a*b,c` is `a*(b,c)`; `w@0<105` is `w@(0<105)`;
   `4%3,1.25` is `4%(3,1.25)`. *Say:* read from the right; parenthesize
   anything on the right of a verb that is more than one noun; in a list
   written with commas, parenthesize anything that is not a plain number.
2. **The minus (q's spacing rule).** A minus immediately before digits is
   part of a negative number, except after a name, constant, `)` or `]`
   with no space, where it subtracts: `3.5 -1` is a two-item list,
   `x -1` applies `x` to `-1`, while `3.5-1`, `x-1`, `x - 1` and
   `(a+b)- 1` subtract. `- 5` is negate five (also `-5`), and `abs -3 2`
   is absolute value of the list `-3 2`. After a word, a minus before
   anything at all subtracts: `exp -x` is `exp` less `x`, and the error
   reads `type -: function against ints`; negate with the word `neg`:
   `exp neg x`. There is no signed plus: `+5` and `+ 5` both say `nyi`.
   Lists of literals separate with any whitespace, including tabs.
3. **x, y and z belong to the function.** A lambda whose body mentions
   `z` takes three arguments, even when `z` was meant as a local name —
   the error is `rank {}: takes 3 arguments, given 1`. Name locals
   anything else.
4. **Nulls are values.** A comparison with one is false; aggregates skip
   them; arithmetic carries them; and whole-number arithmetic that runs
   past the ends wraps, which can land on the null:
   `9223372036854775807+1` is `0N`.
5. **An atom is not a one-item vector.** `1~(,1)` is `0b`. `,` enlists.
   Most verbs accept an atom where a list is wanted — that is scalar
   extension, not equality, and the difference matters when the puzzle
   asks for a shape.
6. **Indexing never fails.** `7 8 9@5` is the null, not an error. That is
   what makes gathers safe and off-by-ones quiet; check with `null` when
   an index was supposed to be there.
7. **A grouped result needs aggregates.** `select price by sym` is a rank
   error, because a group's column is many values. `first`, `last`,
   `avg`, `sum` each say what to keep.
8. **where runs left to right, and only leading constant comparisons go
   to the database.** `explain` shows the split; a clause after a computed
   one is the evaluator's work, which is sometimes fine and sometimes the
   difference between a second and the clock.
9. **The limits are measurements, not punishments.** The ten-second clock,
   the 64,000,000-cell read and the 50,000,000-item vector each say which
   they are and why; each has a way round (narrow the where, group in
   steps, or take it to the prompt, which has no clock).
10. **Booleans are numbers.** `avg won` is a win rate; `sum clicked` is a
    count of clicks; `where won` is a clause by itself.

*To the doctor:* every one of these is a sentence you will be glad to have
read before you meet it. Keep the list beside you for the first fortnight.

## Checking the work

The project checks itself, and the same commands check the doctor.

- `just check` runs `spec/conformance.txt` — the language's own definition,
  a file of `expression => expected` lines (a long line can wrap while its
  delimiters are open or the next line is indented). *To the doctor:* read
  it. Any line you can rewrite three ways and have all three agree, you
  understand.
- `just examples` holds the console's examples against values known from
  outside: exact probabilities from a made-up market, the comma in cents, a
  pangram's letter count, a fit against a line of known slope.
- `just euler` works the first fifteen Project Euler problems against their
  published answers, with the time each took.
- Answers are matched by value and shape, floats within a relative
  millionth. Book answers quoted to four decimals pass as written; where a
  book states a tolerance, state it too:
  `0.01>max abs fit-1.479 0.993 2.055`.
- `grad` is measured by nudging, not exact: about eight figures for points
  near one in size, less as numbers grow. The honest check is against a
  hand-derived slope, as the learner file does.
- `\s expr` at the prompt — and **Steps** under a console result — list
  every application right to left with its value. `explain select …`
  shows what the database was asked and what the evaluator kept.

## Where the puzzles lead

**The Little Learner.** `examples/learner.txt` follows the book chapter by
chapter — a line, lists of lists, the loss, the slope, walking downhill,
curves and planes, batches, momentum and two further ways of stepping, and
a first small network — each step stating what should come out, all of it
checked. Two honest differences to say up front: slopes here are measured
by nudging where the book builds an exact method (they agree to about eight
figures at the book's scale), and the names are this language's. A reader
who has finished the ciphers and harmony chapters can start the file at
line one.

**Dive into Deep Learning.** The groundwork the puzzles build — whole-array
arithmetic, queries, functions, repetition, seeded randomness, the descent
forms — covers what the early chapters ask for: linear regression from
scratch (synthetic data, squared loss, gradient descent, agreement with
`lsq`), softmax regression (a stable softmax is three words), multilayer
perceptrons (the learner file's network already learns the absolute value),
and the optimization chapter, whose menagerie — SGD, momentum, RMSProp,
Adam — is already written and checked in the learner file. What waits: the
chapters that want fast matrix products and exact differentiation. Those
are the design notes' next steps, not small additions, and saying so to a
doctor is itself the lesson: every tool has a scale it is honest at. The
stage-by-stage plan, with the books' own requirements checked against both
codebases, is `docs/learning-path.md`.

**A shape for eight weeks.** Week 1: the arrays and trading chapters, the
first hour twice. Week 2: the ad exchange chapter, and one example of each
kind on the console page. Week 3: ciphers; the doctor writes a shift
cipher of their own. Week 4: harmony and the statistics examples; `lsq`
and `cor` on data of their choosing. Weeks 5–6: the learner file, a
section a sitting, at the prompt with `\s` close by. Week 7: a network of
their own on data they load with `load "file.csv"`. Week 8: a question
worth answering, answered in a script, checked like everything else here.

## The lineage

The pieces of this environment have ancestors worth knowing by name, and
the names teach.

**The primer at a console.** IBM's *APL\1130 Primer* (1968, on the
bitsavers shelf beside that machine's other language manuals) taught an
array language to non-programmers with the method this guide repeats: sit
at the terminal with the book beside you, try the text's calculations, and
"add variations or explorations of your own; that's one of the advantages
of a conversational system: it's so easy to experiment." Its chapter on
order of execution abolishes precedence and teaches the right-to-left rule
with the same read-aloud move this guide uses — a 1968 answer to the same
surprise.

**The teaching machine.** Skinner's programmed instruction — small steps,
an answer required at every frame, confirmation at once — reached the same
shelves, as IBM's own *COBOL Programmed Instruction* volumes sitting beside
the APL primer. The Learn page is that idea with a real evaluator behind
it: every answer computed, every target honest, the next puzzle opened by
the last one solved. Guy Steele's birthday talk for Dan Friedman — whose
Little books carry the same question-and-answer form, and whose foreword
opens *The Little Learner* — walks from Lisp's own papers to Skinner's
machines; the through-line is unbroken.

**The recent lineage.** Papert's turtle and Mindstorms gave the object to
think with; Bret Victor asked that the program be seen as it runs; manim
narrates a transformation one frame at a time. The console's preview, its
scrubbable numbers, the turtle, and the steps that play are this project's
answer to each.

## Housekeeping

`just verify` is the one command that says the project is healthy: format,
lint, build, the test suite, the language against its definition, the
examples against outside values, and the Euler answers. Run it before
handing anything over. `just reset-data` restores the tables from the
fixed seed; `GOODWARD_DATA` moves the data file; the prompt's history lives
beside it.
