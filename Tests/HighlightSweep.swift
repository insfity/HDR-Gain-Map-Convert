// swift Tests/HighlightSweep.swift HELPER EMPTY_DIRECTORY [PREVIOUS_HELPER]
// Compare decoded files in linear P3. 1.0 is SDR reference white.
import CoreImage
import Foundation

let args = CommandLine.arguments
precondition((3...4).contains(args.count), "Usage: swift Tests/HighlightSweep.swift HELPER EMPTY_DIRECTORY [PREVIOUS_HELPER]")
let root = URL(fileURLWithPath: args[2], isDirectory: true)
let fm = FileManager.default
try fm.createDirectory(at: root, withIntermediateDirectories: true)
let existing = try fm.contentsOfDirectory(atPath: root.path)
precondition(existing.isEmpty, "Choose an empty directory")
let ci = CIContext(options: [.cacheIntermediates: false])
let linear = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)!
let pq = CGColorSpace(name: CGColorSpace.displayP3_PQ)!
let width = 2048, height = 800, step = width / 16
typealias Pixel = SIMD4<Float>

func chart(_ levels: [Float], rows: Int, url: URL) throws {
    let stripes = (0..<width).map { x -> Pixel in
        let v = levels[x / step]
        return [v, v, v, 1]
    }
    let ramp = (0..<width).map { x -> Pixel in
        let v = levels.first! + (levels.last! - levels.first!) * Float(x) / Float(width - 1)
        return [v, v, v, 1]
    }
    let middle = [Pixel](repeating: [0.18, 0.18, 0.18, 1], count: width)
    var data = Data(capacity: width * height * 16)
    for row in 0..<height {
        let line = row >= rows ? middle : (row < rows * 3 / 4 ? stripes : ramp)
        line.withUnsafeBytes { data.append(contentsOf: $0) }
    }
    let image = CIImage(bitmapData: data, bytesPerRow: width * 16, size: CGSize(width: width, height: height),
                        format: .RGBAf, colorSpace: linear)
    if url.pathExtension == "png" {
        try ci.writePNGRepresentation(of: image, to: url, format: .RGBX16, colorSpace: pq)
    } else {
        try ci.writeTIFFRepresentation(of: image, to: url, format: .RGBX16, colorSpace: pq)
    }
}

func read(_ url: URL, hdr: Bool) -> [Float] {
    let im = CIImage(contentsOf: url, options: [.expandToHDR: hdr])!
    var buffer = [Pixel](repeating: .zero, count: width * height)
    buffer.withUnsafeMutableBytes { bytes in
        ci.render(im, toBitmap: bytes.baseAddress!, rowBytes: width * 16, bounds: im.extent, format: .RGBAf, colorSpace: linear)
    }
    return buffer.map { 0.228975 * $0.x + 0.691739 * $0.y + 0.079286 * $0.z }
}

func centers(_ frame: [Float], rows: Int) -> [Float] {
    (0..<16).map { i in
        let start = (rows / 3) * width + i * step + step / 4
        return frame[start..<(start + step / 2)].reduce(0, +) / Float(step / 2)
    }
}

func convert(_ url: URL, _ destination: URL, _ helper: String) throws {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: helper)
    task.arguments = [url.path, destination.path, "95", "0"]
    try task.run()
    task.waitUntilExit()
    precondition(task.terminationStatus == 0)
    let file = CGImageSourceCreateWithURL(destination as CFURL, nil)!
    precondition(CGImageSourceCopyAuxiliaryDataInfoAtIndex(file, 0, kCGImageAuxiliaryDataTypeISOGainMap) != nil)
}

var csv = "test,version,step,linear_input,decoded_PQ,SDR,expanded_HDR,HDR_error_EV\n"
func run(_ name: String, _ levels: [Float], _ rows: Int, _ ext: String, save: Bool) throws {
    let url = root.appendingPathComponent(name + "." + ext)
    try chart(levels, rows: rows, url: url)
    let input = centers(read(url, hdr: true), rows: rows)
    for old in (args.count == 4 ? [true, false] : [false]) {
        let label = old ? "previous" : "current"
        let out = root.appendingPathComponent(name + "-" + label + ".HEIC")
        try convert(url, out, old ? args[3] : args[1])
        let base = read(out, hdr: false)
        let sdr = centers(base, rows: rows)
        let hdr = centers(read(out, hdr: true), rows: rows)
        for i in levels.indices {
            let error = log2(hdr[i] / input[i])
            csv += "\(name),\(label),\(i + 1),\(levels[i]),\(input[i]),\(sdr[i]),\(hdr[i]),\(error)\n"
            precondition(abs(input[i] / levels[i] - 1) < 0.002)
            if !old {
                precondition(abs(error) < 0.04, "HDR mismatch in \(name) step \(i)")
                if levels[i] <= 1 { precondition(abs(sdr[i] - input[i] / 2) < 0.004) }
                if i > 0 { precondition(sdr[i] > sdr[i - 1], "Merged steps in \(name) at \(i)") }
            }
        }
        let start = (rows * 7 / 8) * width
        let white = base[start..<(start + width)].filter { $0 >= 0.999 }.count
        print(name, label, "ramp samples at white", white, "/", width)
        if !old {
            precondition(white < width / 100)
            if rows < height { precondition(abs(base.last! - 0.09) < 0.004) }
        }
        if !save { try fm.removeItem(at: out) }
    }
    if !save { try fm.removeItem(at: url) }
}

let steps: [Float] = [0.18, 0.5, 1, 1.5, 2, 3, 4, 4.5, 5, 5.5, 6, 7, 8, 10, 12, 16]
try run("PQ-16", steps, height, "tif", save: true)
for percent in [2, 10, 50, 90, 100] {
    let levels: [Float] = (0..<16).map { 4 + Float($0) * 0.4 }
    try run("high-\(percent)", levels, percent * height / 100, "png", save: percent == 90)
}
try run("PQ-48", [0.18, 0.5, 1, 2, 3, 4, 5, 6, 7, 8, 10, 12, 16, 24, 32, 48], height, "tif", save: false)
try csv.write(to: root.appendingPathComponent("measurements.csv"), atomically: true, encoding: .utf8)
