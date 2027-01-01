# Combinators: a pickup wishlist and order

Written 31 December 2026, after `docs/audit-bqn-apl.md` and
`docs/parity-design.md`. This is the next slice for whoever picks up the
combinator work: what already works, what is missing, and the order I would
build it in.

The goal is not to copy BQN's glyphs. It is to make **first-class functions
and combinators** feel native in Goodward's k/q-shaped, checked language,
while keeping the kernel small and every claim executable.

## What already works (do not rebuild)

Status at pickup (31 December 2026): **K1**, **K3** and **K4** are landed
and checked in `examples/combinators.txt`, Primer, Words panel,
`spec/conformance.txt` and EvalSpec. **K7** landed as explicit unary
inverses and computational Under (`docs/undo-under-design.md`,
`examples/undo-under.txt`); G2 then added structural Under and fixed
combinator inverses (`docs/structural-under-design.md`,
`examples/structural-under.txt`). **K5** landed its cells slice
(`docs/cells-design.md`, `examples/cells.txt`); G1 later added the
bounded `atdepth` traversal (`docs/rank-design.md`), while general rank
modifiers, fills and high-rank arrays remain deferred. **K2** landed
two-body lambdas `{mono || dyad}` as sugar over `valences`
(`docs/valences-design.md`, `examples/valences.txt`). **K6** trains/tacit
and **K8** lexical-only scope/namespaces remain the larger deferred design
steps. The 31 December
`docs/gap-review.md` re-ranks these with the rest of the language gaps and
sets the next stack in `docs/roadmap.md`.

- Functions are values: `plus: +; plus[1;2]` is `3`.
- Closures and higher-order functions work:
  `twice: {[f;x] f[f x]}; twice[{x*2};3]` is `12`.
- Users can write a combinator returning a function:
  `atop0: {[f;g] {f[g x]}}; (atop0[{x*2};{x+1}]) 3` is `8`.
- Adverbs work on function-valued names: `f: {x*2}; f'1 2 3` is `2 4 6`,
  and `{[f] f'}` returns a derived function.
- `outer`, `grad` and `catch` accept function values in bracket calls.
- Errors roll back in `catch`; `assert` has its own error kind; every
  panel/example claim is checked by `just verify`.

## Ground rules for every item

- Keep the k/q shape: ASCII words/glyphs, right-to-left evaluation, one
  kernel table with monadic/dyadic meanings, tables and DuckDB first class.
- Add a word/function before adding grammar. Only touch the parser when a
  concrete, useful syntax cannot be expressed as a word (trains are the
  likely exception; they need their own design note first).
- Every new word appears in the Primer, the Words panel, `spec/conformance.txt`
  and `EvalSpec`; every prose claim is checked.
- State limits honestly: item budgets, fixed arity, dual severing, and
  rollback boundaries are documented, not implied.
- No new dependency, build step, CDN or web library.

## Size key

- **small** — an evening; one word plus checks/docs.
- **medium** — a day or two; touches `Fun`/`applyFun` and several surfaces.
- **large** — a design conversation first; touches parser/roles or the array
  model.

## Order at a glance

| Order | ID | Item | Size | Why this position |
|---|---|---|---|---|
| 1 | **K1** | First-class combinator values with both valences | medium | Unlocks point-free-style composition without new grammar; highest leverage. |
| 2 | **K2** | User-written valences (two-body lambdas) | medium / design first | Makes user combinators as capable as built-ins; options need a design decision. |
| 3 | **K3** | Combinator prelude and checked companion | small | Cheap vocabulary and teaching once K1 exists; can land alongside K1. |
| 4 | **K4** | `choose` — select a function from a list | small–medium | Completes the basic BQN combinator set; useful for dispatch/tacit patterns. |
| 5 | **K5** | Cells/rank/depth for nested lists | large / design first | Real array traversal; tied to the deferred high-rank/fill decision. |
| 6 | **K6** | Trains and tacit syntax | large / design first | Needs parser/role design and K1/K2; valuable only after combinators are usable. |
| 7 | **K7** | Undo / Under | large / design first | Needs explicit inverse rules per verb; do not fake generality. |
| 8 | **K8** | Lexical-only scope and namespaces/modules | large / design first | Needed for packaged combinator libraries; changing scope affects lessons/docs. |

`K1` is the one to start with. `K2`–`K4` are the near completion of the
combinator core. `K5`–`K8` are larger design steps; keep them named here so
nobody mistakes the first slice for the whole BQN model.

---

## K1 — First-class combinator values with both valences (start here)

**Problem.** `Fun` only has `FPrim`, `FAdverb` and `FLambda`
(`src/Array/Types.hs`). A user can write `atop0: {[f;g] {f[g x]}}`, but it
is fixed to one argument; there are no built-in combinator values with both
monadic and dyadic behaviour. The special words `outer`, `grad` and `catch`
do not form a general combinator family.

**Shape to build.** Add evaluated combinator values (so they are functions
in the ordinary `Value` sense) for the BQN core, with one- and two-argument
semantics taken from the BQN documentation:

- `atop[f;g]` — monadic `f[g x]`; dyadic `f[x g y]` (Atop `F∘G`:
  `G` takes the two arguments, then `F` is monadic on the result).
- `over[f;g]` — monadic `f[g x]`; dyadic `f[g[x];g[y]]` (Over `F○G`:
  `G` is applied separately to both arguments, then `F` is dyadic).
- `before[f;g]` — monadic `g[f x;x]`; dyadic `g[f[w];x]`
  (Before `F⊸G`: `F` preprocesses the left argument, or the only argument
  when monadic).
- `after[f;g]` — monadic `f[x;g x]`; dyadic `f[w;g[x]]`
  (After `F⟜G`: `G` preprocesses the right argument).
- `constant[v]` — returns `v` for any one or two arguments (BQN Constant
  `˙`). Useful when a value must be passed where a function is expected.
- `swap[f]` — monadic `f[x;x]` (Self); dyadic `f[y;x]` (Swap) — BQN `˜`.
- `valences[f;g]` — monadic `f x`; dyadic `x g y` — BQN `⊘`.

**Data as constant operands.** A non-function operand in `atop`, `over`,
`before`, `after`, `swap` or `valences` is treated as `constant[value]`,
as in BQN. That makes binding ordinary:
`before[0;<] 3` is `0 < 3` (`1b`), `after[<;0] -1` is `-1 < 0` (`1b`),
and `atop[neg;+]` with two arguments is `-(x+y)`.

**Suggested implementation.**

- Prefer explicit `Fun` constructors (e.g. `FAtop Fun Fun`, `FOver Fun Fun`,
  `FBefore Fun Fun`, `FAfter Fun Fun`, `FSwap Fun`, `FValences Fun Fun`,
  `FConstant Value`) over a magic `VFun` string map. Add one conversion
  helper `asFun :: Value -> Fun` that keeps an actual function or wraps a
  data value in `FConstant`.
- Register the words as primitives with `Prim Nothing Nothing` and handle
  them in `applyFun` (the `grad`/`outer`/`catch` precedent):
  `[f, g]` returns a `VFun` combinator value; the returned value then
  applies with `[x]` or `[x, y]`.
- `takesOne` must return `False` for valenced combinators (they accept
  both arities), matching built-in primitives with both meanings.
- Update `renderFun`/`renderValue` (`src/Array/Value.hs`) so a derived
  combinator prints readably (`atop[f;g]` rather than only `{…}`), and
  make `Web.Explain`/`Web.Coach`/Glossary recognise the names.
- **Duals:** sever loudly at the combinator entry (`severR "atop"`, etc.)
  and strip duals for the first slice, like `outer`/`catch`. Do not claim
  exact slopes through combinators until a checked-gradient need exists;
  add an `EvalSpec` test that `grad` reports the severing combinator.
- **Errors:** non-function first arguments are allowed as constants;
  wrong argument counts are `rank` errors; an `atop[f;g]` whose inner call
  fails propagates the inner error; `try`/`catch` can still wrap it.

**Files and checks.**

- `src/Array/Types.hs`, `src/Array/Value.hs`, `src/Array/Eval.hs`,
  `src/Array/Prim.hs`, `src/Web/Glossary.hs`, `src/Web/Primer.hs`.
- `spec/conformance.txt` (each combinator monadic/dyadic, data operand,
  error cases, dual-sever case), `test/EvalSpec.hs`, and
  `examples/heritage.txt` or a new checked `examples/combinators.txt`.
- Acceptance: `just verify`; Words panel and Primer examples run;
  `renderValue` of a derived combinator is readable; no dead-panel words.

## K2 — User-written valences (design first)

**Problem.** `FLambda [Text] Expr` has one fixed parameter list. A user
cannot write one function with a monadic and a dyadic body (`𝔽⊘𝔾` covers
built-in composition, but a user writing `compose` or a data-specific
combinator still has to write two functions).

**Options to decide before coding.**

1. **Two-body lambda syntax** (e.g. a delimiter between a monadic body and
   a dyadic body) with explicit parameter lists. Needs a parser design
   that does not steal `;` from statements inside a body.
2. **A `lambda2[f;g]`/`valences`-only story**: keep lambdas fixed arity and
   tell users to wrap with K1 `valences`. Cheapest; maybe enough for the
   near term.
3. **One parameter list with an optional left argument**: e.g. a body that
   can inspect whether a left argument was supplied. This is the BQN
   `𝕨`/`𝕩` model and implies changing `FLambda`, `applyFun`, `takesOne`,
   `grad`'s arity inference and the Primer's `x y z` rules. Larger, but
   the most honest long-term path.

**Recommendation.** Start with K1's `valences` word; only do option 1/3 if
a checked companion actually needs an ambivalent user function. Write the
syntax/arity decision in `docs/design.md` before touching the parser.

**Checks.** One function works with one and two arguments; fixed-arity
lambdas still behave identically; existing Primer "name trap" tests pass;
grad/nudge arity logic has a test for the new form.

## K3 — Combinator prelude and checked companion (small)

Add a small prelude vocabulary defined in Goodward itself (no kernel work
where K1 already covers it):

- `identity: {x}` (monadic identity)
- `left: {[x;y] x}`, `right: {[x;y] y}` (dyadic projections; honest fixed
  arity until K2)
- `twice: {[f;x] f[f x]}` and/or `twiceF: {[f] {f[f x]}}` (one round of
  iteration as a value)
- any small helpers that have a concrete lesson use: `flipArgs` maybe
  wait for a consumer; avoid duplicating `flip` (already table transpose).

Add a checked `examples/combinators.txt` (prose + `=>` lines, run by
ScriptSpec like `heritage.txt`) showing each combinator, a pipeline, a
filter/bind example, and the limits. Add the words to the Primer and Words
panel; add a Guide frame or Books snippet only if it teaches a real use.

**Checks.** Every new prelude entry equals its definition (the existing
prelude test), glossary panel check, conformance and EvalSpec lines,
ScriptSpec companion run. Update docs/state/roadmap/wishlist counts.

## K4 — `choose`: function selection by index (small–medium)

Add `choose[f;gs]` (BQN Choose `◶`): apply `f` to the arguments (one or
two) to get a natural index; pick the `gs` item at that index and apply it
to the same arguments. `gs` is a list of functions; non-functions are
constants, as in K1.

- **Semantics to pin:** index must be a non-negative integer; out-of-range
  behaviour must be chosen explicitly (recommend a `length` error rather
  than silent picking) and tested. `f` is monadic/dyadic ambivalent;
  selected function is ambivalent too.
- **Why after K1/K2:** `choose` is mostly useful once composing functions
  is pleasant; it uses the same `Fun`/ambivalence infrastructure.
- **Checks:** boolean two-branch (`choose[{[x] 0<x};{neg;id}]`), three-way
  dispatch, out-of-range error, data constants in `gs`, dual sever.

## K5 — Cells, rank, and depth for nested lists (large; design first)

`outer` now covers the two-argument table; there is still no rank/cells
modifier (`˘`/`⎉`) or depth modifier (`⚇`), and `shape`/`rank` only
inspect nested lists. A `cells[f]` that applies `f` to each major cell of a
vector/list/table is the smallest useful piece; a general rank need not
wait for full BQN high-rank arrays, but it must state exactly what “cell”
means for ragged nested lists and tables.

Design first; check against the exact-chain audit and chart/table
semantics. Do not add `rank` syntax that implies fills or true rank-N
arrays until K5's scope is written down.

## K6 — Trains and tacit syntax (large; design first)

BQN's `(⊢+⌽)`, forks and 2-trains are the deepest combinator syntax and
the hardest to fit into Goodward's right-to-left k/q grammar. `f g`
currently means applying function `f` to value `g`; a train grammar
changes that meaning or needs a clear delimiter. Do this only after K1/K2
show real demand in a checked companion. Write a parser/role design note
first; keep ordinary application behavior tested.

## K7 — Undo and Under (large; design first)

BQN's `⁼` and `⌾` need an explicit inverse table per verb (rotate,
transpose, arithmetic, `exp`/`log`, `sqrt`, etc.) and a decision about
structural versus computational Under. The `grad` exact-chain audit is the
model: every verb's verdict stated, every inverse checked against known
values, errors named honestly. Do not claim general inversion. Start with
the obvious invertible unary verbs and one checked companion; structural
Under and its selection rules landed in G2 (`docs/structural-under-design.md`).

## K8 — Lexical-only scope and namespaces/modules (large; design first)

Closures already remember their defining names, but a called function also
sees the caller's names; the Primer documents this q-style corner. For
combinator libraries that is a footgun: a helper can accidentally capture
a caller name. Lexical-only scope and a small namespace/module form
(`name.field` or equivalent) are the long-term home for a combinator
library. This affects existing tests, lessons and docs, so it needs a
design conversation and a migration note; do not slip it into a word PR.

## Parked / not on this list

- **Macros, quotation, reflection and compile-time evaluation.** Functions
  as values are enough for the target domains; adding quotation is a
  separate language design.
- **Full BQN glyph input and role-spelling.** ASCII k/q shape is a
  deliberate accessibility choice.
- **Full high-rank arrays, fill elements and rank-N shape.** A larger array
  model decision in the audit; K5 only starts with cells on current nested
  lists/tables.
- **Object system, parallel execution, own file format.** Out of target
  scope for this list.
- **Complex value shape, accounts, new runtime dependencies.** Already
  parked with reasons in `docs/design.md` and `docs/parity-design.md`.

## Pickup checklist

1. Read `docs/parity-design.md` and the BQN pages for the chosen item
   (`.firecrawl/bqn-compose.md`, `bqn-hook.md`, `bqn-constant.md`,
   `bqn-swap.md`, `bqn-valences.md`, `bqn-choose.md`, `bqn-under.md`,
   `bqn-undo.md` were scraped for this note; links in those pages point to
   the live docs).
2. Add one item at a time; write the conformance lines before or with the
   implementation.
3. Run `just check` and the relevant EvalSpec match while iterating, then
   `just verify`; update state/handoff/roadmap/wishlist counts and links.
4. Commit as a reviewed wave. Keep the deferrals named in the commit
   message or design note so the next person sees the edge of the slice.
