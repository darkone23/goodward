# Gap review after combinators, undo/under, cells and valences

Written 31 December 2026, after committing the K1/K2/K3/K4/K5-cells/K7
waves. `just verify` is green at **543 tests**, **423 conformance checks**,
22 example checks and 17 Euler checks; `just browser-test` is 13 passed.
This is a fresh look at what is still missing, ordered by leverage and
honesty rather than by vocabulary symmetry. The forward view built from it
is in `docs/roadmap.md` and `docs/wishlist.md`. **Post-review update: G2 landed** — see `docs/structural-under-design.md`
and `examples/structural-under.txt`; **G1 then landed** as
`docs/rank-design.md` plus the bounded `atdepth` traversal
(`examples/rank-depth.txt`). The tree is now green at **553 tests**, **483
conformance**, 22 example, 17 Euler, and **13 browser** passed; G3
(trains/tacit) and G6 (reading map) are the next language steps.

## What just closed

- **Functions as values:** first-class `atop`, `over`, `before`, `after`,
  `constant`, `swap`, `valences`, `choose`; prelude `identity`, `left`,
  `right`, `twice`, `twiceF`; two-body lambdas `{mono || dyad}`.
- **Structural helpers:** `outer`, `rotate`, `windows`, `&` on counts,
  `replicate`, monadic `cells` over vectors/lists/tables.
- **Errors and slopes:** `assert`, `catch` with session rollback;
  `grad` exact where the chain holds, explicit severing elsewhere; `undo`
  over an explicit unary inverse table and computational `under`.
- **The checks:** all example companions and the new words are executable
  claims in conformance, EvalSpec, Primer and Words panel.

## Biggest remaining gaps

### G1. High-rank arrays, fills, and general rank/depth (largest)

**Evidence.** `Value` still has typed flat columns, `VList` nested rows,
`VDict` and `VTable` (`src/Array/Types.hs`). `shape` and `rank` inspect
nested lists; `trans` is 2-D; `reshape` folds into rows; take past the end
cycles rather than filling (`docs/design.md`); `cells` is monadic and only
handles top-level major cells (`docs/cells-design.md`). There is no general
rank (`⎉`) or depth (`⚇`) modifier.

**Why it is the ceiling.** Any true rank-N work touches `Value`, printing,
`Prim`, `Parse`, charts/render, `grad` and its exact-chain audit, store
serialization, and every lesson that says `shape`. Adding a fake `rank`
word without the shape/fill decision would make the teaching claims false.

**Next concrete slice.** Write `docs/rank-design.md` first: decide whether
to keep nested lists as the model (with a clear depth/rank vocabulary and
ragged rules) or introduce shape metadata; state fill/cycling rules and a
migration list. Only then implement one checked traversal word (for
example a depth-limited `atdepth`/rank selection) with a companion. Do not
add rank syntax that implies fills or rank-N arrays before that decision.

### G2. Structural Under and fuller inverse coverage (nearest language win)

**Evidence.** `undo`/`under` only cover the explicit unary table
(`docs/undo-under-design.md`): `-`/`neg`, `%`, `exp`/`log`, `sqrt`/`{x*x}`,
`|`/`reverse`, `trans`, `identity`/`{x}`. Unary right-argument solving only;
no left-argument inversion, no general lambda/combinator inversion, no
inverse of `before`/`after` scaling, and no structural Under that selects
parts of an array and puts changed values back.

**Why it matters.** The target domains constantly edit part of an array
(one column/row/slice of prices or weights). BQN's `⌾` is the idiom;
today a learner must rebuild the whole structure.

**Next concrete slice.** Write `docs/structural-under-design.md` with the
selection/placement rules for a small, honest set (take/drop/index/
copy-on-write/mask selection with shape checks), plus a few more inverse
pairs where the domain is unambiguous (e.g. `xexp`/log with fixed base,
combinator `before`/`after` with a constant scaler). Every verdict goes in
an audit table and a checked companion; ambiguous or lossy functions still
fail `nyi` loudly.

### G3. Trains and tacit syntax (K6 — parser/role change)

**Evidence.** `f g` still means applying function `f` to value `g`;
point-free composition requires lambdas or the bracket combinators.
`examples/heritage.txt` documents the gap. The wishlist warned that trains
are the one likely parser exception and need their own design note before
grammar.

**Next concrete slice.** Write `docs/train-design.md` choosing a delimiter
or explicit train form that cannot be confused with application, e.g. a
parenthesized/bracketed train form or a named `train` constructor. Pin:
2-train (Atop/compose), 3-train fork (monadic and dyadic), role rules for
nouns/verbs/functions, error messages, and that ordinary `f g` application
and the Primer name-trap tests are untouched. Implement only after that
note, with a companion showing a real pipeline and the limits.

### G4. Lexical-only scope and namespaces/modules (K8 — migration first)

**Evidence.** `applyFun` for `FLambda` still unions the caller's `saved`
environment after the function's own arguments and remembered `kept` names
(`src/Array/Eval.hs`), so a called function can see caller names; the
Primer documents this q-style corner. Closures remember defining names
only when created inside a frame; there is no namespace/module form or
import path. Combinator libraries can capture caller names accidentally.

**Next concrete slice.** Write `docs/scope-design.md` first: choose the
module/namespace surface (for example a small `namespace`/`use` form or a
qualified-name rule) and the lexical-scope migration rule for top-level
definitions and closures. Then implement the smallest checked form with a
migration note; keep ordinary session definitions working and update the
Primer "name trap" and existing lessons/tests explicitly. Do not slip this
into an ordinary word PR.

### G5. Target-stack depth: C5 chapters, query planner, exact AD

**Evidence.** C4a/C4b performance foundations, P16 Fourier, P17 Kayser and
T2 Gann are landed, but C5 remains the next target pillar: d2l chapters
5+ (and the convolutional frontier) wait behind measured `mm`/pushdown
gates; `examples/iris.txt` is still the Little Learner capstone. The
planner pushes only leading constant `where` clauses and simple grouped
aggregates; complex aggregates/expressions, joins and windows run in
Haskell; text scans measure 58–83 ms per million rows. `grad` is exact for
the audited arithmetic chain, but the new combinators/cells/undo/under
sever by design and non-smooth functions fall back to nudging.

**Next concrete slices.**
- Choose one C5 chapter with a checked companion, stated tolerance and a
  `just bench` timing; stop at the measured gate.
- Measure and push one more planner shape (for example complex aggregate
  expressions or a join shape) only after recording its `just bench`
  number; keep the memory store and DuckDB agreement tests.
- Keep exact-chain/severance audits current whenever a new word is added;
  do not promise symbolic AD or general inversion.

### G6. Literate source map and language companions in the reader

**Evidence.** The audit's "literate source map" is still unbuilt. The
`examples/` companions (`heritage`, `combinators`, `undo-under`, `cells`,
`valences`) run in ScriptSpec but are not in the Books companion reader
(`src/Web/Companion.hs` lists the book companions), and the new language
surface is spread across design notes and the Primer.

**Next concrete slice.** Add a short `docs/reading-source.md` with one
paragraph per module (what it owns, invariant, which test pins it) and
link the new language companions from the Primer/Books index without
pretending they are book chapters; every link/value checked.

### G7. Smaller vocabulary gaps (only with a consumer)

Named and parked, not urgent: select-cells `⊏` and non-Boolean masks,
character affine arithmetic, `sign`/not-match, first-class error values or
an exception hierarchy, BQN optional-left-argument `w`/`x` lambdas (our
two-body form requires fixed 1/2 arity), and a complex value shape
(parked until a second concrete demand after Fourier/Kayser pairs).

## Recommended order

1. **G2 structural Under + inverse table extension** — medium, nearest
   language win, strong consumer in array editing; design note + audit
   table + companion.
2. **G1 high-rank/fill/rank-depth design** — large; write the decision
   note before touching `Value`; land one bounded traversal slice only
   after the rules are stated.
3. **G3 trains/tacit design and syntax** — large; parser/role note first,
   then a checked companion.
4. **G4 lexical-only scope + namespaces** — large; design and migration
   note before code; protect existing lessons.
5. **G5 target stack and planner** — one measured C5 chapter or one
   measured planner shape at a time; keep benchmarks honest.
6. **G6 literate source map / companion links** — small documentation
   win, useful before the next coworker pickup.
7. **G7 small vocabulary** — only when a concrete lesson or companion asks.

## Review conclusions

The language is no longer missing basic combinators, two-body valences,
or an honest inverse entry point. The largest remaining risks are
structural: the array model (G1), the grammar of tacit trains (G3), and
the scope/module model (G4); structural Under (G2) is the best next
value-for-size language slice. The target stack (G5) should proceed only
with measured companions, and every new language claim should keep the
same checked-companion and severance-audit habits.