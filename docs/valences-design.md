# User-written valences: two-body lambda syntax

Written 31 December 2026 as the K2 design note from
`docs/combinator-wishlist.md`. Option 2 (use the `valences` word) was
already available from K1; this note records the syntax and arity decision
for making user-written ambivalent functions read like built-ins without
changing fixed-arity lambdas.

## Syntax and arity

- `{mono || dyad}` writes a two-body lambda. The first body is the
  one-argument valence (exactly one parameter); the second is the
  two-argument valence (exactly two parameters). A wrong parameter count
  is a parse error.
- Each half accepts the ordinary lambda forms: implicit `x`/`y`/`z`
  parameters or an explicit `[a;b]` list, and `;` statements inside the
  body.
- `||` is recognized only at the top level of the first half of a lambda
  (a `stopValence` parser flag), so `;` statements and single `|` verbs are
  untouched, as are strings and parentheses. `||` was not previously a
  valid expression token; no existing example uses it.
- The parser desugars the form to `ECall (EVar "valences") [ELambda ...,
  ELambda ...]`. The AST, `renderExpr` canonical form, closure capture,
  valenced `takesOne`, `grad`/nudge fallback and dual severing are therefore
  exactly the existing `valences` combinator's. No new `Fun` constructor is
  needed.
- `{[x] x*2 || [w;x] w-x}` and `{x+1 || x-y}` are checked in
  `examples/valences.txt`; fixed-arity lambdas and the Primer name-trap
  tests stay unchanged.

## Limits

The monadic side is fixed to one parameter and the dyadic side to two;
there is no BQN-style `𝕨`/`𝕩` optional left argument, no changing of
implicit `x`/`y`/`z` rules, and no trains or lexical-only scope in this
slice. A dual reaching the valenced lambda severs under `valences` and
`grad` falls back to nudging, as with any combinator.
