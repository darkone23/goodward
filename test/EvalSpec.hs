module EvalSpec (spec) where

import Array.Error
import Array.Eval (prelude)
import Array.Lang
import Array.Syntax (Step (..))
import Array.Value
import Control.Monad (forM_, void)
import Data.Text qualified as T
import Data.Time.Calendar (fromGregorian)
import Data.Time.Clock (UTCTime (..))
import Hedgehog
import Hedgehog.Gen qualified as Gen
import Hedgehog.Range qualified as Range
import Helpers
import System.Timeout (timeout)
import Test.Hspec
import Test.Hspec.Hedgehog (hedgehog)

x1, y1 :: [T.Text]
x1 = ["x: 5 1 4 2"]
y1 = ["x: 5 1 4 2", "y: 3 3 1 7"]

spec :: Spec
spec = do
    describe "reading right to left" $ do
        it "has no precedence" $ "2*3+4" `shouldEvalTo` "14"
        it "parentheses group" $ "(2*3)+4" `shouldEvalTo` "10"
        it "an atom extends to a vector" $ "1 2 3+10" `shouldEvalTo` "11 12 13"
        it "division is always a float" $ "7%2" `shouldEvalTo` "3.5"
        it "a negative literal" $ "-1 2" `shouldEvalTo` "(0-1),2"
        it "follows q's spacing rule for negative constants" $ do
            "-5" `shouldEvalTo` "-5"
            "- 5" `shouldEvalTo` "-5"
            "+5" `shouldFailWith` NyiErr
            "+ 5" `shouldFailWith` NyiErr
            "3.5-1" `shouldEvalTo` "2.5"
            "3.5 - 1" `shouldEvalTo` "2.5"
            "3.5 -1" `shouldEvalTo` "3.5 -1"
            "1 2 -3 4 -5" `shouldEvalTo` "1 2 -3 4 -5"
            "1 2 - 3 4 -5" `shouldFailWith` LengthErr
            "(1+2)- 1" `shouldEvalTo` "2"
            "x: 10 20; x-1" `shouldEvalTo` "9 19"
            "x: 10 20; x - 1" `shouldEvalTo` "9 19"
            "x: 10 20; x[1]-1" `shouldEvalTo` "19"
            "1\t2\t3" `shouldEvalTo` "1 2 3"

    describe "kernel glyphs, alone and between" $ do
        it "# counts and takes" $ do
            "#1 2 3" `shouldEvalTo` "3"
            "2#1 2 3" `shouldEvalTo` "1 2"
            "-2#1 2 3" `shouldEvalTo` "2 3"
            "5#1 2" `shouldEvalTo` "1 2 1 2 1"
        it "! counts up and makes a dictionary" $ do
            "!4" `shouldEvalTo` "0 1 2 3"
            "(1 2!3 4)@2" `shouldEvalTo` "4"
        it "- negates and subtracts" $ do
            "-(1 2)" `shouldEvalTo` "-1 -2"
            "5-3" `shouldEvalTo` "2"
        it "@ takes the first and indexes" $ do
            "@7 8 9" `shouldEvalTo` "7"
            "7 8 9@1" `shouldEvalTo` "8"
            "7 8 9@2 0" `shouldEvalTo` "9 7"
        it "indexing out of range gives a null" $ "null 7 8 9@5" `shouldEvalTo` "1b"
        it ", enlists and joins" $ do
            "#,5" `shouldEvalTo` "1"
            "1 2,3" `shouldEvalTo` "1 2 3"
        it "_ floors and drops" $ do
            "_2.7" `shouldEvalTo` "2"
            "1_7 8 9" `shouldEvalTo` "8 9"
        it "& finds trues and takes the lesser" $ do
            "&0101b" `shouldEvalTo` "1 3"
            "3&5" `shouldEvalTo` "3"
        it "| reverses and takes the greater" $ do
            "|1 2 3" `shouldEvalTo` "3 2 1"
            "3|5" `shouldEvalTo` "5"
        it "< and > grade and compare" $ do
            "<5 1 4" `shouldEvalTo` "1 2 0"
            ">5 1 4 2" `shouldEvalTo` "0 2 3 1"
            "1 5<3" `shouldEvalTo` "10b"
        it "= groups and tests equality" $ do
            "=1 1 2 1" `shouldEvalTo` "1 2!(0 1 3;,2)"
            "1 2 3=2" `shouldEvalTo` "010b"
        it "~ negates and matches" $ do
            "~101b" `shouldEvalTo` "010b"
            "1 2 3~1 2 3" `shouldEvalTo` "1b"
        it "? keeps distinct items and finds" $ do
            "?1 1 2" `shouldEvalTo` "1 2"
            "1 2 3?2" `shouldEvalTo` "1"
            "1 2 3?9" `shouldEvalTo` "3"
        it "^ sorts" $ "^3 1 2" `shouldEvalTo` "1 2 3"
        it "a glyph with no meaning at a valence is nyi" $ do
            "+1 2" `shouldFailWith` NyiErr
            "1^2" `shouldFailWith` NyiErr

    describe "words are names for kernel expressions" $ do
        let same a b = givenThat y1 ("(" <> a <> ")~" <> b) "1b"
        it "each prelude word equals its definition" $
            forM_ prelude $ \(name, def) -> case name of
                "twiceF" ->
                    ("(" <> name <> "[{x*2}]) 3") `shouldEvalTo` ("(" <> def <> "[{x*2}]) 3")
                _ ->
                    let arg = case name of "til" -> " 4"; "key" -> " 1 2!3 4"; "gauss" -> " 100"; "where" -> " x>2"; "not" -> " x>2"; "dropout" -> "[1 2 3 4;0.5;7]"; "left" -> "[3;4]"; "right" -> "[3;4]"; "twice" -> "[{x*2};3]"; _ -> " x"
                     in same (name <> arg) (def <> arg)
        it "derived verbs" $ do
            same "x-y" "x+-y"
            same "desc x" "|^x"
            same "x>y" "y<x"
            same "x>=y" "y<=x"
        it "aggregates equal their folds when nothing is null" $ do
            same "sum x" "+/x"
            same "max x" "|/x"
            same "min x" "&/x"
            same "sums x" "+\\x"
            same "maxs x" "|\\x"
            same "mins x" "&\\x"
            same "avg x" "(+/x)%#x"

    describe "adverbs and functions" $ do
        it "reduce" $ "+/1+til 100" `shouldEvalTo` "5050"
        it "scan" $ "+\\1+til 5" `shouldEvalTo` "1 3 6 10 15"
        it "sums" $ "sums 1+til 5" `shouldEvalTo` "1 3 6 10 15"
        it "each" $ "{x*x}'1 2 3" `shouldEvalTo` "1 4 9"
        it "each over a dictionary keeps its keys" $ "count'group 1 1 2 1" `shouldEvalTo` "1 2!3 1"
        it "a call with arguments" $ "{x+y}[1;2]" `shouldEvalTo` "3"
        it "reduce with a lambda" $ "{x+y}/1 2 3" `shouldEvalTo` "6"
        it "reduce with a start value" $ "10+/1 2 3" `shouldEvalTo` "16"
        it "a session name" $ givenThat ["sq: {x*x}"] "sq 4" "16"

    describe "words" $ do
        it "dropout zeroes the share it names and keeps the average" $ do
            "dropout[1+til 8;0.5;7]" `shouldEvalTo` "(2.0 0.0 6.0 0.0 10.0 12.0 14.0 0.0)"
            "avg dropout[20#2.0;0.5;9]" `shouldEvalTo` "2.4"
        it "filter" $ givenThat x1 "x@where x>3" "5 4"
        it "sort" $ "desc 5 1 4 2" `shouldEvalTo` "5 4 2 1"
        it "grade" $ "idesc 5 1 4 2" `shouldEvalTo` "0 2 3 1"
        it "deltas keeps the first item" $ "deltas 1 4 9" `shouldEvalTo` "1 3 5"
        it "the biggest step" $ "max 1_deltas 1 4 9" `shouldEvalTo` "5"
        it "prev and next fill with nulls" $ do
            "null prev 1 2 3" `shouldEvalTo` "100b"
            "null next 1 2 3" `shouldEvalTo` "001b"
        it "like" $ do
            "\"Horror,Drama\" like \"*Drama*\"" `shouldEvalTo` "1b"
            "(\"ab\";\"cd\") like \"a?\"" `shouldEvalTo` "10b"
        it "in" $ "2 9 in 1 2 3" `shouldEvalTo` "10b"
        it "div and mod" $ do
            "1987 div 10" `shouldEvalTo` "198"
            "7 mod 3" `shouldEvalTo` "1"
        it "med and dev" $ do
            "med 3 1 2" `shouldEvalTo` "2.0"
            "dev 2 2 2" `shouldEvalTo` "0.0"
        it "lsq stays exact on a line far from the origin" $
            givenThat ["x: 100000000+til 10", "y: 2+3*x"] "y lsq (1+0*x;x)" "2 3.0"
        it "two constant lists leave no single answer" $
            "null (1 1 1) lsq (1+0*til 3;1+0*til 3)" `shouldEvalTo` "11b"
        it "mm multiplies matrices, vectors and rows" $ do
            "((1 0);(0 1)) mm ((1 2);(3 4))" `shouldEvalTo` "((1 2);(3 4))"
            "((1 2);(3 4)) mm 1 0" `shouldEvalTo` "1 3"
            "1 2 mm ((1 0);(0 1))" `shouldEvalTo` "1 2"
            "2 3 mm 1 2" `shouldEvalTo` "8.0"
        it "mm handles non-square dimensions and views" $ do
            "((1 2 3);(4 5 6)) mm ((1 0);(0 1);(1 1))" `shouldEvalTo` "((4 5);(10 11))"
            "((1 2 3);(4 5 6)) mm 1 1 1" `shouldEvalTo` "6 15"
            "1 2 3 mm ((1 0);(0 1);(1 1))" `shouldEvalTo` "4 5"
            "((2 3) reshape 1+til 6) mm ((3 2) reshape 1.0+til 6)" `shouldEvalTo` "((22 28);(49 64))"
        it "mm checks inner dimensions" $ do
            "((1 2);(3 4)) mm til 3" `shouldFailWith` LengthErr
            "((1 2 3);(4 5 6)) mm ((1 2);(3 4))" `shouldFailWith` LengthErr
            "((1 2);(3 4)) mm 1 2 3" `shouldFailWith` LengthErr
        it "reshape folds a list into a shape" $ do
            "(2 3) reshape til 6" `shouldEvalTo` "((0 1 2);(3 4 5))"
            "shape (2 3) reshape til 6" `shouldEvalTo` "2 3"
            "shape (2 3 2) reshape til 12" `shouldEvalTo` "2 3 2"
            "((2 3) reshape 1+til 6)@1" `shouldEvalTo` "4 5 6"
        it "reshape refuses a shape that does not fit" $
            "(2 3) reshape til 7" `shouldFailWith` LengthErr
        it "rotate turns lists, vectors and rows, wrapping both ways" $ do
            "2 rotate 1 2 3 4" `shouldEvalTo` "3 4 1 2"
            "-1 rotate 1 2 3" `shouldEvalTo` "3 1 2"
            "3 rotate 1 2 3" `shouldEvalTo` "1 2 3"
            "4 rotate 1 2 3" `shouldEvalTo` "2 3 1"
            "2 rotate 7" `shouldEvalTo` "7"
            "2 rotate ()" `shouldEvalTo` "()"
        it "windows gives every overlapping run, and none when it cannot fit" $ do
            "3 windows 1 2 3 4" `shouldEvalTo` "((1 2 3);(2 3 4))"
            "2 windows 1 2 3" `shouldEvalTo` "((1 2);(2 3))"
            "count 5 windows 1 2 3" `shouldEvalTo` "0"
            "0 windows 1 2 3" `shouldFailWith` LengthErr
            "2.5 windows 1 2 3" `shouldFailWith` TypeErr
        it "ceiling rounds up, as floor rounds down" $ do
            "ceiling 2.1" `shouldEvalTo` "3"
            "ceiling -2.1" `shouldEvalTo` "-2"
            "ceiling 2.1 3.9" `shouldEvalTo` "3 4"
        it "where expands non-negative counts into repeated indices" $ do
            "&2 0 1" `shouldEvalTo` "0 0 2"
            "&1 0 2 0" `shouldEvalTo` "0 2 2"
            "&0 0" `shouldEvalTo` "()"
            "&2 -1" `shouldFailWith` LengthErr
            "&1.5 2" `shouldFailWith` TypeErr
        it "replicate repeats each item by its count" $ do
            "2 0 1 replicate 10 20 30" `shouldEvalTo` "10 10 30"
            "2 replicate 1 2 3" `shouldEvalTo` "1 1 2 2 3 3"
            "1 2 replicate 10 20 30" `shouldFailWith` LengthErr
            "-1 replicate 1 2" `shouldFailWith` LengthErr
            "100000000 replicate 1" `shouldFailWith` LimitErr
            "1.5 replicate 1 2 3" `shouldFailWith` TypeErr
        it "outer applies a function across every pair, keeping atom rank" $ do
            "outer[*;1 2 3;4 5]" `shouldEvalTo` "(4 5;8 10;12 15)"
            "outer[+;1;2 3]" `shouldEvalTo` "3 4"
            "outer[+;1 2;3]" `shouldEvalTo` "4 5"
            "outer[+;1;2]" `shouldEvalTo` "3"
            "outer[+;1 2;3 4;5]" `shouldFailWith` RankErr
            "outer[1;2;3]" `shouldFailWith` TypeErr
        it "assert returns its argument or fails with assert" $ do
            "assert 1b" `shouldEvalTo` "1b"
            "assert 1 2 3" `shouldEvalTo` "1 2 3"
            "assert[\"all positive\"; 1 2 3]" `shouldEvalTo` "1 2 3"
            "assert 0" `shouldFailWith` AssertErr
            "assert 101b" `shouldFailWith` AssertErr
            "assert[\"bad\"; 0>1]" `shouldFailWith` AssertErr
        it "catch returns the fallback and restores the session on failure" $ do
            "catch[{x+1};2;0]" `shouldEvalTo` "3"
            "catch[{x+\"a\"};1;0]" `shouldEvalTo` "0"
            "catch[{assert 0};1;{\"caught\"}]" `shouldEvalTo` "\"caught\""
            "catch[{x+\"a\"};1;{(lower x) like \"type*\"}]" `shouldEvalTo` "1b"
            "catch[+;1;0]" `shouldEvalTo` "0"
            store <- sampleStore
            r <- runWith store ["catch[{inside: 5; assert 0};1;0]", "inside"]
            case r of
                Left e -> errKind e `shouldBe` NameErr
                Right v -> expectationFailure (T.unpack ("the caught assignment leaked: " <> renderValue v))
        it "combinators are first-class functions with both valences" $ do
            "atop[neg;{x+1}] 3" `shouldEvalTo` "-4"
            "(over[neg;{x*2}]) 3" `shouldEvalTo` "-6"
            "(before[{x*2};+]) 3" `shouldEvalTo` "9"
            "(after[{x-y};{x*2}]) 5" `shouldEvalTo` "-5"
            "(constant[5]) 3" `shouldEvalTo` "5"
            "(swap[*]) 4" `shouldEvalTo` "16"
            "(valences[{x+1};*]) 3" `shouldEvalTo` "4"
            "(atop[neg;{x+y}])[3;4]" `shouldEvalTo` "-7"
            "(over[+;{x*x}])[3;4]" `shouldEvalTo` "25"
            "(before[{x*2};+])[3;4]" `shouldEvalTo` "10"
            "(after[{x-y};{x*2}])[3;4]" `shouldEvalTo` "-5"
            "(constant[5])[1;2]" `shouldEvalTo` "5"
            "(swap[-])[3;5]" `shouldEvalTo` "2"
            "(valences[{x+1};*])[3;4]" `shouldEvalTo` "12"
            "(after[<;0])' 1 -1 2" `shouldEvalTo` "0b 1b 0b"
            "(atop[neg;over[+;{x*2}]])[1;2]" `shouldEvalTo` "-6"
            "outer[before[0;<];1 2;3 4]" `shouldEvalTo` "(1b 1b;1b 1b)"
        it "combinators treat data operands as constants" $ do
            "before[0;<] 3" `shouldEvalTo` "1b"
            "after[<;0] -1" `shouldEvalTo` "1b"
            "(atop[1;+])[2;3]" `shouldEvalTo` "1"
            "(over[+;2])[3;4]" `shouldEvalTo` "4"
            "(swap[5]) 2" `shouldEvalTo` "5"
            "(valences[0;+])[2;3]" `shouldEvalTo` "5"
        it "combinators report rank errors and propagate inner errors" $ do
            "atop[neg]" `shouldFailWith` RankErr
            "constant[]" `shouldFailWith` RankErr
            "(atop[neg;+])[1;2;3]" `shouldFailWith` RankErr
            "(atop[{x+\"a\"};{x+1}]) 3" `shouldFailWith` TypeErr
            "catch[{(atop[{x+\"a\"};{x+1}]) x};3;0]" `shouldEvalTo` "0"
        it "combinator values render readably" $ do
            forM_ ["atop[-;+]", "swap[-]", "constant[5]", "valences[-;+]"] $ \src ->
                run src >>= \case
                    Right v -> renderValue v `shouldBe` src
                    Left e -> expectationFailure (T.unpack (renderError e))
        it "combinator prelude words behave as their definitions" $ do
            "identity 5" `shouldEvalTo` "5"
            "left[1;2]" `shouldEvalTo` "1"
            "right[1;2]" `shouldEvalTo` "2"
            "left[1]" `shouldFailWith` RankErr
            "twice[{x*2};3]" `shouldEvalTo` "12"
            "twiceF[{x*2}] 3" `shouldEvalTo` "12"
            "(twiceF[{x+1}]) 5" `shouldEvalTo` "7"
        it "a valenced combinator is not treated as a function of one argument" $
            "(valences[0;+])/2 3 4" `shouldEvalTo` "9"
        it "choose selects a function or constant by an index" $ do
            "(choose[{[x] 0<x};(neg;identity)]) -3" `shouldEvalTo` "3"
            "(choose[{[x] 0<x};(neg;identity)]) 3" `shouldEvalTo` "3"
            "(choose[{[x] x mod 3};(identity;{x+10};{x+20})]) 5" `shouldEvalTo` "25"
            "(choose[{[x] x>0};(0;7)]) 5" `shouldEvalTo` "7"
            "(choose[{[x] x>0};(0;7)]) -5" `shouldEvalTo` "0"
            "(choose[{[x;y] x<y};({x-y};{x+y})])[2;5]" `shouldEvalTo` "7"
        it "choose rejects a missing option or a non-integer index" $ do
            "(choose[2;(identity;neg)]) 5" `shouldFailWith` LengthErr
            "(choose[-1;(identity;neg)]) 5" `shouldFailWith` LengthErr
            "(choose[1.5;(identity;neg)]) 5" `shouldFailWith` TypeErr
            "(choose[{[x] 0};neg]) 9" `shouldFailWith` TypeErr
            "choose[{x<0}]" `shouldFailWith` RankErr
        it "grad names the combinator that severed the exact chain" $ do
            store <- sampleStore
            let cases =
                    [ ("atop", "(atop[neg;{x+1}]) x")
                    , ("over", "(over[neg;{x*2}]) x")
                    , ("before", "(before[{x+1};+]) x")
                    , ("after", "(after[{x-y};{x*2}]) x")
                    , ("swap", "(swap[-]) x")
                    , ("valences", "(valences[neg;+]) x")
                    , ("constant", "(constant[3]) x")
                    , ("choose", "(choose[{x<0};(neg;identity)]) x")
                    ]
            forM_ cases $ \(name, body) -> do
                r <- runTextTraced store farDeadline baseEnv ("grad[{[x] " <> body <> "};3.0]")
                case r of
                    Left e -> expectationFailure (T.unpack (name <> ": " <> renderError e))
                    Right (_, _, _, notes) -> do
                        length notes `shouldBe` 1
                        let said = T.concat notes
                        said `shouldSatisfy` T.isInfixOf ("`" <> name <> "`")
                        said `shouldSatisfy` T.isInfixOf "nudging"
            r <- runTextTraced store farDeadline baseEnv "grad[{[x] (constant[x]) 3};2.0]"
            case r of
                Left e -> expectationFailure (T.unpack (renderError e))
                Right (_, _, _, notes) -> do
                    let said = T.concat notes
                    said `shouldSatisfy` T.isInfixOf "`constant`"
                    said `shouldSatisfy` T.isInfixOf "nudging"
            r2 <- runTextTraced store farDeadline baseEnv "grad[{[x] f: {[v] v+x}; (atop[f;{x+y}])[3;4]};3.0]"
            case r2 of
                Left e -> expectationFailure (T.unpack (renderError e))
                Right (_, _, _, notes) -> do
                    let said = T.concat notes
                    said `shouldSatisfy` T.isInfixOf "`atop`"
                    said `shouldSatisfy` T.isInfixOf "nudging"
        it "undo applies the explicit unary inverse table" $ do
            "undo[neg;5]" `shouldEvalTo` "-5"
            "undo[-;5]" `shouldEvalTo` "-5"
            "undo[%;2.0]" `shouldEvalTo` "0.5"
            "undo[exp;1.0]" `shouldEvalTo` "0.0"
            "undo[log;1.0]" `shouldEvalTo` "exp 1.0"
            "undo[sqrt;4.0]" `shouldEvalTo` "16.0"
            "undo[{x*x};3.0]" `shouldEvalTo` "sqrt 3.0"
            "undo[reverse;1 2 3]" `shouldEvalTo` "3 2 1"
            "undo[trans;trans ((1 2);(3 4))]" `shouldEvalTo` "((1 2);(3 4))"
            "undo[identity;5]" `shouldEvalTo` "5"
            "undo[exp;exp 2.0]" `shouldEvalTo` "2.0"
            "undo[log;log 2.0]" `shouldEvalTo` "2.0"
        it "undo refuses functions with no listed inverse" $ do
            "undo[abs;3]" `shouldFailWith` NyiErr
            "undo[{x+1};3]" `shouldFailWith` NyiErr
            "undo[5;3]" `shouldFailWith` TypeErr
            "undo[neg]" `shouldFailWith` RankErr
            "undo[neg;1;2]" `shouldFailWith` RankErr
        it "under is computational and works with one or two values" $ do
            "under[{x+1};{x*x};3.0]" `shouldEvalTo` "sqrt 10.0"
            "under[floor;{x*x};3.0]" `shouldEvalTo` "3.0"
            "under[neg;neg;5]" `shouldEvalTo` "-5"
            "under[+;{x*x};3;4]" `shouldEvalTo` "5.0"
            "under[+;neg;1;2]" `shouldEvalTo` "3"
            "under[sqrt;{x*x};4 9.0]" `shouldEvalTo` "sqrt 4 9.0"
            "under[+;abs;3]" `shouldFailWith` NyiErr
            "under[+;{x+1};3]" `shouldFailWith` NyiErr
            "under[5;{x*x};3]" `shouldFailWith` TypeErr
            "under[+;{x*x}]" `shouldFailWith` RankErr
        it "undo covers fixed rotations, translations, scalings and fixed-base logs" $ do
            "undo[before[2;rotate]; 2 rotate 1 2 3 4]" `shouldEvalTo` "1 2 3 4"
            "undo[before[-1;rotate]; before[-1;rotate] 1 2 3 4]" `shouldEvalTo` "1 2 3 4"
            "undo[before[2;+]; 7]" `shouldEvalTo` "5"
            "undo[after[+;2]; 7]" `shouldEvalTo` "5"
            "undo[before[2;*]; 10]" `shouldEvalTo` "5.0"
            "undo[after[*;2]; 10]" `shouldEvalTo` "5.0"
            "undo[before[2;xexp]; 32.0]" `shouldEvalTo` "5.0"
            "undo[before[2;xlog]; 3.0]" `shouldEvalTo` "8.0"
            "undo[before[0;*]; 0]" `shouldFailWith` NyiErr
            "undo[before[1;xexp]; 2]" `shouldFailWith` NyiErr
            "undo[before[2;#]; 1 2 3]" `shouldFailWith` NyiErr
        it "structural under edits selected items, masks and slices" $ do
            "under[{x*10}; first; 1 2 3]" `shouldEvalTo` "10 2 3"
            "under[{x*10}; @; 1 2 3]" `shouldEvalTo` "10 2 3"
            "under[{x*10}; last; 1 2 3]" `shouldEvalTo` "1 2 30"
            "under[{x+5}; after[@;1]; 10 20 30]" `shouldEvalTo` "10 25 30"
            "under[{x*10}; after[@; &101b]; 10 20 30]" `shouldEvalTo` "100 20 300"
            "under[neg; after[@; 0 2]; 1 2 3 4]" `shouldEvalTo` "-1 2 -3 4"
            "under[{x}; after[@; til 0]; 1 2 3]" `shouldEvalTo` "1 2 3"
            "under[{x*2}; before[2;#]; 1 2 3 4]" `shouldEvalTo` "2 4 3 4"
            "under[{x*2}; before[-1;#]; 1 2 3 4]" `shouldEvalTo` "1 2 3 8"
            "under[{x*2}; before[2;_]; 1 2 3 4]" `shouldEvalTo` "1 2 6 8"
            "under[{x*2}; before[-2;_]; 1 2 3 4]" `shouldEvalTo` "2 4 3 4"
            "under[{x*2}; before[2;#]; (1 2;3 4;5 6)]" `shouldEvalTo` "(2 4;6 8;5 6)"
        it "structural under edits table columns and rows with shape checks" $ do
            let t = "t: flip (\"a\";\"b\")!(1 2 3;10 20 30); "
            (t <> "under[{x*10}; after[@;\"b\"]; t] ~ flip (\"a\";\"b\")!(1 2 3;100 200 300)") `shouldEvalTo` "1b"
            (t <> "under[{x}; after[@;1]; t] ~ t") `shouldEvalTo` "1b"
            (t <> "under[reverse; after[@;1 2]; t] ~ flip (\"a\";\"b\")!(1 3 2;10 30 20)") `shouldEvalTo` "1b"
            (t <> "under[{x,0}; after[@;\"a\"]; t]") `shouldFailWith` LengthErr
            (t <> "under[{x>1}; after[@;\"a\"]; t]") `shouldFailWith` TypeErr
            (t <> "under[{x}; after[@;\"nope\"]; t]") `shouldFailWith` NameErr
        it "structural under rejects ambiguous or mismatched placements" $ do
            "under[{x,x}; first; 1 2 3]" `shouldFailWith` TypeErr
            "under[{x>2}; before[2;#]; 1 2 3]" `shouldFailWith` TypeErr
            "under[{x}; after[@;5]; 1 2 3]" `shouldFailWith` LengthErr
            "under[{x}; after[@;0 0]; 1 2 3]" `shouldFailWith` LengthErr
            "under[{x*2}; before[4;#]; 1 2 3]" `shouldFailWith` LengthErr
            "under[{x}; first; 5]" `shouldFailWith` TypeErr
            "under[{x}; first; ()]" `shouldFailWith` LengthErr
        it "grad names undo and under when their duals sever" $ do
            store <- sampleStore
            let cases =
                    [ ("undo", "grad[{[x] undo[neg;x]};3.0]")
                    , ("under", "grad[{[x] under[{x+2};neg;x]};3.0]")
                    , ("under", "grad[{[x] (under[neg; first; (x;2)])@0};3.0]")
                    ]
            forM_ cases $ \(name, src) -> do
                r <- runTextTraced store farDeadline baseEnv src
                case r of
                    Left e -> expectationFailure (T.unpack (name <> ": " <> renderError e))
                    Right (_, _, _, notes) -> do
                        length notes `shouldBe` 1
                        let said = T.concat notes
                        said `shouldSatisfy` T.isInfixOf ("`" <> name <> "`")
                        said `shouldSatisfy` T.isInfixOf "nudging"
        it "cells applies a function to each major cell of vectors, lists and tables" $ do
            "cells[{x*2}] 1 2 3" `shouldEvalTo` "2 4 6"
            "cells[sum] (1 2 3;4 5 6)" `shouldEvalTo` "6 15"
            "cells[count] (1 2 3;4;5 6)" `shouldEvalTo` "3 1 2"
            "t: flip (\"a\";\"b\")!(1 2;10 20); cells[{x@\"a\"}] t" `shouldEvalTo` "1 2"
            "t: flip (\"a\";\"b\")!(1 2;10 20); cells[{[r] (r@\"a\")+(r@\"b\")}] t" `shouldEvalTo` "11 22"
            "cells[5] 1 2 3" `shouldEvalTo` "5 5 5"
            "cells[sum] ()" `shouldEvalTo` "()"
        it "cells rejects atoms, dictionaries and extra arguments" $ do
            "cells[sum] 5" `shouldFailWith` TypeErr
            "cells[sum] 1 2!3 4" `shouldFailWith` TypeErr
            "cells[]" `shouldFailWith` RankErr
            "cells[sum;1 2]" `shouldFailWith` RankErr
            "(cells[sum])[1 2;3 4]" `shouldFailWith` RankErr
        it "atdepth applies a function at a chosen nesting level" $ do
            "atdepth[0;count;(1 2;3 4)]" `shouldEvalTo` "2"
            "atdepth[1;{x*2};1 2 3]" `shouldEvalTo` "2 4 6"
            "atdepth[1;sum;(1 2 3;4 5 6)]" `shouldEvalTo` "6 15"
            "atdepth[2;{x*10};(1 2;3 4)]" `shouldEvalTo` "(10 20;30 40)"
            "atdepth[2;{x*10};(1 2;3)]" `shouldEvalTo` "(10 20;3)"
            "atdepth[3;{x*10};(1 2;3 4)]" `shouldEvalTo` "(1 2;3 4)"
            "atdepth[1;{x*10};5]" `shouldEvalTo` "5"
            "atdepth[1;sum;()]" `shouldEvalTo` "()"
            "atdepth[1;5;1 2 3]" `shouldEvalTo` "5 5 5"
        it "atdepth traverses dictionary values but refuses tables below depth zero" $ do
            "d: (\"a\";\"b\")!(1 2;3 4); atdepth[1;{x*10};d] ~ (\"a\";\"b\")!(10 20;30 40)" `shouldEvalTo` "1b"
            "t: flip (\"a\";\"b\")!(1 2;3 4); atdepth[0;count;t]" `shouldEvalTo` "2"
            "t: flip (\"a\";\"b\")!(1 2;3 4); atdepth[1;{x};t]" `shouldFailWith` TypeErr
        it "atdepth rejects bad depths, argument counts and inner errors" $ do
            "atdepth[-1;{x};1 2]" `shouldFailWith` LengthErr
            "atdepth[1.5;{x};1 2]" `shouldFailWith` TypeErr
            "atdepth[1;{x};1 2;3 4]" `shouldFailWith` RankErr
            "atdepth[1;{x+1};(1;\"a\")]" `shouldFailWith` TypeErr
        it "grad names cells when its dual severs" $ do
            store <- sampleStore
            r <- runTextTraced store farDeadline baseEnv "grad[{[x] sum (cells[sum]) x};1.0 2.0]"
            case r of
                Left e -> expectationFailure (T.unpack (renderError e))
                Right (_, _, _, notes) -> do
                    length notes `shouldBe` 1
                    let said = T.concat notes
                    said `shouldSatisfy` T.isInfixOf "`cells`"
                    said `shouldSatisfy` T.isInfixOf "nudging"
        it "grad names atdepth when its dual severs" $ do
            store <- sampleStore
            r <- runTextTraced store farDeadline baseEnv "grad[{[x] sum atdepth[1;{x*2};x]};1.0 2.0]"
            case r of
                Left e -> expectationFailure (T.unpack (renderError e))
                Right (_, _, _, notes) -> do
                    length notes `shouldBe` 1
                    let said = T.concat notes
                    said `shouldSatisfy` T.isInfixOf "`atdepth`"
                    said `shouldSatisfy` T.isInfixOf "nudging"
        it "a two-body lambda works monadically and dyadically" $ do
            "f: {x+1 || x-y}; f 3" `shouldEvalTo` "4"
            "f: {x+1 || x-y}; f[3;5]" `shouldEvalTo` "-2"
            "g: {[x] x*2 || [w;x] w-x}; g 4" `shouldEvalTo` "8"
            "g: {[x] x*2 || [w;x] w-x}; g[3;5]" `shouldEvalTo` "-2"
            "h: {x+1; x*2 || [w;x] w-x; w+x}; h 3" `shouldEvalTo` "6"
            "h: {x+1; x*2 || [w;x] w-x; w+x}; h[3;5]" `shouldEvalTo` "8"
        it "the two-body lambda is valences and composes like it" $ do
            "({x+1 || x-y}) 3" `shouldEvalTo` "4"
            "valences[{x+1};{x-y}][3;5]" `shouldEvalTo` "-2"
            "({x+1 || x*y})/1 2 3" `shouldEvalTo` "6"
            "(choose[{[x] 0>x};({x+1 || [w;x] w*2};neg)]) 3" `shouldEvalTo` "4"
            "(choose[{[x] 0>x};({x+1 || [w;x] w*2};neg)]) -3" `shouldEvalTo` "3"
        it "grad severs valences from a two-body lambda and still nudges its slope" $ do
            store <- sampleStore
            r <- runTextTraced store farDeadline baseEnv "grad[{[x] x*x || [x;y] x*y};3.0]"
            case r of
                Left e -> expectationFailure (T.unpack (renderError e))
                Right (v, _, _, notes) -> do
                    matchValue v (VFloat 6.0) `shouldBe` True
                    length notes `shouldBe` 1
                    let said = T.concat notes
                    said `shouldSatisfy` T.isInfixOf "`valences`"
                    said `shouldSatisfy` T.isInfixOf "nudging"
        it "dates and times" $ do
            "2026.01.05+1" `shouldEvalTo` "2026.01.06"
            "2026.01.09-2026.01.05" `shouldEvalTo` "4"
            "2026.01.05<2026.01.06" `shouldEvalTo` "1b"

    describe "review fixes" $ do
        it "matches a pattern with many stars without backtracking forever" $ do
            r <- timeout 2000000 (run "\"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\" like \"*a*a*a*a*a*a*a*a*a*a*a*a*a*a*a*a*b\"")
            fmap (fmap renderValue) r `shouldBe` Just (Right "0b")
        it "still matches patterns correctly" $ do
            "\"abc\" like \"*b*\"" `shouldEvalTo` "1b"
            "\"abc\" like \"a?c\"" `shouldEvalTo` "1b"
            "\"abc\" like \"a*d\"" `shouldEvalTo` "0b"
            "\"ab\" like \"a*b*\"" `shouldEvalTo` "1b"
            "\"abcbc\" like \"*bc\"" `shouldEvalTo` "1b"
        it "finds several items at once, and never finds a null" $ do
            "1 2 3?2 9" `shouldEvalTo` "1 3"
            "(\"a\";\"b\")?\"b\"" `shouldEvalTo` "1"
            "1 0N?0N" `shouldEvalTo` "2"
        it "in over no items gives no booleans, not a list" $
            "(0#1 2) in 1 2" `shouldEvalTo` "0#0b"
        it "refuses to join past the vector limit" $
            "{x,x+0*y}/til 40" `shouldFailWith` LimitErr
        it "deltas of dates gives days, with nothing before the first" $
            "deltas 2026.01.05 2026.01.07" `shouldEvalTo` "0N 2"
        it "refuses to rebind a word of the language" $ do
            "sum: 1 2 3" `shouldFailWith` NameErr
            "til: 2" `shouldFailWith` NameErr
            "tables: 2" `shouldFailWith` NameErr
            givenThat ["mine: 2"] "mine+1" "3"
        it "keeps large integers exact in moving windows" $ do
            "2 msum 9007199254740992 1" `shouldEvalTo` "9007199254740992 9007199254740993"
            "2 mmin 9007199254740993 9007199254740994" `shouldEvalTo` "9007199254740993 9007199254740993"
            "2 mmax 9007199254740992 9007199254740993" `shouldEvalTo` "9007199254740992 9007199254740993"
        it "skips nulls in floating-point moving windows" $ do
            "2 msum 1.0 0n 3.0" `shouldEvalTo` "1.0 1.0 3.0"
            "2 mavg 1.0 0n 3.0" `shouldEvalTo` "1.0 1.0 3.0"
            "2 mmax 2.0 0n 1.0" `shouldEvalTo` "2.0 2.0 1.0"
            "2 mmin 2.0 0n 1.0" `shouldEvalTo` "2.0 2.0 1.0"
        it "the slow each loop honours the deadline" $ do
            store <- sampleStore
            r <- runText store (Deadline (UTCTime (fromGregorian 2000 1 1) 0)) baseEnv "{1}'1 2 3"
            void r `shouldSatisfy` either ((== LimitErr) . errKind) (const False)
        it "outer honours the deadline in every branch" $ do
            store <- sampleStore
            let past = Deadline (UTCTime (fromGregorian 2000 1 1) 0)
            forM_ ["outer[{x+y};1;1 2 3]", "outer[{x+y};1 2;1]", "outer[{x+y};1 2;3 4]"] $ \src -> do
                r <- runText store past baseEnv src
                void r `shouldSatisfy` either ((== LimitErr) . errKind) (const False)

    describe "random numbers and maths" $ do
        it "rand gives that many numbers from zero up to one" $ do
            "count rand 5" `shouldEvalTo` "5"
            "{(&/x>=0)&&/x<1} rand 1000" `shouldEvalTo` "1b"
        it "the same seed gives the same numbers, another seed gives others" $ do
            "rand[7;3]~rand[7;3]" `shouldEvalTo` "1b"
            "rand[7;3]~rand[8;3]" `shouldEvalTo` "0b"
            "(rand 3)~rand[1;3]" `shouldEvalTo` "1b"
        it "a random walk is the running total of steps" $
            "count sums rand[7;500]-0.5" `shouldEvalTo` "500"
        it "picks in proportion to score, and never what scores nothing" $ do
            -- cumulative shares of the scores 1, 3 and 9 are 1/13, 4/13 and 1
            givenThat ["picks: {+/x>0.0769 0.3077}'rand[4;13000]"] "{((x@0)<x@1)&(x@1)<x@2} count'(group picks)@0 1 2" "1b"
            givenThat ["picks: {+/x>0.0769 0.3077}'rand[4;13000]"] "900<count (group picks)@0" "1b"
            "distinct {+/x>0 0.0 1}'rand[4;1000]" `shouldEvalTo` ",2"
        it "refuses more numbers than a vector may hold" $
            "rand 100000000" `shouldFailWith` LimitErr
        it "gauss gives that many standard normals, the same every time" $ do
            "count gauss 7" `shouldEvalTo` "7"
            "(gauss 3)~gauss 3" `shouldEvalTo` "1b"
        it "gauss sits on zero with spread one" $
            "(0.1>abs avg gauss 100000)&(0.02>abs (dev gauss 100000)-1)" `shouldEvalTo` "1b"
        it "maths words work on whole vectors" $ do
            "sin 0" `shouldEvalTo` "0.0"
            "cos 0" `shouldEvalTo` "1.0"
            "sqrt 9 16" `shouldEvalTo` "3 4.0"
            "exp 0" `shouldEvalTo` "1.0"
            "log 1" `shouldEvalTo` "0.0"
            "abs -3 2" `shouldEvalTo` "3 2"
            "null sqrt -1" `shouldEvalTo` "1b"
        it "the trig words map over a vector item by item" $ do
            "tanh 0 0.5 1.0" `shouldEvalTo` "0 0.46211715726000974 0.7615941559557649"
            "tan 0 0.7853981633974483" `shouldEvalTo` "0 1.0"
            "asin 0 0.5" `shouldEvalTo` "0 0.5235987755982989"
            "acos 1.0" `shouldEvalTo` "0.0"
            "atan 0 1.0" `shouldEvalTo` "0 0.7853981633974483"
            "sinh 0 1.0" `shouldEvalTo` "0 1.1752011936438014"
            "cosh 0 1.0" `shouldEvalTo` "1 1.5430806348152437"
            "null acos 2.0" `shouldEvalTo` "1b"
        it "the trig words carry the chain exactly" $ do
            "0.0000001>abs (grad[{tanh x};0.5])-1-tanh[0.5]*tanh[0.5]" `shouldEvalTo` "1b"
            "0.0000001>abs (grad[{sinh x};1.0])-cosh 1.0" `shouldEvalTo` "1b"
            "0.0000001>abs (grad[{atan x};1.0])-0.5" `shouldEvalTo` "1b"
            "0.0000001>abs (grad[{asin x};0.5])-(1%sqrt 0.75)" `shouldEvalTo` "1b"

    describe "text" $ do
        it "vs splits and sv joins, as in q" $ do
            "\",\" vs \"a,b,c\"" `shouldEvalTo` "(\"a\";\"b\";\"c\")"
            "\"-\" sv (\"a\";\"b\";\"c\")" `shouldEvalTo` "\"a-b-c\""
            "\"\" vs \"abc\"" `shouldEvalTo` "(\"a\";\"b\";\"c\")"
            "\"\" sv \"\" vs \"hello\"" `shouldEvalTo` "\"hello\""
            "count \"\" vs \"\"" `shouldEvalTo` "0"
        it "ord and chr go between characters and their codes" $ do
            "ord \"\" vs \"AZ\"" `shouldEvalTo` "65 90"
            "\"\" sv chr 72 105" `shouldEvalTo` "\"Hi\""
            "ord \"A\"" `shouldEvalTo` "65"
            "null ord \"\"" `shouldEvalTo` "1b"
        it "upper and lower" $ do
            "upper \"Hello\"" `shouldEvalTo` "\"HELLO\""
            "lower (\"Ab\";\"CD\")" `shouldEvalTo` "(\"ab\";\"cd\")"
        it "value gives a dictionary's values" $ "value 1 2!3 4" `shouldEvalTo` "3 4"
        let caesar = "caesar: {\"\" sv chr 65+(y+(ord \"\" vs x)-65) mod 26}"
            vig = "vig: {\"\" sv chr 65+(((ord \"\" vs x)-65)+(count \"\" vs x)#(ord \"\" vs y)-65) mod 26}"
        it "a Caesar cipher shifts every letter, and shifting back undoes it" $ do
            givenThat [caesar] "caesar[\"HELLO\";3]" "\"KHOOR\""
            givenThat [caesar] "caesar[caesar[\"HELLO\";3];23]" "\"HELLO\""
            givenThat [caesar] "caesar[\"URYYBJBEYQ\";13]" "\"HELLOWORLD\""
        it "trying all 26 shifts finds the plain text" $
            givenThat [caesar] "\"HELLO\" in {caesar[\"KHOOR\";x]}'til 26" "1b"
        it "a Vigenere cipher shifts by a repeating key" $
            givenThat [vig] "vig[\"ATTACKATDAWN\";\"LEMON\"]" "\"LXFOPVEFRNHR\""
        it "counts letters, the first step in solving a cryptogram" $
            "(select n: count c by c from flip (,\"c\")!,\"\" vs \"HELLO\")@\"n\"" `shouldEvalTo` "1 1 2 1"

    describe "functions with names and steps" $ do
        it "takes named parameters, as in q" $ do
            "{[a;b] a+b}[1;2]" `shouldEvalTo` "3"
            "{[price;size] (sum price*size)%sum size}[10 20.0;1 3]" `shouldEvalTo` "17.5"
        it "runs several statements and gives the last" $ do
            "{a: x*2; a+1} 5" `shouldEvalTo` "11"
            "{[v] m: avg v; d: v-m; sqrt avg d*d} 2 4 4 4 5 5 7 9" `shouldEvalTo` "2.0"
        it "keeps a function's own names to itself" $ do
            store <- sampleStore
            r <- runWith store ["f: {tmp: x*2; tmp}", "f 3", "tmp"]
            void r `shouldSatisfy` either ((== NameErr) . errKind) (const False)
        it "an inner function sees the names of the one calling it" $
            givenThat ["pick: {[scores;n] c: sums scores%sum scores; count'group {+/x>c}'rand[4;n]}"] "{((x@0)<x@1)&(x@1)<x@2} (pick[1 3 9;13000])@0 1 2" "1b"
        it "several statements on one line" $ do
            "a: 1; a+1" `shouldEvalTo` "2"
            givenThat ["sq: {x*x}; cube: {x*sq x}"] "cube 3" "27"

    describe "steps" $ do
        let stepsOf src = do
                store <- sampleStore
                r <- runTextSteps store farDeadline baseEnv src
                pure (either (const []) (\(_, _, ss) -> [(t, renderValue v) | (t, v) <- ss]) r)
        it "lists each application in the order it happened, right to left" $
            stepsOf "2*3+4" >>= (`shouldBe` [("3 + 4", "7"), ("2 * 3 + 4", "14")])
        it "shows a Caesar cipher being worked out" $ do
            ss <- stepsOf "\"\" sv chr 65+(3+(ord \"\" vs \"HI\")-65) mod 26"
            map snd ss `shouldBe` ["\"H\" \"I\"", "72 73", "7 8", "10 11", "10 11", "75 76", "\"K\" \"L\"", "\"KL\""]
        it "does not list what happens inside a function or a query" $ do
            inFunction <- stepsOf "{x*x+1} 3"
            length inFunction `shouldBe` 1
            inQuery <- stepsOf "count select sum size by sym from t where size>1"
            length inQuery `shouldBe` 1
        it "names each step's rule and its span in the source" $ do
            store <- sampleStore
            Right (_, _, steps, _) <- runTextTraced store farDeadline baseEnv "2*3+4"
            map stText steps `shouldBe` ["3 + 4", "2 * 3 + 4"]
            map stSpan steps `shouldBe` [Just (2, 5), Just (0, 5)]
            map stRule steps `shouldBe` ["dyad + on two atoms, right side first", "dyad * on two atoms, right side first"]
            map stSource steps `shouldBe` ["2*3+4", "2*3+4"]
        it "explains scalar extension, a whole right side, folds, scans and each" $ do
            let rulesOf src = do
                    store <- sampleStore
                    runTextTraced store farDeadline baseEnv src >>= \case
                        Left e -> expectationFailure (T.unpack (renderError e)) >> pure []
                        Right (_, _, ss, _) -> pure (map stRule ss)
            rulesOf "1 2 3+10" >>= (`shouldBe` ["scalar extension: one atom meets every item"])
            rulesOf "avg 1 2 3" >>= (`shouldBe` ["monadic avg takes its whole right side"])
            fold <- rulesOf "+/1 2 3"
            case fold of
                (r : _) -> r `shouldSatisfy` T.isInfixOf "fold +/"
                [] -> expectationFailure "the fold had no step"
            scan <- rulesOf "+\\1 2 3"
            case scan of
                (r : _) -> r `shouldSatisfy` T.isInfixOf "scan +\\"
                [] -> expectationFailure "the scan had no step"
            each <- rulesOf "{x*x}'1 2 3"
            case each of
                (r : _) -> r `shouldSatisfy` T.isPrefixOf "each "
                [] -> expectationFailure "the each had no step"

    describe "harmony" $ do
        it "xexp raises to a power, as in q" $ do
            "2 xexp 10" `shouldEvalTo` "1024.0"
            "1.5 xexp 0 1 2" `shouldEvalTo` "1 1.5 2.25"
            "null -8 xexp 0.5" `shouldEvalTo` "1b"
        it "neighbouring harmonics are an octave, a fifth and a fourth apart" $
            givenThat ["h: 110*1+til 4"] "(1_h)%-1_h" "2 1.5,4%3"
        it "seven stacked fifths folded into one octave make the major scale" $
            givenThat ["r: 1.5 xexp -1+til 7"] "asc r%2 xexp _(log r)%log 2" "1 1.125 1.265625,(4%3),1.5 1.6875 1.8984375"
        it "twelve fifths overshoot seven octaves by the Pythagorean comma" $
            "(1.5 xexp 12)%2 xexp 7" `shouldEvalTo` "531441%524288"
        it "xlog is the logarithm to a base, as in q: in base 2 an octave is 1" $ do
            "2 xlog 8" `shouldEvalTo` "3.0"
            "2 xlog 2 4%1 1" `shouldEvalTo` "1 2.0"
            "null 2 xlog 0" `shouldEvalTo` "1b"
        it "in log base 2, folding into the octave is dropping the whole part" $
            givenThat ["r: 1.5 xexp -1+til 7"] "2 xexp {asc x-_x} 2 xlog r" "asc r%2 xexp _(log r)%log 2"
        it "the comma is about 23.46 cents" $
            "_100*1200*2 xlog (1.5 xexp 12)%2 xexp 7" `shouldEvalTo` "2346"
        it "the Lambdoma holds every ratio m over n, and its diagonal is one note" $ do
            givenThat ["lam: {n: 1+til x; {n%x}'n} 4"] "lam@1" "0.5 1 1.5 2"
            givenThat ["lam: {n: 1+til x; {n%x}'n} 4"] "{x@til 4}'lam" "lam"
            givenThat ["tone: {n: 1+til x; {v: 2 xlog n%x; v-_v}'n} 4"] "{(tone@x)@x}'til 4" "0 0 0 0.0"
            "(count'group (,/{n: 1+til x; {n%x}'n} 4))@1.0" `shouldEvalTo` "4"
        it "two notes add up to one wave" $
            "count {(sin x)+sin 1.5*x} 6.2832*(til 400)%100" `shouldEvalTo` "400"

    describe "repeating a function" $ do
        it "a number of times" $ do
            "{x*2}/[5;1]" `shouldEvalTo` "32"
            "{x*2}\\[3;1]" `shouldEvalTo` "1 2 4 8"
        it "while a test holds" $ do
            "{x*2}/[{x<100};1]" `shouldEvalTo` "128"
            "{x*2}\\[{x<10};1]" `shouldEvalTo` "1 2 4 8 16"
        it "until the answer stops changing" $ do
            "{(x+2%x)%2}/ 1.0" `shouldEvalTo` "sqrt 2"
            "first {(x+2%x)%2}\\ 1.0" `shouldEvalTo` "1.0"
        it "still folds a list when the function takes two" $ do
            "{x+y}/1 2 3" `shouldEvalTo` "6"
            "{x+y}/[10;1 2 3]" `shouldEvalTo` "16"
            "{x+y}\\[10;1 2 3]" `shouldEvalTo` "11 13 16"
        it "gives up on a function that never settles" $
            "{x+1}/ 0" `shouldFailWith` LimitErr
        it "chooses between two values, item by item, as q's ?[test;a;b]" $ do
            "?[1b;10;20]" `shouldEvalTo` "10"
            "?[101b;1 2 3;10 20 30]" `shouldEvalTo` "1 20 3"
            "?[1 5 3>2;0;1 5 3]" `shouldEvalTo` "1 0 0"
            "?[0b;1 2;3 4]" `shouldEvalTo` "3 4"
        it "finds a root by halving an interval" $
            "avg {m: avg x; ?[2>m*m; m,x@1; (x@0),m]}/[40;1 2.0]" `shouldEvalTo` "sqrt 2"
        it "estimates pi by throwing points at a square" $
            "{(x>3.1)&x<3.2} 4*avg 1>+/{x*x}'(rand[1;100000];rand[2;100000])" `shouldEvalTo` "1b"
        it "spends until the budget runs out, a step at a time" $ do
            "last {?[x<20;x+2.5*y<0.35;x]}\\[0;rand[9;300]]" `shouldEvalTo` "20.0"
            "count {?[x<20;x+2.5*y<0.35;x]}\\[0;rand[9;300]]" `shouldEvalTo` "300"
        it "walks a small decision tree a level at a time" $
            givenThat ["f: 0 1 1", "th: 3 1 2.0", "lo: 1 3 5", "hi: 2 4 6", "r: 4 1.5"] "{?[(r@f@x)>th@x; hi@x; lo@x]}/[2;0]" "5"

    describe "nulls" $ do
        it "any comparison with a null is false" $ do
            "0N<5" `shouldEvalTo` "0b"
            "0N=0N" `shouldEvalTo` "0b"
            "0N<>5" `shouldEvalTo` "0b"
        it "aggregates skip nulls" $ do
            "avg 1 0N 3" `shouldEvalTo` "2.0"
            "sum 1 0N 3" `shouldEvalTo` "4"
            "max 1 0N 3" `shouldEvalTo` "3"
        it "arithmetic with a null is null" $ "null 1+0N" `shouldEvalTo` "1b"

    describe "empty inputs" $ do
        it "avg of nothing is null" $ "null avg til 0" `shouldEvalTo` "1b"
        it "first of nothing is null" $ "null first til 0" `shouldEvalTo` "1b"
        it "sum of nothing is zero" $ "sum til 0" `shouldEvalTo` "0"
        it "max of nothing is null" $ "null max 0#1.5" `shouldEvalTo` "1b"
        it "dividing by zero is null" $ "null 1%0" `shouldEvalTo` "1b"
        it "whole-number division by zero is null" $ "null 1 div 0" `shouldEvalTo` "1b"

    describe "tables as values" $ do
        let t = ["t2: flip (\"k\";\"v\")!(\"a\" \"b\" \"c\";3 1 2)"]
        it "flip makes a table from a dictionary of columns" $ givenThat t "cols t2" "(\"k\";\"v\")"
        it "value gives a table's columns, trans turns them into rows" $ givenThat t "first trans value t2" "(\"a\";3)"
        it "count is the number of rows" $ givenThat t "count t2" "3"
        it "a column by name" $ givenThat t "t2@\"v\"" "3 1 2"
        it "xdesc sorts by a column" $ givenThat t "(\"v\" xdesc t2)@\"k\"" "(\"a\";\"c\";\"b\")"
        it "take keeps the first rows" $ givenThat t "(2#t2)@\"v\"" "3 1"
        it "rotate turns a table's rows" $ givenThat t "(1 rotate t2)@\"v\"" "1 2 3"
        it "replicate repeats a table's rows by the same counts" $
            givenThat t "(2 0 1 replicate t2)@\"v\"" "3 3 2"
        it "lj fills nulls where there is no match" $
            givenThat (t <> ["r: flip (\"k\";\"w\")!(\"a\" \"c\";10 30)"]) "null (t2 lj r)@\"w\"" "010b"
        it "lj refuses a repeated key on the right" $ do
            store <- sampleStore
            r <- runWith store (t <> ["r: flip (\"k\";\"w\")!(\"a\" \"a\";10 30)", "t2 lj r"])
            void r `shouldSatisfy` either ((== LengthErr) . errKind) (const False)
        it "a stored table is found by name" $ "count t" `shouldEvalTo` "5"

    describe "errors" $ do
        it "length" $ "1 2 3+1 2" `shouldFailWith` LengthErr
        it "type" $ "1+\"a\"" `shouldFailWith` TypeErr
        it "name" $ "nosuch+1" `shouldFailWith` NameErr
        it "limit" $ "til 100000000" `shouldFailWith` LimitErr
        it "rank" $ "{x+y}[1]" `shouldFailWith` RankErr
        it "names the kind and the verb" $ do
            r <- run "1 2 3+1 2"
            void r `shouldBe` Left (EvalError LengthErr "+: 3 against 2" Nothing)
        it "a deadline in the past stops the evaluation" $ do
            store <- sampleStore
            r <- runText store (Deadline (UTCTime (fromGregorian 2000 1 1) 0)) baseEnv "1+1"
            void r `shouldSatisfy` either ((== LimitErr) . errKind) (const False)
        it "a failed assignment leaves the name unbound" $ do
            store <- sampleStore
            r <- runWith store ["q: 1+\"a\""]
            void r `shouldSatisfy` either (const True) (const False)
            "q" `shouldFailWith` NameErr

    describe "laws" $ do
        let ints = Gen.list (Range.linear 2 30) (Gen.int (Range.linear (-100) 100))
            holds law xs = do
                store <- evalIO sampleStore
                r <- evalIO (runWith store ["x: " <> T.unwords (map (T.pack . show) xs), law])
                case r of
                    Right (VBool True) -> success
                    other -> annotateShow (fmap renderValue other) >> failure
        it "reverse twice is the identity" $ hedgehog $ forAll ints >>= holds "(reverse reverse x)~x"
        it "sum is the fold of +" $ hedgehog $ forAll ints >>= holds "(sum x)~+/x"
        it "indexing by the grade sorts" $ hedgehog $ forAll ints >>= holds "(x@iasc x)~asc x"
        it "sums is the scan of +" $ hedgehog $ forAll ints >>= holds "(sums x)~+\\x"
        it "subtracting is adding the negation" $ hedgehog $ forAll ints >>= holds "(x-1)~x+-1"
        it "each over a column agrees with the columnar form" $ hedgehog $ forAll ints >>= holds "({2*x}'x)~(2*x)"
        it "a body that reaches for one place still works item by item" $ hedgehog $ forAll ints >>= holds "({(x@0)+x}'x)~(x+x)"
