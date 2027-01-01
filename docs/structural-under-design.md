# Structural Under and extended inverse coverage

Written 31 December 2026 as the G2 slice from `docs/gap-review.md` and
`docs/roadmap.md`. It extends K7's explicit inverse table and computational
Under (`docs/undo-under-design.md`) with the selection/placement rules for
structural Under and the unambiguous combinator inverses. The rule stays
the same: every verdict is named, every checked line is executable, and
anything ambiguous or lossy fails `nyi` loudly.

## The two readings of `under`

`under[f;g;x]` has two modes, chosen from `g` itself:

1. **Structural Under** when `g` is one of the selectors below. `g` picks a
   part of `x`; `f` receives that part; the result `f[g x]` is placed back
   into a copy of `x`, and `x` itself is untouched. The four-argument form
   is not structural; it remains computational.
2. **Computational Under** otherwise, when `g` has a listed inverse:
   `undo[g; f[g x]]` (or the dyadic `g w; g x` form).

A selector with no listed placement (for example an atom or dictionary) is
a type error, and a result that does not fit the selected shape is a length
or type error rather than a guess. A dual reaching either mode severs the
exact chain under `under`, counted by `severR`, and `grad` falls back to
nudging with its normal note.

## Selectors and placement rules

Selectors are ordinary function values built from the existing vocabulary;
no new syntax or word is added.

| Selector value | Selected part | Placement rule |
|---|---|---|
| `first` or `@` | first item of a vector/list, first row of a table | replace that item/row |
| `last` | final item/row | replace that item/row |
| `after[@;i]` | item/row at whole-number index `i` | replace that item/row; `0 <= i < count` |
| `after[@;indices]` | items/rows at the whole-number vector `indices`, in order | replace those positions; every index in range and unique |
| `after[@; &mask]` | the mask's true positions, via `&` on Booleans | same as an index vector |
| `after[@;"col"]` on a table | that column vector | replace the column with a vector of the same length |
| `before[n;#]` | first `n` items/rows, or last `|n|` when negative | replace those positions; `|n| <= count` (no cycling) |
| `before[n;_]` | items/rows left after dropping `n` first or last items | replace the remaining positions; dropped items stay untouched |

The supported containers are vectors, lists and tables. When a selector
uses the empty selection (`before[0;#]`, `after[@; til 0]`, dropping every
item) `f` receives the empty value of the same shape and must return an
empty value of that shape.

### Shape and type checks

- **Scalar item selection** (`first`, `last`, `after[@;i]` on a vector/list):
  the replacement must be one atom compatible with the vector's column type;
  integer and float columns may widen numerically, other type changes fail
  `type`. A list item is replaced by any single value. A table row is
  selected as the row dictionary `t@i`; its replacement must be a
  dictionary with the table's columns in order, and each value must fit its
  column.
- **Batch selection** (index vectors, masks, take/drop): a vector must be
  replaced by a vector of the same count and a compatible (same or numeric)
  column type; a list must be replaced by a list or vector with the same
  item count; a table must be replaced by a table with the same column names
  in order and the same row count. Cells must fit their columns.
- **Table column selection**: the replacement must be a vector of the same
  length as the selected column and a compatible column type; the rest of
  the table is unchanged.
- **Structural limits**: selections do not wrap, pad or repeat; duplicate
  indices fail `length` because placement would be ambiguous; `first`/`last`
  on an empty value fail `length`. Nested lists are replaced at the selected
  top-level item or slice, matching the current nested-list model.

## Extended inverse table

The K7 table is kept unchanged, and these unambiguous combinator forms are
added. Non-function operands in `before`/`after` are constants.

| Function value | Inverse applied | Why / limits |
|---|---|---|
| `before[n;rotate]` | rotate by `-n` | whole-number constant `n`; negative `n` turns the other way |
| `before[c;+]`, `after[+;c]` | subtract `c` | finite numeric scalar constant `c` (translation) |
| `before[c;*]`, `after[*;c]` | divide by `c` | finite numeric scalar `c`; `c = 0` fails `nyi` because the input is lost |
| `before[b;xexp]` | `before[b;xlog]` (log base `b`) | finite numeric base `b > 0`, `b /= 1` |
| `before[b;xlog]` | `before[b;xexp]` (power base `b`) | same base rule |

Everything else still fails `nyi`: `abs`, `floor`, `take` (`before[n;#]`),
general lambda bodies and arbitrary combinators are not inverted. `undo`
solves a one-argument right side only; structural Under is monadic only.
The exact-chain verdict for `undo` and `under` is unchanged (a dual in an
argument or captured function severs under the word's name).

## Checks and companion

`examples/structural-under.txt` is the checked companion (45 checks): the
extended inverse pairs and round trips, structural Under on first/last,
scalar index, index vector and Boolean mask, empty selections, take/drop
slices, table columns and rows, shape/type/length/name errors, `nyi`
limits and dual severing. `spec/conformance.txt` and EvalSpec pin the same
rules; Primer section 9, the Words panel and `docs/design.md` teach the
same selection set. The older `examples/undo-under.txt` remains the K7
companion and points here for the structural extension.
