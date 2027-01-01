module ParseSpec (spec) where

import Array.Error
import Array.Parse
import Array.Syntax (sourceNumberSpans, sourceNumbers)
import Array.Value
import Control.Monad (void)
import Data.Text (Text)
import Data.Vector.Unboxed qualified as U
import Test.Hspec

lit :: Integer -> Expr
lit = ELit . VInt . fromInteger

v :: Text -> Expr
v = EVar

parses :: Text -> Expr -> Expectation
parses src want = parseExpr src `shouldBe` Right want

failsAt :: Text -> Int -> Expectation
failsAt src pos = case parseExpr src of
    Left e -> (errKind e, errPos e) `shouldBe` (ParseErr, Just pos)
    Right e -> expectationFailure ("parsed as " <> show e)

spec :: Spec
spec = do
    it "reads right to left with no precedence" $
        "2*3+4" `parses` EDyad (lit 2) (v "*") (EDyad (lit 3) (v "+") (lit 4))
    it "parentheses group" $
        "(2*3)+4" `parses` EDyad (EDyad (lit 2) (v "*") (lit 3)) (v "+") (lit 4)
    it "numbers side by side are one vector" $
        "1 2 3" `parses` ELit (VVec (CInt (U.fromList [1, 2, 3])))
    it "any whitespace separates the items of a literal vector" $
        "1\t2\t3" `parses` ELit (VVec (CInt (U.fromList [1, 2, 3])))
    it "newlines are whitespace inside a parenthesized expression" $
        "(\n (1 2 3);\n (4 5 6)\n)+10"
            `parses` EDyad
                ( EVecLit
                    [ ELit (VVec (CInt (U.fromList [1, 2, 3])))
                    , ELit (VVec (CInt (U.fromList [4, 5, 6])))
                    ]
                )
                (v "+")
                (lit 10)
    it "a verb first is monadic" $
        "#1 2 3" `parses` EMonad (v "#") (ELit (VVec (CInt (U.fromList [1, 2, 3]))))
    it "a verb under an adverb" $
        "+/1 2 3" `parses` EMonad (EAdverb Over (v "+")) (ELit (VVec (CInt (U.fromList [1, 2, 3]))))
    it "a word applies to everything on its right" $
        "sum price*size" `parses` EMonad (v "sum") (EDyad (v "price") (v "*") (v "size"))
    it "dyadic words sit between nouns" $
        "year div 10" `parses` EDyad (v "year") (v "div") (lit 10)
    it "an adverbed word before a noun applies monadically" $
        "count'group x" `parses` EMonad (EAdverb Each (v "count")) (EMonad (v "group") (v "x"))
    it "lambdas take their parameters from use" $ do
        "{x*x} 3" `parses` EMonad (ELambda ["x"] (EDyad (v "x") (v "*") (v "x"))) (lit 3)
        "{x+y}[1;2]" `parses` ECall (ELambda ["x", "y"] (EDyad (v "x") (v "+") (v "y"))) [lit 1, lit 2]
    it "a lambda's parameters do not come from a query's column names" $
        "{select y from t}" `parses` ELambda ["x"] (EQuery (Query Select [(Nothing, v "y")] [] (v "t") []))
    it "follows q's spacing rule for negative constants" $ do
        "abs -3 2" `parses` EMonad (v "abs") (ELit (VVec (CInt (U.fromList [-3, 2]))))
        "-5" `parses` ELit (VInt (-5))
        "- 5" `parses` EMonad (v "-") (lit 5)
        "x -1" `parses` EMonad (v "x") (lit (-1))
        "x - 1" `parses` EDyad (v "x") (v "-") (lit 1)
        "x-1" `parses` EDyad (v "x") (v "-") (lit 1)
        "x- 1" `parses` EDyad (v "x") (v "-") (lit 1)
        "(x) -y" `parses` EDyad (v "x") (v "-") (v "y")
        "3.5 -1" `parses` ELit (VVec (CFloat (U.fromList [3.5, -1.0])))
        "3.5-1" `parses` EDyad (ELit (VFloat 3.5)) (v "-") (lit 1)
        "(1+2)- 1" `parses` EDyad (EDyad (lit 1) (v "+") (lit 2)) (v "-") (lit 1)
        "x[1]-1" `parses` EDyad (ECall (v "x") [lit 1]) (v "-") (lit 1)
    it "a function can name its parameters" $
        "{[a;b] a+b}" `parses` ELambda ["a", "b"] (EDyad (v "a") (v "+") (v "b"))
    it "a two-body lambda writes a monadic and a dyadic body with ||" $ do
        "{x+1 || x-y}"
            `parses` ECall
                (v "valences")
                [ ELambda ["x"] (EDyad (v "x") (v "+") (lit 1))
                , ELambda ["x", "y"] (EDyad (v "x") (v "-") (v "y"))
                ]
        "{[x] x+1 || [w;x] w-x}"
            `parses` ECall
                (v "valences")
                [ ELambda ["x"] (EDyad (v "x") (v "+") (lit 1))
                , ELambda ["w", "x"] (EDyad (v "w") (v "-") (v "x"))
                ]
        "{x+1; x*2 || [w;x] w-x}"
            `parses` ECall
                (v "valences")
                [ ELambda ["x"] (ESeq [EDyad (v "x") (v "+") (lit 1), EDyad (v "x") (v "*") (lit 2)])
                , ELambda ["w", "x"] (EDyad (v "w") (v "-") (v "x"))
                ]
    it "a two-body lambda needs one parameter on the monadic side and two on the dyadic side" $ do
        let isParseError = either ((== ParseErr) . errKind) (const False)
        parseExpr "{[x;y] x+y || x-y}" `shouldSatisfy` isParseError
        parseExpr "{x+1 || [x] x-y}" `shouldSatisfy` isParseError
    it "statements in a function are separated by semicolons" $
        "{a: x*2; a+1}" `parses` ELambda ["x"] (ESeq [EAssign "a" (EDyad (v "x") (v "*") (lit 2)), EDyad (v "a") (v "+") (lit 1)])
    it "so are statements on a line" $
        "a: 1; a+1" `parses` ESeq [EAssign "a" (lit 1), EDyad (v "a") (v "+") (lit 1)]
    it "a verb called with brackets after a word is an argument, not a join" $
        "max ?[c;a;b]" `parses` EMonad (v "max") (ECall (v "?") [v "c", v "a", v "b"])
    it "assignment" $
        "t: til 5" `parses` EAssign "t" (EMonad (v "til") (lit 5))
    it "literals" $ do
        "2026.01.05" `parses` ELit (VDate 20458)
        "09:30:00.000" `parses` ELit (VTime 34200000)
        "101b" `parses` ELit (VVec (CBool (U.fromList [True, False, True])))
        "\"a\\\"b\"" `parses` ELit (VText "a\"b")
        "-1 2" `parses` ELit (VVec (CInt (U.fromList [-1, 2])))
        "3-1" `parses` EDyad (lit 3) (v "-") (lit 1)
        "1_x" `parses` EDyad (lit 1) (v "_") (v "x")
        "(1;\"a\")" `parses` EVecLit [lit 1, ELit (VText "a")]
    it "select with columns, by, and where clauses" $
        "select avg price, n: count size by sym from trades where date=2026.01.05, size>100"
            `parses` EQuery
                ( Query
                    Select
                    [(Nothing, EMonad (v "avg") (v "price")), (Just "n", EMonad (v "count") (v "size"))]
                    [(Nothing, v "sym")]
                    (v "trades")
                    [EDyad (v "date") (v "=") (ELit (VDate 20458)), EDyad (v "size") (v ">") (lit 100)]
                )
    it "select with nothing named" $
        "select from t" `parses` EQuery (Query Select [] [] (v "t") [])
    it "a query is a noun" $
        "count select from t where size>2"
            `parses` EMonad (v "count") (EQuery (Query Select [] [] (v "t") [EDyad (v "size") (v ">") (lit 2)]))
    it "the where word still works inside a clause" $
        "select from t where 0<count where size>2"
            `parses` EQuery (Query Select [] [] (v "t") [EDyad (lit 0) (v "<") (EMonad (v "count") (EMonad (v "where") (EDyad (v "size") (v ">") (lit 2))))])
    it "update" $
        "update notional: price*size from trades"
            `parses` EQuery (Query Update [(Just "notional", EDyad (v "price") (v "*") (v "size"))] [] (v "trades") [])
    it "explain" $
        "explain select from t" `parses` EExplain (Query Select [] [] (v "t") [])
    it "save and drop take a bare name" $ do
        "save t" `parses` ESave "t"
        "drop t" `parses` EDrop "t"
    it "points at the place a parse fails" $ do
        "2 +* " `failsAt` 5
        "select from" `failsAt` 11
        "(1+2" `failsAt` 4
    it "blank input is 'nothing to run'" $ do
        void (parseExpr "   ") `shouldBe` Left (EvalError ParseErr "nothing to run" (Just 0))
        void (parseExpr "/ a comment") `shouldBe` Left (EvalError ParseErr "nothing to run" (Just 0))
    describe "source numbers" $ do
        it "finds the numbers a line was written with, in order" $
            sourceNumbers "2*3+0.5" `shouldBe` [(0, "2"), (0, "3"), (0, "0.5")]
        it "counts repeats of the same literal" $
            sourceNumbers "0.5+0.5" `shouldBe` [(0, "0.5"), (1, "0.5")]
        it "leaves dates, times, booleans and names alone" $ do
            sourceNumbers "select from t where date=2026.01.05, size>100" `shouldBe` [(0, "100")]
            sourceNumbers "09:30:00.000" `shouldBe` []
            sourceNumbers "101b" `shouldBe` []
            sourceNumbers "x2 0N" `shouldBe` []
        it "takes an exponent with its number" $
            sourceNumbers "1.5e30 2.5e30" `shouldBe` [(0, "1.5e30"), (0, "2.5e30")]
        it "gives each literal its exact source span, repeats included" $
            sourceNumberSpans "0.5+0.5" `shouldBe` [(0, 3, "0.5"), (4, 7, "0.5")]
        it "keeps the sign on a negative literal but not on subtraction" $ do
            sourceNumberSpans "-5" `shouldBe` [(0, 2, "-5")]
            sourceNumberSpans "3.5 -1" `shouldBe` [(0, 3, "3.5"), (4, 6, "-1")]
            sourceNumberSpans "x-1" `shouldBe` [(2, 3, "1")]
            sourceNumberSpans "(-2.5)+1" `shouldBe` [(1, 5, "-2.5"), (7, 8, "1")]
