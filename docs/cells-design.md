# Cells: major cells on the current nested-list model

Written 31 December 2026 as the K5 design slice from
`docs/combinator-wishlist.md`. It adds one useful traversal word without
pretending Goodward has BQN's rank, fills or true high-rank arrays.

## What a major cell is

Exactly one rule per supported container:

- **Vector**: each atom in order; a vector of length n has n major cells,
  each a scalar.
- **List**: each top-level item in order; ragged lists are allowed and
  nested rows are left intact (so a list of rows applies `f` to each row,
  and a ragged list applies `f` to each item as it stands).
- **Table**: each row as a dictionary whose keys are the column names and
  whose values are that row's cell values, the same shape as `t@i` (`i`
  an index) returns.
- **Atom, dictionary, function**: no major cell; a `type` error says what
  `cells` needs.

`cells[f]` returns a one-argument function value (`FCells f`); giving it
any other argument count is a `rank` error. A non-function operand becomes
a constant function, matching the K1 combinators. Results are gathered
with `mkList`, so homogeneous atom results stay a typed vector and mixed
results become a list; an empty input gives the empty list `()`. The loop
ticks the deadline every 1024 cells.

## Limits and duals

A dual in the operand (including a closure's kept names) or applied
argument severs the exact chain under `cells`, counted by `severR`, and
`grad` falls back to nudging with the normal note.

Deferred, with reasons: general rank and depth modifiers need a real
rank-N array model and fill decision, because a cell at rank >1 on ragged
nested lists has no single shape and padding/cycling would have to be
chosen; true high-rank arrays and fills remain the audit's largest gap.
No parser grammar changed.

## Checks

`examples/cells.txt` is the 18-check companion; `spec/conformance.txt`,
EvalSpec, Primer section 10, Words panel, `docs/design.md` and the
heritage prose keep the rule and its limits explicit.
