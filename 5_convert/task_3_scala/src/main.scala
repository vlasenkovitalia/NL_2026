import java.nio.file.{Files, Path, StandardOpenOption}
import java.nio.charset.StandardCharsets.UTF_8
import scala.jdk.CollectionConverters.*
import scala.util.control.NonFatal

object Main {
  private val number = "[+-]?(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?".r

  def convert(input: Path, output: Path): Unit = {
    val lines = Files.readAllLines(input, UTF_8).asScala.toVector
    require(lines.nonEmpty, "Empty matrix")
    var columns = -1
    val entries = Vector.newBuilder[(Int, Int, Double)]
    for ((line, row) <- lines.zipWithIndex) {
      val fields = line.stripPrefix(if (row == 0) "\uFEFF" else "").split(",", -1).map(_.trim)
      if (columns == -1) columns = fields.length
      require(fields.length == columns, s"Inconsistent column count at row ${row + 1}")
      for ((field, col) <- fields.zipWithIndex) {
        require(number.pattern.matcher(field).matches(), s"Invalid number at ${row + 1},${col + 1}")
        val value = field.toDouble
        require(java.lang.Double.isFinite(value), s"Non-finite value at ${row + 1},${col + 1}")
        // Reject nonzero input that would underflow to zero in Double.
        require(value != 0.0 || new java.math.BigDecimal(field).signum() == 0, s"Underflow at ${row + 1},${col + 1}")
        if (value != 0.0) entries += ((row + 1, col + 1, value))
      }
    }
    val nonzero = entries.result()
    val writer = Files.newBufferedWriter(output, UTF_8, StandardOpenOption.CREATE_NEW, StandardOpenOption.WRITE)
    try {
      writer.write("%%MatrixMarket matrix coordinate real general\n")
      writer.write(s"${lines.size} $columns ${nonzero.size}\n")
      nonzero.foreach { case (r, c, v) => writer.write(s"$r $c $v\n") }
    } finally writer.close()
    println(s"Rows: ${lines.size}; columns: $columns; nonzero: ${nonzero.size}")
  }

  def main(args: Array[String]): Unit = {
    try {
      require(args.length == 2, "Usage: scala run src/main.scala -- input.csv output.mtx")
      convert(Path.of(args(0)), Path.of(args(1)))
    } catch {
      case NonFatal(e) =>
        Console.err.println(s"Error: ${e.getMessage}")
        sys.exit(1)
    }
  }
}
