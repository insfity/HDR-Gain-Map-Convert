// Run with the built Lightroom helper. No Lightroom installation or test photos required.
import CoreImage
import Foundation

guard CommandLine.arguments.count == 2 else {
    fatalError("Usage: swift Tests/GainMapRoundTrip.swift path/to/hdr-gain-map-export")
}
let helper = URL(fileURLWithPath: CommandLine.arguments[1])
let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
defer { try? FileManager.default.removeItem(at: directory) }

let context = CIContext()
let p3 = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)!
let pq = CGColorSpace(name: CGColorSpace.displayP3_PQ)!
let width = 96
let height = 2048
let colors: [SIMD4<Float>] = [
    [0, 0, 0, 1], [0.18, 0.18, 0.18, 1], [0.8, 0.8, 0.8, 1], [1, 1, 1, 1],
    [1.5, 1.5, 1.5, 1], [2, 2, 2, 1], [4, 4, 4, 1], [7, 7, 7, 1],
    [3.5, 0.35, 0.1, 1], [0.5, 2.5, 3.2, 1],
    [6.6, 5.2, 2.85, 1] // warm specular highlight, red reaches SDR white first
]
let row = colors.flatMap { Array(repeating: $0, count: width) }
// Keep the original patch checks in the sparse-highlight regime. The central
// stripe has less than 0.3% weighted bright pixels in the complete frame.
let background = Array(repeating: colors[1], count: row.count)
let pixels = (0..<height).flatMap { abs($0 - height / 2) < 16 ? row : background }
let chart = CIImage(bitmapData: pixels.withUnsafeBytes { Data($0) }, bytesPerRow: row.count * 16,
                    size: CGSize(width: row.count, height: height), format: .RGBAf, colorSpace: p3)

func decode(_ url: URL, hdr: Bool) -> [SIMD4<Float>] {
    let image = CIImage(contentsOf: url, options: [.expandToHDR: hdr])!
    return render(image)
}

func render(_ image: CIImage) -> [SIMD4<Float>] {
    precondition(image.extent == chart.extent)
    var result = [SIMD4<Float>](repeating: .zero, count: pixels.count)
    result.withUnsafeMutableBytes { data in
        context.render(image, toBitmap: data.baseAddress!, rowBytes: row.count * 16,
                       bounds: image.extent, format: .RGBAf, colorSpace: p3)
    }
    return result
}

func centers(_ frame: [SIMD4<Float>]) -> [SIMD4<Float>] {
    colors.indices.map { frame[height / 2 * row.count + $0 * width + width / 2] }
}

// Use a separate rendering path so an exposure change in the converter cannot
// silently move the expected middle gray and highlights along with the output.
func systemSDR(_ input: URL) -> [SIMD4<Float>] {
    let source = CGImageSourceCreateWithURL(input as CFURL, nil)!
    let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
    let bitmap = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 16,
                           bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.displayP3)!,
                           bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue)!
    bitmap.draw(image, in: chart.extent)
    return centers(render(CIImage(cgImage: bitmap.makeImage()!)))
}

func luminance(_ color: SIMD4<Float>) -> Float {
    color.x * 0.228975 + color.y * 0.691739 + color.z * 0.079286
}

for ext in ["tif", "png"] {
    let input = directory.appendingPathComponent("source." + ext)
    if ext == "tif" {
        try context.writeTIFFRepresentation(of: chart, to: input, format: .RGBX16, colorSpace: pq)
    } else {
        try context.writePNGRepresentation(of: chart, to: input, format: .RGBX16, colorSpace: pq)
    }
    let reference = centers(decode(input, hdr: true))
    precondition(reference[7].x > 6.9)
    var base: [SIMD4<Float>]?
    for adjustment in [0, -100, 100] {
        let output = directory.appendingPathComponent("\(ext)-\(adjustment).HEIC")
        let task = Process()
        task.executableURL = helper
        task.arguments = [input.path, output.path, "95", String(adjustment)]
        try task.run()
        task.waitUntilExit()
        precondition(task.terminationStatus == 0)
        let file = CGImageSourceCreateWithURL(output as CFURL, nil)!
        precondition(CGImageSourceCopyAuxiliaryDataInfoAtIndex(file, 0, kCGImageAuxiliaryDataTypeISOGainMap) != nil)
        let properties = CGImageSourceCopyPropertiesAtIndex(file, 0, nil)! as NSDictionary
        precondition(properties[kCGImagePropertyDepth] as? Int == 10)
        let sdr = decode(output, hdr: false)
        if let base {
            precondition(base == sdr, "Changing HDR highlights altered the SDR base")
        } else {
            base = sdr
            let patches = centers(sdr)
            let steps = patches.prefix(8).map { $0.x }
            let expected = systemSDR(input)
            // The 2.5 SDR base scales all channels to the red peak. Recover some
            // of the missing luminance without going beyond the system reference.
            let limited = luminance(reference[10]) / reference[10].x
            let lifted = luminance(patches[10])
            precondition((0.012...0.026).contains(lifted - limited) && lifted < luminance(expected[10]),
                         "Unexpected warm highlight recovery: \(lifted - limited)")
            for i in steps.indices {
                precondition(abs(steps[i] - expected[i].x) < 0.008,
                             "SDR patch \(i) differs from macOS: \(steps[i]) vs \(expected[i].x)")
            }
            precondition(zip(steps, steps.dropFirst()).allSatisfy { $0 < $1 }, "Lost highlight steps")
        }
        let hdr = centers(decode(output, hdr: true))
        let expectedY = luminance(reference[10]) * exp2(Float(adjustment) / 200)
        precondition(abs(luminance(hdr[10]) / expectedY - 1) < 0.015, "HDR highlight brightness drifted")
        for index in colors.indices {
            if adjustment != 0 && ![1, 2, 6, 7].contains(index) { continue }
            let scale = (index == 6 || index == 7) ? exp2(Float(adjustment) / 200) : 1
            for channel in 0..<3 {
                let expected = reference[index][channel] * scale
                let actual = hdr[index][channel]
                precondition(abs(actual - expected) < 0.012 + expected * 0.04,
                             "\(ext) \(adjustment) patch \(index) channel \(channel): \(actual) vs \(expected)")
            }
        }
        print("PASS \(ext) \(adjustment)")
    }
}
