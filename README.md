# Goodward

*Goodward*: towards the good. Each line you type is checked and answered, and each answer is a step nearer right.

A small array language in the kdb+/q family, written in Haskell, over tables
stored in DuckDB, with a web console and a game for learning it. It is a
proof of concept of the toolchain: a devenv shell that supplies everything,
a library with tests, a server, and a Nix-built binary.

## What this is for

A foundation for mathematical computation: a place where the arithmetic a
business depends on is written down briefly, run at once, and checked.

The ideas are old and well proven. Anyone who has written `A = B + C` over
whole arrays in Fortran will recognise the first of them.

- **Whole arrays at a time.** You say what happens to a column of numbers,
  not to each number in a loop. The loop is still there; you no longer write
  it, so you can no longer get it wrong.
- **A small vocabulary.** A few dozen words, each doing one thing to a whole
  list, and a handful of ways to combine them. All of it can be learned.
  Nothing is hidden in a library: an average, a correlation, a line of best
  fit are each a line or two you can read.
- **Short enough to check.** A calculation that fills a page of loops
  elsewhere is a few lines here. When a rule fits on the screen, the person
  who understands the mathematics can read the code, and a colleague can
  review it in a sitting.
- **Ask, and see.** You type a line and the answer comes back, with a chart
  when one fits, the line as typeset mathematics, and every phrase explained
  with its meaning, value and source span; the steps it took are there too
  if you want them — and while you type, a preview follows along; the numbers
  in the line sit under the result as chips a hand can drag or the keyboard
  can step; the steps will play themselves one at a time.
  Working this way is a conversation with the data.
- **Data and calculation side by side.** Tables are part of the language. A
  query is an expression like any other, and a result is a value you can
  name and carry on from.
- **The same answer every time.** Random numbers come from a seed you can
  see, so a simulation can be rerun exactly. The language itself is defined
  by a file of examples that anyone can run.
- **One small program.** A prompt at the terminal, a script runner and a
  web page are the same binary.
- **Works without the public internet.** The page's styles, htmx, Alpine
  and ECharts are vendored under `assets/vendor/` and embedded in the
  binary, so the console and charts work on a tailnet or classroom without
  a CDN.

Finance took to this style of tool decades ago for plain reasons: the
questions change by the hour, a wrong number is expensive, and the people
who understand the mathematics need to be able to read what the machine was
told. All three hold for a business that buys advertising in auctions.

What it is not: a general-purpose programming language. It does not build
web sites, move files about or talk to other systems. It is for the
calculation in the middle.

Coworker pickup: `HANDOFF.md`. Current state in one screen: `docs/state.md`. Design: `docs/design.md`.
Teaching with it: `docs/teaching.md`. Working through the books after the
puzzles: `docs/learning-path.md`. BQN/APL heritage audit and parity design:
`docs/audit-bqn-apl.md`, `docs/parity-design.md` (with the checked companion
`examples/heritage.txt`). Combinator pickup order:
`docs/combinator-wishlist.md`.
History and learnables: `docs/handoff.md`.
Forward view: `docs/roadmap.md`. Ideas for the next teaching pieces:
`docs/wishlist.md`.

## Quick start

```
devenv shell          # GHC, cabal, HLS, fourmolu, hlint, just, DuckDB
just run              # the web console at http://127.0.0.1:8080  (PORT changes the port, HOST the interface)
just serve-ts         # the same, on the tailnet (HOST=ts finds the Tailscale address)
just repl             # a prompt at the terminal
just test             # the test suite; warnings fail the build
just package          # result/bin/goodward
just fetch-movies     # optional: download the movie database (see below)
just fetch-fashion    # optional: download Fashion-MNIST (see below)
just bench            # time the queries the speed target is stated for
just examples         # check the console's examples against values known from outside
just verify           # fmt, lint, tests and every check, in one command
just browser-install  # outside devenv: npm ci + Playwright Chromium
just browser-test     # Playwright browser tests against a temporary server
```

The first `just run` generates the sample tables into `data/goodward.duckdb`
— `trades`, `syms`, `auctions`, and the `sequences` table of twenty famous
integer series plus the hailstone stopping times, seeded by the language's
own one-liners (set `GOODWARD_DATA` to keep it elsewhere). The server
listens on the loopback address only.

On a Tailscale network, `just serve-ts` serves the console to the other
machines of the tailnet: `HOST=ts` binds the machine's Tailscale address,
found by asking the `tailscale` CLI, and the console answers as
`http://<tailscale-ip>:8080` and as the machine's `…ts.net` name. It still
answers only requests addressed to this tailnet — loopback names, any of
Tailscale's `100.64.0.0/10` and `fd7a:115c:a1e0::/48` addresses, and
`*.ts.net` names — so an address outside them gets nothing. `HOST=0.0.0.0`
binds every interface, the LAN included; `tailscale serve` in front of a
loopback console works too, its host name ending in `ts.net`.

On a tailnet that is not yours alone, set `GOODWARD_TOKEN`: the console
then answers only requests that carry it — the cookie the page keeps after
one visit as `http://…/?token=…`, or `Authorization: Bearer …` for curl.
The comparison is not constant-time; this is a secret for a personal
tailnet, not for strangers. A token that is empty, or carries characters a
cookie value cannot, is refused at startup: an operator who set one meant
a gate, and silence would leave it open. The cookie carries no `Secure`
flag — the console is plain http, and the transport is already
WireGuard-encrypted.

## At the terminal

The same binary is a prompt, a script runner and a one-shot evaluator.

```
goodward                      # a prompt; \h for help, \q or Ctrl-D to leave
goodward -e '+/1+til 100'     # evaluate one expression and print it
goodward run report.txt       # run a script; several files share one session
goodward lesson my-lesson.txt # check a Guide lesson file without the test suite
some-command | goodward run - # a script from standard input
```

At the prompt an error or Ctrl-C ends the statement, never the session: what
you have defined stays defined. `\t expr` times an expression, `\l file`
runs a script inside the session, `\v` lists your names. History is kept
beside the data file.

A script is one statement a line. A line that starts with white space
continues the one above; blank lines and lines starting with `/ ` are
skipped. A definition prints nothing; anything else prints its value. The
first failure stops the script, names the file and line, and exits non-zero.

A lesson author can check a Guide lesson file in one command without the
Haskell toolchain: `goodward lesson FILE` parses the text, runs every
frame's Given lines, opening line, `want` and reference answer over a
file-capable in-memory DuckDB store (with the sample tables seeded),
and reports the passing counts or every failure with its frame and reason
(parse errors name the file, line and reason).

```
/ win rate and spend by exchange
wins: select rate: avg won,
    spend: (sum paid)%1000
  by exchange from auctions
wins
```

The prompt, scripts and the web console all use the same data file, and
DuckDB lets one program at a time open it. Stop the web console before
starting a prompt on the same file, or point one of them elsewhere with
`GOODWARD_DATA`.

## A catalogue of solved problems

`examples/euler.txt` solves the first fifteen Project Euler problems, a few
lines each, with the published answer beside each one. `just euler` checks
every answer and prints how long each took. On an Apple-silicon laptop most
take under 50 milliseconds; adding up the primes below two million takes
about 0.9 seconds, finding the first triangle number with over 500 divisors
about 1.5 seconds, and stepping half a million halve-or-triple chains at
once about 6 seconds. Three of the problems come with a large block of
digits that is not copied here; those are written as functions and checked
on small made-up cases.

`examples/learner.txt` is a companion for working through *The Little
Learner* in this language in place of the book's Scheme, a chapter at a
time: a line, lists of lists, the loss, the slope of the loss, walking
downhill, curves and planes, learning from a few points at a time, momentum
and two further ways of stepping, and a first small network that learns the
shape of the absolute value. Each step states what should come out and
`goodward check examples/learner.txt` confirms it. Slopes are measured
by nudging, where the book builds an exact method; for the small problems
of a first course the answers agree to about eight figures for points near
one in size; the error grows with the square of a number's size.

`examples/rankboost.txt` compares two ways of ranking items by several
measures: a weighted product, where someone chooses the powers, and
RankBoost, which learns from pairs of items known to be better or worse. On
made-up data, learning is far ahead when being good means clearing a bar
(0.96 of pairs ordered correctly against 0.80), and a product with roughly
the right powers is ahead when the truth is itself a product (0.95 against
0.92). The file states both results and checks them.

`examples/linear.txt` works the second chapter's linear regression as a
checked file: synthetic data from a seeded line, the hand gradient
checked against the nudged one (the book's own move in 2.3), minibatch
SGD over a seeded shuffle, agreement with `lsq`, and weight decay
shrinking the weights.

`examples/softmax.txt` works the third chapter at toy scale: three
seeded clusters of two features, the cross-entropy, the derived gradient
of 3.1 checked against the nudged one (to 1e-9), accuracy 1.0 checked.
`examples/softmax-wide.txt` works the same chapter at 784 features, the
width the chapter's real data has: 360 points in three seeded classes
where forty features a class carry it and the rest is noise, the same
gradient checked against the nudge at a tame width (27 parameters) and
used as written at the full width (2352 parameters, too many to nudge),
250 steps of minibatch descent, all 360 points named right and the loss
down from 15.2 to 0.00002. The chapter's real pictures are one `just
fetch-fashion` away, in the store as table `fashion`.

`examples/mlp.txt` works *Dive into Deep Learning*'s fourth chapter: a
2-8-3 relu network on seeded three-class data, trained on `grad` with
dropout between the layers and momentum, plus weight decay shrinking the
weight norm. The exact gradient through dropout and the hidden layer is
checked against the nudge, and the held-back points are named at 0.85 or
better.

`examples/softmax-fashion.txt` and `examples/mlp-fashion.txt` work
chapters 3 and 4 on real Fashion-MNIST pixels from the store: 600 pictures
(500 train, 100 held back), 784 features each. After `just fetch-fashion`,
run them with `goodward check --data`. Softmax regression gets 0.78 on
the held-back pictures, and a 784-16-10 relu MLP with dropout and
momentum gets 0.74; both check the exact full-width gradient against the
hand formula to 1e-9.

`examples/gann.txt` checks the geometry and cycles of W. D. Gann's trading
method as lines in this language: the square of nine as `turtle 200#89`,
the wheel of turns and cycles, swing highs and lows, retracements, price
bands, a fitted trend line, and an honest backtest — a ten-day trend rule
against random entries with the same number of days in the market, compared
across five seeds. No new words were added for it; the console keeps a
group of examples called Gann.

`examples/boas.txt` is a companion for the chapters of Mary Boas's
*Mathematical Methods in the Physical Sciences* that work today: complex
numbers by pairs (chapter 1) — addition, multiplication, conjugate,
modulus, division, polar form, Euler's identity, De Moivre powers and the
cube roots of unity, all checked to 1e-9 — then series and expansions
(2), partial derivatives through `grad` (4), quadrature (5), vectors (6),
Euler and RK4 for ODEs (8), special functions from power series —
Legendre, Bessel J0 (12–13) — and probability by Monte Carlo (15). Complex
numbers stay a pairs convention with no value shape or literal syntax;
the decision is recorded in `docs/design.md`.

`examples/iris.txt` is the capstone of *The Little Learner*'s thirteenth
chapter: the 150 flowers, a 4-8-3 stack of relu blocks, the l2 loss
written unscaled so the book's small learning rate bites, the gradient
derived by hand the way *Dive into Deep Learning*'s fourth chapter works
it and checked against the nudged one, and 2000 revisions at the book's
learning rate. All 15 flowers held back from training are named right.
A revision is a pass over the data, the hidden biases begin above zero
so no relu unit is born dead, and the whole file runs in a few seconds.

## The language on one screen

The **Primer** page (`/primer`) is the full learner's reference: every rule,
how words and adverbs combine, and the corner cases, with every example a
click from the console and checked by the test suite. The **Recursion**
page (`/recursion`) is its companion for SICP / *The Little Schemer*
recursion habits: the step-plus-adverb shapes, the meaning of `{...}`,
`?`, `@`, `/` and `\`, side-by-side translations, and the loop traps.
This is the one-screen version.

It reads right to left with no precedence: `2*3+4` is 14.

Each glyph has two meanings, chosen by whether a noun stands on its left:

| Glyph | Alone | Between |
|---|---|---|
| `+` | | add |
| `-` | negate | subtract |
| `*` | | multiply |
| `%` | reciprocal | divide |
| `!` | `til` | make dictionary |
| `#` | `count` | take |
| `_` | floor | drop |
| `,` | enlist | join |
| `@` | `first` | index |
| `&` | `where` | min / and |
| `\|` | `reverse` | max / or |
| `=` | `group` | equals |
| `<` | `iasc` | less |
| `>` | `idesc` | greater |
| `~` | `not` | match |
| `?` | `distinct` | find |
| `^` | `asc` | |

Adverbs follow a verb: `+/` reduce, `+\` scan, `f'` each. `name: expr`
defines a name.

Functions follow q. `{x*x}` takes `x` (and `y`, `z` if the body uses
them); `{[t;cut] …}` names its parameters. A two-body lambda writes a
monadic body and a dyadic body separated by `||` — `{x+1 || x-y}` is the
same as `valences[{x+1};{x-y}]`, with one parameter on the left and two on
the right. Semicolons separate statements inside a function, names made
inside stay inside, and the last statement is the result:

```
rate: {(sum x)%count x}
shade: {[t;cut] select kept: avg minwin<=(1-cut)*bid by exchange from t where won}
pick: {[scores;n] c: sums scores%sum scores; count'group {+/x>c}'rand[4;n]}
shade[select from auctions where date=2026.01.05;0.1]
```

A function of one argument under `/` is repeated, as in k and q:
`{x*2}/[5;1]` five times, `{x*2}/[{x<100};1]` while a test holds, and
`{(x+2%x)%2}/ 1.0` until the answer stops changing (Newton's method for the
square root of 2). With `\` every value along the way is kept.
`?[test;a;b]` chooses between two values item by item.

Several lines typed into the web console run as a script, all or nothing;
newlines are whitespace inside an expression, and a script statement,
check-file line or lesson expression field (`open:`, `want:`, `answer:`)
continues across lines while its parentheses, brackets or braces are open
(or when the next line is indented).
Under each result, the line is typeset by default as mathematics
(vendored MathJax TeX→SVG, offline, with long statements laid out in
aligned multi-line display blocks, standard notation such as `\log_b x`,
`x^y`, `cases` and `\operatorname{...}`, and TeX source in a folded
disclosure); **Explain this expression** opens the phrase cards, each with what the
phrase does, its value when one was computed, and its source span;
clicking a phrase marks the matching part of the source. **Steps**
lists every application the expression made, right to left, with its value
and the rule that fired; clicking a step marks the matching part of the
source and playing walks the highlights and values; at the prompt,
`\s expr` lists the steps. Chart tooltips name the axes and show the index
beside the value, for example `index 0 · value 10`, instead of a bare
series value. The **Textbook** page (`/textbook`) gathers every example
from the console into chapters, shows each line's mathematics, and runs a
line in a scratch session with its explanation open.
Beside the result, a compact dock keeps **Examples**, **History**,
**Glyphs** and **Words** visible as four stacked panels with bounded scrolls.
Examples show every subject as a visible chip and every example in the
chosen subject as a visible list — click any line to fill and run it; the result
sits in a bounded HUD panel that scrolls internally instead of stretching
the page. Words lists every word and glyph of the language, one line each
with a runnable example, filtered as you type. A fresh console offers its
first steps one click away, then a calm room's map with four ways in —
learn the language (Guide), practise (Learn), explore with knobs (Explore)
and use it on a book (Books) — each with its promise, current progress and
next step, plus visible tiles for Textbook, Primer, Recursion and Tables;
Quick start opens with the same map. A line worth keeping can be copied as a link or
downloaded as a script. When a line fails, a short line under the error
says the rule behind it, and offers a line to try. The
**Quick start** page in the console takes one program apart a line at a
time, for a reader with no background. The **Primer** page is the language
and syntax reference — how expressions combine and the corner cases worth
knowing — every example one click into the console. The **Recursion** page
is the translation guide for recursive habits from Scheme-shaped languages:
the loop shapes, the special syntax (`?`, `{`, `@`, `/`, `\`), and the traps.
The **Guide** page is a
primer you can type in, with all seventeen lessons kept as text files in
`examples/guide/`: short frames in the style of a teaching machine, each with a
line that runs live while you edit it, a check that says whether it gives
the value the frame asks for, a hint on a miss, what to notice on a hit, and
a link to the next frame. The last five build complex arithmetic from pairs,
draw the Mandelbrot set by escape time, walk a chapter of *The Little
Learner* as frames — **The loss, beside The Little Learner**, with a link to
the long companion section — teach **Reading a chart** (axes, zero guides,
start/end paths, square cells, colour scales and stacked waves) and
**Groups and joins** (`group`, `select ... by` and `lj` on the sample
tables). The **Textbook** page (`/textbook`) gathers all of the console's
worked examples into chapters with their mathematics and a *Run & explain*
button. The **Books** page is the map of the
two books this language is being worked through — *The Little Learner* and
*Dive into Deep Learning* — with every piece of code on it one click from
the console; each map row also opens the companion file's section in the
**companion reader** (`/companion/<file>/<section>`), where the prose sits
beside runnable check cells that see the definitions above them and compare
against the file's own `=>` value; the two Fashion-MNIST companions join the
reader when `fashion` is in the store and show the `just fetch-fashion`
recipe when it is not. The **Explore** page is the room to play in: nine
experiments whose numbers are named knobs a hand can move — a descent's
step size, a turtle's turning angle, the Mandelbrot set's span and step
budget — each shell loading its default answer in its own request, and a
worksheet of cells kept side by side in one sheet session; a
sheet keeps its cells and order across reloads, can be saved as a script,
and has a clearly-labelled Forget this sheet control. The
**Teaching** page (`/teach`) is the lector's local view of puzzle and Guide
progress, saved sheets and recent console history, with separate resets for
each. Guide lessons and companion sections have printable student copies
(with writing space) and answer keys, and the Primer and Recursion guide
print as reference booklets.

Words: `sum avg min max med dev`, `sums maxs mins deltas prev next`, `last`,
`div mod in like null`, `flip cols meta xasc xdesc lj value trans rotate windows replicate`, `outer` (outer product), `assert` (fail unless true), `catch` (apply, else fallback), the combinators `atop over before after constant swap valences choose` (function values with both valences), prelude helpers `identity left right twice twiceF`, `undo` (explicit unary inverses), `under` (structural and computational Under), `cells` (apply a function to each major cell of a vector, list or table), `atdepth` (apply a function at a bounded nesting level of nested vectors, lists and dictionaries), `tables`, `load`,
`sin cos tan asin acos atan sinh cosh tanh sqrt exp log abs`, `xexp` (power), `xlog` (logarithm to a base), `wavg cor bin lsq`,
`mavg msum mmax mmin`, `rand`, `gauss n` (standard normals, from the same seed),
`dropout` (zero each item with probability p, the rest scaled to keep the average, from a
seed), and for text `vs sv ord chr upper lower`.

Combinators are functions you build from functions: `atop[f;g]` does
`f[g x]` with one argument and `f[g[x;y]]` with two, `over` applies `g` to
both arguments then `f`, `before` preprocesses the left argument and
`after` the right, `constant[v]` ignores its arguments, `swap[f]` exchanges
or reuses them, `valences[f;g]` picks a one-argument `f` or two-argument
`g`, and `choose[f;options]` dispatches on the index from `f`. A data
operand is a constant, so `before[0;<] 3` is `0 < 3`. `examples/combinators.txt`
is the checked companion; `grad` severs exact slopes at a combinator and
falls back to nudging honestly.

`undo[f;x]` applies an explicit unary inverse (`-`/`neg`, `%`, `exp`/`log`,
`sqrt`/`{x*x}`, `|`/`reverse`, `trans`, `identity`, plus fixed
`before[n;rotate]`, translation/scaling and fixed-base `before[b;xexp]`/
`before[b;xlog]`); anything else fails `nyi` rather than guessing.
`under[f;g;x]` is structural Under when `g` is a selector (`first`/`@`,
`last`, `after[@;i]`, index vectors/masks, `before[n;#]`, `before[n;_]`,
a table column `after[@;"col"]`), applying `f` to the selected part and
placing it back with shape/type checks. Otherwise it is computational
Under, `undo[g; f[g x]]`, and `under[f;g;w;x]` transforms both arguments
through `g` before applying dyadic `f` and inverting. General lambda
inversion remains deferred; `examples/undo-under.txt` and
`examples/structural-under.txt` are the checked companions.

`cells[f]` returns a one-argument function applying `f` to each major cell:
each atom of a vector, each top-level item of a list (ragged lists allowed),
or each row dictionary of a table. `atdepth[n;f;x]` applies `f` at nesting
level `n` of vectors, lists and dictionaries (depth 0 is the whole value;
ragged branches end early unchanged; tables below depth 0 are refused);
non-function operands are constants. General rank modifiers, fills and true
high-rank arrays remain deferred, as decided in `docs/rank-design.md`;
`examples/cells.txt` and `examples/rank-depth.txt` are the checked companions.

Functions remember: a function made inside another keeps that function's
names, so `adder: {[n] {x+n}}` gives `adder 5` as a function that adds 5.
`grad[f;point]` gives the slope of f for each number of the point — exact
where the chain of arithmetic holds (one pass, whatever the parameter
count), measured by nudging wherever it does not, and the same call
either way. `shape` and `rank` describe lists of lists. With these,
gradient descent is one line: `{x-0.01*grad[obj;x]}/[1000;0 0.0]`.

Ways of looking: five words say how the web page should draw a value,
without changing it. `waves` draws each list of a list as its own wave, one
above the next. `circle` places numbers from 0 to 1 round a circle (one
turn of the circle is one octave, or one day, or one of anything that comes
round again). `grid` shades a list of lists as cells — or a dictionary of
`data`, `x`, `y` and optional `xName`/`yName` when the axes have physical
coordinates, as the Mandelbrot picture does. `ruler` marks numbers
from 0 to 1 along a line. `turtle` takes the turns a turtle makes, in
degrees, and draws the path it walks from where it stands: `turtle 4#90`
is a square, and `turtle 200#89` is the spiral that turns 89 degrees at
every step. A plain list of numbers still draws as a line, and
labels against numbers as bars. Charts name their axes, keep one unit on
both axes for a coordinate path, mark start and end, shade grid cells
squarely with a numeric colour key, and carry no arrowheads that would
claim an infinite line.

Statistics: `w wavg x` is an average weighted by w; `x cor y` is how
closely two lists move together; `x bin y` finds which band of an ascending
list each y falls in; `n mavg x` (and `msum mmax mmin`) work over a moving
window; `y lsq (ones;x)` fits a straight line and gives its start and slope.

The language is defined by `spec/conformance.txt`: lines of
`expression => expected` that `just check` runs. Names are borrowed from k
and q as remembered and were not checked against their documentation; where
they differ, that file is what counts.

Text splits and joins: `"," vs "a,b"` splits and `"-" sv x` joins. An empty
separator splits text into its letters, `ord` gives their codes and `chr`
turns codes back, so a Caesar cipher is arithmetic on a vector:
`"" sv chr 65+(3+(ord "" vs "HELLO")-65) mod 26` is `KHOOR`.

`rand 500` is five hundred numbers from zero up to one; `rand[7;500]` is the
same from seed 7. A seed always gives the same numbers, so a simulation can
be repeated exactly: `sums rand[7;500]-0.5` is a random walk. `rand n` is
`rand[1;n]`: the seed you do not name is 1. `gauss n` is n standard normal
numbers, from the same seed.

A minus is part of a negative number when it is written immediately before
the digits with no space between, except that after a name, a constant, `)`
or `]` with no space it is subtraction — q's rule: `3.5 -1` is two numbers,
`x -1` applies `x` to `-1`, while `3.5-1`, `x-1`, `x - 1` and `(a+b)- 1`
subtract. `- 5` is the monadic negate of `5`, so it also gives `-5`. After a
word, a minus before anything at all subtracts too: `exp -x` is `exp` less
`x`; to negate first, use the word `neg`: `exp neg x`. There is no signed
plus: `+5` and `+ 5` are both errors, because `+` alone has no meaning. And
with no precedence, `a*b,c` works out `a*(b,c)`: parenthesize when in doubt.

Queries are part of the language:

```
select avg price, sum size by sym from trades where date=2026.01.05, size>100
update notional: price*size from trades
explain select title from titles where kind="movie", year=1999
```

`explain` shows which columns are read and which `where` clauses DuckDB
applies while scanning; everything else, grouping included, runs in the
Haskell evaluator. `save name` stores a session table, `drop name` removes
one, `load "file.csv"` reads a local CSV or Parquet file.

Nulls: `0N` (integer), `0n` (float), empty text. Any comparison with a null
is false; aggregates skip nulls; `null x` tests for them. Arithmetic on
whole numbers wraps: `9223372036854775807+1` is `0N`.

## Data

| Table | Rows | What |
|---|---|---|
| `trades`, `syms` | 1,000,000 and 20 | Generated. A week of trades in invented symbols. |
| `auctions` | 1,000,000 | Generated. A week of ad auctions as a bidder sees them. |
| `titles` | about 13 million | IMDb's public title files, fetched by `just fetch-movies`. |
| `fashion`, `fashion_test` | 60,000 and 10,000 | Fashion-MNIST, fetched by `just fetch-fashion`. One row a picture: `idx`, `label`, and `p0` … `p783`, each a gray level 0 to 255. |

`just fetch-movies` downloads two files from `datasets.imdbws.com` (a few
hundred megabytes) into `data/downloads/`. IMDb offers them for personal,
non-commercial use; they stay on your machine and `data/` is not committed.

`just fetch-fashion` downloads Fashion-MNIST's four IDX files (about 30
megabytes, MIT licence; the project's bucket first, the GitHub mirror
of the same files second, because the bucket has been seen to fail)
and imports them. The pictures reach the language
as a matrix of rows: `trans` turns a list of rows into its columns, so
`value` on a table gives its columns and the pixel columns are what
remains after the first two:

```
t: select from fashion where idx<1000
x: trans (784#2 _ value t)      / 1000 pictures of 784 gray levels
y: first 1 _ value t            / the label of each picture
```

A picture is 784 numbers from 0 to 255; `x % 255.0` scales them, as d2l's
third chapter does. The direction matters here and teaches a rule: dividing
by zero is null in this language, so `255.0 % x` fills every black pixel
(a 0) with null, while `x % 255.0` makes it 0.

## Measured on an x86_64 Linux laptop

The numbers depend on the machine, and on the executable's RTS options
(`-N1 -A64m`: one evaluation at a time, so parallel garbage collection only
cost time — see the design notes). Write and read are as the test suite
prints them; the rest are medians from `goodward time`.

| What | Time |
|---|---|
| Write a million rows, three columns | about 780 ms (test suite) |
| Read a million rows, two numeric columns | about 21 ms (test suite) |
| `select avg price by sym from trades` | about 150 ms (target: under 500) |
| `select sum size by sym from trades where date=2026.01.05` | about 33 ms |
| Click rate by site, device and exchange (3,200 groups) | about 0.6 s |

## Known limits

- One user, one session, one evaluation at a time.
- In the web console an evaluation is stopped after 10 seconds. The prompt and scripts have no limit; Ctrl-C stops a statement. An evaluation that recurses without bound is stopped and reported in a moment either way: the interpreter's stack is bounded at 64 MB.
- A scan may bring a limited amount into the evaluator (64,000,000 cells,
  a text cell counting as eight); narrow it with a `where` DuckDB can apply.
- The web console answers only requests addressed to this machine — its
  loopback names, Tailscale's `100.64.0.0/10` and `fd7a:115c:a1e0::/48`
  addresses, and `*.ts.net` names — and only posts sent by its own page
  (they carry the `HX-Request` header). With curl, add `-H 'HX-Request: true'`.
- A request body that declares itself bigger than a mebibyte is refused.
  A chunked body with no `Content-Length` is not capped; the evaluator's
  own limits still apply.
- Grouping evaluates each group separately, so keys with very many distinct
  values are slow. `docs/design.md` lists the next steps for the planner.
- The packaged binary is a Nix build and needs the Nix store it was built in.
- Bulk storage uses `duckdb-ffi` directly (chunk reads, appender writes);
  DuckDB's interrupt is called when an evaluation runs out of time.

## Licence

Public domain, under the Unlicense: see `UNLICENSE`. Use it for anything.

What that covers is this project's own code, examples and writing. It does
not cover things the project fetches or links to when you run it:

- the libraries it is built with (DuckDB, the Haskell packages) and the
  four browser libraries vendored under `assets/vendor/` (and embedded in
  the binary) keep their own licences; see `assets/vendor/README.md` for
  versions, sizes and hashes;
- the movie files `just fetch-movies` downloads are IMDb's, offered for
  personal, non-commercial use, and are never part of this project;
- the Project Euler problems belong to projecteuler.net. `examples/euler.txt`
  describes them in its own words and gives its own solutions, and leaves
  out the blocks of digits three of them come with.
