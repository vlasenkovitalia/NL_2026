package main

import "core:fmt"
import "core:os"

BLOCK_SIZE :: 64 * 1024

// All input handles are opened and validated before the output is created.
// Exclusive creation prevents overwriting any existing file, even via an alias.
xor_files :: proc(output: string, inputs: []string) -> bool {
    files := make([]^os.File, len(inputs))
    defer delete(files)
    defer {
        for f in files {
            if f != nil { _ = os.close(f) }
        }
    }
    size: i64 = 0
    for path, i in inputs {
        f, err := os.open(path)
        if err != nil {
            fmt.eprintfln("Cannot open %s: %v", path, err)
            return false
        }
        files[i] = f
        n, size_err := os.file_size(f)
        if size_err != nil || n < 0 {
            fmt.eprintfln("Cannot obtain size of %s: %v", path, size_err)
            return false
        }
        if i == 0 { size = n }
        if n != size {
            fmt.eprintfln("Size mismatch: %s (%d instead of %d bytes)", path, n, size)
            return false
        }
    }
    out, err := os.open(output, {.Write, .Create, .Excl})
    if err != nil {
        fmt.eprintfln("Cannot create new output %s: %v", output, err)
        return false
    }
    ok := true
    block: [BLOCK_SIZE]u8
    buffer: [BLOCK_SIZE]u8
    remaining := size
    for remaining > 0 {
        count := int(min(remaining, i64(BLOCK_SIZE)))
        for j in 0..<count { block[j] = 0 }
        for f, i in files {
            n, read_err := os.read_full(f, buffer[:count])
            if read_err != nil || n != count {
                fmt.eprintfln("Read failed: %s (%v)", inputs[i], read_err)
                ok = false
                break
            }
            for j in 0..<count { block[j] ~= buffer[j] }
        }
        if !ok { break }
        n, write_err := os.write(out, block[:count])
        if write_err != nil || n != count {
            fmt.eprintfln("Write failed: %v", write_err)
            ok = false
            break
        }
        remaining -= i64(count)
    }
    close_err := os.close(out)
    if close_err != nil {
        fmt.eprintfln("Close failed: %v", close_err)
        ok = false
    }
    if !ok {
        fmt.eprintln("Output may be incomplete; remove it before retrying. Inputs are unchanged.")
        return false
    }
    fmt.printfln("Processed %d bytes; output: %s", size, output)
    return true
}

main :: proc() {
    args := os.args
    if len(args) < 5 || (args[1] != "create" && args[1] != "recover") {
        fmt.eprintln("Usage:")
        fmt.eprintln("  parity create output.bin input1.bin input2.bin [input3.bin ...]")
        fmt.eprintln("  parity recover output.bin parity.bin remaining1.bin [remaining2.bin ...]")
        os.exit(1)
    }
    // Recovery is the same XOR operation: parity XOR every remaining original.
    if !xor_files(args[2], args[3:]) { os.exit(1) }
}
