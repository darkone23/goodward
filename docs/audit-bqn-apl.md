# Goodward against the array heritage: a BQN/APL audit

Written 31 December 2026. This is an audit of Goodward's language and
teaching surface against two open reference points:

- the BQN documentation index and its syntax, types, primitives, leading
  axis, fill and train pages
  (<https://mlochbaum.github.io/BQN/doc/index.html>), and
- the Computer History Museum's *The APL Programming Language Source Code*
  by Leonard J. Shustek
  (<https://computerhistory.org/blog/the-apl-programming-language-source-code/>).

The scraped reference notes used for this pass are kept out of the tree in
`.firecrawl/` (BQN pages and `apl-source-history.md`), as the project's
research notes are. The companion executable essay is
`examples/heritage.txt`: every idea that has a working equivalent here has
a checked line there, and the gaps are named in prose rather than hidden.
The language definition remains `spec/conformance.txt`; this note compares
Goodward to the state of the art, it does not replace the definition.

## Verdict

Goodward is a **k/q-shaped array-and-table language with a strong teaching
and data layer**, not a BQN-class general array language. On the two things
the reference documents care about most - *executable notation for
teaching* and *whole-array thinking* - it is already faithful in spirit and
often stronger in practice. On BQN's modern array machinery it is
deliberately behind: no leading-axis rank model, no fill elements, no
trains/tacit programming, no namespaces, and an explicit partial undo/under slice
(structural Under and fixed combinator inverses landed in G2; `assert`/`catch` landed in the post-audit slice).

That is a defensible position for a tool whose target domains are Gann-style
trading exploration, Kayser-style harmonic analysis, modern deep-learning
fundamentals, and fast DuckDB-backed tables. The risk is drift: prose that
sounds like a general APL-family language can promise more than the
evaluator actually provides. The audit's main recommendation is to keep
the difference **explicit and checked**, then add small structural words
where they pay for themselves and defer the large runtime redesigns until
the target domains ask for them.

| Dimension | BQN / APL reference | Goodward today | Read |
|---|---|---|---|
| Reading the notation | Right to left, no precedence (APL's `2×4+3 = 14`) | Same (`2*4+3 = 14`), with q's negative-literal spacing rule | **Matches** |
| Whole-array arithmetic | Atoms extend over arrays; APL creates vectors on assignment | Same, one `lift2`/`lift1` kernel and scalar extension | **Matches** |
| Structural primitives | Take/drop, reverse/rotate, range/windows, reshape, transpose, group, grade, find, distinct, join, indices/replicate | Take/drop, reverse, reshape (nested lists), 2-D `trans`, group, grade, find, distinct, join, `in`, `bin`; **rotate, windows, `&` on counts, `replicate` and a monadic `cells` added** | **Good k/q subset; growing** |
| Outer product / combining | APL `∘.f`, BQN Table | **`outer[f;x;y]` added** (bracket-call function value, atom rank kept, item budget) | **Landed** |
| Indexing and sorting | Pick/select, grade up/down, self-search functions | `@`, `where`, `<`/`>`, `asc`/`desc`, `?`, `in`, `bin` | **Matches for q shapes** |
| Folds and mapping | Fold, insert, scan, each, table | `/`, `\`, `'`; repeat/while forms; dyadic each | **Matches, without trains** |
| Array model | Multidimensional arrays with shape, rank, leading axis, fills | Vectors, nested lists, tables, dictionaries; `shape`/`rank` on nested lists; **monadic `cells` and bounded `atdepth` landed**; no fill elements, no general rank modifier | **Largest gap; bounded traversal landed, array-model decision deferred** |
| Tacit / combinators | Trains, atop/over, before/after, constant, under/undo, choose, catch | **atop/over/before/after/constant/swap/valences/choose and assert/catch landed**; **structural and computational undo/under landed**; lambdas, closures, adverbs; no trains | **Combinator core and undo/under landed; trains deferred** |
| Scope and modules | Lexical scope, closures, namespaces | Closures remember their defining names; called functions also see the caller's names; no namespaces | **Deliberate q-style corner** |
| Types and nulls | One number type, characters, immutable arrays, per-array fill | Typed columns (int64, float64, bool, text, date, time), per-type nulls, tables/dicts/functions | **Different, stronger for the store** |
| Error handling | Assert/catch, named errors, errors stop unless caught | Named short errors, deadlines, stack and cell limits; **`assert` and `catch` added** (session rollback); **explicit structural/computational `undo`/`under` landed** | **Good baseline, growing** |
| Data and state | System values / FFI / workspaces | Local DuckDB store, `select`/`update`/`explain`, save/load/drop, seeded sample tables | **Goodward's own country** |
| Interactive teaching | APL's conversational workspaces; BQN's runnable documentation | Console, live previews, Steps, Explain, charts, Guide, Learn, Primer, Recursion, Textbook, companion reader, print booklets | **Matches or exceeds** |
| Checking claims | Documentation examples runnable | Every quoted value in lessons/examples consumed by the test suite; every word-panel example checked | **Strong habit** |
| Literate contact | APL's formal description plus line-by-line text | Prose + checked files in `examples/`; module Haddocks; new `examples/heritage.txt` | **Strong, can be more systematic** |

## What already lands well

These are not small things; they are the parts of the legacy the project
has genuinely internalised.

- **Notation first.** The Primer teaches the one rule before any
  vocabulary: read right to left, no precedence, a verb takes its whole
  right side. That is Iverson's and APL's first surprise, and Goodward
  keeps it intact (`src/Array/Parse.hs`, `Web.Primer`). The q minus-spacing
  rule is documented with the traps it creates rather than smoothed away.
- **One small kernel, two meanings per glyph.** `src/Array/Prim.hs` keeps
  ksimple's shape: every glyph has a monadic and dyadic meaning, result
  building goes through `build`/`lift1`/`lift2`, and derived words are
  prelude expressions that tests check against their definitions. This is
  the right inheritance from `kparc/ksimple` and the right shape for a
  language meant to be read.
- **The adverbs people actually use.** Reduce, scan, each and the repeat
  forms cover a surprising amount of APL's daily life: `+/`, `+\`, `f'`,
  `f/[n;x]`, `f/[{test};x]`, fixed points, `?[test;a;b]`. The checked files
  show them carrying real mathematics (Euler, Little Learner, Boole, Gann,
  Fourier, Kayser) rather than toy examples.
- **Executable teaching is the identity.** APL's article makes the point
  that APL's most important use may remain "a simple, precise, executable
  notation for the teaching of a wide range of subjects". Goodward's
  every-quoted-value-is-a-claim discipline, companion reader, Guide frames,
  Textbook and Steps/Explain panels are a direct continuation of that
  claim. BQN's documentation is excellent because its examples run; here
  the examples are not only runnable but checked by the same evaluator in
  CI.
- **Data is part of the language, not a bolt-on.** BQN and classic APL
  mostly leave the store/world to system values or the host. Goodward's
  `select ... by ... from ... where`, `update`, `explain` and DuckDB store
  make tables first-class nouns and keep scans/pushdown honest. Porting
  APL's sieve to Goodward is a checked three-liner; running it on a
  million-row table is the same expression with a `where`.
- **Honest limits.** The exact-chain audit, the nudge-fallback coaching
  note, chart thinning notes, the 10-second deadline, cell limits and the
  "no CDN" offline story are in the same spirit as the reference pages'
  habit of saying what a primitive does and does not promise. That habit
  is worth more than any one missing primitive.

## The gaps, ordered by leverage

### 1. High-rank arrays, leading axis, rank/cells, fills (large; cells and bounded atdepth landed, rest deferred)

BQN's defining modern commitment is one array type with a shape of any
rank, a leading-axis model for structure words, and fill elements for
padding. Goodward's arrays are q-shaped: flat typed columns, vectors, and
nested lists for rows, with `shape`/`rank` as inspection words and a 2-D
only `trans`. `reshape` works over nested lists; K5 landed a monadic
`cells[f]` for the top-level major cells of vectors, lists and tables
(`docs/cells-design.md`), and G1 landed the bounded `atdepth[n;f;x]`
deep traversal over vectors, lists and dictionaries (`docs/rank-design.md`).
There is still no general rank modifier (`⎉`), no fill (take past the end
*cycles* instead, like k/q), and no true rank-N model.

Why defer: this touches `Value`, `Prim`, `Parse`, printing, charts, `grad`,
the exact-chain audit, store serialization and every lesson. It is a
runtime redesign, not a primitive addition. Until a target domain needs
rank-polymorphic code, nested lists plus `trans`/`reshape`/`mm` are
carrying the mathematics honestly. **Keep the gap named in the Primer and
the heritage companion** so readers do not infer BQN's rank model from the
word `shape`.

### 2. Trains and tacit combinators (trains deferred; combinator core landed)

BQN's trains (`(⊢+⌽)`) make point-free expressions readable and composable,
while its combinators (`atop`, `over`, `before`, `after`, `constant`,
`swap`, `valences`, `choose`) build valenced function values. Goodward
landed the combinator core as K1/K3/K4 in
`examples/combinators.txt` and `docs/combinator-wishlist.md`, with
`assert`/`catch` and the outer product (`outer[f;x;y]`) checked in
`examples/heritage.txt`. General function-argument surfaces are bracket
calls like `grad[f;point]` and the combinator words, not new modifier
grammar. Trains proper remain a parser and role-system change, deferred
until a concrete lesson or companion wants point-free syntax; K2
user-written valences now uses `{mono || dyad}` two-body lambda sugar over
`valences` (`docs/valences-design.md`).

### 3. Error handling: assert/catch and structural/computational undo/under landed

APL/BQN let a program assert a condition and catch a failure; Under/Undo
let a transformation be applied and reversed. Goodward has good *system*
error handling (named errors, deadline, rollback of a failed session
assignment) and the check-file `=>` culture. The post-audit slice landed
`assert` (return x or raise the `assert` error kind, optionally with a
message) and `catch[f;x;fallback]` (session rollback, fallback value or
error-text function). K7 landed an explicit unary inverse table and
computational `undo`/`under` (`docs/undo-under-design.md`); G2 then landed
structural Under selection/placement and fixed combinator inverses
(`docs/structural-under-design.md`).

### 4. Grammar of structure: rotate, windows, ceiling (landed here)

The audit found three small omissions that are standard in the reference
languages and cheap to make honest in Goodward's existing kernel:

- `n rotate x` - turns a list, vector or table by `n` places (negative
  turns right; counts wrap the length). This is BQN's dyadic `⌽` / q's
  rotate shape; implemented through `gatherValue` in `src/Array/Prim.hs`,
  so table rows behave like every other gather primitive (a dual reaching
  it severs loudly like the other shape words).
- `n windows x` - every overlapping run of `n` adjacent items (BQN's dyadic
  `↕`); `3 windows 1 2 3 4` is `((1 2 3);(2 3 4))`. Fewer than `n` items
  gives an empty list, which makes sliding calculations safe on short
  series. Added beside `rotate`, with length/type/limit checks.
- `ceiling x` - rounds up where `floor`/`_` rounds down. It is a prelude
  expression `{-_ -x}`, not a new kernel, keeping the "small kernel" rule.

They are documented in the Primer, the Words panel (Glossary), `README.md`
and `spec/conformance.txt`, and pinned by `EvalSpec` and
`examples/heritage.txt`. The exact-chain audit keeps them in the
"remaining shape/statistic words" group: a dual reaching them severs
loudly and `grad` nudges, which is the honest current verdict until a
companion needs exact slopes through them.

### 5. Literate programming and source as a second source (ongoing)

The request behind this audit was literate style: code with human-language
descriptions around it, readable as a kind of second source. Goodward
already has this in two places:

- **Executable prose**: `examples/*.txt` and `examples/guide/*.txt` put
  explanations around checked lines; `examples/heritage.txt` is now one
  more such file, specifically comparing the heritage and the gaps.
- **Module Haddocks**: `src/Array/Prim.hs`, `src/Array/Eval.hs`,
  `src/Array/Parse.hs`, `src/Array/Value.hs`, `src/Array/Script.hs`,
  `src/Web/Glossary.hs` and others open with prose that explains the
  design, not just the types. New code in this wave follows the same rule:
  comments say *why* a primitive exists and what it preserves, while the
  code stays small.

What is still missing is a single reading path through the source for a
new maintainer: a short "literal source" map (module-by-module prose,
pointing at the invariant each module guards) would make the codebase
easier to read as a second source without inventing a new build step. It
is a documentation slice, not a runtime feature; add it when the next
person picks the tree up.

### 6. Smaller vocabulary differences (parked, easy)

- **Select and remaining structure**: BQN's monadic `/` (indices) and
  dyadic `/` (replicate) are now covered by `&` on counts and `replicate`;
  `⊏` select cells and a non-Boolean mask still have no direct word; `@` by
  index covers the common cases.
- **Character arithmetic**: BQN treats characters as an affine space
  (char + number = char, char - char = number); Goodward has `ord`/`chr`
  and text as an atom, which is simpler and has served the cipher lessons.
- **`sign` / `not-match`**: easy prelude additions if a lesson asks; not
  worth adding just for vocabulary symmetry.
- **Namespaces and lexical-only scope**: q-style dynamic visibility is
  documented in the Primer, and closures already remember their defining
  names. A namespace/module story is parked until the target domains need
  code organisation beyond a session.
- **Complex values**: already deliberately parked in `docs/design.md`;
  pairs carried Boas, Fourier and Kayser without a new value shape.

## What landed in this audit wave

- `src/Array/Prim.hs`: `rotateValue`, `windowsValue`, and their entries in
  `prims`; prose explains the BQN/q correspondence and the dual/gather
  behaviour.
- `src/Array/Parse.hs`: `rotate` and `windows` registered as dyadic words.
- `src/Array/Eval.hs`: `ceiling` added to the prelude as `{-_ -x}`.
- `src/Web/Glossary.hs`: entries for `ceiling`, `rotate`, `windows`; the
  duplicate `cor` row removed so the Words panel stays honest.
- `src/Web/Primer.hs`, `README.md`, `docs/design.md`: the new words taught
  beside the existing structure words.
- `spec/conformance.txt`, `test/EvalSpec.hs`, `test/ScriptSpec.hs`:
  checked positive and error cases, including table rotation, empty
  rotation, empty windows and type/length failures.
- `examples/heritage.txt`: a checked literate comparison of APL/BQN ideas
  and Goodward's answers, run by `ScriptSpec`.

## Post-audit parity design (31 December)

`docs/parity-design.md` records the first design round after the audit and
the slice that landed with it:

- **Indices and replicate.** `&` on non-negative counts expands like q's
  `where` and BQN's Indices (`&2 0 1` is `0 0 2`); `counts replicate x` is
  BQN/APL Replicate, with a single count or one per item, table rows through
  `gatherValue`, and a shared item budget. Negative counts and bad types
  are errors.
- **Outer product.** `outer[f;x;y]` applies a function value between every
  item of `x` and every item of `y` — APL `∘.f` and BQN Table as one
  bracket-call word. Atom rank is kept (`outer[+;1;2 3]` is `3 4`), tables
  and dictionaries are refused, duals sever loudly, and the item budget is
  checked.
- **Assert and catch.** `assert x` returns `x` when truthy and raises a new
  `assert` error kind otherwise; `assert[msg;x]` supplies the message.
  `catch[f;x;fallback]` applies `f` to `x`, restores session bindings on
  failure, and returns the fallback or calls it with the error text. Parse
  errors and already-committed store writes stay outside the rollback;
  structural Under and fixed combinator inverses landed in G2 (computational undo/under landed in K7).
- **Checked everywhere.** `spec/conformance.txt`, `EvalSpec`, the Primer,
  the Words panel and `examples/heritage.txt` all carry the new rules;
  `docs/parity-design.md` states what is deliberately deferred and why.

## Recommended next order

1. **Keep the gap honest.** Do not call `shape` BQN's rank model or claim
   trains/fills exist. The heritage file is the place to keep the
   comparison executable.
2. **Literate source map.** Add a short `docs/reading-source.md` (or expand
   `docs/design.md`'s opening) with one paragraph per module: what it
   owns, what invariant it protects, and which test pins it. No new build
   step.
3. **Next small language slice (only with a consumer).** Possibilities
   now: `sign`/not-match or character affine arithmetic as prelude/lesson
   needs arise. Add each with a checked companion line, not for vocabulary
   symmetry. Structural Under selection rules landed in G2
   (`docs/structural-under-design.md`); the bounded depth traversal
   `atdepth` landed in G1 (`docs/rank-design.md`).
4. **Only then, a larger array-model decision.** If a target domain
   actually wants rank-polymorphic arrays, plan high-rank arrays + fills +
   cells/rank as a design with migration notes for `grad`, charts and the
   store. Until then, nested lists and tables are the language's real
   shape and should be taught as such.

## What not to copy

- Unicode glyph input and BQN's role-spelling system: the ASCII k/q
  vocabulary is a deliberate accessibility choice (the Primer and Words
  panel exist to make it learnable).
- Compatibility with q, k or BQN: the design note already says the
  language borrows their shape only.
- Accounts, multi-user workspaces, a CDN or a new runtime build step: the
  project's constraints and the offline story stay as they are.
- A complex value shape without a second concrete demand: the pairs
  convention has carried three checked companions so far.

## Sources inspected

- BQN documentation index, syntax, types, paradigms, primitives, leading
  axis, fill elements and trains:
  <https://mlochbaum.github.io/BQN/doc/index.html> (scraped copies in
  `.firecrawl/bqn-*.md`).
- Leonard J. Shustek, *The APL Programming Language Source Code*, Computer
  History Museum, 10 October 2012:
  <https://computerhistory.org/blog/the-apl-programming-language-source-code/>
  (scraped copy in `.firecrawl/apl-source-history.md`): right-to-left
  evaluation, automatic vectors, the prime sieve, the interactive
  workspace, the System/360 formal description and the teaching motive.
- Goodward's own record: `README.md`, `docs/design.md`, `docs/state.md`,
  `docs/roadmap.md`, `docs/teaching.md`, `spec/conformance.txt` and the
  checked companions under `examples/`.
