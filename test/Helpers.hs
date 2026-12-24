module Helpers (
    run,
    runWith,
    shouldEvalTo,
    shouldFailWith,
    givenThat,
    sampleStore,
    sampleTable,
) where

import Array.Error
import Array.Lang
import Array.Store.Api
import Array.Store.Memory
import Array.Value
import Data.IORef
import Data.Map.Strict qualified as M
import Data.Text (Text)
import Data.Text qualified as T
import Data.Vector qualified as V
import Data.Vector.Unboxed qualified as U
import Test.Hspec

-- | Five rows used by the query tests.
sampleTable :: Table
sampleTable =
    Table
        [ ("sym", CText (V.fromList ["A", "B", "A", "B", "A"]))
        , ("price", CFloat (U.fromList [10, 20, 30, 40, 50]))
        , ("size", CInt (U.fromList [1, 2, 3, 4, 5]))
        , ("d", CDate (U.fromList [20458, 20458, 20458, 20459, 20459]))
        ]

sampleStore :: IO StoreApi
sampleStore = memoryStore <$> newIORef (M.fromList [("t", sampleTable)])

-- | Run statements in order in one session; the value of the last.
runWith :: StoreApi -> [Text] -> IO (Either EvalError Value)
runWith store = go baseEnv
  where
    go _ [] = pure (Left (err ParseErr "nothing to run"))
    go env [s] = fmap fst <$> runText store farDeadline env s
    go env (s : rest) =
        runText store farDeadline env s >>= \case
            Left e -> pure (Left e)
            Right (_, env') -> go env' rest

run :: Text -> IO (Either EvalError Value)
run src = sampleStore >>= \s -> runWith s [src]

-- | Both sides are evaluated; they must match by value and shape.
shouldEvalTo :: (HasCallStack) => Text -> Text -> Expectation
shouldEvalTo = givenThat []

-- | The same, after running some statements first.
givenThat :: (HasCallStack) => [Text] -> Text -> Text -> Expectation
givenThat setup src want = do
    store <- sampleStore
    got <- runWith store (setup <> [src])
    expected <- runWith store (setup <> [want])
    case (got, expected) of
        (Right g, Right w)
            | matchValue g w -> pure ()
            | otherwise -> expectationFailure (T.unpack (src <> "\n  gave:   " <> renderValue g <> "\n  wanted: " <> renderValue w))
        (Left e, _) -> expectationFailure (T.unpack (src <> " failed: " <> renderError e))
        (_, Left e) -> expectationFailure (T.unpack ("expected value " <> want <> " failed: " <> renderError e))

shouldFailWith :: (HasCallStack) => Text -> ErrKind -> Expectation
shouldFailWith src kind =
    run src >>= \case
        Left e -> errKind e `shouldBe` kind
        Right v -> expectationFailure (T.unpack (src <> " gave " <> renderValue v))
