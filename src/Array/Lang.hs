{- | The language as one piece: parse and evaluate text against a session
and a store.
-}
module Array.Lang (
    runText,
    runTextSteps,
    runTextTraced,
    evalExpr,
    Env,
    Deadline (..),
    baseEnv,
    farDeadline,
) where

import Array.Error
import Array.Eval
import Array.Parse (parseExpr)
import Array.Query (runQueryHook)
import Array.Store.Api
import Array.Syntax (Step (..), matchSpans, renderExpr, stepRuleFor)
import Array.Value
import Data.IORef (newIORef, readIORef)
import Data.Text (Text)

evalExpr :: StoreApi -> Deadline -> Env -> Expr -> IO (Either EvalError (Value, Env))
evalExpr store deadline = evalWith (Ctx store deadline runQueryHook Nothing Nothing Nothing)

runText :: StoreApi -> Deadline -> Env -> Text -> IO (Either EvalError (Value, Env))
runText store deadline env src = case parseExpr src of
    Left e -> pure (Left e)
    Right e -> evalExpr store deadline env e

{- | Like 'runText', and also the steps the evaluation took: each application
the expression itself makes, as text, with the value it gave, in the order
they happened (right to left). What goes on inside a function or a query is
not listed. At most forty steps are kept.
-}
runTextSteps :: StoreApi -> Deadline -> Env -> Text -> IO (Either EvalError (Value, Env, [(Text, Value)]))
runTextSteps store deadline env src =
    fmap (fmap (\(v, env', steps, _) -> (v, env', [(stText s, stValue s) | s <- steps]))) (runTextTraced store deadline env src)

{- | Like 'runText', and also the steps the last evaluation took and the
quiet teaching notes it left (a @grad@ that fell back to nudging). Each
step carries the phrase naming the rule that fired and the source span of
the subexpression, matched against the statement as it was typed.
-}
runTextTraced :: StoreApi -> Deadline -> Env -> Text -> IO (Either EvalError (Value, Env, [Step], [Text]))
runTextTraced store deadline env src = case parseExpr src of
    Left e -> pure (Left e)
    Right e -> do
        ref <- newIORef []
        notes <- newIORef []
        r <- evalWith (Ctx store deadline runQueryHook Nothing (Just ref) (Just notes)) env e
        noted <- readIORef ref
        said <- readIORef notes
        let raw = take 40 (reverse noted)
            rendered = [renderExpr x | (x, _, _, _) <- raw]
            spans = matchSpans src rendered
            steps =
                [ Step
                    { stText = text
                    , stValue = v
                    , stRule = stepRuleFor x mfun args
                    , stSpan = span'
                    , stSource = src
                    }
                | ((x, mfun, args, v), text, span') <- zip3 raw rendered spans
                ]
        pure (fmap (\(v, env') -> (v, env', steps, reverse said)) r)
