import kotlin.math.abs

private const val TEST_EPS = 1e-9

private fun assertClose(actual: DoubleArray, expected: DoubleArray) {
    check(actual.size == expected.size)
    for (i in expected.indices) {
        check(abs(actual[i] - expected[i]) <= TEST_EPS) {
            "At index $i: expected ${expected[i]}, got ${actual[i]}"
        }
    }
}

private fun verifySolution(matrix: Array<DoubleArray>, expected: DoubleArray, threads: Int) {
    val x = solveGauss(matrix, threads)
    assertClose(x, expected)
    check(maxAbs(residual(matrix, x)) <= TEST_EPS) { "Residual is too large" }
}

private fun expectSingular(matrix: Array<DoubleArray>, threads: Int) {
    try {
        solveGauss(matrix, threads)
        error("Singular matrix was accepted")
    } catch (_: SingularMatrixException) {
        // Expected.
    }
}

fun runTests() {
    val tests = listOf<Pair<String, () -> Unit>>(
        "one unknown" to {
            verifySolution(parseInput("1 2 6"), doubleArrayOf(3.0), 4)
        },
        "known solution" to {
            val matrix = parseInput("3 2 1 -1 8 -3 -1 2 -11 -2 1 2 -3")
            verifySolution(matrix, doubleArrayOf(2.0, 3.0, -1.0), 2)
        },
        "pivot row swap" to {
            val matrix = parseInput("2 0 2 4 1 1 3")
            verifySolution(matrix, doubleArrayOf(1.0, 2.0), 2)
        },
        "singular matrix" to {
            for (rhs in listOf(6, 7)) {
                val matrix = parseInput("2 1 2 3 2 4 $rhs")
                for (threads in listOf(1, 4)) expectSingular(matrix, threads)
            }
            expectSingular(parseInput("1 0 0"), 1)
        },
        "single-thread and multithread results" to {
            val n = 9
            val expected = DoubleArray(n) { (it - 4).toDouble() }
            val matrix = Array(n) { i ->
                DoubleArray(n + 1).also { row ->
                    for (j in 0 until n) {
                        row[j] = if (i == j) 20.0 else ((i * 3 + j * 2) % 7 - 3).toDouble()
                        row[n] += row[j] * expected[j]
                    }
                }
            }
            val single = solveGauss(matrix, 1)
            assertClose(single, expected)
            check(maxAbs(residual(matrix, single)) <= TEST_EPS)
            for (threads in listOf(2, 3, 4, 8, 20)) {
                val parallel = solveGauss(matrix, threads)
                assertClose(parallel, single)
                check(maxAbs(residual(matrix, parallel)) <= TEST_EPS)
            }
        },
        "original matrix and residual" to {
            val matrix = parseInput("2 0 2 4 1 1 3")
            val copy = Array(matrix.size) { matrix[it].copyOf() }
            val x = solveGauss(matrix, 2)
            check(matrix.indices.all { matrix[it].contentEquals(copy[it]) })
            assertClose(residual(matrix, x), doubleArrayOf(0.0, 0.0))
            assertClose(residual(matrix, doubleArrayOf(0.0, 0.0)), doubleArrayOf(-4.0, -3.0))
        },
        "invalid input" to {
            for (text in listOf("", "0", "-1", "2 1 2 3", "1 a 2", "1 NaN 2", "1 2 Infinity", "1 2 3 4")) {
                check(runCatching { parseInput(text) }.isFailure) { "Accepted invalid input: $text" }
            }
            check(runCatching { solveGauss(parseInput("1 2 6"), 0) }.isFailure)
        }
    )
    var passed = 0
    for ((name, test) in tests) {
        test()
        println("PASS: $name")
        passed++
    }
    println("Tests passed: $passed/${tests.size}")
}
