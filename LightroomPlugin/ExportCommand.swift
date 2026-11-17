import Darwin
import Foundation
import ImageIO
import UniformTypeIdentifiers

private struct ExportError: LocalizedError {
    let errorDescription: String?

    init(_ message: String) {
        errorDescription = message
    }
}

@main
enum ExportCommand {
    static func main() {
        do {
            try export(arguments: Array(CommandLine.arguments.dropFirst()))
        } catch {
            FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
            exit(EXIT_FAILURE)
        }
    }

    private static func export(arguments: [String]) throws {
        guard arguments.count == 4,
              let quality = Int(arguments[2]), (1...100).contains(quality),
              let highlight = Int(arguments[3]), (-100...100).contains(highlight) else {
            throw ExportError("用法：hdr-gain-map-export 输入图像 输出.HEIC 质量(1–100) 高光(-100–100)")
        }

        let input = URL(fileURLWithPath: arguments[0])
        let output = URL(fileURLWithPath: arguments[1])
        guard output.pathExtension.lowercased() == "heic" else {
            throw ExportError("导出文件必须使用 .HEIC 扩展名。")
        }

        let fileManager = FileManager.default
        let staging = output.deletingLastPathComponent()
            .appendingPathComponent(".hdr-gain-map-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? fileManager.removeItem(at: staging) }

        let converter = Converter(
            src: input.path, dest: staging.path, imageQuality: Double(quality) / 100,
            colorSpace: "P3", colorDepth: 10, SDR: false, PQ: false, HLG: false,
            Google: false, outputType: 0, highlightAdjustment: Double(highlight) / 100
        )
        guard converter.convert() == 0 else {
            throw ExportError("无法将 Lightroom 渲染的图像转换为 HEIC。")
        }

        let filename = input.deletingPathExtension().appendingPathExtension("HEIC").lastPathComponent
        let converted = staging.appendingPathComponent(filename)
        guard let source = CGImageSourceCreateWithURL(converted as CFURL, nil),
              CGImageSourceGetType(source) as String? == UTType.heic.identifier else {
            throw ExportError("无法读取生成的 HEIC 文件。")
        }
        guard CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, kCGImageAuxiliaryDataTypeISOGainMap) != nil else {
            throw ExportError("导出图像缺少 HDR 增益图。请确认照片在 Lightroom 的「修改照片」模块中启用了 HDR。")
        }

        if renamex_np(converted.path, output.path, UInt32(RENAME_EXCL)) != 0 {
            let reason = String(cString: strerror(errno))
            throw ExportError("无法保存 \(output.lastPathComponent)：\(reason)")
        }
    }
}
