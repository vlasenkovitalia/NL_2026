import java.io.File
import java.util.Locale
import java.util.concurrent.Callable
import java.util.concurrent.Executors
import kotlin.math.abs

// Relative tolerance for detecting numerically singular matrices.
private const val PIVOT_EPS = 1e-12

class SingularMatrixException(message: String) : IllegalArgumentException(message)

// The first n columns contain A; the last column contains b.
fun parseInput(text: String): Array<DoubleArray> {
    val tokens = text.trim().split(Regex("\\s+"))
    val n = tokens.first().toIntOrNull()
        ?: throw IllegalArgumentException("Invalid matrix size")
    require(n > 0) { "Matrix size must be positive" }
    require(tokens.size.toLong() == 1L + n.toLong() * (n.toLong() + 1)) {
        "Expected $n rows with ${n.toLong() + 1} numbers each"
    }
    var pos = 1
    return Array(n) {
        DoubleArray(n + 1) {
            val value = tokens[pos++].toDoubleOrNull()
                ?: throw IllegalArgumentException("Invalid number")
            require(value.isFinite()) { "All numbers must be finite" }
            value
        }
    }
}

fun poolSize(n: Int, threads: Int): Int = minOf(threads, maxOf(1, n - 1))

fun solveGauss(original: Array<DoubleArray>, threads: Int): DoubleArray {
    val n = original.size
    require(n > 0 && threads > 0) { "Size and thread count must be positive" }
    require(original.all { row -> row.size == n + 1 && row.all { it.isFinite() } }) {
        "Invalid augmented matrix"
    }

    // Keep the original system intact for calculating Ax - b.
    val matrix = Array(n) { original[it].copyOf() }
    var scale = 0.0
    for (row in matrix) {
        for (j in 0 until n) scale = maxOf(scale, abs(row[j]))
    }
    val tolerance = scale * PIVOT_EPS
    val workers = poolSize(n, threads)
    val executor = Executors.newFixedThreadPool(workers)

    try {
        for (k in 0 until n) {
            // Partial pivoting: choose the largest absolute value in column k.
            var pivot = k
            for (i in k + 1 until n) {
                if (abs(matrix[i][k]) > abs(matrix[pivot][k])) pivot = i
            }
            val pivotValue = matrix[pivot][k]
            check(pivotValue.isFinite()) { "Numerical overflow" }
            if (abs(pivotValue) <= tolerance) {
                throw SingularMatrixException("Singular or numerically singular matrix at column ${k + 1}")
            }
            if (pivot != k) {
                val tmp = matrix[k]
                matrix[k] = matrix[pivot]
                matrix[pivot] = tmp
            }

            val remaining = n - k - 1
            if (remaining == 0) continue
            val taskCount = minOf(workers, remaining)
            val base = remaining / taskCount
            val extra = remaining % taskCount
            val pivotRow = matrix[k]
            val tasks = ArrayList<Callable<Unit>>(taskCount)
            var nextRow = k + 1

            // Each task updates its own disjoint range of rows.
            for (taskIndex in 0 until taskCount) {
                val start = nextRow
                val end = start + base + if (taskIndex < extra) 1 else 0
                nextRow = end
                tasks.add(Callable {
                    for (i in start until end) {
                        val row = matrix[i]
                        val factor = row[k] / pivotRow[k]
                        row[k] = 0.0
                        for (j in k + 1..n) {
                            row[j] -= factor * pivotRow[j]
                        }
                    }
                })
            }

            // A barrier between elimination steps; get() propagates task errors.
            executor.invokeAll(tasks).forEach { it.get() }
        }

        // Sequential back substitution.
        val x = DoubleArray(n)
        for (i in n - 1 downTo 0) {
            var sum = matrix[i][n]
            for (j in i + 1 until n) sum -= matrix[i][j] * x[j]
            x[i] = sum / matrix[i][i]
            check(x[i].isFinite()) { "Numerical overflow" }
        }
        return x
    } finally {
        executor.shutdownNow()
    }
}

fun residual(matrix: Array<DoubleArray>, x: DoubleArray): DoubleArray {
    val n = matrix.size
    return DoubleArray(n) { i ->
        var sum = 0.0
        for (j in 0 until n) sum += matrix[i][j] * x[j]
        (sum - matrix[i][n]).also { check(it.isFinite()) { "Residual overflow" } }
    }
}

fun maxAbs(values: DoubleArray): Double = values.maxOf { abs(it) }

private fun format(value: Double): String = String.format(Locale.US, "%.10g", value)

fun main(args: Array<String>) {
    try {
        if (args.contentEquals(arrayOf("--test"))) {
            runTests()
            return
        }
        require(args.size == 2) { "Usage: java -jar output/main.jar <input.txt> <threads> | --test" }
        val threads = args[1].toIntOrNull() ?: error("Invalid thread count")
        require(threads > 0) { "Thread count must be positive" }
        val matrix = parseInput(File(args[0]).readText())

        val start = System.nanoTime()
        val solution = solveGauss(matrix, threads)
        val elapsed = (System.nanoTime() - start) / 1e6
        val r = residual(matrix, solution)

        println("System size: ${matrix.size}")
        println("Threads requested: $threads")
        println("Pool size: ${poolSize(matrix.size, threads)}")
        println("Solution:")
        solution.forEachIndexed { i, value -> println("x${i + 1} = ${format(value)}") }
        println("Residual (Ax - b): ${r.joinToString(" ") { format(it) }}")
        println("Max absolute residual: ${format(maxAbs(r))}")
        println(String.format(Locale.US, "Computation time: %.3f ms", elapsed))
    } catch (e: Exception) {
        System.err.println("Error: ${e.message}")
        kotlin.system.exitProcess(1)
    }
}
