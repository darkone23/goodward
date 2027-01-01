# Rank, depth, ragged lists and fills: the G1 decision

Written 1 January 2027 as the G1 design note from `docs/gap-review.md` and
`docs/roadmap.md`. It records the array-model decision before any
high-rank work and lands one bounded traversal word rather than pretending
the nested-list model is a BQN rank-N array model.

## Decision: keep the current nested-list model

Goodward keeps its current model for this iteration:

- a **vector** is a typed flat column (`VVec`);
- a **list** is a nested sequence of values (`VList`), ragged lists allowed;
- a **dictionary** maps keys to values (`VDict`);
- a **table** is named equal-length typed columns (`VTable`).

No shape metadata is added to `Value`, no fill element is introduced, and
no rank-N literal or modifier syntax is added. `shape` remains the
common agreeing lengths of a nested value (an atom has no shape, a ragged
list reports only the shared prefix), and `rank` remains `#shape x`. Those
words describe the current model; they are not promises of BQN leading
axis, padding or fill semantics.

## Fill and cycling rules stay explicit

- Taking past the end with `#` **cycles** (the k/q rule); there are no fill
  elements and no padding.
- `reshape` folds the flat items into the requested shape and requires the
  exact product; it does not pad.
- Ragged lists are legal; operations that ask for a common shape use the
  lengths they agree on. A depth walk leaves branches that end before the
  requested depth unchanged rather than inventing values.

Changing those rules is a later, larger decision, not a side effect of a
word.

## Bounded traversal: `atdepth[n;f;x]`

`atdepth[n;f;x]` applies `f` at a chosen nesting level and rebuilds the
result from the outside in. `n` is a non-negative whole number; the depth
is counted from the outside:

- depth `0` is the whole value: `atdepth[0;f;x]` is `f x`;
- depth `1` is its direct items: atoms of a vector, top-level items of a
  list, values of a dictionary;
- depth `2` applies one level further inside, and so on.

Rules and limits:

- **Containers it descends:** vectors, lists and dictionaries. A
  dictionary keeps its keys and traverses its values; keys are not mapped.
- **Leaves:** an atom (or an empty collection) has no deeper level; once
  the walk reaches it before depth `n`, it stays unchanged. This is what
  makes ragged lists safe: `atdepth[2;{x*10};(1 2;3)]` maps `1` and `2` and
  leaves the short branch `3` alone.
- **Tables:** a table is not traversed below depth 0; use `cells[f]` for
  row dictionaries. A table reached at positive depth is a `type` error,
  not a silent reshape.
- **Results:** each container is gathered with `mkList`, so homogeneous
  atom results stay a typed vector and mixed results become a list, as
  with `cells`; an empty input gives the empty list `()`.
- **Constants and errors:** a non-function `f` is a constant function
  (the `cells` rule). Wrong argument counts are `rank`; a negative depth
  is `length`; a non-whole-number depth is `type`; an inner error
  propagates normally.
- **Duals:** a dual in the depth, operand (including a closure's kept
  names) or applied argument severs the exact chain under `atdepth`,
  counted by `severR`; `grad` falls back to nudging with its normal note.
  The walk ticks the deadline every 1024 items.

This is deliberately a **depth traversal**, not `⎉`/`⚇` rank syntax: it
does not provide leading-axis cells, negative depth from the leaves,
multidimensional shape checks, padding or fills. Those wait for the array
model decision above to be revisited with a concrete consumer.

## Migration list for a future high-rank/fill decision

If a target domain later needs true rank-N arrays with fills, the change
must touch and check all of these together, not arrive as a word:

- `src/Array/Types.hs`: shape metadata (or a new array constructor) and
  fill elements per type;
- `src/Array/Value.hs`: printing, matching, indexing and item extraction;
- `src/Array/Prim.hs`: `shape`, `rank`, `take`, `reshape`, `trans`,
  `rotate`, `windows`, `replicate`, `trans`/`mm` and gather paths;
- `src/Array/Parse.hs`: only if new rank/fill syntax is chosen;
- charts/render and `Web.Explain`/`Web.Primer`/`Web.Glossary`;
- `grad` shares and the exact-chain audit (`test/ExactSpec.hs`,
  `docs/design.md`);
- store serialization and the DuckDB/memory agreement tests;
- lessons, companions and the BQN/APL heritage table, with a migration
  note for every claim that currently says `shape` or `rank`.

Until then, nested lists and tables are the real shape and are taught as
such.

## Checks

`examples/rank-depth.txt` is the checked companion for `atdepth`;
`spec/conformance.txt`, EvalSpec, Primer section 10, the Words panel,
`docs/design.md`, the heritage table and the state/roadmap records carry
the same rules. The existing `cells` and fill/cycling rules are unchanged.
