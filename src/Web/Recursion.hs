{- | The recursion guide: how SICP / Little Schemer / Little Lisper recursion
shapes are written in Goodward, with the syntax pieces named plainly and
every example runnable in the console and checked by the test suite.
-}
module Web.Recursion (
    recursionSections,
    recursionExamples,
    recursionTraps,
    recursionView,
) where

import Data.Text (Text)
import Lucid
import Web.Primer (PrimerBlock (..), PrimerExample (..), PrimerSection (..), PrimerTrap (..), sectionsView)

-- | Every example on the page, for the test that runs them.
recursionExamples :: [PrimerExample]
recursionExamples = [e | s <- recursionSections, PExamples es <- psBlocks s, e <- es]

{- | Every trap row on the page, for the test that checks the right column
works and the wrong one does not.
-}
recursionTraps :: [PrimerTrap]
recursionTraps = [t | s <- recursionSections, PTraps ts <- psBlocks s, t <- ts]

ex :: Text -> Text -> PrimerExample
ex = PrimerExample []

exWith :: [Text] -> Text -> Text -> PrimerExample
exWith = PrimerExample

trap :: Text -> Text -> Text -> PrimerTrap
trap = PrimerTrap []

trapWith :: [Text] -> Text -> Text -> Text -> PrimerTrap
trapWith = PrimerTrap

recursionSections :: [PrimerSection]
recursionSections =
    [ PrimerSection
        "1. The pieces, named plainly"
        [ PProse "`{...}` is a function. Inside a loop it is the step: it receives the current state as `x` and returns the next state. If the state holds two numbers, keep it as a two-item list `(a;b)` and read the parts with `x@0` and `x@1`."
        , PProse "The semicolon has two jobs: inside `{...}` it separates statements, with the last one the answer; inside `(...)` it builds a list, as in `(a;b)`. A comma joins values into one list, and `()` is the empty list."
        , PProse "`?[test;a;b]` chooses a value: `a` when the test is true, `b` when it is false. It is eager: all three arguments are evaluated before the choice. So `?` is for choosing between values inside a step, never for stopping a recursive call. Stopping is the loop test's job."
        , PProse "`@` indexes a list, counting from zero. It takes its whole right side: `x@0-1` is `x@(0-1)`, not `(x@0)-1`. Parenthesize the indexed value before doing arithmetic on it."
        , PProse "`/` and `\\` are the loop adverbs. With a one-argument step they repeat it; with a two-argument step they fold a list. `/` gives the last answer; `\\` gives a list of every state along the way — the trail."
        , PTable
            ["Call", "Step takes", "What it does"]
            [ ["`f/[n; seed]`", "one argument", "apply `f` n times to `seed`; give the last state"]
            , ["`f\\[n; seed]`", "one argument", "same, but keep every state (the start included)"]
            , ["`f/[test; seed]`", "one argument", "repeat while `test` is true of the current state; give the last"]
            , ["`f\\[test; seed]`", "one argument", "same, keeping the trail"]
            , ["`f/seed`", "one argument", "repeat until the next state equals the current one"]
            , ["`f\\seed`", "one argument", "same, keeping the trail"]
            , ["`f/[seed; items]`", "two arguments", "fold `items`: `x` is the accumulator, `y` the next item"]
            , ["`f\\items`", "two arguments", "fold from the first item, keeping the trail"]
            , ["`f'items`", "one argument", "apply `f` to each item (map)"]
            ]
        , PExamples
            [ ex "?[3<5;10;20]" "10"
            , ex "?[1 2 3>2;10;20]" "20 20 10"
            , exWith ["x: 10 20"] "x@0" "10"
            , exWith ["x: 10 20"] "x@1" "20"
            , exWith ["x: 10 20"] "(x@0)-1" "9"
            , ex "{x*2}/[5;1]" "32"
            , ex "{x*2}\\[5;1]" "1 2 4 8 16 32"
            ]
        , PNote "The arity of the step decides which bracket form you get: a one-argument step reads `[how; start]`, a two-argument step reads `[seed; items]`. And remember the lambda rule: mentioning `y` or `z` makes the function take two or three arguments, so a one-argument step should only mention `x` (or say `{[x] ...}`)."
        ]
    , PrimerSection
        "2. The Rosetta stone"
        [ PProse "Here is what the five shapes you already know look like in Goodward. Every line in the table is also a runnable example below, checked by the test suite."
        , PTable
            ["Scheme-shaped thought", "Goodward", "Gives"]
            [ ["Do a step n times", "`{x*2}/[10;1]`", "`1024`"]
            , ["Keep every step of a countdown", "`{x*2}\\[5;1]`", "`1 2 4 8 16 32`"]
            , ["Tail recursion while a test holds", "`{x-3}/[{3<=x};10]`", "`1`"]
            , ["Watch the tail-recursive states", "`{x-3}\\[{3<=x};10]`", "`10 7 4 1`"]
            , ["Fold a list with an accumulator", "`{x+y}/[0;1 2 3 4]`", "`10`"]
            , ["Map a function over each item", "`{x*x}'1+til 5`", "`1 4 9 16 25`"]
            , ["Repeat until the state settles", "`{x div 2}\\8`", "`8 4 2 1 0`"]
            ]
        , PExamples
            [ ex "{x*2}/[10;1]" "1024"
            , ex "{x*2}\\[5;1]" "1 2 4 8 16 32"
            , ex "{x-3}/[{3<=x};10]" "1"
            , ex "{x-3}\\[{3<=x};10]" "10 7 4 1"
            , ex "{x+y}/[0;1 2 3 4]" "10"
            , ex "{x*x}'1+til 5" "1 4 9 16 25"
            , ex "{x div 2}\\8" "8 4 2 1 0"
            ]
        ]
    , PrimerSection
        "3. Shape 1 — do a step n times"
        [ PProse "When a Scheme function simply runs a fixed number of times, Goodward's count form is the loop: `f/[n; seed]` applies a one-argument step `f` n times to `seed`. The step does not receive n; it only receives the current state. If it needs a counter or two accumulators, carry them in the state."
        , PExamples
            [ ex "{x*2}/[10;1]" "1024"
            , ex "{x*2}\\[5;1]" "1 2 4 8 16 32"
            , ex "{x,count x}/[5;()]" "0 1 2 3 4"
            , ex "1+{x,count x}/[5;()]" "1 2 3 4 5"
            , exWith ["fact: {[n] last {((x@0)-1;(x@1)*(x@0))}/[n;(n;1)]}"] "fact 5" "120"
            , exWith ["fact: {[n] last {((x@0)-1;(x@1)*(x@0))}/[n;(n;1)]}"] "fact 0" "1"
            , ex "{((x@0)-1;(x@1)*(x@0))}\\[4;4,1]" "(4 1;3 4;2 12;1 24;0 24)"
            , exWith ["fibs: {[n] {x,sum -2#x}/[n;0 1]}"] "fibs 10" "0 1 1 2 3 5 8 13 21 34 55 89"
            ]
        , PNote "The `{x,count x}/[5;()]` line builds a list by growing the state: an empty list becomes 0 1 2 3 4 without a separate counter. The pair-state factorial carries both numbers it needs — remaining n at `x@0`, accumulator at `x@1` — and swaps `/` for `\\` to show the chain of states your Scheme recursion would have kept on the call stack: `(4 1;3 4;2 12;1 24;0 24)`. Of course `*/1+til n` is the shorter Goodward factorial; the longer form is here because it is the exact shape of the recursive countdown."
        ]
    , PrimerSection
        "4. Shape 2 — repeat while a test holds (tail recursion)"
        [ PProse "A tail-recursive Scheme function has a test that picks the base case, and otherwise calls itself with a changed argument. In Goodward the test belongs to the adverb: `f/[test; seed]` keeps applying `f` while `test` is true of the current state and stops when it is false. Translate `(if base? value (self next))` as: seed is the starting state; step is next; test is the negation of base?."
        , PProse "The test says whether to take another step, not whether we have reached the base case. If the base case is `x<d`, the loop test is `d<=x`."
        , PExamples
            [ exWith ["rem: {[n;d] {x-d}/[{d<=x};n]}"] "rem[10;3]" "1"
            , exWith ["rem: {[n;d] {x-d}/[{d<=x};n]}"] "rem[27;5]" "2"
            , exWith ["rem: {[n;d] {x-d}/[{d<=x};n]}"] "rem[0;3]" "0"
            , ex "{x-3}\\[{3<=x};10]" "10 7 4 1"
            , exWith ["gcd: {[a;b] first {(x@1;(x@0) mod (x@1))}/[{0<x@1};a,b]}"] "gcd[48;18]" "6"
            , exWith ["gcd: {[a;b] first {(x@1;(x@0) mod (x@1))}/[{0<x@1};a,b]}"] "gcd[1071;462]" "21"
            , exWith ["gcd: {[a;b] first {(x@1;(x@0) mod (x@1))}/[{0<x@1};a,b]}"] "gcd[0;5]" "5"
            , exWith ["step: {?[0=x mod 2; x div 2; 1+3*x]}"] "step\\[{1<x};6]" "6 3 10 5 16 8 4 2 1"
            , exWith ["step: {?[0=x mod 2; x div 2; 1+3*x]}"] "count step\\[{1<x};6]" "9"
            ]
        , PNote "The `?` in the Collatz step is used exactly where it belongs: both branches are harmless values, and `?` chooses between them. Nothing in a branch recurses; the loop is `\\` and the test `{1<x}` stops it when the state reaches 1. In the gcd, the state is a pair: `(a;b)` becomes `(b; a mod b)`, the loop runs while the second slot is not zero, and `first` takes the answer from `(g;0)`."
        ]
    , PrimerSection
        "5. Shape 3 — repeat until it settles"
        [ PProse "With no count and no test, `f/seed` repeats `f` until the next state matches the current one, and `f\\seed` keeps the trail. This is fixed-point recursion; the evaluator caps it at 100,000 rounds."
        , PExamples
            [ ex "{(x+2%x)%2}/1.0" "sqrt 2"
            , ex "{x div 2}\\8" "8 4 2 1 0"
            ]
        , PNote "The settling test is `matchValue`: floats must land on the very same value, and an integer sequence that cycles never settles. Newton's method here reaches the square root of 2 exactly, and halving settles at 0."
        ]
    , PrimerSection
        "6. Shape 4 — recursion over a list is fold or map"
        [ PProse "In Scheme, structural recursion on a list peels off `car` and recurses on `cdr` with a `null?` base case. Goodward's `'` maps over items without writing recursion at all, and the dyadic `/` folds a list into an accumulator: `f/[seed; items]` calls a two-argument step `f` with `x` the accumulator and `y` the next item, and returns the next accumulator. A unary `f/` folds from the first item; the `\\` versions keep every accumulator."
        , PProse "Nothing stops a step from building a list in the accumulator: `{y,x}` prepends, `{x,y}` appends."
        , PExamples
            [ ex "{x*x}'1+til 5" "1 4 9 16 25"
            , ex "{x,y}'[1 2;10 20]" "(1 10;2 20)"
            , ex "{x+y}/[0;1 2 3 4]" "10"
            , exWith ["sumsq: {[xs] {x+y*y}/[0;xs]}"] "sumsq[1 2 3 4]" "30"
            , exWith ["rev: {[xs] {y,x}/[();xs]}"] "rev[1 2 3]" "3 2 1"
            , exWith ["pos: {[xs] {?[0<y;x,y;x]}/[();xs]}"] "pos[-2 5 -1 4]" "5 4"
            , ex "+\\1+til 10" "1 3 6 10 15 21 28 36 45 55"
            ]
        , PNote "Goodward style checks whether the general loop is even needed: `+/xs` sums, `{x*x}'xs` maps, `x@where 0<x` filters, `#` takes, and `\\` scans. The fold form is the machine underneath, and the right tool when the accumulator is not a simple vector."
        ]
    , PrimerSection
        "7. Shape 5 — non-tail recursion: accumulate or keep the trail"
        [ PProse "A non-tail recursion such as `(cons n (range (- n 1)))` does its real work on the way back out of the recursive call. Goodward's loops have no \"on the way back out\": each step receives the state and returns the next state. The translation is to make whatever the return trip would build part of the state — usually an accumulator list — or to use `\\` when what you want is the history of states."
        , PExamples
            [ ex "1+{x,count x}/[5;()]" "1 2 3 4 5"
            , ex "reverse 1+{x,count x}/[5;()]" "5 4 3 2 1"
            , ex "{((x@0)-1;(x@1)*(x@0))}\\[4;4,1]" "(4 1;3 4;2 12;1 24;0 24)"
            ]
        , PNote "The factorial trail is the call stack written down; `reverse 1+{x,count x}/[5;()]` builds the result the way `cons` would, by growing the state in the loop. `'` maps and whole-array arithmetic replace most explicit structural recursion in Goodward; reach for fold when the accumulator is not a simple vector."
        ]
    , PrimerSection
        "8. Which word already does it?"
        [ PProse "Most hand-written recursion in a first course has a shorter Goodward word already waiting. Use the table as a first question: does the language already have this shape?"
        , PTable
            ["Intention", "Reach for", "What it hides"]
            [ ["Sum a list", "`+/xs`", "a fold with add"]
            , ["Running total", "`+\\xs`", "a scan with add"]
            , ["Transform each item", "`f'xs`", "structural map recursion"]
            , ["Keep items that pass", "`x@where test x`", "filter recursion"]
            , ["Repeat a step n times", "`f/[n;seed]`", "a countdown loop"]
            , ["Repeat while a test holds", "`f/[test;seed]`", "tail recursion"]
            , ["Repeat until stable", "`f/seed`", "fixed-point recursion"]
            , ["Fold any state over a list", "`f/[seed;xs]`", "structural recursion with an accumulator"]
            , ["See every step", "`f\\...`", "recording the call stack"]
            ]
        , PNote "The general `f/[test; seed]` and `f/[seed; items]` forms are the full recursion machine; the named words are idioms on top of it. That is why the same language can teach both the loop's mechanics and the short array style."
        ]
    , PrimerSection
        "9. Corner cases worth knowing"
        [ PProse "These are the loop-specific traps. The language and syntax primer has the rest of the grammar traps."
        , PTraps
            [ trap "?[1b;10;nosuch]" "?[1b;10;20]" "`?` evaluates all three arguments before it chooses, so a branch that fails is a failure even when the other branch is chosen. Use `?` only to choose between values; stopping belongs in the adverb's test."
            , trap "{x*2}/[1;10]" "{x*2}/[10;1]" "With a one-argument step, brackets are `[how many; start]`. The wrong line doubles 10 once (20); the right line doubles 1 ten times."
            , trap "{x-3}/[{x<3};10]" "{x-3}/[{3<=x};10]" "The test says whether to take another step, not whether we are at the base case. To stop when `x<3`, keep going while `3<=x`."
            , trap "{x-3}/[{x>3};9]" "{x-3}/[{x>=3};9]" "The boundary case decides whether the final subtraction happens: `>` stops at 3, `>=` takes the last step to 0."
            , trapWith ["x: 10 20"] "x@0-1" "(x@0)-1" "`@` takes its whole right side: `x@0-1` is `x@(0-1)`, an index of -1 (null). Parenthesize the indexed value before arithmetic."
            , trap "{x*2-1}/[3;4]" "{(2*x)-1}/[3;4]" "Right to left, `x*2-1` is `x*(2-1)` = `x`, so the loop never moves from 4. Parentheses say what the step means."
            , trap "{x+y}/[1 2 3;0]" "{x+y}/[0;1 2 3]" "With a two-argument step, brackets are `[seed; items]`: first the starting accumulator, then the list to walk."
            ]
        , PNote "And the big one, stated once more because it is the whole difference from Scheme: a named function that calls itself in a `?` branch does not terminate lazily here. `?` is a value chooser, not `if`; write the loop as `{...}/[test;seed]` instead."
        ]
    ]

recursionView :: Html ()
recursionView = div_ [class_ "prose-column"] $ do
    h2_ [class_ "text-xl font-medium text-gray-900"] "Recursion in Goodward"
    p_ [class_ "text-sm text-gray-700 mt-2"] $ do
        "Goodward belongs to the k/q family, not Scheme. It has no special recursive function form; recursion is a step plus an adverb that repeats it. Once you see the shapes — do it n times, while a test holds, until it settles — most SICP and Little Schemer / Little Lisper recursion becomes one line. This page is the Rosetta stone and the syntax guide for the pieces: "
        code_ [class_ "mono text-gray-900"] "{...}"
        ", "
        code_ [class_ "mono text-gray-900"] "?[...]"
        ", "
        code_ [class_ "mono text-gray-900"] "@"
        ", "
        code_ [class_ "mono text-gray-900"] "/"
        " and "
        code_ [class_ "mono text-gray-900"] "\\"
        ". The "
        a_ [href_ "/primer", class_ "text-accent-600 hover:text-accent-700 hover:underline"] "language and syntax primer"
        " has the rest of the grammar, and the "
        a_ [href_ "/guide", class_ "text-accent-600 hover:text-accent-700 hover:underline"] "Guide"
        " walks the same ideas as frames."
    p_ [class_ "text-xs print-hide mt-2"] $
        a_ [href_ "/print/recursion", class_ "text-accent-600 hover:text-accent-700 hover:underline"] "Print this reference booklet"
    sectionsView recursionSections
