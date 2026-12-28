# A microworld, not a calculator

Written 26 December 2026. The question this note answers: what would it
mean for this console to be a **learning environment in Seymour Papert's
sense** — a place where mathematics is met by building, not by being told —
rather than a very quick calculator with lessons beside it?

## What the research says

Four sources, read with this project in mind:

- **Papert, *Mindstorms* (1980).** A microworld is a small, runnable world
  with an **object-to-think-with** at its centre — his was the turtle —
  where a learner explores by building, and where **debugging is the
  pedagogy**: the wrong turn is where the learning happens, so errors must
  be met, not avoided.
- **Resnick, *Designing for Wide Walls* (2016).** Papert's **low floor**
  (easy to start) and **high ceiling** (room to go far) need a third
  dimension: **wide walls** — many different paths and projects, because
  learners engage through what is personally meaningful to *them*, and no
  one project is meaningful to everyone.
- **Victor, *Learnable Programming* (2012).** Make meaning transparent and
  the flow tangible: **show the data**, **show the steps**, and — the one
  this project was missing — **start constant, then vary**: a learner
  meets a working thing first, and the environment turns its constants into
  variables a hand can move.
- **Observable's notebooks and Inputs.** The working precedent for cells
  kept side by side and for knobs as first-class interface: exploration is
  a *worksheet* of small runs, each kept, comparable, revisable.

## Where this project already is

The floor is low (the empty state's one-click starts, the Quick start, the
Guide). The ceiling is high and proven (the companion files run the books'
chapters; the same words fit a line, train a network, check a gradient).
The Victor surface is partly there: the preview answers as you type, Steps
show the evaluation, scrub chips turn numbers physical, and five ways of
looking draw the answer.

What was missing was the **room**: nowhere to keep three attempts side by
side and compare; nowhere for a constant to become a named variable a hand
can move.

## What that asks of the interface

1. **A worksheet, not a slot.** An exploration is usually several questions
   at once — "what if alpha is 0.1? what if the window is 50?" — and the
   console's single result panel replaces each answer as it comes. The
   worksheet keeps every cell's answer on the page. (Wishlist item 4,
   first cut: each cell is its own fresh session, like a Guide frame.)
2. **Named knobs on working lines.** Scrubbing is anonymous; a knob has a
   name and a range — alpha from 0.001 to 0.05, a turtle's turning angle —
   and moving it redraws the answer live. This is Victor's "start constant,
   then vary", made self-serve. (Wishlist item 5.)
3. **The traps walked on purpose.** Papert's debugging pedagogy: the
   catalogue of wrong turns becomes a lesson where the learner meets the
   trap, predicts, runs, and fixes it by value. (Wishlist item 11.)
4. **The house keeps its ground rules.** No new build step, no new web
   dependencies, one evaluation at a time, a scratch surface that never
   touches the console session, and every quoted value a checked claim.

## As built (26 December)

- `/explore` (**Explore** in the nav, and one of the room map's ways in)
  is the microworld page: an index that jumps to every experiment, then
  an **Experiments** shelf — ten working lines with named knobs (the
  descent's alpha, the turtle's turns, the moving average's window,
  dropout's p, the what-if's bid cut, the stacked fifths, Kayser's
  Lambdoma size, the poly-spiral's legs and angle, the network's alpha,
  and the Mandelbrot set's span and step budget), whose defaults
  load in their own scoped requests and redraw as a knob moves — above a
  **worksheet** of cells over one shared session, the sheet's, like the
  script it saves, with an add/save/forget toolbar, visible cell labels,
  and a disclosure for the session rules.
- A knob **drag animates the chart** rather than redrawing it: the living
  chart element is carried into the fresh answer and the new spec is drawn
  onto it, so the picture glides; each card keeps one run in flight and
  queues only the latest value, the drag is throttled, and reduced motion is
  honoured. Knobs show endpoints, reset, named presets and touch-sized range
  thumbs; scrub chips open a native slider/number panel for fine touch work.
- Guide lesson 6, **Wrong turns, met on purpose**: five traps from the
  catalogue as teaching-machine frames.
- `renderResult` gained a scope, so every cell's chart and steps carry
  their own element ids and the steps play per cell.
- The page now shares `Web.UI`'s page header, card, panel, badge and button
  patterns with the console and the other tool pages, and the console's
  side dock shows Examples, History, Glyphs and Words as visible panels with
  subject chips instead of hidden tabs.

## What is deliberately not here yet

The reader for book sections (item 10), which would let a chapter be
worked as a worksheet that starts itself — best after the lesson-file
format (item 8). Further experiments will come as the teaching asks for
them; the shelf is not a museum.
