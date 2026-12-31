//
//  Converter.swift
//  HDR Gain Map Convert
//
//  Created by Vincent Tsang on 21/11/2024.
//

//
//  main.swift
//  PQHDR_to_GainMapHDR
//  This code will convert PQ HDR file to luminance gain map HDR heic file.
//
//  Created by Luyao Peng on 2024/9/27.
//

import CoreImage
import Foundation
import CoreImage.CIFilterBuiltins

class Converter {
    var src: String
    var dest: String
    var imageQuality: Double
    var colorSpace: String
    var colorDepth: Int
    var SDR: Bool
    var PQ: Bool
    var HLG: Bool
    var MonoGainMap: Bool
    private let highlightAdjustment: Float
    /**
     * outputType: 0: HEIC, 1: JPEG, 2: PNG, 3: TIFF
     */
    var outputType: Int
    
    // Shared context for better resource management
    private static let sharedContext: CIContext = {
        // Create context with safe options - avoid problematic outputColorSpace
        let options: [CIContextOption: Any] = [
            .useSoftwareRenderer: false
        ]
        return CIContext(options: options)
    }()
    
    init(
        src: String, dest: String, imageQuality: Double, colorSpace: String, colorDepth: Int,
        SDR: Bool, PQ: Bool, HLG: Bool, Google: Bool, outputType: Int, highlightAdjustment: Double = 0
    ) {
        self.src = src
        self.dest = dest
        self.imageQuality = imageQuality
        self.colorSpace = colorSpace
        self.colorDepth = colorDepth
        self.SDR = SDR
        self.PQ = PQ
        self.HLG = HLG
        self.MonoGainMap = Google
        self.outputType = outputType
        self.highlightAdjustment = highlightAdjustment.isFinite ? Float(max(-1, min(1, highlightAdjustment))) : 0
    }
    
    deinit {
        // Ensure cleanup of any retained resources
        // The shared context will handle its own cleanup
    }
    
    func convert() -> Int {
        if MonoGainMap {
            return self.convertMonoGainMap()
        } else {
            return self.convertDefault()
        }
    }
    
    private func getFileName(url: URL) -> String {
        switch self.outputType {
        case 0:
            return url.deletingPathExtension().appendingPathExtension("HEIC")
                .lastPathComponent
        case 1:
            return url.deletingPathExtension().appendingPathExtension("JPG")
                .lastPathComponent
        case 2:
            return url.deletingPathExtension().appendingPathExtension("PNG")
                .lastPathComponent
        case 3:
            return url.deletingPathExtension().appendingPathExtension("TIFF")
                .lastPathComponent
        default:
            return url.lastPathComponent
        }
    }
    
    private func convertDefault() -> Int {
        let ctx = Converter.sharedContext // Use shared context for better resource management
        
        let url_hdr = URL(fileURLWithPath: self.src)
        let filename = self.getFileName(url: url_hdr)
        let path_export = URL(fileURLWithPath: self.dest)
        let url_export_image = path_export.appendingPathComponent(filename)
        //let imageoptions
        
        var imagequality: Double? = 0.85
        var sdr_export: Bool = false
        var pq_export: Bool = false
        var hlg_export: Bool = false
        var bit_depth = CIFormat.RGBA8
        
        guard let hdr_image = CIImage(contentsOf: url_hdr, options: [.expandToHDR: true]) else {
            print("Unable to decode image: \(url_hdr.path)")
            return -1
        }
        var sdr_color_space = CGColorSpace.displayP3
        var hdr_color_space = CGColorSpace.displayP3_PQ
        var hlg_color_space = CGColorSpace.displayP3_HLG
        
        let image_color_space = String(describing: hdr_image.colorSpace)
        
        if image_color_space.contains("709") {
            sdr_color_space = CGColorSpace.itur_709
            hdr_color_space = CGColorSpace.itur_709_PQ
            hlg_color_space = CGColorSpace.itur_709_HLG
        }
        if image_color_space.contains("sRGB") {
            sdr_color_space = CGColorSpace.itur_709
            hdr_color_space = CGColorSpace.itur_709_PQ
            hlg_color_space = CGColorSpace.itur_709_HLG
        }
        if image_color_space.contains("2100") {
            sdr_color_space = CGColorSpace.itur_2020_sRGBGamma
            hdr_color_space = CGColorSpace.itur_2100_PQ
            hlg_color_space = CGColorSpace.itur_2100_HLG
        }
        if image_color_space.contains("2020") {
            sdr_color_space = CGColorSpace.itur_2020_sRGBGamma
            hdr_color_space = CGColorSpace.itur_2100_PQ
            hlg_color_space = CGColorSpace.itur_2100_HLG
        }
        if image_color_space.contains("Adobe RGB") {
            sdr_color_space = CGColorSpace.adobeRGB1998
            hdr_color_space = CGColorSpace.adobeRGB1998
            hlg_color_space = CGColorSpace.adobeRGB1998
        }
        
        
        if self.imageQuality > 1 {
            imagequality = self.imageQuality / 100
        } else {
            imagequality = self.imageQuality
        }
        
        if self.SDR {
            if self.PQ || self.HLG {
                debugPrint("Error: Only one type of export can be specified.")
                return -1
            }
            sdr_export = true
        }
        
        if self.PQ {
            if self.SDR || self.HLG {
                debugPrint("Error: Only one type of export can be specified.")
                return -1
            }
            pq_export = true
        }
        
        if self.HLG {
            if self.SDR || self.PQ {
                debugPrint("Error: Only one type of export can be specified.")
                return -1
            }
            hlg_export = true
        }
        
        if self.colorDepth == 10 {
            bit_depth = CIFormat.RGB10
        }
        
        if self.colorDepth == 16 {
            bit_depth = CIFormat.RGBX16
        }
        
        switch self.colorSpace {
        case "srgb", "709", "rec709", "rec.709", "bt709", "bt,709", "itu709", "sRGB":
            sdr_color_space = CGColorSpace.itur_709
            hdr_color_space = CGColorSpace.itur_709_PQ
            hlg_color_space = CGColorSpace.itur_709_HLG
        case "p3", "dcip3", "dci-p3", "dci.p3", "displayp3", "P3":
            sdr_color_space = CGColorSpace.displayP3
            hdr_color_space = CGColorSpace.displayP3_PQ
            hlg_color_space = CGColorSpace.displayP3_HLG
        case "rec2020", "2020", "rec.2020", "bt2020", "itu2020", "2100", "rec2100", "rec.2100",
            "Rec. 2020":
            sdr_color_space = CGColorSpace.itur_2020_sRGBGamma
            hdr_color_space = CGColorSpace.itur_2100_PQ
            hlg_color_space = CGColorSpace.itur_2100_HLG
        default:
            debugPrint(
                "Error: The colorSpace argument requires color space argument. (srgb, p3, rec2020)")
        }

        let exportsGainMap = !SDR && !PQ && !HLG && (outputType == 0 || outputType == 1)
        let hdrForExport: CIImage
        let tonemapped_sdrimage: CIImage
        if exportsGainMap {
            guard let pair = gainMapImages(from: hdr_image, outputColorSpace: sdr_color_space) else {
                print("Unable to prepare the HDR gain map and SDR base.")
                return -1
            }
            (hdrForExport, tonemapped_sdrimage) = pair
        } else {
            (hdrForExport, tonemapped_sdrimage) = (hdr_image, makeSDRBase(from: hdr_image))
        }

        while sdr_export {
            let sdr_export_options = NSDictionary(dictionary: [
                kCGImageDestinationLossyCompressionQuality: imagequality ?? 0.90
            ])
            switch self.outputType {
            case 0:
                do {
                    try ctx.writeHEIFRepresentation(of: tonemapped_sdrimage,
                                                     to: url_export_image,
                                                     format: bit_depth,
                                                     colorSpace: CGColorSpace(name: sdr_color_space)!,
                                                     options: sdr_export_options as! [CIImageRepresentationOption: Any])
                } catch {
                    print("Error writing SDR HEIF: \(error)")
                    return -1
                }
            case 1:
                do {
                    try ctx.writeJPEGRepresentation(of: tonemapped_sdrimage,
                                                     to: url_export_image,
                                                     colorSpace: CGColorSpace(name: sdr_color_space)!,
                                                     options: sdr_export_options as! [CIImageRepresentationOption: Any])
                } catch {
                    print("Error writing SDR JPEG: \(error)")
                    return -1
                }
            case 2:
                do {
                    try ctx.writePNGRepresentation(of: tonemapped_sdrimage,
                                                    to: url_export_image,
                                                    format: bit_depth,
                                                    colorSpace: CGColorSpace(name: sdr_color_space)!,
                                                    options: sdr_export_options as! [CIImageRepresentationOption: Any])
                } catch {
                    print("Error writing SDR PNG: \(error)")
                    return -1
                }
            case 3:
                do {
                    try ctx.writeTIFFRepresentation(of: tonemapped_sdrimage,
                                                     to: url_export_image,
                                                     format: bit_depth,
                                                     colorSpace: CGColorSpace(name: sdr_color_space)!,
                                                     options: sdr_export_options as! [CIImageRepresentationOption: Any])
                } catch {
                    print("Error writing SDR TIFF: \(error)")
                    return -1
                }
            default:
                return -1
            }
            return 0
        }
        
        while hlg_export {
            let hlg_export_options = NSDictionary(dictionary: [
                kCGImageDestinationLossyCompressionQuality: imagequality ?? 0.85
            ])
            switch self.outputType {
            case 0:
                do {
                    try ctx.writeHEIF10Representation(
                        of: hdr_image,
                        to: url_export_image,
                        colorSpace: CGColorSpace(name: hlg_color_space)!,
                        options: hlg_export_options as! [CIImageRepresentationOption: Any])
                } catch {
                    print("Error writing HLG HEIF: \(error)")
                    return -1
                }
            case 1:
                do {
                    try ctx.writeJPEGRepresentation(of: tonemapped_sdrimage,
                                                     to: url_export_image,
                                                     colorSpace: CGColorSpace(name: hdr_color_space)!,
                                                     options: hlg_export_options as! [CIImageRepresentationOption: Any])
                } catch {
                    print("Error writing HLG JPEG: \(error)")
                    return -1
                }
            case 2:
                do {
                    try ctx.writePNGRepresentation(of: tonemapped_sdrimage,
                                                    to: url_export_image,
                                                    format: bit_depth,
                                                    colorSpace: CGColorSpace(name: hdr_color_space)!,
                                                    options: hlg_export_options as! [CIImageRepresentationOption: Any])
                } catch {
                    print("Error writing HLG PNG: \(error)")
                    return -1
                }
            case 3:
                do {
                    try ctx.writeTIFFRepresentation(of: tonemapped_sdrimage,
                                                     to: url_export_image,
                                                     format: bit_depth,
                                                     colorSpace: CGColorSpace(name: hdr_color_space)!,
                                                     options: hlg_export_options as! [CIImageRepresentationOption: Any])
                } catch {
                    print("Error writing HLG TIFF: \(error)")
                    return -1
                }
            default:
                return -1
            }
            return 0
        }
        
        while pq_export {
            let pq_export_options = NSDictionary(dictionary: [
                kCGImageDestinationLossyCompressionQuality: imagequality ?? 0.85
            ])
            switch self.outputType {
            case 0:
                do {
                    try ctx.writeHEIF10Representation(
                        of: hdr_image,
                        to: url_export_image,
                        colorSpace: CGColorSpace(name: hdr_color_space)!,
                        options: pq_export_options as! [CIImageRepresentationOption: Any])
                } catch {
                    print("Error writing PQ HEIF: \(error)")
                    return -1
                }
            case 1:
                do {
                    try ctx.writeJPEGRepresentation(of: tonemapped_sdrimage,
                                                     to: url_export_image,
                                                     colorSpace: CGColorSpace(name: hdr_color_space)!,
                                                     options: pq_export_options as! [CIImageRepresentationOption: Any])
                } catch {
                    print("Error writing PQ JPEG: \(error)")
                    return -1
                }
            case 2:
                do {
                    try ctx.writePNGRepresentation(of: tonemapped_sdrimage,
                                                    to: url_export_image,
                                                    format: bit_depth,
                                                    colorSpace: CGColorSpace(name: hdr_color_space)!,
                                                    options: pq_export_options as! [CIImageRepresentationOption: Any])
                } catch {
                    print("Error writing PQ PNG: \(error)")
                    return -1
                }
            case 3:
                do {
                    try ctx.writeTIFFRepresentation(of: tonemapped_sdrimage,
                                                     to: url_export_image,
                                                     format: bit_depth,
                                                     colorSpace: CGColorSpace(name: hdr_color_space)!,
                                                     options: pq_export_options as! [CIImageRepresentationOption: Any])
                } catch {
                    print("Error writing PQ TIFF: \(error)")
                    return -1
                }
            default:
                return -1
            }
            return 0
        }
        
        let exportOptions: [CIImageRepresentationOption: Any] = [
            CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): imagequality ?? 0.85,
            .hdrImage: hdrForExport,
        ]
        switch self.outputType {
        case 0:
            do {
                try ctx.writeHEIFRepresentation(of: tonemapped_sdrimage,
                                                 to: url_export_image,
                                                 format: bit_depth,
                                                 colorSpace: CGColorSpace(name: sdr_color_space)!,
                                                 options: exportOptions)
            } catch {
                print("Error writing HEIF: \(error)")
                return -1
            }
        case 1:
            do {
                try ctx.writeJPEGRepresentation(of: tonemapped_sdrimage,
                                                 to: url_export_image,
                                                 colorSpace: CGColorSpace(name: sdr_color_space)!,
                                                 options: exportOptions)
            } catch {
                print("Error writing JPEG: \(error)")
                return -1
            }
        case 2:
            do {
                try ctx.writePNGRepresentation(of: tonemapped_sdrimage,
                                                to: url_export_image,
                                                format: bit_depth,
                                                colorSpace: CGColorSpace(name: sdr_color_space)!,
                                                options: exportOptions)
            } catch {
                print("Error writing PNG: \(error)")
                return -1
            }
        case 3:
            do {
                try ctx.writeTIFFRepresentation(of: tonemapped_sdrimage,
                                                 to: url_export_image,
                                                 format: bit_depth,
                                                 colorSpace: CGColorSpace(name: sdr_color_space)!,
                                                 options: exportOptions)
            } catch {
                print("Error writing TIFF: \(error)")
                return -1
            }
        default:
            return -1
        }
        
        return 0
    }
    
    // Core Image encodes the ratio of .hdrImage to the primary image as an ISO gain map.
    // Always compute the primary image from the unmodified source, even for manual edits.
    private func gainMapImages(from image: CIImage, outputColorSpace: CFString) -> (hdr: CIImage, sdr: CIImage)? {
        let linearName: CFString
        let weights: CIVector
        if CFEqual(outputColorSpace, CGColorSpace.displayP3) {
            linearName = CGColorSpace.extendedLinearDisplayP3
            weights = CIVector(x: 0.228975, y: 0.691739, z: 0.079286)
        } else if CFEqual(outputColorSpace, CGColorSpace.itur_2020_sRGBGamma) {
            linearName = CGColorSpace.extendedLinearITUR_2020
            weights = CIVector(x: 0.2627, y: 0.6780, z: 0.0593)
        } else {
            linearName = CGColorSpace.extendedLinearSRGB
            weights = CIVector(x: 0.2126, y: 0.7152, z: 0.0722)
        }

        guard !image.extent.isEmpty, !image.extent.isInfinite,
              let space = CGColorSpace(name: linearName),
              let linear = image.matchedFromWorkingSpace(to: space) else { return nil }

        let range = Self.highlightRange(linear, weights: weights, declared: image.contentHeadroom)
        let mapped = makeSDRBase(from: image)
        guard let target = mapped.matchedFromWorkingSpace(to: space) else { return nil }

        guard let baseLinear = Self.gainMapBaseKernel?.apply(
                extent: image.extent, arguments: [linear, target, weights, range.shoulder, range.mix]
              ), let base = baseLinear.matchedToWorkingSpace(from: space),
              let adjusted = Self.gainMapTargetKernel?.apply(
                extent: image.extent, arguments: [linear, baseLinear, weights, highlightAdjustment * 0.5]
              )?.matchedToWorkingSpace(from: space) else { return nil }
        guard range.headroom > 1 else { return (adjusted, base) }

        // Color kernels drop contentHeadroom. Tag the HDR target separately
        // from the SDR curve so that limited displays can interpolate the gain.
        guard let rendered = Self.sharedContext.createCGImage(
            adjusted, from: image.extent, format: .RGBAh, colorSpace: space, deferred: true
        ) else { return nil }
        let tagged = CIImage(cgImage: rendered, options: [.contentHeadroom: range.headroom])
        return (tagged, base)
    }

    // Meter a bounded preview in linear output RGB. Ignore isolated specular
    // pixels and use the area near the SDR shoulder to transition continuously
    // between the native mapping and the wider highlight range.
    private static func highlightRange(_ linear: CIImage, weights: CIVector, declared: Float)
        -> (headroom: Float, shoulder: Float, mix: Float) {
        let scale = min(1, 512 / max(linear.extent.width, linear.extent.height))
        let preview = linear.transformed(by: CGAffineTransform(scaleX: scale, y: scale),
                                         highQualityDownsample: true)
        let bounds = preview.extent.integral
        let width = Int(bounds.width)
        var samples = [SIMD4<Float>](repeating: .zero, count: width * Int(bounds.height))
        samples.withUnsafeMutableBytes { bytes in
            sharedContext.render(preview, toBitmap: bytes.baseAddress!, rowBytes: width * MemoryLayout<SIMD4<Float>>.stride,
                                 bounds: bounds, format: .RGBAf, colorSpace: nil)
        }
        let r = Float(weights.x), g = Float(weights.y), b = Float(weights.z)
        var peaks: [Float] = []
        peaks.reserveCapacity(samples.count)
        var bright: Float = 0
        for p in samples where p.w > 0.5 {
            let peak = max(p.x, p.y, p.z) / p.w
            let y = (p.x * r + p.y * g + p.z * b) / p.w
            guard peak.isFinite, y.isFinite else { continue }
            peaks.append(peak)
            // Fractional coverage avoids a jump as a gradient crosses white.
            bright += min(1, max(0, (y - 3.5) / 0.75))
        }
        guard !peaks.isEmpty else { return (declared, declared, 0) }
        peaks.sort()
        // Use the 99.9th percentile instead of a single pixel to set the
        // adapted range. Below 0.3% coverage keep the previous rendering,
        // reaching full adaptation at 3% weighted coverage.
        let peak = peaks[(peaks.count - 1) * 999 / 1000]
        let fraction = bright / Float(peaks.count)
        let t = min(1, max(0, (fraction - 0.003) / 0.027))
        let mix = t * t * (3 - 2 * t)
        let headroom = declared + mix * max(0, peak - declared)
        return (headroom, max(peak, 4), mix)
    }

    // Retain the 2.5 base until a channel reaches SDR white. Then allow a
    // limited lift in the remaining channels towards the system SDR luminance.
    private static let gainMapBaseKernel = CIColorKernel(source: """
        kernel vec4 gainMapBase(__sample source, __sample mapped, vec3 weights, float shoulder, float amount) {
            if (source.a <= 0.0) return source;
            vec3 rgb = max(source.rgb, vec3(0.0));
            float peak = max(rgb.r, max(rgb.g, rgb.b));
            float y = dot(rgb, weights);
            if (y <= 0.00001) return mapped;
            float target = max(dot(mapped.rgb, weights), 0.0);
            float scale = min(target / y, source.a / peak);
            vec3 base = rgb * scale;
            float level = dot(base, weights) / source.a;
            if (level > 0.65 && y > source.a && target * peak > source.a * y) {
                // Avoid washing out saturated colors. Lift at most 75% of the gap
                // and never add more than 2% of SDR white in linear luminance.
                vec3 room = max(min(rgb * (target / y), vec3(source.a)) - base, vec3(0.0));
                float lift = dot(room, weights) / source.a;
                float blend = smoothstep(0.65, 0.80, level) * min(0.75, 0.020 / max(lift, 0.0001));
                base += blend * room;
            }
            if (amount > 0.0 && peak > source.a) {
                // Reserve the upper SDR codes for equal steps in stops above
                // 2x white. Join the native curve with a smooth minimum, then
                // gently roll off the rare pixels beyond the measured range.
                float p = peak / source.a;
                float high = max(0.0, log2(p * 0.5));
                float limit = 0.80 + 0.175 * high / log2(shoulder * 0.5);
                float excess = max(limit - 0.975, 0.0);
                limit = min(limit, 0.975) + excess / (1.0 + 40.0 * excess);
                float nativePeak = peak * scale / source.a;
                float d = max(0.04 - abs(nativePeak - limit), 0.0);
                float soft = min(nativePeak, limit) - d * d / 0.16;
                float weight = amount * smoothstep(0.5, 0.78, level);
                base = mix(base, rgb * (soft / p), weight);
            }
            return vec4(base, source.a);
        }
        """)

    // Core Image on macOS 15 derives scalar gain from the ratio of channel peaks.
    // Compensate for the lifted SDR channels so (peakHDR / peakSDR) * correction
    // equals Y_HDR / Y_SDR. This preserves luminance, with a small chroma tradeoff.
    private static let gainMapTargetKernel = CIColorKernel(source: """
        kernel vec4 gainMapTarget(__sample source, __sample base, vec3 weights, float ev) {
            if (source.a <= 0.0) return source;
            float y = dot(source.rgb, weights) / source.a;
            float weight = smoothstep(0.0, log2(3.0), log2(max(y, 1.0)));
            float correction = 1.0;
            if (y > 1.0 && dot(base.rgb, weights) > 0.65 * source.a) {
                float peak = max(source.r, max(source.g, source.b));
                float basePeak = max(base.r, max(base.g, base.b));
                correction = min(1.0, (y * source.a / peak) * (basePeak / dot(base.rgb, weights)));
            }
            return vec4(source.rgb * (correction * exp2(ev * weight)), source.a);
        }
        """)

    private func makeSDRBase(from image: CIImage) -> CIImage {
        image.applyingFilter("CIToneMapHeadroom", parameters: ["inputTargetHeadroom": 1.0])
    }

    private func peakHeadroom(of image: CIImage) -> Float {
        guard !image.extent.isEmpty, !image.extent.isInfinite else { return 1.0 }
        let peak = image.applyingFilter("CIAreaMaximum", parameters: [
            kCIInputExtentKey: CIVector(cgRect: image.extent),
        ])
        var channels = [Float](repeating: 0, count: 4)
        channels.withUnsafeMutableBytes { buffer in
            Converter.sharedContext.render(peak, toBitmap: buffer.baseAddress!, rowBytes: buffer.count,
                                           bounds: peak.extent, format: .RGBAf, colorSpace: nil)
        }
        let rgb = channels.prefix(3).filter(\.isFinite)
        return max(1.0, rgb.max() ?? 1.0)
    }

    private func imageWithMeasuredHeadroom(_ image: CIImage, from url: URL, peak: Float) -> CIImage {
        guard peak > image.contentHeadroom else { return image }
        // TIFF's inferred headroom can be missing or smaller than its brightest pixels.
        return CIImage(contentsOf: url, options: [
            .expandToHDR: true, .contentHeadroom: peak,
        ]) ?? image
    }

    // Compile the small color kernel at runtime so the local build needs no Metal toolchain.
    // Encode the inverse of Apple's documented SDR × (1 + (headroom - 1) × gain) formula.
    // macOS 15.5 decodes this auxiliary channel with the sRGB EOTF.
    private static let monoGainKernel = CIColorKernel(source: """
        kernel vec4 monoGain(__sample hdr, __sample sdr, float headroom) {
            vec3 weights = vec3(0.2126, 0.7152, 0.0722);
            float lumaHDR = dot(hdr.rgb, weights);
            float lumaSDR = dot(sdr.rgb, weights);
            float ratio = lumaSDR > 0.00001 ? lumaHDR / lumaSDR : 1.0;
            float gain = clamp((ratio - 1.0) / (headroom - 1.0), 0.0, 1.0);
            float encoded = gain <= 0.0031308 ? 12.92 * gain : 1.055 * pow(gain, 1.0 / 2.4) - 0.055;
            return vec4(vec3(encoded), 1.0);
        }
        """)

    private func convertMonoGainMap() -> Int {
        guard outputType == 0 || outputType == 1 else {
            print("Monochrome gain map export requires HEIF or JPEG.")
            return -1
        }

        let sourceURL = URL(fileURLWithPath: src)
        let outputURL = URL(fileURLWithPath: dest).appendingPathComponent(getFileName(url: sourceURL))
        guard let hdrImage = CIImage(contentsOf: sourceURL, options: [.expandToHDR: true]),
              !hdrImage.extent.isEmpty, !hdrImage.extent.isInfinite else {
            print("Unable to decode image: \(sourceURL.path)")
            return -1
        }

        let context = Converter.sharedContext
        let measuredHeadroom = peakHeadroom(of: hdrImage)
        let headroom = max(2.0, measuredHeadroom)
        let hdrForExport = imageWithMeasuredHeadroom(hdrImage, from: sourceURL, peak: measuredHeadroom)
        let toneMapped = hdrForExport.applyingFilter(
            "CIToneMapHeadroom", parameters: ["inputSourceHeadroom": measuredHeadroom, "inputTargetHeadroom": 1.0]
        )

        let colorSpaceName: CFString
        switch colorSpace {
        case "sRGB":
            colorSpaceName = CGColorSpace.itur_709
        case "Rec. 2020":
            colorSpaceName = CGColorSpace.itur_2020_sRGBGamma
        default:
            colorSpaceName = CGColorSpace.displayP3
        }
        // Match the bounded SDR pixels that will actually be stored alongside the map.
        guard let outputColorSpace = CGColorSpace(name: colorSpaceName),
              let sdrImage = toneMapped.matchedFromWorkingSpace(to: outputColorSpace)?
                .applyingFilter("CIColorClamp", parameters: [
                    "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
                    "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1),
                ])
                .matchedToWorkingSpace(from: outputColorSpace) else {
            print("Unable to map the SDR base to the output color space.")
            return -1
        }
        guard let gain = Converter.monoGainKernel?.apply(
            extent: hdrForExport.extent, arguments: [hdrForExport, sdrImage, headroom]
        ), let graySpace = CGColorSpace(name: CGColorSpace.linearGray),
           let linearRGB = CGColorSpace(name: CGColorSpace.extendedLinearSRGB) else {
            print("Unable to render a monochrome HDR gain map.")
            return -1
        }
        // Render floats before quantizing. An 8-bit Core Image render can tone-map a PQ TIFF's gain values.
        let bounds = gain.extent.integral
        let width = Int(bounds.width)
        let height = Int(bounds.height)
        let stripHeight = min(128, height)
        var samples = [Float](repeating: 0, count: width * stripHeight * 4)
        var gainBytes = Data(count: width * height)
        gainBytes.withUnsafeMutableBytes { (bytes: UnsafeMutableRawBufferPointer) in
            for row in stride(from: 0, to: height, by: stripHeight) {
                let rows = min(stripHeight, height - row)
                let strip = CGRect(x: bounds.minX, y: bounds.maxY - CGFloat(row + rows),
                                   width: bounds.width, height: CGFloat(rows))
                samples.withUnsafeMutableBytes { bitmap in
                    context.render(gain, toBitmap: bitmap.baseAddress!, rowBytes: width * 16,
                                   bounds: strip, format: .RGBAf, colorSpace: linearRGB)
                }
                for index in 0..<(width * rows) {
                    let sample = samples[index * 4]
                    let clamped = sample.isFinite ? min(max(sample, 0), 1) : 0
                    bytes[row * width + index] = UInt8((clamped * 255).rounded())
                }
            }
        }
        let grayGain = CIImage(bitmapData: gainBytes, bytesPerRow: width, size: bounds.size,
                               format: .L8, colorSpace: graySpace)

        let stops = log2(headroom)
        var properties = hdrImage.properties
        let makerKey = kCGImagePropertyMakerAppleDictionary as String
        var maker = properties[makerKey] as? [String: Any] ?? [:]
        switch stops {
        case 2.3...:
            maker["33"] = Float(1)
            maker["48"] = (3.0 - stops) / 70.0
        case 1.8..<2.3:
            maker["33"] = Float(1)
            maker["48"] = (2.30303 - stops) / 0.303
        case 1.6..<1.8:
            maker["33"] = Float(0)
            maker["48"] = (1.8 - stops) / 20.0
        default:
            maker["33"] = Float(0)
            maker["48"] = (1.60101 - stops) / 0.101
        }
        properties[makerKey] = maker

        let quality = imageQuality > 1 ? imageQuality / 100 : imageQuality
        let options: [CIImageRepresentationOption: Any] = [
            CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): quality,
            .hdrGainMapImage: grayGain,
        ]
        let base = sdrImage.settingProperties(properties)
        do {
            if outputType == 0 {
                try context.writeHEIFRepresentation(of: base, to: outputURL,
                                                     format: colorDepth == 10 ? .RGB10 : .RGBA8,
                                                     colorSpace: outputColorSpace, options: options)
            } else {
                try context.writeJPEGRepresentation(of: base, to: outputURL,
                                                     colorSpace: outputColorSpace, options: options)
            }
            return 0
        } catch {
            print("Error writing monochrome gain map: \(error)")
            return -1
        }
    }
}
