# Undo and Under: explicit inverses and computational Under

Written 31 December 2026 as the K7 design note from
`docs/combinator-wishlist.md`. The rule is the same as the exact-chain
audit: state each verdict honestly, check every inverse against known
values, and never claim general inversion.

## Words and rules

- `undo[f;x]` applies the inverse of a unary function `f` to `x`.
- `under[f;g;x]` is computational Under: `undo[g; f[g x]]`.
- `under[f;g;w;x]` is its dyadic form: `g` transforms both arguments, `f`
  receives `g w` and `g x`, and `undo[g;...]` is applied to the answer.
- Non-function operands are `type` errors, wrong argument counts are
  `rank` errors, and a function with no listed inverse fails
  `nyi undo: no inverse for ...` (or `nyi under: ...`) rather than
  guessing.

## The checked inverse table

| Function | Inverse applied | Why / shape |
|---|---|---|
| `-` (monadic), `neg` | negate | involution |
| `%` (monadic) | reciprocal | involution |
| `exp` | `log` | natural pair |
| `log` | `exp` | natural pair |
| `sqrt` | square `x*x` | principal square root |
| `{x*x}` | `sqrt` | principal square root |
| `|` (monadic), `reverse` | reverse | involution |
| `trans` | transpose | involution on equal-length rows |
| `identity`, `{x}` | identity | no change |

Anything else is `nyi`: `abs` loses sign, `floor` loses fractional data,
and general lambda bodies are not inspected. Undo solves for a unary right
argument only; there is no left-argument inversion, no general combinator
inversion, and no structural Under (selection/placement rules) in this
slice. These are named limits, not implied promises. The G2 extension
(`docs/structural-under-design.md`) adds structural Under selectors and
the unambiguous fixed-rotation, translation, scaling and fixed-base
combinator inverses on top of this table.

## Duals and checks

A dual reaching `undo` or `under` (or a closure in their function operands)
severs the exact chain under the word's name, counted by `severR`, and
`grad` falls back to nudging with its normal note. `examples/undo-under.txt`
is the checked companion (36 checks); `spec/conformance.txt`, EvalSpec,
Primer, Words panel and `docs/design.md` pin the same rules.
