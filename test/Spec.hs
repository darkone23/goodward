module Main (main) where

import EvalSpec qualified
import ExactSpec qualified
import ParseSpec qualified
import PracticeSpec qualified
import PuzzlesSpec qualified
import QuerySpec qualified
import SampleSpec qualified
import ScriptSpec qualified
import StoreSpec qualified
import Test.Hspec
import ValueSpec qualified
import WebSpec qualified

main :: IO ()
main = hspec $ do
    describe "Values" ValueSpec.spec
    describe "Parser" ParseSpec.spec
    describe "Evaluator" EvalSpec.spec
    describe "Exact slopes" ExactSpec.spec
    describe "Queries" QuerySpec.spec
    describe "DuckDB store" StoreSpec.spec
    describe "Sample data" SampleSpec.spec
    describe "Puzzles" PuzzlesSpec.spec
    describe "Practice" PracticeSpec.spec
    describe "Scripts and the terminal" ScriptSpec.spec
    describe "Web" WebSpec.spec
