# Parity design: one coherent slice toward BQN/APL

Written 31 December 2026 after `docs/audit-bqn-apl.md`. The audit named the
gaps; this note records the design decisions for the round that closes the
cheapest, highest-leverage ones without pretending Goodward is BQN.

Status: the slice described here is landed and checked (see Acceptance at
the end).

## Goal and constraints

**Goal.** Add real BQN/APL expressive power where the language's own shape
can carry it: indices/replicate, outer product, and assert/catch. These are
the primitives a learner meets early in APL/BQN material, and they were the
next three items in the audit's order.

**Constraints kept from the project:**

- The language stays k/q-shaped: ASCII words and glyphs, right-to-left
  evaluation, one kernel table with monadic/dyadic meanings, tables and
  DuckDB as first-class values.
- No new parser grammar unless a word cannot carry the idea. `outer`,
  `assert` and `catch` use the existing bracket-call form (`grad[f;x]` is
  the precedent); `replicate` is a dyadic word beside `rotate`/`windows`.
- Every new claim is checked: `spec/conformance.txt`, `EvalSpec`, the
  Primer, the Words panel, the heritage companion and the ordinary test
  suite. No dead-panel words.
- Limits stay honest: item budgets, type/length errors, session rollback
  where promised, and no silent gradient claim.

## Decisions

### 1. `&` on counts, and `counts replicate x`

BQN's monadic `/` (Indices) and scalar/vector Replicate, and q's `where` on
non-negative integer lists, both reduce to one idea: a count vector says how
many times each position appears.

- `&2 0 1` is `0 0 2` (indices); `&101b` still gives `0 2`. A count of zero
  contributes nothing; negative counts are a `length` error; the total is
  capped at the language's 50,000,000-item vector limit.
- `counts replicate x` keeps item `i` count `i` times. The left side may be
  one non-negative count for every item, or one count per item (same length
  as `x`); a mismatch is a `length` error, a float count is a `type` error.
- Implementation uses one guard (`countIndices`) and the existing
  `gatherValue` path, so vectors, nested lists and table rows behave like
  take/drop/rotate, with one shared limit check.
- A dual reaching either word severs by the existing shape-word rule
  (counted by `severR`, `grad` falls back to nudging and says so). Exact
  gradients through reordering are not claimed.

### 2. `outer[f;x;y]` — APL's outer product, BQN's Table

The APL article's sieve uses `T∘.×T`; BQN writes the same idea with its
Table modifier. Goodward has no second-operand modifier grammar, and adding
one just for this would touch the parser and role model. The bracket-call
form already passes functions as values (`grad[f;point]`), so:

- `outer[*;1 2 3;4 5]` gives `(4 5;8 10;12 15)`. The first argument must
  be a function value (a bare symbol, prelude word or lambda); the next two
  are lists, vectors or atoms.
- **Rank rule:** an atom on one side keeps its rank, matching APL shape
  concatenation: `outer[+;1;2 3]` is `3 4`, `outer[+;1 2;3]` is `4 5`,
  and `outer[+;1;2]` is `3`. A table or dictionary is refused with a clear
  `type` error rather than silently treated as one item.
- **Limits and duals:** the product of side counts is checked against the
  vector limit; a dual reaching `outer` severs loudly, like the other
  structural words; the loop ticks the deadline every 1024 rows.
- The APL sieve then reads `outer[*;T;T]` directly (or `T@&~T in ,/outer[*;T;T]`),
  and the heritage companion keeps the older each-closure form beside it.

### 3. `assert` and `catch` — a minimal error-handling pair

BQN's Assert (`!`) and Catch (`⎊`) cover two different needs: stop with a
clear failure when a condition is false, and recover when an operation
fails. Goodward already has named errors, deadlines and check files; this
round adds the in-language pair without a full exception system.

- **`assert x`** returns `x` when it is truthy: a true Boolean, a non-zero
  non-null number, or a vector/list whose items are all truthy. An empty
  list is vacuously true. Anything else fails with a new `assert` error kind
  (`renderError` starts `assert ...`), so check files can write `=> !assert`.
- **`assert[message;x]`** uses the message as the failure clause; a
  non-text message is a `type` error. It returns `x` on success, so it can
  sit inside a larger expression or wrap a result.
- **`catch[f;x;fallback]`** applies `f` to `x`. On success the session
  keeps its changes, as a normal function call does. On failure the session
  is restored to its state before the call (no half-defined names), and
  `fallback` is returned. If `fallback` is a function, it is called with one
  text argument: `renderError e` (kind plus message), so a caller can branch
  on the error kind or show it.
- **Limits stated:** parsing happens before evaluation, so `catch` cannot
  catch a syntax error; a store write already committed before the failure
  is outside the session rollback; catching does not grant more time (the
  deadline still applies). These are documented in the Primer and the
  design note rather than implied away.
- The new `assert` error kind is inert in the coach (`_ -> Nothing`), so a
  user's own assertion message is shown as written, never rewritten.

## Deliberately deferred

These stay in the audit as design work, not hidden promises:

- **True high-rank arrays, fills, rank/cells/depth modifiers.** They touch
  `Value`, printing, `grad`, charts, serialization and every lesson. Nested
  lists and table columns remain the real shape until a target domain asks
  for rank polymorphism.
- **Trains and tacit syntax.** A role/grammar change; the combinator core
  (K1/K3/K4 in `docs/combinator-wishlist.md`) and `outer`/`grad` prove
  bracket-call function arguments cover the immediate need.
- **Lexical-only scope and namespaces.** Dynamic visibility is documented
  in the Primer and closures already remember defining names; a module
  system is a separate design conversation.
- **Structural Under and a full exception hierarchy.** `catch` is the
  recover slice; K7 later landed explicit unary inverses and computational
  `undo`/`under` (`docs/undo-under-design.md`), while structural Under
  selection/placement rules remain deferred.
- **Replicate with negative counts, bit-level masks or nested count
  arrays.** Non-negative integer counts are the checked contract; error on
  the rest rather than guess.

## Acceptance

- `spec/conformance.txt`: positive, boundary and error lines for every word
  and rule above; `assert` and `catch` lines pin `!assert`, fallback values,
  fallback functions receiving error text, and session rollback.
- `test/EvalSpec.hs`: the same rules as executable examples, including
  table rotation/replication through the shared gather path.
- `src/Web/Primer.hs` and `src/Web/Glossary.hs`: prose and runnable examples
  (WebSpec runs every primer and word-panel example).
- `examples/heritage.txt`: the literate comparison updated with the parity
  slice, naming what still remains ahead.
- `just verify`: formatting, lint, build, full tests, conformance,
  examples and Euler; `just browser-test` unchanged because no browser
  asset or layout changed.
