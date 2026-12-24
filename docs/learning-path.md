# From the puzzles to the books

Written 23 December 2026. The README says how to run it; the design says why
it is built this way; `docs/teaching.md` says how to teach with it. This file
is the plan for what comes after the puzzles: working through *The Little
Learner* (with its Racket package, malt, as the reference implementation) and
*Dive into Deep Learning* in this environment. It is grounded in a read of
both codebases — malt@main file by file, and the second edition of d2l (the
`smolix/d2l-neu` repo, with `d2l-ai/d2l-en` cross-checked) section by section.
Chapter placements were cross-checked a second time against the
frame-by-frame reader's code at `yangchenyun/the-little-learner`, whose
per-chapter files settle where each definition first appears.

## Where we stand

Everything below is checked, with the check named.

- The language and its arithmetic: `just check` holds the definition, 189
  lines of `expression => expected`.
- The Little Learner's first twelve chapters, as a checked companion:
  `examples/learner.txt` — a line, shapes, the loss, the slope, descent,
  a curve, a plane, batches, momentum, RMSProp, Adam, and a first network
  that learns the absolute value — 23 checks, every one against a stated
  value.
- The statistics the books lean on: `lsq` (exact under offsets), `cor`,
  `wavg`, `bin`, moving windows.
- Seeded Gaussian random numbers: `gauss n` — the one construct both books
  assume everywhere (initialisation, synthetic data, dropout, noise).
- The live console: answers while being typed, numbers that can be dragged,
  a turtle, and steps that play.
- A health command that proves all of it in one go: `just verify`.

## What the two books actually ask

**The Little Learner** needs, in order: `line` (chapter 1); tensors as
nested lists with pointwise extended arithmetic (chapter 2 and interlude 1 —
its `ext1`/`ext2` is our scalar extension, built in); the loss (chapter 3)
and its gradient operator `∇` (chapter 4); `revise`, `quad` and `plane`
with hypers (chapter 5); batching by sampling with replacement
(`sampling-obj`, chapter 6); the gradient-descent constructor (chapter 7,
"the crazy 'ates"); momentum (chapter 8); RMSProp and Adam (chapter 9, with
`smooth` from interlude 4); `rectify` and `linear` composed into blocks
(chapters 10–12); and at chapter 13, the Iris example — a 4→8→3 network
of relu layers trained by l2 loss against one-hot labels, 67 parameters,
grid-searched over revs, alpha and batch-size, accepted at 0.9 test
accuracy. Convolutions (`correlate`) wait until chapter 14, and the Morse
example needs malt's own faster tensor representation — its authors needed
one too.

**Dive into Deep Learning** asks more and says what for. Its first chapter
teaches finite differences — our `grad` is the book's own tool — and
demonstrates automatic differentiation, which we can replicate numerically
but not yet implement. Chapter 2 (linear regression) is fully feasible as
written: 1000×2 synthetic data, three parameters, and the book itself
derives the gradient `Xᵀ(y−Xw)/n` and cross-checks it against autograd.
Chapter 3 (softmax) and chapter 4 (perceptrons) derive their gradients too
(`∇(ŷ−y)`, and a complete hand-written backward pass in 4.3) — every
training loop in chapters 2–4 can run on hand-derived gradients alone.
What the frameworks add around the math is ceremony: data loaders, module
objects, training boards. The book's own preprocessing (Kaggle CSVs,
label corruption, standardisation) is the part a DuckDB-backed console
does better than a notebook. From section 3.3 onward the sole compute
bottleneck is the matrix product; the neural benchmarks of chapter 9
(convolutions, a byte-level transformer) are out of scale for this
machine by design.

## Stage 1 — The Little Learner, chapters 1 to 12 (ready now)

Work `examples/learner.txt` at the prompt, a section a sitting, `\s` close
by. The mapping to the book:

| The book | The learner file | The word here |
|---|---|---|
| `line` (ch 1) | §1 | `line: {[x] {[th] (x*th@0)+th@1}}` |
| tensors, extended arithmetic (ch 2, Int 1) | §2 | nested lists; extension is the language |
| the loss (ch 3) | §3 | `l2: {[target] {[xs;ys] {[th] sum {x*x} ys-(target xs) th}}}` |
| the gradient `∇`, `revise` (ch 4) | §4–5 | `grad` — measured by nudging, not exact |
| `quad`, `plane`, hypers (ch 5) | §6–7 | `quad` and `plane` the same shape; `alpha: 0.01` is just a name |
| `sampling-obj`, `batch-size` (ch 6) | §8 | indices from a seed: `i: floor n*rand[st@1;size]` |
| the gradient-descent constructor (ch 7) | §5 | inflate, deflate, update — "the crazy 'ates" |
| momentum (ch 8) | §9 | `v: (mu*st@1)-alpha*grad[obj;st@0]` |
| RMSProp, Adam (ch 9) | §10, §11 | the same shape as the book's, one line each |
| `rectify`, `linear`, blocks (ch 10–12) | §12 | `net: {[xs] {[th] h: {relu (xs*x)+y}'[th@0;th@1]; …}}` |

Vocabulary notes worth saying once: the book's activation is `rectify`
(there is no `tanh` and no `bin` in malt); its curve is `quad`; what it
calls `ext` we call scalar extension and never write.

**The honest difference, and the bridge.** Slopes here are measured by
nudging; the book builds an exact method. At the book's scale the answers
agree to about eight figures. The bridge exercise: at chapter 5 the book
derives the slope of the line loss by hand — write that formula in the
language and check it against `grad` the way `d2l` checks autograd against
its own hand formula. From then on the working method is: derive by hand,
express, and use `grad` as the checker.

## The Iris example (reachable now)

Chapter 13's example is a 4→8→3 stack of relu blocks, l2 loss, 67
parameters, trained 2000 revisions at alpha 0.0002 on batches of 8, accepted
at 0.9 accuracy on 15 test flowers. Nudging a 67-parameter objective costs
two evaluations per parameter — a few milliseconds a step here — so one
training run is seconds and the full grid search is minutes. That makes Iris
the capstone the environment can reach *today*; a hand-derived backward pass
(for the line layer: `∇W = G·xᵀ`, `∇b = G` summed; carried through relu by
`G·(z>0)`) would cut it a hundredfold, and the book derives exactly this in
chapter 4.3 of d2l and appendix-shaped exercises of its own.

**Now built and checked** (`examples/iris.txt`, 8/8): the hand gradient is
checked against the nudged one on a batch, and training reaches **15/15**
on the held-back flowers in about 8 seconds. Three readings make the
book's hypers bite, each discovered by watching the loss:

- **The l2 loss is written unscaled** — the sum of the squared errors,
  not their mean. With the mean form the same 2000 revisions stall at
  13/15 (loss still descending at the end); the unscaled sum multiplies
  every step by the batch size and the book's alpha lands.
- **A revision is a pass over the data** — 17 batches of 8 drawn from
  the carried seed, so 2000 revisions is 34,000 batch-steps.
- **The hidden biases begin at 0.5.** A relu unit born below zero passes
  nothing on and takes no gradient — it never learns to. Lifting the
  bias starts every unit above zero; half of them are born dead with a
  zero bias.

A bias reaches a batch's rows through a lambda (`{x+b}'(x mm w)`): a
column meets rows of exactly its width when the counts differ, but when
the counts are equal the pairs go item by item - a row against a scalar
- and an eight-row batch of eight-wide rows plus an eight-wide bias is
exactly that trap. The lambda is the fast form, too: `each` runs its
body once over the whole batch.

The rule of thumb the numbers give: **nudged gradients are fine below a few
hundred parameters; past that, derive by hand or wait for the hump.** The
softmax chapter's 7,850 parameters would cost fifteen thousand forward
passes a step — that is where nudging dies and the hand-derived gradient
(or the hump) begins.

## Stage 2 — gradients by hand (the books' own derivations)

The deliverable is a pair of checked example files in the conformance
style, the way `learner.txt` carries the first book:

- `examples/linear.txt` — d2l chapter 2: synthetic data from `gauss`, the
  squared loss, the hand-derived gradient, SGD with shuffled minibatches,
  agreement with `lsq` to tolerance, weight decay as one more term, and the
  loss falling (checked: `0>=max 1_deltas walk`, as the learner file does).
- `examples/softmax.txt` — d2l chapter 3 at toy scale: a stable softmax,
  cross-entropy, the derived gradient `(ŷ−y)`, accuracy by per-row argmax,
  three classes on two features, accuracy to 1.0 checked.

Both run today; both become the templates a learner imitates on their own
data. The reader's repositories even bake the book's own results in:
chapter 5's plane, fitted 1000 revisions at alpha 0.001, lands at theta
(3.9749, 2.0635) and 5.7682 — the very fit `learner.txt` §7 checks at 0.01
tolerance, our nudged descent standing next to the book's exact gradients.
The checking culture carries over: malt compares within 1e-4, our
match rule within 1e-9, so book answers quoted to four decimals pass, and
anything trained or nudged states its tolerance the way the learner file
does.

## Stage 3 — the two humps, in the order of their payoff

**First, `mm` and `reshape` as words.** The matrix product is the sole
bottleneck from d2l 3.3 onward, and `reshape` is everywhere an image batch
or a label-pick appears. A native product over unboxed columns — one tight
loop per output cell, the shape `mm: {[a;b] …}` takes as a primitive —
turns the in-language product's ~0.1 s for 100×100 into milliseconds, and
a 784×128 layer into well under a second. Acceptance: agreement with the
in-language product on random matrices (the differential-test pattern the
query planner already uses), and a timing target stated in the README.
This alone moves softmax regression at reduced scale and the MLP chapters
into reach.

**Then, exact differentiation.** The book's own Appendix A is the design:
a dual value carrying a link, `prim1`/`prim2` wrapping each kernel with its
local partials, a backward walk that accumulates at leaves. In this
evaluator that is a new value shape and a wrapper around the primitive
table — a designed hump of some hundreds of lines and their tests, not a
research project. Its payoff: d2l 1.5 becomes implementable rather than
replicable, chapter 9's gradient-noise and sharpness diagnostics open, and
the nudge's parameter-count ceiling disappears. Until then, hand-derived
gradients cover every training loop in chapters 2–4 — the books derive
them; that is not a workaround but the chapter's own content.

**Cheap words while the humps are built:** `zeroes` (`0*θ`), He
initialisation (`theta: (2%fan-in xexp 0.5)*gauss …`), one-hot
(`(= y)'til q`), dropout (`?[rand count x<p;0;x]` or an inverted mask) —
each is a line of the language, each unblocks a book passage, and each
joins the prelude only with a conformance line and a test.

## Stage 4 — the d2l chapters, mapped

| Section | Today | After `mm` | After exact AD |
|---|---|---|---|
| 1.1–1.3, 1.6 | fully | — | — |
| 1.4 calculus | fully (finite differences are the book's own tool) | — | — |
| 1.5 autograd | **exact, landed** (`grad` walks the graph the forward pass made; the nudge remains for severed chains) | — | — |
| 2.1–2.7 | fully, via `examples/linear.txt` | — | — |
| 3.1 derivation | fully | — | — |
| 3.2–3.4 softmax | toy scale (`examples/softmax.txt`), at synthetic width (`examples/softmax-wide.txt`), and **real pixels** (`examples/softmax-fashion.txt`: 600 Fashion-MNIST pictures, exact full-width gradient checked against hand formula, 0.78 held-back) | — | — |
| 3.5–3.6 | fully (simulations) | — | — |
| 4.1–4.3 | toy scale, backward pass by hand (`examples/iris.txt`) and via `grad` (`examples/mlp.txt`); real-pixel `examples/mlp-fashion.txt` (784-16-10, 0.74 held-back) | — | — |
| 4.4 stability | fully — the environment exhibits the failure modes honestly | — | — |
| 4.5–4.6 | `dropout` is a word (conformance lines, a test); `examples/mlp.txt` and `examples/mlp-fashion.txt` check dropout, momentum and weight decay | fuller runs | — |
| 4.7 Kaggle | reduced (fewer folds and decays); data via `load` and DuckDB | fuller | — |
| 9.1–9.2, the 2-D halves of 9.4–9.7 | fully — the optimiser zoo is already written in the learner file | — | diagnostics open |
| 9.3, 9.8–9.11 neural benchmarks | substitute the dense models | qualitative reproduction | — |
| 6–8, 10–12 (convolutions, attention) | blocked: 2-D structure and GEMM | partial, small | partial |

Fashion-MNIST is in the store now: `import-images` (beside
`import-movies`) reads the IDX files, one column a pixel, and
`trans`/`value` put a picture matrix in the language.

## Stage 5 — what stays blocked, and why that is the lesson

Convolutions at Morse scale, the transformer benchmark, width-8192 scaling,
second-derivative diagnostics: these wait for both humps, and a learner who
hits the ten-second clock on one of them has hit the same wall the `titles`
table exists to teach — every tool has a scale it is honest at, and `explain`
is how you see it.

## The work list, in order

1. `examples/linear.txt` and `examples/softmax.txt` (Stage 2) — start here;
   nothing new is needed.
2. `examples/iris.txt` — the TLL capstone, trained by nudging, checked
   against 0.9 accuracy; the data is small enough to embed or `load`.
3. `mm` and `reshape` as primitives, with differential tests against the
   in-language product.
4. ~~The cheap words with conformance lines~~ — **`dropout` landed** (a
   prelude word, seven conformance lines, a test; d2l's 4.6). One-hot
   stays the files' `(til k)=x`, the book's own shape; zeroes and He
   init are `n#0.0` and `reshape gauss` as the files already write
   them.
5. ~~`import-images` for Fashion-MNIST~~ **landed**: `just fetch-fashion`
   and `goodward import-images` put `fashion` (60000) and `fashion_test`
   (10000) in the store, one column a pixel; `trans` and `value`-on-tables
   make the extraction a line.
6. Exact differentiation — the design note is written in
   `docs/design.md` (malt's duals with links, the build order, the
   differential tests); the implementation is the largest single item,
   and the one that ends the caveats.
7. `vectorize f'` — the measured interpreter lever (a million nudge
   evaluations a minute becomes a hundred million), which every training
   loop above silently benefits from.

## How the live console serves the work

Scrubbing is the what-if of training: drag `alpha` or `batch-size` in a
descent line and watch the loss curve move. Playing the steps narrates one
gradient step — nudge, slope, update — the way manim narrates a
transformation. The turtle is the first-hour joy that keeps the console a
place to play rather than a place to file. And `explain` stays the honest
answer to "why is this slow", which by the later chapters is a question
worth teaching rather than hiding.
