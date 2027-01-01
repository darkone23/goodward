{-# LANGUAGE OverloadedStrings #-}

{- | The word panel: every word and glyph of the language, one line each,
with a runnable example beside it.

The list is curated, not derived: prose written for a learner does not come
out of @prims@. What /is/ checked, in WebSpec, is that every name here
really exists in the evaluator (@prims@, the prelude, an adverb or query
syntax) and that every example runs and gives the value it quotes. A quoted
value is a claim.

@load@ and @tables@ are left out on purpose: what they give depends on which
data file is open, so no example of them could be checked honestly here. The
Tables page documents them. @explain@ is left out for a smaller reason: its
answer is a plan whose text has no literal form to quote.
-}
module Web.Glossary (
    WordEntry (..),
    glossary,
    adverbs,
    queryWords,
    wordPanel,
) where

import Control.Monad (forM_)
import Data.Text (Text)
import Data.Text qualified as T
import Lucid
import Web.UI (attr, panelHead)

{- | One word of the language, as the panel shows it: the name, its kind
(glyph, verb, adverb, prelude or query), how it takes its arguments, a
one-line meaning, a line to try, and the value that line gives — written as
an expression, and checked in WebSpec, but not displayed.
-}
data WordEntry = WordEntry
    { wName :: Text
    , wKind :: Text
    , wSig :: Text
    , wMeans :: Text
    , wTry :: Text
    , wGives :: Text
    }

{- | One entry, positionally: name, kind, signature, meaning, try, gives.
Keeping each entry on one line here keeps the table easy to scan and easy
to keep honest.
-}
w :: Text -> Text -> Text -> Text -> Text -> Text -> WordEntry
w a b c d e f = WordEntry{wName = a, wKind = b, wSig = c, wMeans = d, wTry = e, wGives = f}

-- | The words that are written after a verb, not before it.
adverbs :: [Text]
adverbs = ["/", "\\", "'"]

-- | The words of the query and store forms, which are syntax, not values.
queryWords :: [Text]
queryWords = ["select", "update", "from", "by", "where", "save", "drop"]

-- The kernel glyphs, in the order the Glyphs card shows them; then the
-- words of @prims@, then the adverbs, the prelude, and the query and store
-- forms. Within a section, alphabetical.

glossary :: [WordEntry]
glossary =
    [ w "+" "glyph" "x y" "add" "2+3" "5"
    , w "-" "glyph" "x [y]" "negate alone; subtract between" "10-3" "7"
    , w "*" "glyph" "x y" "multiply" "2*3" "6"
    , w "%" "glyph" "x [y]" "reciprocal alone; divide between" "10%4" "2.5"
    , w "!" "glyph" "x [y]" "til alone: 0 up to n-1; between: make a dictionary" "!4" "til 4"
    , w "#" "glyph" "x [y]" "count alone; between: take" "3#9" "9 9 9"
    , w "_" "glyph" "x [y]" "floor alone; between: drop" "_2.5" "2"
    , w "," "glyph" "x [y]" "enlist alone; between: join" "1 2,3 4" "1 2 3 4"
    , w "@" "glyph" "x [y]" "first alone; between: index" "1 2 3@1" "2"
    , w "&" "glyph" "x [y]" "where alone: positions of the yeses, or indices from counts; between: least, and" "&101b" "0 2"
    , w "|" "glyph" "x [y]" "reverse alone; between: greatest, or" "|1 2 3" "3 2 1"
    , w "=" "glyph" "x [y]" "group alone; between: equals" "2=2" "1b"
    , w "<" "glyph" "x [y]" "iasc alone; between: less" "1<2" "1b"
    , w ">" "glyph" "x [y]" "idesc alone; between: greater" "1>2" "0b"
    , w "~" "glyph" "x [y]" "not alone; between: match" "1 2~1 2" "1b"
    , w "?" "glyph" "x [y]" "distinct alone; between: find; ?[test;a;b] chooses item by item" "?[101b;\"yes\";\"no\"]" "(\"yes\";\"no\";\"yes\")"
    , w "^" "glyph" "x" "sort up" "^3 1 2" "1 2 3"
    , w "<>" "glyph" "x y" "not equal" "1<>2" "1b"
    , w "<=" "glyph" "x y" "at most" "2<=2" "1b"
    , w ">=" "glyph" "x y" "at least" "2>=3" "0b"
    , w "abs" "verb" "x" "how far from zero" "abs -3 2" "3 2"
    , w "acos" "verb" "x" "the angle whose cosine is x" "acos 1.0" "0.0"
    , w "after" "verb" "[f;g]" "apply g to x, then f to x and that result (BQN After) alone; between: apply g to the right argument, then f to the left argument and that result" "(after[{x-y};{x*2}])[3;4]" "-5"
    , w "asin" "verb" "x" "the angle whose sine is x" "asin 0.0" "0.0"
    , w "assert" "verb" "x or [msg;x]" "fail with an assert error unless x is true; returns x" "assert 2>1" "1b"
    , w "atan" "verb" "x" "the angle whose tangent is x" "atan 0.0" "0.0"
    , w "atdepth" "verb" "[n;f;x]" "apply f n levels into nested vectors, lists and dictionaries; 0 is the whole value, ragged branches end early unchanged, and tables are refused below depth 0" "atdepth[2;{x*10};(1 2;3 4)]" "(10 20;30 40)"
    , w "atop" "verb" "[f;g]" "apply g then f with one argument: f[g x] (BQN Atop) alone; between: apply g to both arguments, then f: f[g[x;y]]" "(atop[neg;+])[2;3]" "-5"
    , w "avg" "verb" "x" "the average; nulls skipped" "avg 2 4 6.0" "4.0"
    , w "before" "verb" "[f;g]" "preprocess the only argument with f, then g: g[f x;x] (BQN Before) alone; between: preprocess the left argument with f, then g: g[f[x];y]" "before[0;<] 3" "1b"
    , w "bin" "verb" "x y" "which band of an ascending list each y falls in" "0 1 2 4 8 bin 0.5 1.5 3 9" "0 1 2 4"
    , w "catch" "verb" "[f;x;fallback]" "apply f to x; on failure return fallback or call it with the error text" "catch[{x+\"a\"};1;0]" "0"
    , w "ceiling" "prelude" "x" "round up" "ceiling 2.1" "3"
    , w "cells" "verb" "[f]" "apply f to each major cell: atoms of a vector, items of a list, row dictionaries of a table" "cells[sum] (1 2 3;4 5 6)" "6 15"
    , w "choose" "verb" "[f;options]" "apply the selector f to the arguments, then the option at that index to the same arguments" "(choose[{[x] 0<x};(neg;identity)]) -3" "3"
    , w "chr" "verb" "x" "the text of each code" "chr 72 73" "\"H\" \"I\""
    , w "cols" "verb" "t" "the column names of a table" "cols flip (\"a\";\"b\")!(1 2;3 4)" "\"a\" \"b\""
    , w "constant" "verb" "[v]" "return the captured value for any argument (BQN Constant)" "(constant[5]) 3" "5"
    , w "cor" "verb" "x y" "how closely two lists move together, -1 to 1" "1 2 3.0 cor 2 4 6.0" "1.0"
    , w "dev" "verb" "x" "how far the values spread about their average" "dev 1 2 3.0" "sqrt 2%3"
    , w "div" "verb" "x y" "whole division" "7 div 2" "3"
    , w "exp" "verb" "x" "e to the x" "exp 0.0" "1.0"
    , w "flip" "verb" "d" "a dictionary of columns becomes a table" "flip (\"a\";\"b\")!(1 2 3;4 5 6)" "select from flip (\"a\";\"b\")!(1 2 3;4 5 6)"
    , w "in" "verb" "x y" "whether each x is in y" "2 in 1 2 3" "1b"
    , w "last" "verb" "x" "the final item" "last 1 2 3" "3"
    , w "like" "verb" "x y" "does the text match the pattern: * any run, ? one character" "\"hello\" like \"h*\"" "1b"
    , w "lj" "verb" "x y" "left join: the right table's columns, looked up by the columns the tables share" "t1: flip (\"k\";\"v\")!(1 2;10 20); t2: flip (\"k\";\"w\")!(2 3;200 300); t1 lj t2" "flip (\"k\";\"v\";\"w\")!((1 2);(10 20);(0N 200))"
    , w "log" "verb" "x" "the natural logarithm" "log 1.0" "0.0"
    , w "lower" "verb" "t" "the text in lower case" "lower \"ABC\"" "\"abc\""
    , w "lsq" "verb" "y cols" "the line of best fit: a start and a slope for each column" "(3+2*til 5) lsq (5#1.0;0 1 2 3 4.0)" "3.0 2.0"
    , w "mavg" "verb" "n x" "the moving average over a window of n" "3 mavg 10 20 30 40 50" "10.0 15.0 20.0 30.0 40.0"
    , w "max" "verb" "x" "the greatest; nulls skipped" "max 3 1 2" "3"
    , w "maxs" "verb" "x" "the running greatest" "maxs 1 3 2" "1 3 3"
    , w "med" "verb" "x" "the middle value" "med 1 2 3 4" "2.5"
    , w "min" "verb" "x" "the least; nulls skipped" "min 3 1 2" "1"
    , w "mins" "verb" "x" "the running least" "mins 3 1 2" "3 1 1"
    , w "mmax" "verb" "n x" "the moving greatest over a window of n" "2 mmax 1 5 3" "1 5 5"
    , w "mmin" "verb" "n x" "the moving least over a window of n" "2 mmin 1 5 3" "1 1 3"
    , w "mm" "verb" "x y" "the matrix product: dot, matrix against vector, matrix against matrix" "1 2 3.0 mm 1 2 3.0" "14.0"
    , w "mod" "verb" "x y" "the remainder" "7 mod 2" "1"
    , w "msum" "verb" "n x" "the moving total over a window of n" "2 msum 1 5 3" "1 6 8"
    , w "null" "verb" "x" "where the nulls are" "null 1 0N" "01b"
    , w "ord" "verb" "t" "the code of each character" "ord \"\" vs \"HELLO\"" "72 69 76 76 79"
    , w "outer" "verb" "[f;x;y]" "apply f between every item of x and every item of y (the APL/BQN table)" "outer[*;1 2 3;4 5]" "(4 5;8 10;12 15)"
    , w "over" "verb" "[f;g]" "apply g then f with one argument: f[g x] (BQN Over) alone; between: apply g to both arguments, then f: f[g[x];g[y]]" "(over[+;{x*x}])[3;4]" "25"
    , w "prev" "verb" "x" "each replaced by the one before" "prev 1 2 3" "0N 1 2"
    , w "next" "verb" "x" "each replaced by the one after" "next 1 2 3" "2 3 0N"
    , w "rand" "verb" "x [y]" "numbers from 0 up to 1; the same seed gives the same numbers" "rand[7;3]~rand[7;3]" "1b"
    , w "replicate" "verb" "counts x" "repeat each item of x by its count, or by one count for all" "2 0 1 replicate 10 20 30" "10 10 30"
    , w "reshape" "verb" "s x" "the items folded into the shape s, read outer first" "2 3 reshape til 6" "((0 1 2);(3 4 5))"
    , w "rotate" "verb" "n x" "rotate a list, vector or table left by n places; negative turns right" "2 rotate 1 2 3 4" "3 4 1 2"
    , w "shape" "verb" "x" "the lengths along each level of a list of lists" "shape ((1 2 3);(4 5 6))" "2 3"
    , w "sin" "verb" "x" "the sine" "sin 0.0" "0.0"
    , w "sinh" "verb" "x" "the hyperbolic sine" "sinh 0.0" "0.0"
    , w "sqrt" "verb" "x" "the square root" "sqrt 16.0" "4.0"
    , w "sum" "verb" "x" "the total; nulls skipped" "sum 1 2 3" "6"
    , w "sums" "verb" "x" "the running total" "sums 1 2 3" "1 3 6"
    , w "sv" "verb" "sep texts" "the texts joined with the separator between them" "\"-\" sv (\"a\";\"b\")" "\"a-b\""
    , w "swap" "verb" "[f]" "call f with the argument twice: f[x;x] (BQN Self) alone; between: call f with its arguments swapped: f[y;x]" "(swap[-])[3;5]" "2"
    , w "tan" "verb" "x" "the tangent" "tan 0.0" "0.0"
    , w "tanh" "verb" "x" "the hyperbolic tangent" "tanh 0.0" "0.0"
    , w "trans" "verb" "m" "rows become columns" "trans ((1 2 3);(4 5 6))" "((1 4);(2 5);(3 6))"
    , w "under" "verb" "[f;g;x]" "structural Under when g selects (first, last, after[@;i], masks, take/drop, a table column) and places the result back; otherwise computational Under: apply g, then f, then undo g; four arguments transform both through g" "under[{x*10}; first; 1 2 3]" "10 2 3"
    , w "undo" "verb" "[f;x]" "apply the listed inverse of unary f: negate, reciprocal, exp/log, sqrt/square, reverse, trans, identity, and fixed rotation/translation/scaling/fixed-base log; others fail nyi" "undo[neg;3]" "-3"
    , w "upper" "verb" "t" "the text in upper case" "upper \"abc\"" "\"ABC\""
    , w "valences" "verb" "[f;g]" "call the one-argument function: f x (BQN Valences; also written {mono || dyad}) alone; between: call the two-argument function: x g y" "(valences[{x+1};*])[3;4]" "12"
    , w "value" "verb" "d" "a dictionary's values; a table's columns" "value (\"a\";\"b\")!1 2" "1 2"
    , w "vs" "verb" "sep text" "the pieces between separators" "\",\" vs \"a,b,c\"" "(\"a\";\"b\";\"c\")"
    , w "wavg" "verb" "w x" "an average weighted by w" "2 1 wavg 10 20.0" "40%3"
    , w "windows" "verb" "n x" "every overlapping run of n adjacent items" "3 windows 1 2 3 4" "((1 2 3);(2 3 4))"
    , w "xasc" "verb" "col t" "sort a table up by a column" "\"s\" xasc flip (\"n\";\"s\")!(2 1 3;(\"b\" \"a\" \"c\"))" "flip (\"n\";\"s\")!((1 2 3);(\"a\" \"b\" \"c\"))"
    , w "xdesc" "verb" "col t" "sort a table down by a column" "\"n\" xdesc flip (\"n\";\"s\")!(1 3 2;(\"a\" \"b\" \"c\"))" "flip (\"n\";\"s\")!((3 2 1);(\"b\" \"c\" \"a\"))"
    , w "xexp" "verb" "x y" "x to the power y" "2 xexp 10" "1024.0"
    , w "xlog" "verb" "b x" "the logarithm of x to the base b" "2 xlog 8" "3.0"
    , w "/" "adverb" "verb x" "fold: the verb between every item; after a function of one argument, apply it that many times" "+/1 2 3" "6"
    , w "\\" "adverb" "verb x" "scan: like the fold, keeping every value along the way" "+\\1 2 3" "1 3 6"
    , w "'" "adverb" "verb x" "each: the verb on every item" "{x*2}'1 2 3" "2 4 6"
    , w "asc" "prelude" "x" "the values sorted up" "asc 3 1 2" "1 2 3"
    , w "count" "prelude" "x" "how many" "count 1 2 3" "3"
    , w "desc" "prelude" "x" "the values sorted down" "desc 3 1 2" "3 2 1"
    , w "distinct" "prelude" "x" "each value once, in order of first appearance" "distinct 1 2 1 3" "1 2 3"
    , w "enlist" "prelude" "x" "one item, as a list" "enlist 5" ",5"
    , w "first" "prelude" "x" "the opening item" "first 7 8 9" "7"
    , w "floor" "prelude" "x" "round down" "floor 2.5 2.0" "2 2"
    , w "gauss" "prelude" "n" "standard normal numbers, from the seed; ten thousand of them average near 0" "0.1>abs avg gauss 10000" "1b"
    , w "grad" "prelude" "[f;point]" "the slope of f at the point, one number per item of the point" "grad[{x*x};3]" "6.0"
    , w "grid" "prelude" "x" "draw a list of lists as shaded cells" "grid ((1 2);(3 4))" "(\"view\";\"data\")!(\"grid\";((1 2);(3 4)))"
    , w "circle" "prelude" "x" "place numbers from 0 to 1 round a circle" "circle (\"a\";\"b\")!0.0 0.5" "(\"view\";\"data\")!(\"circle\";((\"a\";\"b\")!0.0 0.5))"
    , w "waves" "prelude" "x" "draw each list of a list as its own wave, one above the next" "waves ((1 2 3);(3 2 1))" "(\"view\";\"data\")!(\"waves\";((1 2 3);(3 2 1)))"
    , w "ruler" "prelude" "x" "mark numbers from 0 to 1 along a line" "ruler 0.25 0.5" "(\"view\";\"data\")!(\"ruler\";(0.25 0.5))"
    , w "turtle" "prelude" "x" "the turns a turtle makes, in degrees, and the path it walks from where it stands" "turtle 4#90" "(\"view\";\"data\")!(\"turtle\";((0,sums cos 0.017453292519943295*sums 4#90);(0,sums sin 0.017453292519943295*sums 4#90)))"
    , w "iasc" "prelude" "x" "the indexes that sort x up" "iasc 30 10 20" "1 2 0"
    , w "idesc" "prelude" "x" "the indexes that sort x down" "idesc 30 10 20" "0 2 1"
    , w "key" "prelude" "d" "a dictionary's keys" "key (\"a\";\"b\")!1 2" "\"a\" \"b\""
    , w "neg" "prelude" "x" "each with its sign turned" "neg 3 -4" "-3 4"
    , w "not" "prelude" "x" "each yes becomes no, and each no yes" "not 1 0 1" "010b"
    , w "group" "prelude" "x" "the positions of each distinct value" "group (\"a\";\"b\";\"a\")" "(\"a\";\"b\")!(0 2;,1)"
    , w "identity" "prelude" "x" "give x back unchanged" "identity 5" "5"
    , w "left" "prelude" "x y" "the left argument" "left[1;2]" "1"
    , w "right" "prelude" "x y" "the right argument" "right[1;2]" "2"
    , w "twice" "prelude" "[f;x]" "apply f twice to x" "twice[{x*2};3]" "12"
    , w "twiceF" "prelude" "[f]" "a function that applies f twice to its argument" "twiceF[{x*2}] 3" "12"
    , w "rank" "prelude" "x" "how many levels: 1 for a list, 2 for a list of lists" "rank ((1 2);(3 4))" "2"
    , w "dropout" "prelude" "[x;p;s]" "zero each item with probability p, the rest scaled so the average stays" "dropout[1+til 8;0.5;7]" "2.0 0.0 6.0 0.0 10.0 12.0 14.0 0.0"
    , w "til" "prelude" "x" "0 up to x-1" "til 4" "0 1 2 3"
    , w "where" "prelude" "x" "the positions of the yeses; in a query, the clause that keeps rows" "where 101b" "0 2"
    , w "reverse" "prelude" "x" "the items back to front" "reverse 1 2 3" "3 2 1"
    , w "select" "query" "…" "choose columns, work out new ones, group: select cols by keys from t where cond" "select sum x by k from flip (\"k\";\"x\")!((\"a\" \"b\" \"a\");(1 2 3.0))" "flip (\"k\";\"x\")!((\"a\";\"b\");(4.0 2.0))"
    , w "by" "query" "…" "makes one group per key" "select count x by k from flip (\"k\";\"x\")!((\"a\" \"a\" \"b\");(1 2 3.0))" "flip (\"k\";\"x\")!((\"a\";\"b\");(2 1))"
    , w "from" "query" "…" "names the table a select reads" "select from flip (\"k\";\"x\")!((\"a\" \"b\");(1.0 2.0)) where x>1" "flip (\"k\";\"x\")!((,\"b\");(,2.0))"
    , w "where" "query" "…" "keeps the rows that pass" "select from flip (\"k\";\"x\")!((\"a\" \"b\" \"a\");(1.0 2.0 3.0)) where x>1" "flip (\"k\";\"x\")!((\"b\" \"a\");(2.0 3.0))"
    , w "update" "query" "…" "add or change columns: update new: expr from t" "update y: x*2 from flip (,\"x\")!,1 2" "flip (\"x\";\"y\")!((1 2);(2 4))"
    , w "save" "query" "name" "keep a session table in the store" "zz: flip (,\"k\")!,1 2; save zz; drop zz" "\"dropped zz\""
    , w "drop" "query" "name" "remove a stored table" "zz: flip (,\"k\")!,1 2; save zz; drop zz" "\"dropped zz\""
    ]

{- | The reference panel beside the console: a filter box and one row a
word, each with a line that runs in the console when clicked.
-}
wordPanel :: Html ()
wordPanel =
    div_ [id_ "words", class_ "dock-card gw-panel"] $ do
        panelHead "Words" (T.pack (show (length glossary)) <> " words")
        p_ [class_ "gw-panel-note"] "Every word and glyph, one line each. Type to filter; click a line to run it here."
        input_
            [ type_ "search"
            , class_ "word-filter gw-input mt-2"
            , placeholder_ "filter the words"
            , attr "aria-label" "Filter the words"
            ]
        div_ [class_ "word-list mt-2"] $
            forM_ glossary $ \e ->
                div_ [class_ "word-row", attr "data-words" (haystack e)] $ do
                    div_ [class_ "flex items-baseline gap-2"] $ do
                        span_ [class_ "mono text-sm font-medium text-gray-900"] (toHtml (wName e))
                        span_ [class_ "text-xs text-muted-500"] (toHtml (wKind e))
                        span_ [class_ "ml-auto text-xs text-gray-400"] (toHtml (wSig e))
                    p_ [class_ "text-sm text-gray-700"] (toHtml (wMeans e))
                    button_
                        [ type_ "button"
                        , attr "data-expr" (wTry e)
                        , title_ (wTry e)
                        , class_ "mono text-xs text-accent-600 hover:text-accent-700 hover:underline"
                        ]
                        (toHtml (wTry e))
  where
    -- what the filter matches against, all lower case
    haystack e = T.toLower (T.unwords [wName e, wKind e, wSig e, wMeans e, wTry e])
