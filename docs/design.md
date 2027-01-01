# Goodward in Haskell — design

First written 23 December 2026. See `README.md` for how to run it.

## Intent

A proof of concept that answers one question: is modern Haskell a pleasant
place to build a small array-language database with a web console?

The model is the kdb+/q family: a terse array language whose tables are just
dictionaries of columns, with a SQL-like `select … by … from … where` form
built into the language. The page is in the spirit of the BQN site: type an
expression, see the result immediately, and learn the language by playing.

It is a standalone project with no outside code dependencies. Success
is: enter the devenv shell, run one command, and interact with real local
compute on a million-row table; run another and get a packaged binary.

## Goals

1. `devenv shell` supplies the whole toolchain; nothing is installed by hand.
2. `just run` serves the console on `127.0.0.1`; `just package` produces a
   self-contained binary; `just test` runs the tests; `just fetch-movies`
   adds the movie database.
3. A small array language, parsed and evaluated in Haskell.
4. Tables persist in a local DuckDB file and are queried with a q-style
   `select` form.
5. A "learn the language" game with checked puzzles.
6. The page is server-rendered HTML with no build step: litewind for
   styles, htmx for interaction, Alpine for small client state, ECharts for
   charts.

## Non-goals

- Compatibility with q, k or BQN. The language borrows their shape only.
- Glyph input. Primitives are ASCII symbols and words.
- More than one user, authentication, or any network exposure.
- Matching kdb+ or Polars for speed. Interactive on a million rows is enough.

## Anti-goals

- Haskell reduced to passing SQL strings to DuckDB. The evaluator does the
  computing; DuckDB stores and scans.
- A game whose checks are faked. Every puzzle answer is evaluated by the real
  evaluator and compared with a real expected value.
- A custom visual language. The page uses the lite stack as documented.

## Approaches considered

| Approach | Trade-off |
|---|---|
| SQL console over DuckDB | About a third of the work; Haskell is only plumbing. |
| Array language in Haskell, DuckDB as the store (chosen) | More work; the language and its planner are where Haskell earns its place. |
| Array language with its own on-disk column files (kdb-style splayed tables) | Closest to the model; spends the effort on a file format rather than the language. |

The second was chosen. Using DuckDB as the store also gives
Parquet and CSV loading for free.

## Toolchain

All versions come from `nixpkgs-unstable`.
Checked on this machine on 2026-12-23:

| Piece | Choice |
|---|---|
| Compiler | GHC 9.12 (`haskellPackages` default on the day of the build) |
| Build | cabal, one package: a library, an executable, a test suite |
| Editor support | haskell-language-server, fourmolu, hlint |
| HTTP | servant-server 0.20 on warp |
| HTML | lucid2 |
| Parsing | megaparsec 9.7 |
| Columns | `vector` (unboxed for numbers) |
| DuckDB | `duckdb-ffi` 1.5 (the C API directly: chunk reads, appender writes, interrupt); DuckDB 1.5.5 |
| Tests | hspec, with hedgehog for evaluator laws |
| Tasks | `just` |

The first plan named `duckdb-simple`; the build uses `duckdb-ffi` alone,
because whole columns move a chunk at a time through the C API (a million
rows of two numeric columns read in about 8 ms) and the row-at-a-time
binding is not needed.

Language edition `GHC2021`, `-Wall`, warnings fail the build in `just test`.

## The language

**Parsing.** `src/Array/Parse.hs` is a small megaparsec 9.7 parser-combinator
grammar, not a PEG engine: the term/verb shapes follow ksimple, `try` is
kept to the few lookaheads that need it, and `ParseSpec` plus the
conformance file pin every shape. Keeping it an explicit combinator
grammar is the deliberate choice; a typed-PEG dependency is not planned.
Its one deliberate whitespace rule is q's for negative constants: a minus
immediately before digits is part of a negative number, except directly
after a name, constant, `)` or `]` (then it subtracts) — so `3.5 -1` is a
list and `x -1` applies `x` to `-1`, while `x-1`, `x - 1` and
`(a+b)- 1` subtract. The canonical examples are pinned in `ParseSpec`,
`EvalSpec` and `spec/conformance.txt`; the parser has no signed positive
literal and `+` has no monadic meaning, also as in q. Any whitespace,
including newlines, is a separator inside an expression, so a list or call
can be spread over several lines in parentheses or brackets. Scripts split
statements one to a line, continuing a statement when a line is indented or
while `()`, `[]`, `{}` or a double-quoted string is left open. Check files
(`expr => want`), companion files and lesson expression fields (`open:`,
`want:`, `answer:`) use the same continuation rule through
`Array.Script.logicalLines`, keeping the logical item's first line number
for diagnostics.

Evaluation is right to left, and no verb binds tighter than another:
`2*3+4` is 14.

**Values.** Atoms: integer (64-bit), float, boolean, text, date, time
(milliseconds since midnight). Vectors of each. Lists of mixed values.
Dictionaries. Tables (a dictionary of equal-length columns). Functions.

**Missing values.** Each type except boolean has a null. `null x` tests for
it. Any comparison involving a null is false (the SQL rule, so that a clause
gives the same answer wherever it runs). Aggregates skip nulls.

**Match.** `x ~ y` is true when the two values have the same shape and equal
contents: an integer equals a float of the same value, floats match within a
relative 1e-9, and order matters for vectors, rows, columns and dictionary
keys. The game uses this same rule to check answers.

**What is kept from ksimple.** The reference k interpreter at
`kparc/ksimple` (`ref/a.c`, 27 lines) is the model for how the core is put
together, and these points of it are requirements here:

1. **One glyph, two meanings.** Each symbol has a monadic and a dyadic
   meaning, chosen only by whether a noun stands on its left. The primitives
   are one table with those two columns, as ksimple's `f[]` and `F[]` are.
2. **A small kernel; everything else is defined from it.** Words such as
   `sum` or `til` are names for kernel expressions (`+/`, monadic `!`), and
   verbs are derived from each other where they can be (ksimple's subtract is
   add of the negation). A test states each such identity.
3. **One way to build a result, one way to extend atoms.** ksimple's `r(n,e)`
   ("the vector of n items given by e at i") and its atom/vector cases in
   `Add` are each written once and reused by every element-wise verb, not
   repeated per verb.
4. **The evaluator is a screenful.** Right to left: a verb first means apply
   it monadically to the rest; a noun first means, if anything follows, apply
   the next verb dyadically to it and the rest. Queries and definitions sit
   around that core, not inside it.
5. **Indexing never fails.** An index out of range gives a null, as ksimple's
   `xi` gives 0.
6. **Errors are short and named**: the kind and the verb, e.g. `rank #`,
   with `nyi` for a glyph that has no meaning at that valence.

Naive implementations are fine; this shape is what matters.

**Kernel glyphs.**

| Glyph | Alone (monadic) | Between (dyadic) |
|---|---|---|
| `+` | — (`nyi`) | add |
| `-` | negate | subtract (add of the negation) |
| `*` | — (`nyi`) | multiply |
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
| `?` | `distinct` | find (index of) |
| `^` | `asc` | — (`nyi`) |

**Primitives.**
Words in this table that the kernel covers are names for the kernel form:

| Kind | Names |
|---|---|
| Arithmetic and comparison, applied element-wise with scalar extension | `+ - * %` (divide) `= <> < > <= >=` `&` (min/and) `\|` (max/or) |
| Structure | `,` join, `#` take, `_` drop, `@` index, `!` make dictionary, `reshape`, `rotate`, `windows`, `replicate`, `til`, `count`, `first`, `last`, `reverse`, `distinct`, `where` (Booleans or counts), `group`, `asc`, `desc`, `iasc`, `idesc` |
| Combining | `outer[f;x;y]` (APL outer product / BQN Table) |
| Combinators | `atop[f;g]`, `over[f;g]`, `before[f;g]`, `after[f;g]`, `constant[v]`, `swap[f]`, `valences[f;g]` (first-class function values with one- and two-argument meanings; non-function operands are constants; exact slopes sever and fall back to nudging), `choose[f;options]` (dispatch by index); prelude helpers `identity`, `left`, `right`, `twice`, `twiceF` |
| Cells and depth | `cells[f]` (one-argument function applying `f` to each major cell: atoms of a vector, top-level items of a list, row dictionaries of a table), `atdepth[n;f;x]` (apply `f` at non-negative nesting level `n` of vectors, lists and dictionaries; ragged branches end unchanged, tables refused below depth 0; general rank/fills deferred) |
| Undo/Under | `undo[f;x]` (explicit unary inverse table: `-`/`neg`, `%`, `exp`/`log`, `sqrt`/`{x*x}`, `|`/`reverse`, `trans`, `identity`/`{x}`, plus fixed rotation/translation/scaling and fixed-base `xexp`/`xlog`; anything else is `nyi`), `under[f;g;x]` (structural selection/placement for `first`/`@`, `last`, `after[@;i]`, index vectors/masks, `before[n;#]`, `before[n;_]`, table columns `after[@;"col"]`; otherwise computational `g` inverse around `f`), `under[f;g;w;x]` (dyadic computational only) |
| Error handling | `assert x` / `assert[msg;x]` (returns x or fails with kind `assert`), `catch[f;x;fallback]` (session-rolling recovery) |
| Aggregates | `sum`, `avg`, `min`, `max`, `med`, `dev` |
| Running | `sums`, `maxs`, `mins`, `deltas`, `prev`, `next` |
| Modifiers | `f/` reduce, `f\` scan, `f'` each |
| Definitions | `name: expr`, lambdas `{x+y}` with implicit `x y z` |
| Text | `like` (match with `*` and `?` wildcards) |
| Text as vectors | `sep vs text` split, `sep sv texts` join (as in q; an empty separator gives the letters), `ord`, `chr`, `upper`, `lower` |
| Numbers | `rand n`, `rand[seed;n]` (zero up to one, repeatable), `gauss n` (standard normals, from the same seed), `sin cos sqrt exp log abs`, `x xexp y` (power) and `b xlog x` (logarithm to base b), as in q |
| Tables | `flip`, `cols`, `meta`, `tables`, `lj` (left join on every column the two tables share) |

**Functions.** As in q: `{x*x}` with implicit `x y z`, or `{[a;b] …}` with
named parameters; statements inside are separated by `;`, names assigned
inside are local, and the last statement is the value. A function sees the
names of the function that called it. Several statements may also share a
line at the top level, and several lines typed into the console run as one
script, all or nothing.

Combinator values are functions too: `atop`, `over`, `before`, `after`,
`constant`, `swap`, `valences` and `choose` are built from function or data
operands (data operands act as constants) and take one or two arguments.
Each combinator is valenced (`takesOne` is false), and a dual reaching one
severs the exact chain under that combinator's name, so `grad` falls back
to nudging honestly. User-written two-body lambdas landed as K2:
`{mono || dyad}` is parser sugar for `valences[{mono};{dyad}]`, with one
parameter required on the monadic side and two on the dyadic side; each
body keeps the ordinary lambda parameter list and `;` statements, and
fixed-arity lambdas are unchanged (see `docs/valences-design.md`).

Undo and Under are explicit and partial: `undo[f;x]` applies the listed
unary inverse table (including fixed rotation, translation, scaling and
fixed-base power/log combinator forms), and `under[f;g;x]` is structural
Under when `g` is a selector (`first`/`@`, `last`, `after[@;i]`, index
vectors/masks via `after[@; &mask]`, take/drop via `before[n;#]`/`before[n;_]`,
table columns via `after[@;"col"]`) or computational `g` inverse around `f`
otherwise; `under[f;g;w;x]` is dyadic computational only. Anything not
listed fails `nyi`; selections check range, uniqueness, shape and type,
and take past the end does not cycle (see `docs/undo-under-design.md` and
`docs/structural-under-design.md`). A dual reaching `undo` or `under`
severs the exact chain under that word's name.
`cells[f]` returns a one-argument function over the current nested-list
model: major cells are vector atoms, top-level list items or table row
dictionaries; ragged lists are allowed, atoms and dictionaries are type
errors, and general rank modifiers, fills and high-rank arrays stay
deferred (see `docs/cells-design.md`). `atdepth[n;f;x]` is the bounded G1
depth traversal: depth 0 is the whole value, depth 1 its direct items
(vector/list items, dictionary values with keys kept), and deeper levels
descend into nested containers; ragged branches that end before the depth
stay unchanged, tables are refused below depth 0, constants act as
functions, and a dual severs under `atdepth`. The array-model decision
(keep nested lists, cycling take, no fills) and the future migration list
are in `docs/rank-design.md`.

**Repeating.** A function of one argument under `/` or `\\` is applied to
its own result, as in k and q: `f/[n;x]` n times, `f/[test;x]` while the
test holds, `f/ x` until the answer stops changing (within the match
tolerance; called off after 100,000 rounds). `\\` keeps every value. A
function of two arguments still folds a list. `?[test;a;b]` is q's
item-by-item choice. Together these cover root finding, fixed points and
simulations where each step depends on the last.

**Steps.** While evaluating, the evaluator can note each application the
expression itself makes, with its value, in the order they happen. The
console shows them folded under the result and the prompt prints them with
`\s`. What happens inside a function or a query is not listed. The idea is
borrowed from the BQN site's staged walk-throughs.

**Query form.**

```
select avg price, sum size by sym from trades where date=2026.01.05, size>100
update notional: price*size from trades
```

`select` and `update` are syntax, not functions. Column expressions are
ordinary expressions of the language evaluated with column names bound to
column vectors. `by` groups; `where` clauses apply left to right, each
narrowing the rows the next one sees.

**Planning (the Polars idea).** A `select` is turned into a plan before it
runs. The plan reads only the columns the query mentions, and comparisons of
a stored column against a constant are sent to DuckDB as a `WHERE`.
Everything else runs in the Haskell evaluator. `explain select …` prints the
plan, showing which columns are read and which clauses were sent to DuckDB.

Only the leading run of `where` clauses can be sent to DuckDB, and only when
each compares a stored integer, float, date, time or text column with a
constant. A `select` whose filters are all pushed, whose keys are bare
columns and whose values are simple supported aggregates (`sum`, `avg`,
`min`, `max`, `count`/`#` over one column) is grouped and aggregated in
DuckDB, with the evaluator's null-skipping, empty-table, type and key-order
rules kept by casts, null normalization (SQL NULL, empty text, NaN floats
and null bools) and ordering; supported aggregates are listed in
`supportsAgg`, and complex expressions or unsupported aggregates run in
Haskell. A query must give the same answer with and without pushdown;
property tests and StoreSpec's external-row null test run both ways and
compare, nulls included. The grouped output is still checked against the
cell limit (the input rows are not, since the store never brings them into
Haskell).

**Persistence.**

- `save name` writes a table to the DuckDB file; `drop name` removes it.
- Names not bound in the session resolve to stored tables.
- `load "path.parquet"` and `load "path.csv"` return a table.
- Session bindings are in memory and lost on restart; stored tables survive.
- Stored column types are BIGINT, DOUBLE, BOOLEAN, VARCHAR, DATE and TIME.
  On `load`, narrower integers widen to integer and decimals and narrower
  floats become float. A column of any other type (a timestamp, a nested
  type) fails the load with a `type` error naming the column; nothing is
  silently converted or dropped.
- `load` takes a local file path, absolute or relative to the working
  directory. URLs and glob patterns are refused, and DuckDB's remote-file
  extension is never loaded.

**Errors** name the kind (`parse`, `type`, `length`, `rank`, `name`,
`assert`) and, for parse errors, point at the position. An error never takes
the server down. `assert` raises the `assert` kind on a false condition;
`catch[f;x;fallback]` restores the session bindings on a runtime failure
and returns or calls the fallback, while parse errors and already-committed
store writes stay outside its rollback (see `docs/parity-design.md`).

**One evaluation at a time.** The session sits behind a lock; a second
request waits its turn. A failed or cancelled evaluation leaves the session's
bindings as they were.

**At the terminal.** The same binary gives a prompt (`goodward`), a
script runner (`goodward run FILE…`, `-` for standard input) and a
one-shot evaluator (`-e EXPR`). The prompt is a session that an error or
Ctrl-C never ends. Scripts are one statement a line, with indented lines
continuing the one above. These run without the web console's time limit.

**Limits.** An evaluation is cancelled after 10 seconds: the evaluator checks
the deadline between primitive applications, and a running DuckDB call is
interrupted if the binding exposes DuckDB's interrupt, otherwise allowed to
finish (a scan of the sample table is well under a second). The page shows
the first 200 rows or elements, with the full count.

**Speed target.** `select avg price by sym from trades` returns in under
500 ms on this machine. That is the bar for "interactive"; no further tuning
is asked for.

## Sample data

Three data sets: finance, where this family of tools lives; ad auctions,
a second field with the same kind of arithmetic; and a real public database.

**Finance (generated).** On first run the program generates a `trades` table
(date, time, sym, price, size; one million rows; fixed random seed; invented
ticker symbols) and a small `syms` reference table (sym, sector), and stores
them in `data/goodward.duckdb`. `just reset-data` regenerates them. This is
the home ground of q and its relatives, and needs no download.

**Ad auctions (generated).** An `auctions` table of one million rows, a week
of auctions as a bidder sees them: date, hour, exchange, format, campaign,
site, device, floor, bid, minwin (the least that would have won), won, paid
(null when lost), clicked. First-price: a winning bid pays what it bid. Two
hundred invented sites with a few carrying most of the traffic, four
exchanges, four devices, twelve campaigns. No real partner, site or
campaign names.

**Movies (a real public database).** `just fetch-movies` downloads IMDb's
public non-commercial data files (title basics and title ratings, a few
hundred megabytes compressed, on the order of ten million titles) into
`data/downloads/` and imports them as one stored `titles` table: id, kind
(movie, tvSeries, short, …), title, year, minutes, genres, rating, votes.
Rating and votes are null for unrated titles. The files are fetched to the
user's machine for personal use and are never committed or bundled, as
IMDb's terms require. The import is done by DuckDB from the downloaded
files; the running console still never reads remote files.

`titles` is deliberately too big to pull whole into the evaluator: it is
where sending `where kind="movie"` to DuckDB and reading only the mentioned
columns visibly matters, and `explain` shows why. A query that drags every
title's text into Haskell may hit the 10-second limit; that is the lesson,
not a defect.

## The page

One chassis with a view per surface, switched by htmx with
`hx-push-url`. The header groups the surfaces by purpose — **Work**
(Console, Explore), **Learn** (Quick start, Guide, Learn, Books) and
**Reference** (Primer, Recursion, Tables) — so the whole room is visible at
once on a wide screen and wraps rather than disappearing on a narrow one.
The current link is marked with `aria-current="page"` and synced after an
htmx swap.

```
┌ Goodward  [local]   WORK  Console · Explore   LEARN  Quick start · Guide · Learn · Books   REFERENCE  Primer · Recursion · Tables ┐
│  Console · Ask the data                         [Explore experiments →] [Quick start]                 │
│  ┌ Expression ───────────────────────────────────────────────────────────────┐                         │
│  │ > select avg price by sym from trades                         [Run ⌘↵]   │                         │
│  └───────────────────────────────────────────────────────────────────────────┘                         │
│  ┌ result HUD ───────────────────────────────┐  ┌ Examples ─────────────────┐                         │
│  │ sym   price                               │  │ subject chips · active line│                         │
│  │ AAA   101.3   … 12 rows                   │  ├ History ───────────────────┤                         │
│  │ Steps ▸                                   │  ├ Glyphs ────────────────────┤                         │
│  └───────────────────────────────────────────┘  └ Words ────────────────────┘                         │
└────────────────────────────────────────────────────────────────────────────────────────────────────────┘
```

- **Console.** Expression input; the result is a server-rendered fragment: a
  table for tables and dictionaries, a line of values for vectors, and a
  small ECharts line or bar under numeric vectors and two-column results.
  Each result carries its elapsed time. The result lives in a bounded HUD
  panel (`result-hud` / `hud-body`) that scrolls internally, so a long table
  or chart does not stretch the page; the side column is a compact stack of
  four tools — **Examples**, **History**, **Glyphs** and **Words** — each
  visible with its own count and bounded scroll rather than hidden behind a
  tab. Examples show every subject as a chip (the full catalogue rides as
  JSON) and every example in the chosen subject as a visible, scrollable list
  of runnable buttons — no pager hiding the rest — so the catalogue is
  browsable and comparable at a glance (Smashing Magazine's pagination
  research finds users browse far fewer items behind pagers), and History stays
  out-of-band-swappable and clickable to re-run. The HUD header has
  **Focus** (expands the result over the viewport, Escape exits) and
  **Compact** (tightens table rows) controls; small screens tighten dock
  bounds and wrap the header controls, and print resets focus mode and hides
  the controls. While the console is being
  typed it answers on its own, against a session a preview cannot change; a
  run cancels any pending or in-flight preview so an older answer cannot
  replace it; the numbers of the line sit under the result as drag chips
  with a fine-controls panel; and the steps of an evaluation can be played,
  one application at a time. A fresh console's room map now names all four
  ways in — Guide, Learn, Explore and Books — and lists Primer, Recursion
  and Tables as visible tool tiles.
- **Explore.** A page header, an index of every experiment that jumps to
  its card, experiment cards with the knobs and rewritten line beside the
  scoped result, and the worksheet with its add/save/forget toolbar and a
  quiet disclosure for the session rules. Each knob is a native range with
  a visible track, endpoints, reset, named preset chips and a touch-sized
  thumb; a drag keeps one answer in flight per card and queues only the
  latest value, so the server lock never carries stale moves.
- **Quick start.** One program (a day's bidding report) taken apart a line
  at a time, written for a reader who has not programmed and does not know
  what an ad auction is. Every piece is a link that opens it in the console
  with the lines it depends on.
- **Learn.** The game, below.
- **Tables.** A card per stored table: row count, columns with types, a
  "query it" link that pre-fills the console.

The stack's rules: litewind, htmx, Alpine and ECharts are vendored under
`assets/vendor/` at pinned versions, embedded in the binary, and served
locally with their integrity hashes kept in one module; colours in a small
theme stylesheet of the project's own; no arbitrary-value classes; charts
hydrated by an inline script in the fragment (dispose, then init, data from
a JSON blob); every interpolated value escaped. All assets are embedded in
the binary, and the CSP names no external host.

**One interface layer.** The tool pages share a small design system rather
than repeating utility strings: `Web.UI` supplies the page header, section
heading, card, panel heading, badge, button classes/functions, view link
attributes and tool tile, and `assets/theme.css` + `assets/app.css` hold the
matching tokens (`--surface`, `--border`, `--text`, `--radius`,
`--shadow-sm`, `--focus-ring`) and `gw-*` component rules. Console, Explore,
Glossary, Learn, Guide and the companion reader use the same buttons, cards
and headings; every interactive control gets one visible `:focus-visible`
ring. Consistent patterns follow from the same rules: headings name each
surface, the experiment index is a labelled navigation landmark, status
counts sit in the heading row, progressive disclosure is a labelled
`<details>` rather than a hidden tab, and a tool that exists is visible
before it is opened. The living style guide is this section plus `Web.UI`
and the two stylesheets; a new component belongs there before it is copied
into a view.

**Ways of looking.** A learner builds intuition from a picture that matches
the idea, so five words tag a value with how to draw it: `waves` (lists as
waves stacked one above the next, the way a string's harmonics are usually
drawn), `circle` (positions from 0 to 1 round a circle, as a scale is drawn
round the octave), `grid` (a list of lists as shaded cells, as the Lambdoma
is drawn), `ruler` (positions along a line, as stops on a string) and
`turtle` (the turns a turtle makes, in degrees, drawn as the path it walks,
in the order it walked it). The value itself is unchanged and is shown
below the picture when a chart fits, so data never pushes the visualization
down; every collection shape (table, dictionary, vector and list) shares
the same bounded `.result-scroll` preview and the same 200-item cap with a
"showing 200 of N" note when it is truncated.

Charts are part of the first build. A chart's data travels in the fragment's
JSON blob, thinned to at most 2,000 points with the full count shown.

**How a chart tells the truth.** A chart is a claim about values, so it
follows a few rules that keep the picture honest (Tufte's graphical
integrity and data-ink, and the Little Learner's warning that an arrow at
the end of a line can promise more than the data):

- **No arrows.** An axis or path carries no arrowhead claiming it extends
  indefinitely; a plotted line joins only the observed points, and a path
  marks its **start** and **end** so its direction is legible.
- **Name the axes and show the ticks.** A vector's x axis is its zero-based
  `index`, a labelled series takes its label column's name, a path uses
  `x` and `y`, and a grid uses `column` and `row`. Lines may scale to the
  data when zero is out of view; the tick labels say where the axis lies.
  A line that crosses zero draws a quiet zero guide, so the origin is where
  the ticks say it is, not where a picture implies.
- **Keep one unit on both axes for a coordinate path.** A square trajectory
  looks square and a diagonal walk really is 45 degrees, so geometry is
  not stretched by the shape of the chart box. Grid cells are square for
  the same reason; a Mandelbrot grid is not a rectangle.
- **Colour needs a key.** A heat grid's shading is explained by a small
  colour scale stating its numeric minimum and maximum; missing cells stay
  blank. Rows and columns are labelled from zero, matching the language's
  indices — unless the grid is handed a dictionary with physical axes:
  `("data";"x";"y";"xName";"yName")!(rows;xs;ys;"re";"im")` carries the
  coordinate labels and names, so the Mandelbrot grid shows its real and
  imaginary parts rather than sample indices. A plain list of rows keeps
  the zero-based index labels.
- **Data-ink, not chartjunk.** One accent colour, light gridlines, no boxes
  or shadows inside the plot, direct start/end labels rather than a legend
  for one series, and marks on the observed points of a short series.
- **Say what is not shown.** Thinning is stated in a note under the chart,
  each chart carries an `aria-label` describing its kind, counts and axes,
  and reduced motion removes animation.
- **Hover names the point.** Series and bar tooltips use the chart's own
  axis names (`day 1 · sales 10`; for a bare vector `index 0 · value 10`),
  path tooltips name the x and y axes and the point's order, and user text
  in a tooltip is escaped. The index is shown beside the value rather than
  as an unlabelled series default.

**Steps that explain themselves.** The Steps table under a result is the
program seen as it runs, so each step carries more than a value:

- **The source and its span.** A step records the statement it came from
  and the character span of the subexpression it applied. Spans are lined
  up by tokenizing the source and the formatted step expression with
  whitespace and grouping parentheses ignored; when the same subexpression
  occurs twice, the rightmost unused occurrence wins, since evaluation runs
  right to left. A formatter mismatch leaves the span empty rather than
  pointing at the wrong text.
- **The rule in one honest phrase.** Each step names what fired: a monadic
  verb taking its whole right side, a dyad on two atoms or item by item,
  scalar extension where one atom meets every item, an overhang where
  shapes meet by row and column, a fold or scan or each, a call or an
  index. What happens inside a function or a query is still not listed —
  that deliberate rule stands.
- **Interaction.** The Steps panel shows the source line; clicking a step
  or pressing Enter/Space on its row marks the matching subexpression in
  the source and lights the row; *Play the steps* walks the rows in order,
  redrawing the chart from each step's value when it has one, and a click
  stops playback. Reduced motion still yields through the chart draw path.
- **Charts stay alive.** A redraw reuses the living ECharts instance and
  clears its options rather than disposing it (a disposed instance leaves
  the old object in hand and blanks the canvas); pending render timers are
  cancelled per chart, and a chart waits for ECharts and a non-zero box
  size before drawing, retrying if the embedded script arrives late.

**The explainer and the textbook.** Every result carries a folded
`Explain this expression` panel (`Web.Explain`), alongside the steps:

- **Mathematics, offline.** The syntax tree is emitted as TeX and typeset
  in the browser by the vendored MathJax 4.1.3 `tex-svg` bundle (Apache-2.0,
  `assets/vendor/mathjax-4.1.3-tex-svg.js`, SHA-384 pinned): SVG output
  with no external fonts, no CDN and no network access. CSP allows the
  renderer's `data:` font fallback and blob worker locally; the script is
  re-typeset after every htmx/result swap. The folded `TeX source`
  disclosure keeps the raw source inspectable.
- **Journal-style layout.** Server-side TeX formatting turns multi-line
  statements, lambda bodies, call arguments, vectors and long binary
  expressions into `aligned` display blocks with commas and assignment
  alignment, rather than one unbroken line. Nested expressions are
  parenthesised so right-to-left grouping is unmistakable; `til n` renders
  as the range `{0, 1, …, n-1}`, `x xlog y` as `\log_x(y)`, `x xexp y` as
  `x^y`, conditional choice as `cases`, window verbs with subscripts, and
  operators are ordinary mathematical symbols (`\times`, `\bmod`, `\in`,
  `\le`, `\operatorname{...}` for non-standard words). Long formulas scroll
  rather than clip; the TeX is stable across page swaps.
- **Visible math by default.** The aligned mathematics block sits under
  the result and is always visible, before anything is clicked; the
  `Explain this expression` disclosure opens the phrase cards, source line
  and TeX source. Phrase rows are a stacked list (phrase and value on top,
  meaning and inline math below) rather than a cramped five-column table.
- **Every phrase.** The tree is walked in evaluation order (right to left)
  and each expression phrase gets a plain-language meaning, the evaluator's
  rule when a step fired for it, its value when known, its depth, and its
  source span matched by `matchSpans`. Literals, names, lambdas, adverbs,
  calls, repeat/fold/scan/while forms, queries and assignments are all
  described; functions and queries still do not expose inner execution
  steps.
- **Interaction.** Clicking or activating a phrase row marks its span in
  the source line and lights the row, using the same source highlighter as
  steps. The panel starts folded like Steps so the scrub row stays close to
  the result in the HUD; the textbook opens it automatically after
  *Run & explain*.
- **The textbook.** `/textbook` (`Web.Textbook`) turns the console's checked
  example catalogue into chapters, each card showing the title, source and
  mathematics; *Run & explain* evaluates the line in a fresh session through
  `/textbook/run`, scoped to the card, never touching the console session,
  and opens the result, chart, explanation and steps in place. Every example
  is still the same checked line as the console's Examples panel.

**Numeric controls and motion.** Controls share one motion vocabulary
(`--motion-fast`, `--motion-base`, `--motion-chart`, `--motion-flash` and
`--ease-out-ui` in `theme.css`) and one result-swap path. A scrub chip
rewrites its literal by source span, so repeated literals stay distinct;
its panel offers a native slider, number field, nudge buttons, a Fine step
and Reset for touch and precision. Reset writes the literal back verbatim,
including tiny decimals and exponent notation. The result HUD preserves the
living chart (clearing stale marks on a chart-kind change and ignoring
stale resize listeners), an active scrub row and its focus across swaps;
changed scalar and list numbers tween for ~170ms while changed table cells
flash briefly. `runExperiment` and `/preview` each keep one request in
flight and queue only the newest value, aborting stale previews on view
navigation or history restore, and show a quiet "updating…" state after
160ms. Focus mode makes the background `inert` and traps Tab inside the
HUD. View navigation crossfades `#view` through htmx's View Transitions
hook; result swaps opt out so canvases stay crisp. Every JS motion checks
`prefers-reduced-motion`, and the global stylesheet reset removes CSS
transition, animation and view transitions for a hand that asks for less.
The `browser-test` recipe runs the Playwright suite in `test/browser/`
against its own temporary Goodward server and database (`npm run
browser:test`; the Playwright config starts `test/browser/server.js`, or
uses `BASE_URL` for an existing server). The devenv shell supplies Node and
sets `PLAYWRIGHT_BROWSERS_PATH` from nixpkgs' `playwright-driver.browsers-chromium`
(matching the pinned Playwright 1.65.2), so `just browser-test` works inside
the shell with no manual browser path. Outside devenv, run `just
browser-install` once to run `npm ci` and install Playwright Chromium;
`CHROMIUM_PATH` can override a system Chromium. It is deliberately outside
`just verify` so the core health check stays free of browser downloads. The
suite exercises living chart reuse, kind-switch cleanup, scrub
spans/panels/reset, focus mode inertness, view transitions and their
reduced-motion opt-out, Explore presets, worksheet cell targeting and
mobile layout.

## The game

Fifty-one puzzles in seven chapters. Two were added after the first build:
Ciphers (letters, codes, a Caesar cipher, trying every shift, counting
letters, a Vigenère cipher) and Pythagoras and harmony (harmonics,
intervals as ratios, stacking fifths, a scale from fifths, the comma, two
notes as one wave, and Kayser's Lambdoma; the examples also give tone
values in logs to base 2 and cents). Number sequences (queries against the
stored `sequences` table) is the latest chapter. The first four:

1. **Arrays.** Small vectors: arithmetic, right-to-left reading, `til`,
   reduce and scan, `where`, sorting, `group`.
2. **A trading day.** The `trades` table, with the questions the tools are
   actually used for: volume by symbol, volume-weighted average price,
   high/low/open/close per symbol per day, running maximum and drawdown,
   returns from `deltas`, biggest trades, volume by sector through a join
   with `syms`.
3. **An ad exchange day.** The `auctions` table: win rate by exchange, spend
   by campaign, click-through rate and cost per click by format, spend
   accumulated through the day, what was paid beyond the least that would
   have won, the win rate against the bid in 50-cent steps, and the share of
   wins a 10% lower bid would have kept.
4. **The movie database.** The `titles` table: films per decade, best-rated
   films with enough votes, how running times changed over the years, genre
   counts with `like`, reading an `explain` to see what DuckDB did. This
   chapter shows a "run `just fetch-movies` to unlock" card until the table
   exists.

Chapter 4 targets are computed from whatever snapshot was downloaded, by
running each puzzle's reference answer, rather than stored as fixed values.

Each puzzle shows a short explanation, the data, and the
target result. The player types an expression; the server evaluates it and
compares the value with the expected value. A wrong answer shows the
player's result beside the target. Each puzzle has one hint and, after three
tries, a reveal. Solving one unlocks the next. Progress is stored in the
DuckDB file. Puzzles are data (a Haskell list), and a test proves every
puzzle's reference answer produces its target.

## Chance, made repeatable

Buying in auctions leans on chance, and the console's examples show three
cases of it with a seeded `rand`: picking at random in proportion to a
score (scores 1, 3 and 9 are picked about 1, 3 and 9 times in 13, and a
zero score never), spreading a bid at random around a base price, and
seeing where winning prices cluster. Because a seed always gives the same
numbers, a simulation here can be repeated exactly and checked in a test.

## Standing target: The Little Learner

A student should be able to work through *The Little Learner* (Friedman and
Mendhekar) in this environment in place of the book's Scheme. What that
needs, against what exists:

- lists of lists of numbers to any depth, and arithmetic that reaches
  through them: present;
- functions as values, functions that return functions and remember the
  names of where they were made, and repetition (`revise` in the book is the
  repeat form of `/` here): present;
- a gradient operator: `grad[f;point]` is present, exact where the chain
  holds and measuring by nudging where a kernel severs it. The book builds
  automatic differentiation; that is now as built below;
- `shape` and `rank`: present;
- the book's later tools (random tensors, layers, a correlation layer) are
  each a short function once the above are in.

`examples/learner.txt` follows the book's order as a checked companion:
line, shapes, loss, slope, descent, a curve, a plane, batches, momentum,
the two further ways of stepping, and a three-unit network. All of it runs
in about a second.

A second, larger target is *Dive into Deep Learning*. Its early chapters
(linear and softmax regression, small multilayer networks) rest on the
same groundwork. Its later ones (convolutional and recurrent networks,
attention) still need the wider vocabulary and real-pixel chapters; exact
automatic differentiation and fast matrix products have landed, which is
what makes that next step reachable.

## Exact differentiation, as designed and now as built

Nudging costs two evaluations of the objective for every number being
learned, every step. Iris's 67 parameters cost 134 — fine at a few
seconds a run. The chapters after d2l's fourth have a hundred thousand
parameters; two hundred thousand forward passes a step is not a step.
The books derive by hand up to that point and no further, so the
language needs the real thing: reverse-mode automatic differentiation,
exact, in the language's own values.

Malt's design is the one taken (its Appendix A and the book's own
Scheme both work this way), with one change of representation: **the
shares are data, not closures** — `VDual` holds its primal and a list
of `Back` edges, each edge carrying `ShareOp` steps (SMul, SDiv, SNeg,
SRow, STake, SOuter, SMm, STrans, SSumDown) that the backward walk applies
with the language's own kernels. That keeps `Value` derivable (Eq,
Show) and keeps the walk inside the language: the backward pass is
itself an evaluation, ticked by the same deadline, printed by the same
steps if asked.

**Built and checked** (commit "The exact slope"): pointwise prims
(arithmetic, comparisons, exp log sqrt sin cos abs, min max) wrap duals
with shares the forward pass already computed; `mm` carries the hand
backward pass the iris file writes, and a batch meeting it routes
through one node so the walk does one big product rather than one per
row; the aggregates fold dual-bearing lists as duals; indexing and
taking keep the chain with scatter edges; `grad` takes the exact path
first and falls back to the nudge when a kernel severs the chain
(severing is counted, and only a clean forward pass is trusted).

Two bugs the probes earned, both permanent lessons:

- **A serial is assigned on first demand, not at call.** `mkDualV`'s
  counter ticks inside `unsafePerformIO` when the dual's fields are
  first read. A dual consumed during the forward pass gets its serial
  then, in creation order — but the routing node of a batched `mm` is
  *only held inside a back edge*, never consumed, so it took its serial
  at walk time, became the newest node in the graph, and was walked
  first with no gradient. The walk's serial-descending order silently
  trusted demand order. The routing node is now forced at birth
  (`rd \`seq\``). Any new dual whose consumer is lazy must be forced the
  same way.
- **The composed minus attached SNeg twice.** `x-y` runs as `x+(neg y)`;
  composed, the `neg` dual carries `SNeg` and the right side of `-`
  carries another, they cancel, and gradients flipped sign
  (conformance's own descent line climbed). With a dual present, minus
  takes its shares directly (`dual2 "-"` with a real sub kernel).

The earlier exact-vs-hand question is settled, and the answer was rule
one again: `examples/exact.txt` wrote the loss as `0|u mm p@2`, which
right-to-left parses as `0|(u mm p@2)` — relu after the second product,
a different network from the one the hand pass differentiated
(`(0|u) mm p@2`). With the parentheses fixed, exact, nudge and hand
agree; the four exact-vs-hand comparisons hold at `1.0e-9` (measured
around `1e-13`), and `exact.txt` has 18 checks.

`trans` now carries the chain too: a dual meeting `trans` gets the
`STrans` share (the pure reshape of its gradient), and the evaluator
lets `trans` through as a slope word. `examples/exact.txt` has the
network gradient to `1.0e-9`, and conformance pins transposing a dual.

All four book files now train with `grad` (their hand formulas remain
as cross-checks), and the honest whole-file timings before → after on
this machine are linear 0.04 → 0.05 s, softmax 0.06 → 0.11 s, iris
3.8 → 6.1 s, softmax-wide 0.8 → 1.0 s. The exact walk is slower than a
hand-tuned backward pass at these small widths; the win it promises is
independence of parameter count.

`examples/mlp.txt` is the chapter-4 file: a 2-8-3 relu network trained
on `grad` with dropout and momentum, weight decay checked, and the exact
gradient through dropout checked against the nudge. The real-pixel files
`softmax-fashion.txt` and `mlp-fashion.txt` train on 600 real Fashion-MNIST
pictures at 784 width with `goodward check --data`; both compare the exact
gradient to the hand formula at full width to 1e-9 (the MLP at 12,730
parameters). `#` (count) is shape-only and detaches rather than severing,
so per-row dropout length checks keep the chain.

What remains on the exact path: wider d2l runs after the performance
gate (group-aggregate pushdown landed; text reads measured in StoreSpec).

The `SSumDown` share is wired into the walk (a gradient summed down to
a scalar slot); `SRow` scatters into list and vector slots, a scalar
spread across its slot — which is how a bias's gradient becomes the sum
over a batch. `SOuter v False` puts the gradient on the right as a row
and `v` on the left as a column, the shape a row-vector `mm` matrix
needs. Shape mismatches at accumulation are loud (the length error names
the dual and its primal), never a silent drop.

Cost model, to keep honest: one forward pass plus a walk of the graph
the forward pass made — about 2–3 times a forward pass, independent of
parameter count. The walk allocates (immutable links, a fresh
accumulation table per evaluation) — allocation is the price of keeping
the language's values pure, paid per step, not per parameter.

## The exact-chain audit

C1's audit, written 26 December and checked by `test/ExactSpec.hs`:
every verb a differentiated body may meet is classified, and a small
expression for each verb proves the table against the live evaluator.
The audit reads the seven differentiating companion files
(`exact.txt`, `learner.txt`, `linear.txt`, `softmax.txt`,
`softmax-wide.txt`, `mlp.txt`, `iris.txt`), extracts every verb they
use, and fails if the table below does not name it. Each row's checked
expressions assert a known exact slope (or, for a severed verb, the
nudged one), observe the live sever counter, and require a quiet
teaching note whenever `grad` falls back to nudging. The audit found
two real bugs on the way: `xlog`'s shares had the base and argument
mixed up (its derivative was wrong), and monadic `@`/`first` returned a
dual unchanged instead of taking its first item (so `first` always
fell back to the nudge). Both are fixed and pinned by the audit.

Four verdicts, kept honest:

- **exact** — the chain carries a slope, with a share named in the
  table (or folds the pointwise shares).
- **detached** — the answer carries no slope by nature (a mask, a
  count, a comparison), so the dual detaches silently; the chain
  survives through any other use of the point.
- **severed** — the chain breaks; `severR` counts the verb, `grad`
  falls back to nudging, and a coach line names the verb and says the
  gradient is a finite-difference estimate, good to about eight figures
  for smooth functions.
- **plain** — seeded or index data, called with a plain count in the
  files. It is not a slope word; if a dual reaches one, the evaluator's
  guard severs and counts it the same way.

| Verb | Valence | Verdict | Why / share |
|---|---|---|---|
| `+` | dyad | exact | `dual2` with empty shares; the language's own addition kernel |
| `-` | monad, dyad | exact | `SNeg`; dyadic subtraction takes `dual2` directly with `[SNeg]` on the right |
| `*` | dyad | exact | `SMul` of the other side |
| `%` | monad, dyad | exact | reciprocal `SDiv x*x` then `SNeg`; divide `SDiv y` left and `SDiv y*y`, `SMul x`, `SNeg` right |
| `xexp` | dyad | exact | `SMul y*p` with `SDiv x` on the base; `SMul p*log x` on the exponent |
| `xlog` | dyad | exact | base `SMul log y`, `SNeg`, `SDiv x*(log x)^2`; argument `SDiv y`, `SDiv log x` |
| `exp` | monad | exact | `SMul exp x` |
| `log` | monad | exact | `SDiv x` |
| `sqrt` | monad | exact | `SDiv 2*sqrt x` |
| `sin` | monad | exact | `SMul cos x` |
| `cos` | monad | exact | `SMul -sin x` |
| `tan` | monad | exact | `SMul 1+tan^2 x` |
| `tanh` | monad | exact | `SMul 1-tanh^2 x` |
| `sinh` | monad | exact | `SMul cosh x` |
| `cosh` | monad | exact | `SMul sinh x` |
| `asin` | monad | exact | `SDiv sqrt(1-x^2)` |
| `acos` | monad | exact | `SDiv sqrt(1-x^2)` then `SNeg` |
| `atan` | monad | exact | `SDiv 1+x^2` |
| `abs` | monad | exact | `SMul sign x` (0 at zero) |
| `neg` | monad | exact | prelude `-x`: `SNeg` |
| `sum` | monad | exact | whole dual `Back d []`; a list of duals folds `+` with the language's shares |
| `avg` | monad | exact | `SDiv count` on the whole dual; a list folds `+` and divides by the count |
| `min` | monad | exact | `SMul` of the winner mask (ties choose the first) |
| `max` | monad | exact | `SMul` of the winner mask |
| `&` | dyad | exact | minimum: `SMul` of each side's winner mask |
| `\|` | dyad | exact | maximum: `SMul` of each side's winner mask |
| `mm` | dyad | exact | `SMul` for vector-vector, `SOuter`/`SMm` for matrix-vector and matrix-matrix; batched rows route one node and distribute with `STake` |
| `trans` | monad | exact | `STrans`; a list holding duals inside severs through `trans` |
| `@` | monad, dyad | exact | `dualAt`: `SRow` scatter on an item, gather on a vector of indices, valid indexes keep the chain; out-of-range or non-whole indexes sever as `@` |
| `first` | monad | exact | prelude `@x`; the monadic `@` takes item 0 with `SRow` |
| `#` | monad | detached | count is shape-only; the answer carries no slope, the chain survives through other uses |
| `#` | dyad | exact | take gathers `SRow` edges back into a dual; negative/repeating counts scatter correctly |
| `,` | monad, dyad | severed | enlist/join have no share; `severR` counts `,` |
| `distinct` | monad | severed | prelude `?x`; the mask/index result has no slope, `severR` counts `?` |
| `?` | monad, dyad | severed | distinct/find return selection data; `severR` counts `?` |
| `<` | monad, dyad | severed / detached | monadic grade severs at `<`; dyadic less is a comparison and detaches |
| `>` | monad, dyad | severed / detached | monadic grade severs at `>`; dyadic greater detaches |
| `<` / `>` / `=` | dyad, `<=` | detached | comparison masks carry no slope; `dual2` detaches them silently |
| `=` | monad | severed | group builds a dictionary of positions; `severR` counts `=` |
| `~` | monad, dyad | detached | not/match are Boolean data; `dual1`/`dual2` detach |
| `&` | monad | detached | `where` takes a Boolean mask (comparisons detach first); if a dual ever reaches `&` the guard severs it |
| `\|` | monad | severed | reverse reorders data; `severR` counts `\|` |
| `in` | dyad | detached | membership finds positions in the mask; the answer carries no slope |
| `_` | monad | detached | floor is shape/step data; `dual1` detaches silently |
| `floor` | monad | detached | prelude `_x`; same as `_` monad |
| `dropout` | dyad/3-arg | exact | prelude `(p<=rand[s;count x])*x%(1-p)`: the mask is plain, `*`, `%` carry the chain; `count` detaches silently |
| `rand` | monad, dyad | plain | seeded data from a plain count; not a slope word; a dual reaching it severs at the guard |
| `gauss` | monad | plain | prelude over `rand` and Box-Muller; seeded data, called with a plain count; not a slope word |
| `til` | monad | plain | prelude `!x` builds an index vector; not differentiable; a dual reaching `!` severs at the guard |
| `rank` | monad | severed | prelude `#shape x`; `shape` breaks the chain, `severR` counts `shape` |
| `shape` | monad | severed | shape is metadata; `severR` counts `shape` |
| `reshape` | dyad | severed | reshaping data severs; `severR` counts `reshape` |
| `lsq` | dyad | severed | least-squares fit is a solver, not a chain of elementary kernels; `severR` counts `lsq` |
| `idesc` | monad | severed | prelude `>x`; grade severs at `>` |
| `grad` | dyad | exact | the evaluator's own slope operator; it dualises the point and walks the chain, or nudges and notes the fallback |
| combinators | monad, dyad | severed | a dual in an operand or argument (including a closure's kept names) severs under the combinator's name (`atop`, `over`, `before`, `after`, `constant`, `swap`, `valences`, `choose`); `grad` falls back to nudging |
| `undo`, `under` | bracket words | severed | a dual in an argument or function closure severs under `undo` or `under`; `grad` falls back to nudging |
| `cells` | modifier value | severed | a dual in the applied argument or captured operand severs under `cells`; `grad` falls back to nudging |
| `atdepth` | bracket word | severed | a dual in the depth, operand or applied argument severs under `atdepth`; `grad` falls back to nudging |

The rest of the language's verbs either work only on tables, text, views
or queries (`tables`, `load`, `save`, `drop`, `select`, `update`,
`explain`, `flip`, `cols`, `meta`, `xasc`, `xdesc`, `lj`, `value`, `vs`,
`sv`, `ord`, `chr`, `upper`, `lower`, `grid`, `circle`, `waves`,
`ruler`, `turtle`) or are the remaining shape/statistic, control and
combining words (`last`, `sums`, `mins`, `maxs`, `deltas`, `prev`, `next`,
`med`, `dev`, `wavg`, `cor`, `bin`, `mavg`, `msum`, `mmax`, `mmin`,
`rotate`, `windows`, `replicate`, `outer`, `assert`, `catch`, `^`, `!`,
`_` dyad, `?` and the rest not named above). None is in the slope-word
sets: if a dual ever reaches one, the evaluator's guard calls `severR` with
its name and `grad` falls back to nudging with the same coaching note.
Every severing verb's fallback line says which word broke the chain and
that the number shown is the nudge's finite-difference estimate; it is
one sentence under the value, never a warning banner. Example:
`grad[{sum distinct x};1.0 2.0 3.0]` says `grad` could not carry the
chain through `?` and measured each number by nudging instead.

## Next steps for the planner

Group-aggregate pushdown (C4b) now runs simple grouped sums, counts,
averages, minima and maxima in DuckDB, including high-cardinality and
repeated keys; the `MatVec × MatRows` outer-product share shape was fixed
alongside it. Text reads are measured in StoreSpec (about 58–83 ms per
million rows). Still deliberately modest:

1. **Chunked scans with partial aggregates.** Fold `sum`, `count`, `min`,
   `max` and `avg` chunk by chunk as DuckDB hands chunks over for
   expressions the pushdown cannot take, so a scan over all of `titles`
   no longer needs every row in memory.
2. **Statistics-driven strategy.** Ask DuckDB for a key's distinct count and
   heaviest values when planning joins or expressions outside the pushdown;
   the same statistics can pick the join strategy for `lj`.

## Structure

```
goodward/
  devenv.nix  devenv.yaml  justfile  goodward.cabal
  src/Array/Types.hs      values and the syntax tree
  src/Array/Value.hs      nulls, match, rendering
  src/Array/Parse.hs      text → syntax tree
  src/Array/Prim.hs       the primitive table
  src/Array/Eval.hs       evaluator, adverbs, lambdas
  src/Array/Query.hs      select/update planning and running
  src/Array/Store/…       storage interface; memory and DuckDB
  src/Array/Sample.hs     generated tables, movie import
  src/Array/Puzzles.hs    puzzle definitions and checking
  src/Web/…               routes, pages, fragments, assets
  app/Main.hs
  test/…
  docs/design.md
```

`Parse`, `Eval` and `Query` do no I/O except through a small interface that
`Store` implements, so they are tested without a database.

One process, one session held in memory, bound to `127.0.0.1` only, port
from `PORT` (default 8080).

## Packaging

`just package` builds with Nix and leaves `result/bin/goodward`, which
runs outside the shell and creates its data file on first start. It is an
ordinary Nix build: it links to DuckDB in the Nix store, so it runs on a
machine with Nix, not anywhere. Apple-silicon macOS is the required
platform; Linux should work and is not tested. A container
image is a possible follow-up, not part of this build.

## Decisions, and why

- ASCII words and symbols rather than glyphs.
- The kernel glyph table above: ksimple's six glyphs keep its meanings
  except dyadic `!`, which makes a dictionary (as in q) rather than modulo.
- q as the main model for syntax (right to left, `select … by … from`).
- The Polars reference is honoured as query planning with `explain`, not as
  a Polars dependency (it has no usable Haskell binding).
- The finance data is generated; the real public database is IMDb's movie
  files, chosen over music and books because they load as two flat files.
  MusicBrainz and Open Library ship as much larger database dumps.
- The movie data is an optional download; the web libraries are vendored
  and embedded, so the console and charts work with the public internet
  unreachable.
- Nulls follow the SQL comparison rule rather than q's.
- Unsupported column types fail a `load` rather than being converted.
- `load` is local files only.
- The packaged binary is a Nix build, not a relocatable one.
- The read limit became 64,000,000 weighted cells with a text cell counting
  as eight, after review: twenty million text cells would not fit the time
  or memory the limit is there to protect.
- The executable runs with `-N1 -A64m`: one evaluation runs at a time, so
  parallel garbage collection only cost time (about fifteen times on queries
  that read text columns, measured); a large nursery suits the vector work.
- `lsq` fits around the means where exactly one regressor is constant, so a
  line far from the origin still fits exactly.
- The web console refuses requests not addressed to this machine and posts
  not sent by its own page, so another site open in the same browser cannot
  drive it.
- "Interactive" means under 500 ms for a grouped average over the sample
  table, with grouping done in Haskell.
- Game answers are checked by value and shape (`~`), not by how they were
  written.
- Aggregates that skip nulls (`sum avg min max med dev sums maxs mins`) are
  native rather than prelude definitions, because a fold of `+` carries a
  null through. The prelude words are `til key count first where reverse
  group iasc idesc not distinct asc desc enlist floor neg gauss turtle`.
- `-1 2` is the two-item vector, as in k; write `-(1 2)` to negate.
- Complex numbers stay a pairs convention (`a b` is a+bi), not a value
  shape or literal syntax. The pairs already carry Guide lessons 13-14,
  the Mandelbrot picture and Boas chapter 1; a complex value shape would
  touch `Value`, parsing, tables, printing, charts, `grad` and the
  exact-chain audit, so it waits for a second concrete demand (complex
  tables, complex plotting, a Fourier companion).
- The language is defined by `spec/conformance.txt`, a file of
  `expression => expected` lines run by `just check`. An implementation is
  this language if that file passes, in the way a Shen port is certified by
  its kernel's test suite. q and k are where many names and shapes come
  from, but q has no specification and nothing here was checked against its
  documentation; earlier wording in this document that says "as in q" means
  "as remembered from q". Where they differ, the conformance file counts.
