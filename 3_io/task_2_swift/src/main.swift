import Foundation

struct JPEGError: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}
struct Result {
    let bytes: [UInt8]
    let removedSegments: Int
    let removedBytes: Int
    let scanStart: Int
}

// Parse the header and validate that the sole entropy-coded scan ends at EOI.
// Copy all non-EXIF bytes verbatim, including marker fill bytes and scan data.
func stripExif(_ bytes: [UInt8]) throws -> Result {
    guard bytes.count >= 2, bytes[0] == 0xff, bytes[1] == 0xd8 else {
        throw JPEGError("Missing JPEG SOI")
    }
    var result: [UInt8] = [0xff, 0xd8]
    var p = 2, removed = 0, removedBytes = 0
    var frameIDs: Set<UInt8>? = nil
    let signature: [UInt8] = [0x45, 0x78, 0x69, 0x66, 0, 0]
    func word(_ i: Int) -> Int { Int(bytes[i]) * 256 + Int(bytes[i+1]) }
    while p < bytes.count {
        let start = p
        guard bytes[p] == 0xff else { throw JPEGError("Expected marker at byte \(p)") }
        while p < bytes.count && bytes[p] == 0xff { p += 1 }
        guard p < bytes.count else { throw JPEGError("Truncated marker") }
        let marker = bytes[p]
        let markerStart = p - 1
        p += 1
        guard marker == 0xc0 || marker == 0xc4 || marker == 0xdb || marker == 0xdd || marker == 0xda || marker == 0xfe || (0xe0...0xef).contains(marker) else {
            throw JPEGError("Unsupported marker 0x\(String(marker, radix: 16)) before scan")
        }
        guard bytes.count - p >= 2 else { throw JPEGError("Missing segment length") }
        let length = word(p)
        guard length >= 2, length <= bytes.count - p else { throw JPEGError("Invalid segment length") }
        let payload = p + 2, end = p + length
        if marker == 0xc0 {
            guard frameIDs == nil, length >= 8, bytes[payload] == 8 else { throw JPEGError("Expected a single 8-bit baseline frame") }
            let count = Int(bytes[payload+5])
            guard (1...4).contains(count), length == 8 + 3*count, word(payload+1) > 0, word(payload+3) > 0 else { throw JPEGError("Invalid baseline frame") }
            let ids = Set((0..<count).map { bytes[payload+6+3*$0] })
            guard ids.count == count else { throw JPEGError("Duplicate frame component") }
            frameIDs = ids
        }
        if marker == 0xdb {
            var t = payload
            guard t < end else { throw JPEGError("Empty DQT") }
            while t < end {
                guard end - t >= 65, bytes[t] <= 3 else { throw JPEGError("Invalid baseline DQT length or table") }
                t += 65
            }
        }
        if marker == 0xc4 {
            var t = payload
            guard t < end else { throw JPEGError("Empty DHT") }
            while t < end {
                guard end - t >= 17, bytes[t] >> 4 <= 1, bytes[t] & 15 <= 3 else { throw JPEGError("Invalid DHT header") }
                let symbols = bytes[(t+1)..<(t+17)].reduce(0) { $0 + Int($1) }
                guard symbols > 0, symbols <= 256, symbols <= end - t - 17 else { throw JPEGError("Invalid DHT length") }
                t += 17 + symbols
            }
        }
        if marker == 0xdd && length != 4 { throw JPEGError("Invalid DRI length") }
        if marker == 0xda {
            guard let ids = frameIDs, length >= 6 else { throw JPEGError("Scan without baseline frame") }
            let count = Int(bytes[payload])
            guard count == ids.count, length == 6 + 2*count else { throw JPEGError("Only one scan containing all components is supported") }
            let scanIDs = Set((0..<count).map { bytes[payload+1+2*$0] })
            guard scanIDs == ids, bytes[end-3] == 0, bytes[end-2] == 63, bytes[end-1] == 0 else { throw JPEGError("Unsupported scan parameters") }
            var q = end
            while q < bytes.count {
                if bytes[q] != 0xff { q += 1; continue }
                q += 1
                while q < bytes.count && bytes[q] == 0xff { q += 1 }
                guard q < bytes.count else { throw JPEGError("Truncated scan marker") }
                let code = bytes[q]; q += 1
                if code == 0 || (0xd0...0xd7).contains(code) { continue }
                guard code == 0xd9 else { throw JPEGError("Unsupported marker in scan; multiple scans are not supported") }
                guard q == bytes.count else { throw JPEGError("Trailing data after EOI is unsupported") }
                let scanStart = result.count + end - start
                result.append(contentsOf: bytes[start..<q])
                return Result(bytes: result, removedSegments: removed, removedBytes: removedBytes, scanStart: scanStart)
            }
            throw JPEGError("Missing EOI")
        }
        if marker == 0xe1 && end - payload >= 6 && bytes[payload..<(payload+6)].elementsEqual(signature) {
            result.append(contentsOf: bytes[start..<markerStart])
            removed += 1; removedBytes += end - markerStart
        } else {
            result.append(contentsOf: bytes[start..<end])
        }
        p = end
    }
    throw JPEGError("Missing SOS")
}

func load(_ path: String) throws -> [UInt8] { Array(try Data(contentsOf: URL(fileURLWithPath: path))) }
func require(_ condition: Bool, _ message: String) throws {
    if !condition { throw JPEGError(message) }
}
func rejected(_ bytes: [UInt8]) -> Bool {
    do { _ = try stripExif(bytes); return false } catch { return true }
}
func tests() throws {
    let withExif = try load("tests/with_exif.jpg")
    let noExif = try load("tests/no_exif.jpg")
    let clean = try stripExif(withExif)
    try require(clean.removedSegments == 1 && clean.removedBytes == withExif.count - noExif.count, "Removal count")
    try require(clean.bytes == noExif, "Every non-EXIF byte must match reference")
    guard let app1 = withExif.indices.dropLast().first(where: { withExif[$0] == 0xff && withExif[$0+1] == 0xe1 }) else { throw JPEGError("Missing test EXIF") }
    let appEnd = app1 + 2 + Int(withExif[app1+2])*256 + Int(withExif[app1+3])
    var twice = withExif
    twice.insert(contentsOf: withExif[app1..<appEnd], at: appEnd)
    let twiceClean = try stripExif(twice)
    try require(twiceClean.removedSegments == 2 && twiceClean.removedBytes == 2*clean.removedBytes && twiceClean.bytes == noExif, "Multiple EXIF segments")
    let plain = try stripExif(noExif)
    try require(plain.removedSegments == 0 && plain.bytes == noExif, "No EXIF must be unchanged")
    // Independently locate the SOS in the known test photo; compare scan bytes.
    guard let sos = withExif.indices.dropLast().first(where: { withExif[$0] == 0xff && withExif[$0+1] == 0xda }) else { throw JPEGError("Missing test SOS") }
    let scan = sos + 2 + Int(withExif[sos+2])*256 + Int(withExif[sos+3])
    try require(withExif[scan...].elementsEqual(clean.bytes[clean.scanStart...]), "Compressed scan changed")
    try require(rejected(try load("tests/broken.jpg")), "Broken header accepted")
    try require(rejected(try load("tests/progressive.jpg")), "Progressive JPEG accepted")
    try require(rejected(Array(withExif.dropLast())), "Truncated scan accepted")
    var twoScans = noExif; twoScans[twoScans.count-1] = 0xda
    try require(rejected(twoScans), "Second scan accepted")
    print("All Swift tests passed (including byte-for-byte scan comparison)")
}
func main() throws {
    let args = Array(CommandLine.arguments.dropFirst())
    if args == ["--test"] { try tests(); return }
    guard args.count == 2 else { throw JPEGError("Usage: jpeg_exif input.jpg output.jpg | --test") }
    let data = try stripExif(load(args[0]))
    // Exclusive creation prevents accidental overwrite of an existing source or output.
    try Data(data.bytes).write(to: URL(fileURLWithPath: args[1]), options: .withoutOverwriting)
    print("Removed EXIF segments: \(data.removedSegments)")
    print("Removed bytes: \(data.removedBytes)")
}
do { try main() } catch {
    FileHandle.standardError.write(Data("Error: \(error)\n".utf8)); exit(1)
}
