{- | The language and syntax primer: the grammar rules and the corner cases a
new reader needs, stated plainly, with every example runnable in the console
and checked by the test suite.
-}
module Web.Primer (
    PrimerExample (..),
    PrimerTrap (..),
    PrimerBlock (..),
    PrimerSection (..),
    primerSections,
    primerExamples,
    primerTraps,
    primerView,
    sectionsView,
) where

import Control.Monad (forM_)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding qualified as TE
import Lucid
import Network.HTTP.Types (urlEncode)

{- | One runnable example: optional setup lines, the line, and the value it
gives (written as an expression so the test can compare by value).
-}
data PrimerExample = PrimerExample
    { peNeeds :: [Text]
    , peCode :: Text
    , peGives :: Text
    }
    deriving (Eq, Show)

-- | A wrong line and the right way to say it, with the rule between them.
data PrimerTrap = PrimerTrap
    { ptNeeds :: [Text]
    , ptWrong :: Text
    , ptRight :: Text
    , ptWhy :: Text
    }
    deriving (Eq, Show)

data PrimerBlock
    = PProse Text
    | PNote Text
    | PExamples [PrimerExample]
    | PTable [Text] [[Text]]
    | PTraps [PrimerTrap]
    deriving (Eq, Show)

data PrimerSection = PrimerSection
    { psTitle :: Text
    , psBlocks :: [PrimerBlock]
    }
    deriving (Eq, Show)

-- | Every example on the page, for the test that runs them.
primerExamples :: [PrimerExample]
primerExamples = [e | s <- primerSections, PExamples es <- psBlocks s, e <- es]

{- | Every trap row on the page, for the test that checks the right column
works and the wrong one does not.
-}
primerTraps :: [PrimerTrap]
primerTraps = [t | s <- primerSections, PTraps ts <- psBlocks s, t <- ts]

ex :: Text -> Text -> PrimerExample
ex = PrimerExample []

exWith :: [Text] -> Text -> Text -> PrimerExample
exWith = PrimerExample

trap :: Text -> Text -> Text -> PrimerTrap
trap = PrimerTrap []

trapWith :: [Text] -> Text -> Text -> Text -> PrimerTrap
trapWith = PrimerTrap

primerSections :: [PrimerSection]
primerSections =
    [ PrimerSection
        "1. The one rule: read from the right"
        [ PProse "Every expression is read from right to left, and there is no precedence table — no multiplication-before-addition. The rightmost verb acts first. Its right argument is everything to its right; its left argument is the one value immediately to its left: a number, a name, a vector, or a parenthesized expression. Parentheses are the only grouping there is."
        , PProse "So `2*3+4` is not 20 and not `(2*3)+4`: the addition happens first, and the answer is `2*(3+4)` = 14. Whenever a part should happen before a verb that stands to its left, put it in parentheses. Under any result in the console, the Steps list shows the order the evaluator really took."
        , PExamples
            [ ex "2*3+4" "14"
            , ex "(2*3)+4" "10"
            , ex "2*(3+4)" "14"
            , ex "%2+2" "0.25"
            , ex "(%2)+2" "2.5"
            , ex "neg 1+1" "-2"
            , ex "1+2 3+4" "7 8"
            ]
        , PNote "A verb takes its whole right side. `%2+2` is `%(2+2)`, not `(%2)+2`: the reciprocal of 4 is 0.25. Wrap the part a verb should not swallow. The same rule swallows comparisons, joins, and takes — see the corner cases at the end."
        ]
    , PrimerSection
        "2. Nouns: numbers, text, lists, tables"
        [ PProse "Any value is called a noun here. The simple nouns are whole numbers (`42`), decimal numbers (`1.5`), Booleans (`1b` for yes and `0b` for no), text in double quotes (`\"ant\"`), and dates written with dots (`2026.01.05`). A float with an exponent needs a decimal point: `1.0e-7`, not `1e-7`. A table is a value too, and so is a function."
        , PProse "A vector is written with spaces between items: `1 2 3`. A comma joins two values into a longer list; a semicolon between parenthesized pieces makes a list of them: `(1 2;3 4)` is two rows. Parentheses group without changing a value. A leading comma enlists a single item: `,1` is a one-item vector, not the atom `1`. The empty list is `()`."
        , PExamples
            [ ex "1 2 3+10" "11 12 13"
            , ex "1 2 3,4 5" "1 2 3 4 5"
            , ex "1,2" "1 2"
            , ex "(1 2;3 4)" "(1 2;3 4)"
            , ex ",1" ",1"
            , ex "()" "()"
            , ex "\"ant\"" "\"ant\""
            , ex "\"ant\"=\"ant\"" "1b"
            , ex "2026.01.05" "2026.01.05"
            , ex "1.0e-7" "1.0e-7"
            , ex "1.5+1" "2.5"
            , ex "- 5" "-5"
            , ex "3.5 -1" "3.5 -1"
            , ex "3.5-1" "2.5"
            ]
        , PNote "An atom is one value and a vector is several: `1` is an atom, `,1` a one-item vector. Most arithmetic accepts an atom wherever a vector is expected, but `~` (match) compares shape too — so `1~(,1)` is `0b`. Newlines count as spaces inside an expression: a vector, list or call can be spread over several lines while its parentheses, brackets or braces are open."
        , PNote "Spacing around a minus follows q's rule: a minus immediately before digits is part of a negative number, except directly after a name, a constant, `)` or `]` with no space, where it subtracts. So `3.5 -1` is two numbers, `x -1` applies `x` to `-1`, and `3.5-1`, `x-1`, `x - 1`, `(1+2)- 1` subtract. `- 5` is negate five (the same value as `-5`). There is no signed positive number: `+5` and `+ 5` are both an error because `+` alone has no meaning."
        ]
    , PrimerSection
        "3. A verb's meaning depends on its left"
        [ PProse "A verb is an action. Most glyphs and words have a one-argument (monadic) meaning when nothing stands to their left, and a two-argument (dyadic) meaning when a noun stands to their left. The meaning is chosen by whether a noun is immediately on the left, so the same glyph counts or takes, negates or subtracts. A blank cell means there is no such meaning for that glyph."
        , PTable
            ["Glyph", "Alone", "With a noun on its left"]
            [ ["`+`", "", "add"]
            , ["`-`", "negate", "subtract"]
            , ["`*`", "", "multiply"]
            , ["`%`", "reciprocal", "divide"]
            , ["`!`", "`til`", "make a dictionary"]
            , ["`#`", "`count`", "take"]
            , ["`_`", "floor", "drop"]
            , ["`,`", "enlist", "join"]
            , ["`@`", "`first`", "index"]
            , ["`&`", "`where`", "min / and"]
            , ["`|`", "reverse", "max / or"]
            , ["`=`", "`group`", "equals"]
            , ["`<`", "`iasc`", "less"]
            , ["`>`", "`idesc`", "greater"]
            , ["`~`", "`not`", "match"]
            , ["`?`", "`distinct`", "find"]
            , ["`^`", "`asc`", ""]
            ]
        , PExamples
            [ ex "#1 2 3" "3"
            , ex "2#1 2 3" "1 2"
            , ex "@1 2 3" "1"
            , ex "1 2 3@1" "2"
            , ex "%2" "0.5"
            , ex "6%2" "3.0"
            , ex "-3" "-3"
            , ex "5-3" "2"
            , ex "|1 2 3" "3 2 1"
            , ex "2|5" "5"
            , ex "_1.7" "1"
            , ex "1_1 2 3" "2 3"
            , ex "!5" "0 1 2 3 4"
            , ex "^3 1 2" "1 2 3"
            ]
        , PNote "Named words work the same way: `sum` takes one list, while `2#1 2 3` uses `#` as a verb with `2` on its left. If a line surprises you, ask which side of the verb the noun was really on."
        ]
    , PrimerSection
        "4. Adverbs: fold, scan, and item by item"
        [ PProse "An adverb is written immediately after a verb and makes a new verb from it. `/` is fold: `+/1+til 10` puts `+` between every item of the list and keeps the final answer. `\\` is scan: it does the same work but keeps every running answer along the way, so a scan's result is a list you can draw as a path."
        , PProse "With a one-argument function, `/` repeats the function and `\\` keeps every value along the way. `[n;seed]` says how many times to repeat and where to start; `[test;seed]` repeats while a test stays true. `'` applies a function to each item of a list; given two lists, it takes one item from each in parallel."
        , PExamples
            [ ex "+/1+til 10" "55"
            , ex "+\\1+til 10" "1 3 6 10 15 21 28 36 45 55"
            , ex "{x*x}'1+til 5" "1 4 9 16 25"
            , ex "{x,y}'[1 2;10 20]" "(1 10;2 20)"
            , ex "{x*2}/[5;1]" "32"
            , ex "{x*2}\\[5;1]" "1 2 4 8 16 32"
            , ex "{x*2}/[{x<100};1]" "128"
            ]
        , PNote "Slash folds to one answer; backslash keeps the whole trail. That is the difference between where a walk ended and the walk itself."
        ]
    , PrimerSection
        "5. Functions and names"
        [ PProse "`name: expression` works out the expression and keeps it under that name for the rest of the session. A line that is only a definition shows nothing when it runs. The language's own words (`avg`, `sum`, `til`, and the rest of the glyph and word vocabulary) cannot be given a new meaning; choose a fresh name such as `rate`. The console's Words panel lists them."
        , PProse "Curly brackets make a function. Inside, `x`, `y` and `z` are the parameter names: a function takes as many arguments as the highest of these its body mentions — `{x*x}` takes one, `{x+y}` takes two — and this counts names mentioned anywhere inside, including nested functions and local definitions. `{[a;b] ...}` names the parameters explicitly and settles the count."
        , PProse "Call a function by putting it before one argument (`{x*x} 5`), or with arguments in order in brackets (`{[a;b] a+b}[3;4]`). A function is not a verb: `3 {x+y} 4` is a rank error — use brackets. A function extends over a vector too: `{10*x} 3 4` gives `30 40`."
        , PProse "Inside braces, semicolons separate statements and the last statement's value is the answer. A name assigned inside stays local. A name that is not `x`, `y` or `z` and not local is looked up where the call happens, so it can see the caller's names."
        , PExamples
            [ ex "{x*x} 5" "25"
            , ex "{10*x} 3 4" "30 40"
            , ex "{[a;b] a+b}[3;4]" "7"
            , ex "{v: x*x; x+v} 3" "12"
            , ex "{g: {[y] y*y}; g x} 5" "25"
            , ex "{k: x*x; {k*10} 0} 3" "90"
            , ex "{[f;v] f v}[{x*x};5]" "25"
            ]
        , PNote "The name trap: a local or parameter called `y` or `z` still counts as an argument slot. `{y*y} 5` fails with a rank error because mentioning `y` makes it a function of two arguments; `{[y] y*y} 5` names the one parameter it means. The same applies to a local named `y` or `z` inside a function."
        ]
    , PrimerSection
        "6. Indexes, Booleans, choices, and shapes"
        [ PProse "Positions count from zero. `x@i` picks one position. Comparisons (`=`, `<`, `>`, `<=`, `>=`, `<>`) work item by item and give Booleans; `where` turns a Boolean list into the positions that are true, so `x@where x>3` picks every item that passes. `?[test;a;b]` chooses `a` where the test is true and `b` where it is false, item by item."
        , PProse "`#` takes a count on the left, `_` drops that many on the left, `^` sorts ascending, `|` reverses, and `shape` reports the lengths of a list's dimensions. `trans` turns rows into columns, `reshape` folds a flat list into a given shape, `n rotate x` turns a list round by n places, and `n windows x` gives every overlapping run of n items. `ceiling` rounds up where `floor` (`_`) rounds down."
        , PExamples
            [ exWith ["x: 5 1 4 2 9 3"] "x@where x>3" "5 4 9"
            , ex "1 2 3>2" "0b 0b 1b"
            , ex "1 2 3=2" "0b 1b 0b"
            , ex "?[1 2 3>2;10;20]" "20 20 10"
            , ex "shape (1 2 3;4 5 6)" "2 3"
            , ex "trans (1 2 3;4 5 6)" "(1 4;2 5;3 6)"
            , ex "(2 3) reshape 1+til 6" "(1 2 3;4 5 6)"
            , ex "2 rotate 1 2 3 4" "3 4 1 2"
            , ex "-1 rotate 1 2 3" "3 1 2"
            , ex "3 windows 1 2 3 4" "((1 2 3);(2 3 4))"
            , ex "ceiling 2.1" "3"
            ]
        , PNote "`~` matches whole values, shape included; `=` compares item by item. And `<` takes its whole right side: `(100 200 300)@0<150` asks `@` to index by a Boolean rather than comparing the first item. Write `((100 200 300)@0)<150`."
        ]
    , PrimerSection
        "7. Replicating, outer products, and failing safely"
        [ PProse "`&` (`where`) on Booleans gives the positions of the yeses. On non-negative counts it gives the indices repeated that many times: `&2 0 1` is `0 0 2`, the same idea as q's `where` and BQN's Indices. `counts replicate x` keeps each item of `x` the number of times its count says; a single count repeats every item. `outer[f;x;y]` applies a function between every item of `x` and every item of `y`, the APL outer product (and BQN's Table): `outer[*;1 2 3;4 5]` is a three-row multiplication table. An atom on one side keeps its rank, so `outer[+;1;2 3]` is `3 4`, not a one-row matrix."
        , PProse "`assert x` returns `x` when it is true (or non-zero, or a list whose items are all true) and fails with an `assert` error otherwise; `assert[message;x]` adds your message. `catch[f;x;fallback]` applies `f` to `x`; if it fails, the session is put back as it was and `fallback` is returned, or called with the error text when `fallback` is a function. A syntax error never reaches `catch`, because parsing happens before evaluation."
        , PExamples
            [ ex "&2 0 1" "0 0 2"
            , ex "2 0 1 replicate 10 20 30" "10 10 30"
            , ex "2 replicate 1 2 3" "1 1 2 2 3 3"
            , ex "outer[*;1 2 3;4 5]" "(4 5;8 10;12 15)"
            , ex "outer[+;1;2 3]" "3 4"
            , ex "assert 2>1" "1b"
            , ex "assert[\"positive\"; 3>0]" "1b"
            , ex "catch[{x+1};2;0]" "3"
            , ex "catch[{x+\"a\"};1;0]" "0"
            ]
        , PNote "The new words share the existing shape and error rules: `replicate` rebuilds through the same gather path as take and rotate, so tables repeat rows; `assert` adds an `assert` error kind for check files (`=> !assert`); and `catch` rolls back session names, though a store write already done is not rolled back."
        ]
    , PrimerSection
        "8. Function-valued combinators"
        [ PProse "Functions are values, so the bracket form can take them and hand back a new function. `atop[f;g]` with one argument is `f[g x]`; with two it is `f[x g y]` (g takes both arguments, then f takes the result). `over[f;g]` is `f[g x]` with one argument and `f[g[x];g[y]]` with two. `before[f;g]` is `g[f x;x]` with one and `g[f[x];y]` with two; `after[f;g]` is `f[x;g x]` with one and `f[x;g[y]]` with two. `constant[v]` returns `v` for any one or two arguments, `swap[f]` calls `f[x;x]` with one and `f[y;x]` with two, and `valences[f;g]` calls `f x` with one and `x g y` with two. An operand that is not a function is treated as `constant[value]`, so `before[0;<] 3` is `0 < 3`."
        , PProse "A lambda can write both valences directly, separated by `||`: `{x+1 || x-y}` is one function whose monadic body takes one parameter and dyadic body takes two, the same value as `valences[{x+1};{x-y}]`. Either body may name a parameter list (`{[x] x*2 || [w;x] w-x}`) and may hold `;` statements; a wrong parameter count is a parse error."
        , PProse "`choose[f;options]` applies the selector `f` to the arguments, reads its non-negative whole-number or Boolean index, and applies that option from `options` to the same arguments; an index outside the list is a length error. The prelude adds named helpers written in the language itself: `identity`, `left`, `right`, `twice` and `twiceF`."
        , PExamples
            [ ex "atop[neg;{x+1}] 3" "-4"
            , ex "(atop[neg;+])[2;3]" "-5"
            , ex "(over[+;{x*x}])[3;4]" "25"
            , ex "(before[{x*2};+]) 3" "9"
            , ex "before[0;<] 3" "1b"
            , ex "after[<;0] -1" "1b"
            , ex "(constant[5]) 3" "5"
            , ex "(swap[-])[3;5]" "2"
            , ex "(valences[{x+1};*])[3;4]" "12"
            , ex "(choose[{[x] 0<x};(neg;identity)]) -3" "3"
            , ex "(choose[{[x] x mod 3};(identity;{x+10};{x+20})]) 5" "25"
            , ex "identity 5" "5"
            , ex "left[1;2]" "1"
            , ex "right[1;2]" "2"
            , ex "twice[{x*2};3]" "12"
            , ex "twiceF[{x*2}] 3" "12"
            , exWith ["f: {x+1 || x-y}"] "f 3" "4"
            , exWith ["f: {x+1 || x-y}"] "f[3;5]" "-2"
            , ex "({x+1 || x-y}) 3" "4"
            , ex "valences[{x+1};{x-y}][3;5]" "-2"
            ]
        , PNote "Each combinator value takes one or two arguments; another count is a rank error. `choose` rejects a negative or out-of-range index with a length error and a fractional index with a type error. `grad` does not carry exact slopes through a combinator: a dual reaching one severs the chain under that combinator's name and falls back to nudging. A plain lambda still has one fixed parameter list; a two-body lambda writes a one-parameter monadic body and a two-parameter dyadic body separated by `||`. Trains and lexical-only scope are not part of this slice; structural Under is in section 9."
        ]
    , PrimerSection
        "9. Undo and Under: explicit inverses and structural edits"
        [ PProse "Some unary functions have a checked inverse. `undo[f;x]` applies the inverse of `f` to `x`: `-` and `neg` negate, `%` is its own reciprocal, `exp` and `log` invert each other, `sqrt` inverts `{x*x}` (the principal square root), `|` and `reverse` are their own inverses, `trans` is its own inverse, and `identity` or `{x}` returns `x`. The unambiguous combinator scalings also invert: `before[n;rotate]` by `-n`, `before[c;+]` and `after[+;c]` by subtracting `c`, `before[c;*]` and `after[*;c]` by dividing by `c`, and `before[b;xexp]`/`before[b;xlog]` swap for a positive base other than one. Any other function fails with a `nyi` error naming it, rather than guessing an inverse."
        , PProse "`under[f;g;x]` is structural Under when `g` is a selector: `first`/`@` or `last` select one item, `after[@;i]` selects item `i`, `after[@;indices]` selects several positions (so `after[@; &mask]` selects a Boolean mask), `after[@;\"col\"]` selects a table column, `before[n;#]` takes a slice and `before[n;_]` drops one. Apply `f` to the selected part and place its result back into a copy, checking length and type. With any other invertible `g` it is computational Under: apply `g`, apply `f`, then `undo[g;...]`; with four arguments `g` transforms both arguments and its result is inverted through `g` (the dyadic form stays computational)."
        , PExamples
            [ ex "undo[neg;3]" "-3"
            , ex "undo[%;2.0]" "0.5"
            , ex "undo[exp;1.0]" "0.0"
            , ex "undo[log;1.0]" "exp 1.0"
            , ex "undo[sqrt;4.0]" "16.0"
            , ex "undo[{x*x};3.0]" "sqrt 3.0"
            , ex "undo[reverse;1 2 3]" "3 2 1"
            , ex "undo[trans;trans ((1 2);(3 4))]" "((1 2);(3 4))"
            , ex "undo[before[2;rotate]; 2 rotate 1 2 3 4]" "1 2 3 4"
            , ex "undo[before[2;*]; 10]" "5.0"
            , ex "under[{x+1};{x*x};3.0]" "sqrt 10.0"
            , ex "under[+;{x*x};3;4]" "5.0"
            , ex "under[+;neg;1;2]" "3"
            , ex "under[{x*10}; first; 1 2 3]" "10 2 3"
            , ex "under[{x*10}; after[@; &101b]; 10 20 30]" "100 20 300"
            , ex "under[{x*2}; before[2;#]; 1 2 3 4]" "2 4 3 4"
            , ex "t: flip (\"a\";\"b\")!(1 2 3;10 20 30); under[{x*10}; after[@;\"b\"]; t] ~ flip (\"a\";\"b\")!(1 2 3;100 200 300)" "1b"
            ]
        , PNote "`undo` solves only a one-argument right side from the listed inverse table; it does not invert arbitrary lambdas or arbitrary combinators. Structural selections must be in range and unique, must not cycle (take past the end fails), and replacements must keep the selected length and type (integer/float widening is allowed); atoms and dictionaries are not selected, and the dyadic form of `under` is computational only. A dual reaching `undo` or `under` severs the exact chain under that word's name, so `grad` falls back to nudging honestly."
        ]
    , PrimerSection
        "10. Cells and depth: one function over cells or levels"
        [ PProse "`cells[f]` returns a one-argument function that applies `f` to each major cell of its argument. A major cell is each atom of a vector, each top-level item of a list (ragged lists included), or each row of a table, given to `f` as a dictionary named by the columns. An atom has no major cell and is a type error; dictionaries are not cell containers. A non-function operand is treated as a constant function."
        , PProse "`atdepth[n;f;x]` applies `f` at a chosen nesting level of a vector, list or dictionary: depth 0 is the whole value, depth 1 its direct items, and depth 2 one level further in. Dictionaries keep their keys and traverse their values. Ragged branches and atoms that end before the requested depth stay as they are; tables are not traversed below depth 0 (use `cells` for rows). A non-function operand is a constant function."
        , PExamples
            [ ex "cells[{x*2}] 1 2 3" "2 4 6"
            , ex "cells[sum] (1 2 3;4 5 6)" "6 15"
            , ex "cells[count] (1 2 3;4;5 6)" "3 1 2"
            , ex "t: flip (\"a\";\"b\")!(1 2;10 20); cells[{x@\"a\"}] t" "1 2"
            , ex "cells[5] 1 2 3" "5 5 5"
            , ex "atdepth[1;{x*2};1 2 3]" "2 4 6"
            , ex "atdepth[2;{x*10};(1 2;3 4)]" "(10 20;30 40)"
            , ex "atdepth[2;{x*10};(1 2;3)]" "(10 20;3)"
            , ex "atdepth[1;5;1 2 3]" "5 5 5"
            ]
        , PNote "`cells[f]` takes exactly one argument and `atdepth` takes a non-negative whole depth, a function (or constant) and a value; wrong counts are rank, a negative depth is length and a fractional depth is type. A dual reaching `cells` or `atdepth` severs the exact chain under that word, so `grad` falls back to nudging. General rank modifiers, fills and true high-rank arrays remain deferred (`docs/rank-design.md`); take still cycles and `shape`/`rank` still describe the nested-list model."
        ]
    , PrimerSection
        "11. How shapes meet"
        [ PProse "A single number extends across a whole vector, item by item: `1 2 3+10` is `11 12 13`. Two vectors pair item by item and must be the same length: `1 2+2 3` gives `3 5`, while two vectors of different lengths give a length error."
        , PProse "A list of rows (a matrix) can also meet a vector. If the vector is as wide as a row, it reaches every row; if the vector's length is the number of rows, one item reaches each row. When the shape you meant is not obvious, make it explicit with `reshape` or parentheses."
        , PExamples
            [ ex "1 2 3+10" "11 12 13"
            , ex "10-1 2 3" "9 8 7"
            , ex "1 2+2 3" "3 5"
            , ex "(1 2 3;4 5 6)+(10 20 30)" "(11 22 33;14 25 36)"
            , ex "(1 2 3;4 5 6)+10 20" "(11 12 13;24 25 26)"
            ]
        , PNote "A shape error names both lengths: `length +: 3 against 2`. Check both sides' `shape` before rewriting the line; usually one side needs an atom or a `reshape`."
        ]
    , PrimerSection
        "12. Corner cases worth knowing"
        [ PProse "These are the lines that most often surprise a new reader. The middle column says the same intention plainly; the right column is the rule behind the difference. The Guide's lesson Wrong turns, met on purpose walks some of the same traps as frames you can try."
        , PTraps
            [ trap "2*3,4" "(2*3),4" "`,` is a verb: it takes its whole right side, so `2*3,4` is `2*(3,4)`. Parenthesize what the comma should not swallow."
            , trap "%2+2" "(%2)+2" "The reciprocal takes the whole right side: `%2+2` is `%(2+2)`. Bracket the reciprocal to add two to its value."
            , trap "1 2 3+1 2" "1 2+2 3" "Two vectors must have the same length, item for item. A single number is the one that extends across a whole vector."
            , trap "{x+y} 3" "{x+y}[3;4]" "The body mentions both `x` and `y`, so the lambda takes two arguments. Arguments of a lambda go in brackets, not between them like a dyadic verb."
            , trap "{y*y} 5" "{[y] y*y} 5" "Mentioning `y` makes the lambda take `x` and `y`. `{[y] ...}` names the one parameter it means."
            , trapWith ["x: 1.0"] "exp -x" "exp neg x" "After a word, a minus subtracts: this is `exp` less `x`. Use `neg` to negate first. A negative literal such as `-1.0` is one number, not subtraction."
            , trap "(100 200 300)@0<150" "((100 200 300)@0)<150" "`<` takes the whole right side, so `@` is asked to index by a Boolean. Brackets make the comparison the outer verb."
            , trap "1~(,1)" "(,1)~(,1)" "`1` is an atom and `,1` is a one-item vector. `~` matches shape too: an atom is not the same as a one-item list."
            , trap "count ,/1 2 3" "count (,/1 2 3)" "After a noun, a comma joins: this joins the function `count` with the raze of the list. Bracket the raze so `count` applies to it."
            , trap "1e-7" "1.0e-7" "A float with an exponent needs a decimal point: `1.0e-7`, not `1e-7`."
            ]
        ]
    , PrimerSection
        "13. Where a line runs makes a difference"
        [ PProse "A name survives only as far as its session. In the console, several lines run as one script, all or nothing, and names you define stay in the session. In the Guide, every frame runs in a fresh session: its Given lines are set up, but a name from the console or from another frame is not visible. On Explore, the worksheet's cells share one sheet session in order, while an experiment's knobs keep nothing."
        , PProse "In a script file, one statement a line; a line starting with `/ ` is a note, and a line starting with white space continues the line above. In a check file, each line is a claim `expression => expected`, and a `#` line starts a new section — definitions do not cross it. In a lesson file, definitions do not travel between frames either: write what a frame needs as a `given:` line."
        ]
    ]

primerView :: Html ()
primerView = div_ [class_ "prose-column"] $ do
    h2_ [class_ "text-xl font-medium text-gray-900"] "Language and syntax primer"
    p_ [class_ "text-sm text-gray-700 mt-2"] $ do
        "This is the reference for how the language is written and how its pieces fit together, including the corner cases that catch everyone at first. You do not need a background in trading, music, or data science to read it — every word is defined where it is used, and every example opens in the console with one click. For learning by doing, the "
        a_ [href_ "/start", class_ "text-accent-600 hover:text-accent-700 hover:underline"] "Quick start"
        " walks through one program, and the "
        a_ [href_ "/guide", class_ "text-accent-600 hover:text-accent-700 hover:underline"] "Guide"
        " teaches the same ideas one frame at a time. For recursion patterns specifically, the "
        a_ [href_ "/recursion", class_ "text-accent-600 hover:text-accent-700 hover:underline"] "recursion guide"
        " is the Rosetta stone."
    p_ [class_ "text-xs print-hide mt-2"] $
        a_ [href_ "/print/primer", class_ "text-accent-600 hover:text-accent-700 hover:underline"] "Print this reference booklet"
    sectionsView primerSections

{- | Render a list of primer-shaped sections (headings, prose, examples,
tables and traps) on any pedagogy page.
-}
sectionsView :: [PrimerSection] -> Html ()
sectionsView = mapM_ section
  where
    section :: PrimerSection -> Html ()
    section s = do
        h3_ [class_ "text-lg font-light text-gray-500 mt-6"] (toHtml (psTitle s))
        mapM_ block (psBlocks s)
    block :: PrimerBlock -> Html ()
    block = \case
        PProse t -> p_ [class_ "text-sm text-gray-700 mt-2"] (rich t)
        PNote t ->
            div_ [class_ "bg-muted-50 rounded p-3 mt-3 text-sm text-gray-700"] (rich t)
        PExamples es -> mapM_ example es
        PTable hs rows ->
            table_ [class_ "text-sm mt-2 min-w-full"] $ do
                thead_ $ tr_ $ forM_ hs $ \h ->
                    th_ [class_ "text-left font-medium text-gray-500 border-b pr-4 py-1"] (toHtml h)
                tbody_ $ forM_ rows $ \row ->
                    tr_ [class_ "border-b border-gray-100"] $ forM_ row $ \cell ->
                        td_ [class_ "pr-4 py-1 text-gray-700"] (rich cell)
        PTraps ts ->
            table_ [class_ "text-sm mt-2 min-w-full"] $ do
                thead_ $ tr_ $ forM_ (["Not this", "Write this", "Why"] :: [Text]) $ \h ->
                    th_ [class_ "text-left font-medium text-gray-500 border-b pr-4 py-1"] (toHtml h)
                tbody_ $ forM_ ts $ \t ->
                    tr_ [class_ "border-b border-gray-100 align-top"] $ do
                        td_ [class_ "pr-4 py-2"] $ do
                            forM_ (ptNeeds t) $ \n ->
                                p_ [class_ "mono text-xs text-gray-500"] (toHtml ("with " <> n))
                            code_ [class_ "mono text-sm text-gray-900"] (toHtml (ptWrong t))
                        td_ [class_ "pr-4 py-2"] $ do
                            forM_ (ptNeeds t) $ \n ->
                                p_ [class_ "mono text-xs text-gray-500"] (toHtml ("with " <> n))
                            code_ [class_ "mono text-sm text-gray-900"] (toHtml (ptRight t))
                        td_ [class_ "py-2 text-gray-700"] (rich (ptWhy t))
    example :: PrimerExample -> Html ()
    example e =
        div_ [class_ "snippet mt-2 mb-2"] $ do
            forM_ (peNeeds e) $ \n ->
                p_ [class_ "mono text-xs text-gray-500"] (toHtml ("with " <> n))
            pre_ [class_ "mono text-sm"] (toHtml (peCode e))
            div_ [class_ "flex items-baseline gap-3 flex-wrap"] $ do
                span_ [class_ "text-xs text-gray-500"] $ do
                    "gives "
                    code_ [class_ "mono text-xs text-gray-700"] (toHtml (peGives e))
                a_
                    [ href_ (consoleLink (T.intercalate "\n" (peNeeds e <> [peCode e])))
                    , class_ "print-hide text-xs text-accent-600 hover:text-accent-700 hover:underline"
                    ]
                    "Open in the console ↗"
    consoleLink :: Text -> Text
    consoleLink src = "/console?expr=" <> TE.decodeUtf8 (urlEncode True (TE.encodeUtf8 src))
    rich :: Text -> Html ()
    rich t =
        sequence_
            [ if odd i
                then code_ [class_ "mono text-gray-900"] (toHtml piece)
                else toHtml piece
            | (i, piece) <- zip [0 :: Int ..] (T.splitOn "`" t)
            ]
