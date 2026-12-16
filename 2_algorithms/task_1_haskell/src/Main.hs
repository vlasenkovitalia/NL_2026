module Main (main) where

import Data.Array (Array, (!), listArray)
import Data.Char (digitToInt)
import System.Environment (getArgs)
import System.Exit (die)

-- Count decodings of a nonempty string of ASCII digits.
countDecodings :: String -> Either String Integer
countDecodings input
    | null input = Left "Input must not be empty"
    | not (all isAsciiDigit input) = Left "Input must contain only digits 0-9"
    | otherwise = Right (memo ! 0)
  where
    isAsciiDigit c = c >= '0' && c <= '9'
    n = length input
    digits :: Array Int Int
    digits = listArray (0, n - 1) (map digitToInt input)

    -- Lazy array: each suffix result is computed at most once.
    memo :: Array Int Integer
    memo = listArray (0, n) [ways i | i <- [0 .. n]]

    ways :: Int -> Integer
    ways i
        | i == n = 1
        | digits ! i == 0 = 0
        | otherwise = memo ! (i + 1) + twoDigits
      where
        twoDigits
            | i + 1 < n && 10 * (digits ! i) + digits ! (i + 1) <= 26 =
                memo ! (i + 2)
            | otherwise = 0

runTests :: IO ()
runTests = do
    let cases =
            [ ("226", Right 3)
            , ("10", Right 1)
            , ("06", Right 0)
            , ("101", Right 1)
            , ("100", Right 0)
            , ("110", Right 1)
            , ("1010", Right 1)
            , ("230", Right 0)
            , ("0", Right 0)
            , ("7", Right 1)
            , ("26", Right 2)
            , ("27", Right 1)
            , (replicate 100 '1', Right 573147844013817084101)
            , ("", Left "Input must not be empty")
            , ("12a", Left "Input must contain only digits 0-9")
            ]
        check (input, expected) = do
            let actual = countDecodings input
            if actual == expected
                then putStrLn ("PASS: " ++ show input)
                else die ("FAIL: " ++ show input ++ "; expected " ++ show expected
                          ++ ", got " ++ show actual)
    mapM_ check cases
    putStrLn ("Tests passed: " ++ show (length cases) ++ "/" ++ show (length cases))

main :: IO ()
main = do
    args <- getArgs
    case args of
        ["--test"] -> runTests
        [input] -> case countDecodings input of
            Left message -> die ("Error: " ++ message)
            Right result -> do
                putStrLn ("Input: " ++ input)
                putStrLn ("Decoding ways: " ++ show result)
        _ -> die "Usage: decode <digits> | decode --test"
