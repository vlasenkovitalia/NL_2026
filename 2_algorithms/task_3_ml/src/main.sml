(* Standard ML: direct BWT and inverse BWT using LF-mapping. *)
val marker = #"$"

fun require condition message = if condition then () else raise Fail message

(* The marker is ordered before every other character. *)
fun rank c = if c = marker then 0 else Char.ord c + 1

fun compareText (a, b) =
    let
        fun loop i =
            if i = String.size a then EQUAL
            else case Int.compare (rank (String.sub (a, i)),
                                   rank (String.sub (b, i))) of
                     EQUAL => loop (i + 1)
                   | order => order
    in loop 0 end

fun mergeSort cmp xs =
    let
        fun merge ([], ys) = ys
          | merge (xs, []) = xs
          | merge (x :: xs, y :: ys) =
                if cmp (x, y) = GREATER then y :: merge (x :: xs, ys)
                else x :: merge (xs, y :: ys)
        fun sort [] = []
          | sort [x] = [x]
          | sort xs =
                let val mid = List.length xs div 2
                in merge (sort (List.take (xs, mid)),
                          sort (List.drop (xs, mid))) end
    in sort xs end

fun forward text =
    let
        val () = require (not (List.exists (fn c => c = marker) (String.explode text)))
                         "Input must not contain the reserved marker $"
        val s = text ^ String.str marker
        val n = String.size s
        fun rotation i = String.extract (s, i, NONE) ^ String.substring (s, 0, i)
        val rows = mergeSort compareText (List.tabulate (n, rotation))
    in String.implode (List.map (fn row => String.sub (row, n - 1)) rows) end

fun inverse encoded =
    let
        val n = String.size encoded
        val positions = List.filter (fn i => String.sub (encoded, i) = marker)
                                    (List.tabulate (n, fn i => i))
        val start = case positions of [i] => i
                    | _ => raise Fail "BWT must contain exactly one marker $"
        val counts = Array.array (257, 0)
        val first = Array.array (257, 0)
        val seen = Array.array (257, 0)
        val lf = Array.array (n, 0)
        fun key i = rank (String.sub (encoded, i))
        fun each limit f = let fun loop i = if i = limit then () else (f i; loop (i + 1))
                           in loop 0 end
        val () = each n (fn i => let val k = key i
                                in Array.update (counts, k, Array.sub (counts, k) + 1) end)
        val total = ref 0
        val () = each 257 (fn k => (Array.update (first, k, !total);
                                    total := !total + Array.sub (counts, k)))
        (* LF(i) = first occurrence of L[i] + number of earlier copies in L. *)
        val () = each n (fn i => let val k = key i
                                    val occurrence = Array.sub (seen, k)
                                in Array.update (lf, i, Array.sub (first, k) + occurrence);
                                   Array.update (seen, k, occurrence + 1) end)
        val visited = Array.array (n, false)
        fun restore (0, row, acc) =
                (require (row = start) "Invalid BWT cycle"; acc)
          | restore (remaining, row, acc) =
                (require (not (Array.sub (visited, row))) "Invalid BWT cycle";
                 Array.update (visited, row, true);
                 restore (remaining - 1, Array.sub (lf, row), String.sub (encoded, row) :: acc))
        val restored = String.implode (restore (n, start, []))
    in String.substring (restored, 0, n - 1) end

fun runTests () =
    let
        fun roundTrip s = inverse (forward s) = s
        fun rejects f = ((f (); false) handle Fail _ => true)
        val tests = [
            ("BANANA forward", fn () => forward "BANANA" = "ANNB$AA"),
            ("BANANA inverse", fn () => inverse "ANNB$AA" = "BANANA"),
            ("empty string", fn () => forward "" = "$" andalso inverse "$" = ""),
            ("repeated characters", fn () => forward "AAAA" = "AAAA$" andalso roundTrip "AAAA"),
            ("single character", fn () => roundTrip "A"),
            ("round trip", fn () => List.all roundTrip ["ABRACADABRA", "MISSISSIPPI", "abc abc", "ababab"]),
            ("marker sorts first", fn () => forward "!A" = "A$!" andalso roundTrip "!A"),
            ("reserved marker rejected", fn () => rejects (fn () => ignore (forward "A$B"))),
            ("invalid BWT rejected", fn () => List.all (fn s => rejects (fn () => ignore (inverse s))) ["", "ABC", "$$", "$AA"])
        ]
        fun test (name, check) =
            let val ok = (check () handle _ => false)
            in print ((if ok then "PASS: " else "FAIL: ") ^ name ^ "\n"); ok end
        val passed = List.length (List.filter (fn x => x) (List.map test tests))
        val () = print ("Tests passed: " ^ Int.toString passed ^ "/" ^ Int.toString (List.length tests) ^ "\n")
    in if passed = List.length tests then OS.Process.success else OS.Process.failure end

(* Read one line without its line ending, preserving spaces and empty input. *)
fun readLine () =
    case TextIO.inputLine TextIO.stdIn of
        NONE => raise Fail "Expected an input line"
      | SOME s =>
        let fun trim n = if n > 0 andalso (String.sub (s, n-1) = #"\n" orelse String.sub (s, n-1) = #"\r")
                         then trim (n-1) else n
        in String.substring (s, 0, trim (String.size s)) end

fun main () =
    (print "Mode (forward / inverse / roundtrip / test): "; TextIO.flushOut TextIO.stdOut;
     case readLine () of
         "test" => runTests ()
       | mode =>
          let
              val () = require (List.exists (fn m => m = mode) ["forward", "inverse", "roundtrip"]) "Unknown mode"
              val () = print "Text: "
              val () = TextIO.flushOut TextIO.stdOut
              val text = readLine ()
              val () = case mode of
                  "forward" => print ("BWT: " ^ forward text ^ "\n")
                | "inverse" => print ("Restored: " ^ inverse text ^ "\n")
                | _ => let val encoded = forward text
                           val decoded = inverse encoded
                       in print ("BWT: " ^ encoded ^ "\nRestored: " ^ decoded ^ "\n");
                          require (decoded = text) "Round-trip mismatch";
                          print "Round trip: OK\n" end
          in OS.Process.success end)

val status = (main () handle Fail msg => (TextIO.output (TextIO.stdErr, "Error: " ^ msg ^ "\n"); OS.Process.failure))
val () = OS.Process.exit status
