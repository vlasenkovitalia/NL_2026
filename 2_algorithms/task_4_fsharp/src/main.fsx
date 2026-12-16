open System

// dp[i,j] is the minimum number of insertions for text[i..j].
let makePalindrome (text: string) : int * string =
    let n = text.Length
    if n = 0 then
        0, ""
    else
        let dp = Array2D.zeroCreate<int> n n
        for length in 2 .. n do
            for i in 0 .. n - length do
                let j = i + length - 1
                if text.[i] = text.[j] then
                    dp.[i,j] <- if length = 2 then 0 else dp.[i+1,j-1]
                else
                    dp.[i,j] <- 1 + min dp.[i+1,j] dp.[i,j-1]

        let count = dp.[0,n-1]
        let result = Array.zeroCreate<char> (n + count)
        let mutable i = 0
        let mutable j = n - 1
        let mutable left = 0
        let mutable right = result.Length - 1

        while i <= j do
            if i = j then
                result.[left] <- text.[i]
                i <- i + 1
            else
                let c =
                    if text.[i] = text.[j] then
                        let c = text.[i]
                        i <- i + 1
                        j <- j - 1
                        c
                    elif dp.[i+1,j] <= dp.[i,j-1] then
                        let c = text.[i]
                        i <- i + 1
                        c
                    else
                        let c = text.[j]
                        j <- j - 1
                        c
                result.[left] <- c
                result.[right] <- c
                left <- left + 1
                right <- right - 1
        count, String(result)

let isPalindrome (text: string) =
    text = String(text.ToCharArray() |> Array.rev)

let isSubsequence (source: string) (target: string) =
    let mutable i = 0
    for c in target do
        if i < source.Length && source.[i] = c then
            i <- i + 1
    i = source.Length

let runTests () =
    let cases =
        [ "empty string", "", 0
          "existing palindrome", "radar", 0
          "ab", "ab", 1
          "abc", "abc", 2
          "single character", "x", 0
          "repeated characters", "aaaa", 0
          "different ends", "aab", 1
          "longer example", "abcda", 2
          "spaces", "a b", 2 ]
    let mutable passed = 0
    for (name, text, expected) in cases do
        let count, result = makePalindrome text
        if count = expected && isPalindrome result &&
           isSubsequence text result && result.Length = text.Length + expected then
            printfn "PASS: %s" name
            passed <- passed + 1
        else
            printfn "FAIL: %s (count=%d, palindrome=%s)" name count result
    printfn "Tests passed: %d/%d" passed cases.Length
    if passed <> cases.Length then exit 1

let args = fsi.CommandLineArgs |> Array.skip 1
match args with
| [| "--test" |] -> runTests ()
| [||] ->
    printf "Text: "
    Console.Out.Flush()
    let text = Console.ReadLine()
    if isNull text then
        eprintfn "Error: No input"
        exit 1
    let count, result = makePalindrome text
    printfn "Minimum insertions: %d" count
    printfn "Palindrome: %s" result
| _ ->
    eprintfn "Usage: dotnet fsi src/main.fsx [--test]"
    exit 1
