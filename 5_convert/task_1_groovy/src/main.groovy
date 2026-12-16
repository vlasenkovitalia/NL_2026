import groovy.json.JsonSlurper
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.StandardOpenOption

String sourceText(Object source) {
    if (source instanceof String) return source
    if (source instanceof List && source.every { it instanceof String }) return source.join('')
    throw new IllegalArgumentException('Invalid cell source')
}

try {
    if (args.length != 2) throw new IllegalArgumentException('Usage: groovy src/main.groovy input.ipynb output.py')
    def notebook = new JsonSlurper().parse(new File(args[0]), 'UTF-8')
    if (!(notebook instanceof Map) || notebook.nbformat != 4 || !(notebook.cells instanceof List)) {
        throw new IllegalArgumentException('Expected nbformat 4 notebook')
    }
    def language = notebook.metadata?.language_info?.name
    def kernelLanguage = notebook.metadata?.kernelspec?.language
    if ([language, kernelLanguage].any { it != null && !it.toString().equalsIgnoreCase('python') }) {
        throw new IllegalArgumentException('Expected Python notebook')
    }
    def result = new StringBuilder()
    int count = 0
    notebook.cells.each { cell ->
        if (!(cell instanceof Map)) throw new IllegalArgumentException('Invalid cell')
        if (cell.cell_type == 'code') {
            String code = sourceText(cell.source)
            result.append('# %%\n').append(code)
            if (!code.endsWith('\n')) result.append('\n')
            result.append('\n')
            count++
        }
    }
    Files.writeString(Path.of(args[1]), result.toString(), StandardOpenOption.CREATE_NEW, StandardOpenOption.WRITE)
    println "Converted code cells: ${count}"
} catch (Exception e) {
    System.err.println("Error: ${e.message}")
    System.exit(1)
}
