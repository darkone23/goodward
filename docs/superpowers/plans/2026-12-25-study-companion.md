# The study companion: build plan for the pedagogy review's menu

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.
> Picked up on a new day: read this header, then docs/pedagogy-review.md (the
> argument), then Task 1. The premise lives in the review's opening: the
> books are the primary text; the console is the companion beside them —
> APL-style instead of Scheme or Java. Do not re-derive the design from
> scratch; this file is the plan.

**Goal:** Make the parallel text visible and writable: the Books page as
a chapter map with prefilled console runs, the trig words the books
assume, and the Gann and Boas companions as checked files — so a study
session is the book open on one side and its mathematics typed here.

**Architecture:** All content rides existing structures — the chapter map
is `booksView` rebuilt around the `learning-path.md` mapping table
(parsed from the companion files' own `/` headers, cross-checked in a
WebSpec test), the trig words are one primitive stanza with conformance
lines and a test, the companions are `examples/*.txt` files run by the
existing `check` machinery and linked from the Books page. No new
routes, no new pages, no new dependencies.

**Tech Stack:** Haskell (GHC 9.12.4 via devenv), Lucid pages, the
existing `goodward check` file format, hspec/hspec-wai.

**Spec:** `docs/pedagogy-review.md` (the argument), plus
`docs/learning-path.md` (the mapping table, verified against both
books' codebases) and `docs/teaching.md` (the lector/doctor method).

## Global Constraints

- Every build/test/lint command goes through devenv, positionally:
  `devenv shell -- cabal build all`. Never `devenv shell -c "…"`.
- Land edits before building (handoff learnable 9). Build before probing
  `serve`-like behavior — `cabal test` does not rebuild the executable
  (the review's own lesson).
- Every code line quoted on a page must run before it ships, in a
  WebSpec test — a quoted value is a claim (the handoff's rule).
- Companion files use the check format: definitions, `/ ` comments, `=>`
  lines with stated tolerances; they must pass `goodward check` and join
  `just verify`'s run.
- Docs in the project's prose voice — short sentences, no marketing.
- Formatted and lint-clean before each commit (`just fmt`, `just lint`).
- Commit messages: plain sentence-case imperative.

## Review Focus

1. **A quoted book value that does not hold** — every page-quoted value
   comes from a checked line in a companion file or a WebSpec run, never
   from memory of the book. Pinned: WebSpec runs each map entry's lines
   (Task 1).
2. **The map lying about the file** — a chapter entry pointing at a
   section the file does not carry, or vice versa. Pinned: the map and
   the files are cross-checked from one parsed source (Task 1).
3. **A trig word with the wrong value or shape** — `tanh 0.5` must be
   the book's 0.462117, a vector must map elementwise. Pinned:
   conformance lines with outside values (Task 2).
4. **A Gann rule that only works on one seed** — the backtest compares a
   rule against random entries across seeds, not one. Pinned: the check
   file states tolerance across seeds (Task 3).
5. **A Boas line silently wrong** — series sums, ODE steps and
   quadrature are checked against values the book or an outside tool
   states (Task 4). Complex-number chapters are parked, and the file
   says so in its header.

---

### Task 1: The chapter map — the parallel text made visible

**Files:**
- Modify: `src/Web/Pages.hs` (booksView rebuilt around the mapping)
- Modify: `test/WebSpec.hs` (the map-vs-files cross-check; run each
  entry's lines)
- Reference: `docs/learning-path.md` (the mapping table, Stage 1–2 and
  Stage 4 rows)

**Interfaces:**
- Consumes: the companion files' `/ ` section headers (they are the
  parse source — do not invent a second numbering); `booksSnippets`
  machinery for prefilled links; `examples` group "The books" stays.
- Produces:
  - A new pure list in `Web/Pages.hs`, `chapterMap :: [(Text, [MapEntry])]`
    — `Text` is the book ("The Little Learner", "Dive into Deep
    Learning"); each `MapEntry` carries: the book's chapter (e.g. "3.
    The loss"), the file and section it lives at (e.g. "learner.txt
    §3"), the snippet text to open in the console (prefilled with
    `needs` lines first, exactly as `booksSnippets` does), and the
    expected value quoted from the file's own `=>` line.
  - The Books page renders: invitation first (type the book's
    calculation here), then the two book sections, each chapter entry
    with its "Open in the console ↗" link; the check-culture prose and
    the humps/scale material follow below, as today.
  - The page keeps its existing exports and does not change any route.

- [ ] **Step 1: Extract the mapping from the two sources** (`docs/learning-path.md`'s Stage-1 table for TLL 1–13; its Stage-4 table for d2l 1–9). Write the `chapterMap` list with real snippets whose values the files themselves check (learner.txt §3's `obj 0 0.0 => 33.21`, linear.txt's `0.0001>max abs … => 1b`, and so on — quote the file, not the book).

- [ ] **Step 2: Write the WebSpec cross-check first (RED)** — a test that (a) parses each companion file's `/ ` headers and `=>` lines from `examples/*.txt`, (b) asserts every `chapterMap` entry's quoted expected value appears in the file it claims, and (c) runs each entry's console text through `evalScript` (the fixture session) without error. Run it; expect failure (no `chapterMap` yet).

- [ ] **Step 3: Rebuild `booksView`** around `chapterMap` — invitation first, then book sections, then today's prose below. Reuse `snippet`/`booksSnippets` shape for links; keep `booksSnippets` (the existing "The books" console group depends on it).

- [ ] **Step 4: Run the suite (GREEN)** — `devenv shell -- cabal test --test-show-details=direct --ghc-options=-Werror`; expect all pass.

- [ ] **Step 5: Format, lint, commit** — `just fmt`, `just lint`, commit
  "The Books page as a chapter map: the parallel text made visible".

### Task 2: The trig words

**Files:**
- Modify: `src/Array/Prim.hs` (one stanza beside the existing `sin`/`cos`/`sqrt`/`exp`/`log`)
- Modify: `spec/conformance.txt` (one line per word, real values)
- Modify: `test/EvalSpec.hs` (elementwise-over-vectors test)
- Modify: `README.md` (the words line, which lists `sin cos sqrt exp log`)

**Interfaces:**
- Produces: `tan tanh asin acos atan sinh cosh`, each monadic over
  int/float columns exactly as `sin` and `cos` are implemented (same
  stanza, same `R Value` path). `tanh 0.5` ⇒ `0.46211715726000974`;
  conformance lines state values to full float precision, matched by the
  existing relative-1e-6 rule.

- [ ] **Step 1: Conformance lines first (RED)** — add to `spec/conformance.txt`, e.g. `tanh 0.5 => 0.46211715726000974`, `tan 0.7853981633974483 => 1.0`, `asin 0.5 => 0.5235987755982989`, `atan 1.0 => 0.7853981633974483`, `sinh 1.0 => 1.1752011936438014`, `cosh 1.0 => 1.5430806348152437`, plus one vector line. Run `just check`; expect the seven new words to fail as not defined.

- [ ] **Step 2: Implement the stanza (GREEN)** — mirror the `sin`/`cos` implementation shape in `Prim.hs` exactly (same helper they share, if any). Run `just check` to green.

- [ ] **Step 3: EvalSpec elementwise test** — vectors map per item, like `sin 1 2 3` behaves today; one test. Suite green.

- [ ] **Step 4: README words line updated; fmt, lint, commit** — "The trig words: tan, tanh and kin, for the books' expressions as written".

### Task 3: gann.txt — the Gann companion

**Files:**
- Create: `examples/gann.txt` (check-format file)
- Modify: `goodward.cabal` (`extra-source-files` gains `examples/*.txt` — already globbed; verify)
- Modify: `src/Web/Pages.hs` (an example group "Gann" in `examples`, every line run by WebSpec's existing examples test)
- Modify: `README.md` (a line in the catalogue section: what the file carries and the culture it joins)

**Interfaces:**
- Consumes: existing words only — `turtle`, `circle`, `grid`, `ruler`,
  `maxs`/`mins`/`deltas`, `where`, `bin`, `lsq`, `mavg`, `xexp`, `mod`,
  `rand`/`gauss`. No new primitives.
- Produces: a checked file whose sections are the method's pieces, each
  with stated expectations, plus the console group quoting them.

- [ ] **Step 1: Draft the sections** — square of nine (spiral `turtle 200#89`, table via `grid`, rotation via `xexp`/`mod`); cycles with `circle` and `mod` (day-of-year, time-of-day); swing highs/lows via `maxs`/`mins`/`deltas`+`where`; retracement levels via `ruler` and `bin`; trend via `lsq`/`mavg`; the honest backtest — a seeded rule vs seeded random entries, compared across several seeds with stated tolerance.

- [ ] **Step 2: Verify every `=>` value before writing it** — probe each at `just repl` with a fixed seed; the file states the seeds. Nothing quoted from memory.

- [ probed values, not memory ]
- [ ] **Step 3: `goodward check examples/gann.txt` green; join `just verify`** — the check command picks up `examples/*.txt` files listed where the other companions are checked; update that list.

- [ ] **Step 4: Console group + README; fmt, lint, commit** — group "Gann" in `src/Web/Pages.hs` examples; WebSpec's examples-run test covers it automatically.

### Task 4: boas.txt — the partial Boas companion

**Files:**
- Create: `examples/boas.txt`
- Modify: the verify list as in Task 3
- Modify: `src/Web/Pages.hs` (an example group "Boas" or fold into "The books")

**Interfaces:**
- Consumes: existing words; `grad` for exact slopes (the review's
  "works better than the book's tool" row); Task 2's trig words.
- Produces: checked sections for Boas chapters 2 (series), 4 (partials
  via `grad`), 5 (quadrature idioms), 6 (vector idioms), 8 (ODE steps:
  Euler and RK4 as `/` iterations), 12–13 (special functions from power
  series, drawn with `waves`/`grid`), 15 (probability: Monte Carlo,
  seeded). Header states what waits: chapter 1 (complex numbers) is
  parked pending a design conversation.

- [ ] **Step 1: Draft sections, probing every value at the repl** — e.g. Simpson's rule on ∫x² = 1/3 exact to float; RK4 on y'=y at x=1 within 1e-6 of e = 2.71828…; a Legendre polynomial from its recurrence checked at a known root. Tolerances stated per line, seeds visible.

- [ ] **Step 2: `goodward check examples/boas.txt` green; join `just verify`**

- [ ] **Step 3: Console group; fmt, lint, commit**

### Task 5: The handoff, brought current

- [ ] **Step 1: `just verify` full gate green** — fmt, lint, build, tests, conformance, examples, euler, plus the two new companion files.

- [ ] **Step 2: Handoff entry** — the chapter map, the trig words, the Gann and Boas companions; the review premise recorded (books primary, console the companion); the parked items (complex numbers, derived puzzle chapters, perf pushdown) listed with their reasons.

- [ ] **Step 3: Commit, push.**
