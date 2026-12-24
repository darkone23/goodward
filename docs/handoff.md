# Handoff

Written 23 December 2026, for whoever picks this up next. The one-line
state: **the tree is green — `just verify` proves all of it** — and the
remaining work is listed at the bottom in the order I would do it.

## Read in this order

1. `README.md` — what it is, how to run it, the measured numbers.
2. `docs/design.md` — why it is built this way; decisions with reasons.
3. `docs/teaching.md` — how to teach with it (lector and doctor, the puzzle
   curriculum, the catalogue of wrong turns, the lineage).
4. `docs/learning-path.md` — the plan for *The Little Learner* and *Dive
   into Deep Learning*, checked against both codebases.
5. `spec/conformance.txt` — the language's definition: every line is the
   law.

## What landed most recently (all verified by `just verify`)

- **The runtime flags** `-N1 -A64m`: one evaluation at a time, so parallel
  garbage collection only cost time — about fifteen times on queries that
  read text columns. The flagship query now runs in ~150 ms (target: 500).
- **`gauss n`** — seeded standard normals (Box-Muller over the seeded
  `rand`), the construct both books assume everywhere.
- **`mm` and `reshape`** — the matrix product (dot, matrix-times-vector and
  matrix-times-matrix in one word; a bare vector is a row on the left and a
  column on the right) and shape folding. Native over unboxed columns: a
  784×128 by 128×10 product runs in ~175 ms. Differentially tested against
  the hand-written product.
- **`lsq`** now fits around the means, so a line far from the origin fits
  exactly (it used to drown in rounding).
- **`examples/linear.txt`** — d2l chapter 2 as a checked file: synthetic
  data, the hand gradient checked against the nudged one (the book's own
  2.3 move), minibatch SGD over a seeded shuffle, agreement with `lsq`,
  weight decay shrinking the weights.
- **`examples/softmax.txt`** — d2l chapter 3 at toy scale: three clusters,
  a stable softmax, cross-entropy, the derived gradient of 3.1 checked
  against the nudged one (to 1e-9), accuracy 1.0 checked.
- **The live console** — a preview while typing (a scratch session, a
  shorter clock, nothing kept), scrubbable numbers under each result, the
  steps of an evaluation played one application at a time, and `turtle`,
  Logo's turtle as a fifth way of looking.
- **The conformance file grew to 197 lines**; the check-file culture now
  covers the runtime behaviour too (the web tests, the timeouts, the parse
  caret).

## How to work here

    devenv shell          # everything needed, nothing installed by hand;
                          # pass commands positionally — `devenv shell -c
                          # "cmd"` runs NOTHING and still exits 0
    just verify           # THE health gate: fmt, lint, build, tests,
                          # conformance, examples, euler — one command
    just repl             # probe the language directly; \s shows steps

The checking culture is the project's spine: every claim becomes a `=>`
line; anything trained or nudged states its tolerance; the differential
pattern (same answer with and without the fast path) is how the planner and
now `mm` are tested.

## The learnables — traps I fell into, so you don't

Every one of these produced a real bug or a wasted hour. They are all the
same few rules wearing different hats.

1. **Everything to the right belongs to the verb.** No precedence, right to
   left. The corollaries that actually bit:
   - `w@0<105` is `w@(0<105)` — a comparison swallowed by an index.
   - `a*b,c` is `a*(b,c)` — a join swallowed by a product.
   - `count t*rand[s;n]` is `count (t*rand)` — a multiplication swallowed
     by `count`. Use `n: count t` first.
   - `count ,/x` is the VALUE `count` joined with the raze of x — `count`
     is itself a lambda and after a noun the `,` takes over. Write
     `count (,/x)`.
   - In a list written with commas, parenthesize anything that is not a
     plain number: `(4%3)` inside `2,4%3,5` or the `4` distributes.
2. **`(A,B)` joins; `(A;B)` makes a list.** The reshape-based data assembly
   needs `((2 60) reshape (x-block,y-block))` transposed — the block order
   is row-major, so a flat `[x(60), y(60)]` reshaped (60 2) pairs
   CONSECUTIVE x values and shreds the clusters.
3. **A lambda's value is its LAST statement.** `(...);1+st@1` without
   enclosing parens returns just the seed. Build the state as one
   expression: `((next-th);next-seed)`.
4. **x, y and z belong to the function.** A lambda whose body mentions `z`
   takes three arguments — even when `z` was meant as a local name.
5. **The minus.** After a noun-word, a minus before anything at all
   subtracts: `exp -x` is `exp` less `x` (`type -: function against ints`);
   negate with `exp neg x`. And `1e-12` is not a literal — floats need the
   dot: `1.0e-12`.
6. **Check files: a `#` line is a chapter gate, not a comment.** Definitions
   do not cross it; write running notes with `/ `. And in RUN mode (`goodward
   run`) `#` lines are code — a check file's header will not parse as a
   script.
7. **`#` takes a count on the left; `@` gathers.** `60#x` takes 60; the
   index list goes through `@`: `x@60+til 60`.
8. **Stale-binary discipline.** If a build fails, the old binary still runs
   — and its missing words produce errors that look like language bugs. If
   a probe surprises you, check that the build succeeded BEFORE theorizing.
   (Twice I theorized for ten minutes around a binary that lacked the word
   I was probing.)
9. **Edit-and-build in one message is a race.** The build can read the file
   mid-edit and report errors from a half-applied state. Land the edits,
   then build.
10. **mm's inner dimension is the RIGHT side's ROW COUNT** (`A m×n mm B n×p`
    — check `n` against B's row count, not B's row length). My first
    conformance lines passed because they were square.

## The remaining work, in order

1. **`examples/iris.txt`** — the TLL capstone (chapter 13): 4→8→3 relu
   blocks, l2 loss, 67 parameters, the book's hypers (revs 2000, alpha
   0.0002, batch 8), accuracy ≥ 0.9 checked. Nudge-gradients are fine at
   67 parameters (seconds per run). The data is 150×4 — embed or `load`.
2. **Vectorize `f'`** — the measured lever: bind the column, run the lambda
   body once, check the shape, fall back per item. Every training loop
   above gets ~100×; differential-test against the per-item path.
3. **`import-images`** beside `import-movies` — Fashion-MNIST IDX files
   into the store, which d2l chapters 3–4 need at real scale.
4. **Exact reverse-mode autodiff** — malt's Appendix A is the design:
   duals with links, `prim1`/`prim2` wrapping each kernel, a backward walk
   accumulating at leaves. Write the design note in `docs/design.md`
   first; it ends the nudge caveats and opens d2l 1.5 and ch 9's
   diagnostics.
5. **d2l chapters 3–4 at reduced scale** once `mm` lands — the softmax file
   is the template.
6. **The perf list** (measured, lower priority): group-aggregate pushdown
   for high-cardinality keys; text-read micro-optimizations.

## Numbers to keep honest

- Flagship query ~150 ms (target 500); text-scan 83 ms (was 1485).
- `mm`: 784×128×10 in ~175 ms; 1024-cube in ~4.4 s — the hand-written
  in-language product was ~0.1 s at 100×100, so the native word is the
  difference between "expressible" and "usable".
- Nudged gradients: fine under ~300 parameters; past that, derive by hand
  (the books derive everything needed through d2l ch 4) or land the hump.
- The Euler chain problem: 4.2 s (was 21.8 before the RTS fix).

## Where the research lives

`.firecrawl/` (gitignored) caches the malt docs, the APL\1130 Primer and
the bitsavers listing. The distilled findings — the malt function
inventory, the d2l primitive and data-scale tables, the hand-derived
gradient list — are in `docs/learning-path.md`. The teaching material, the
puzzle curriculum and the wrong-turn catalogue are in `docs/teaching.md`.
