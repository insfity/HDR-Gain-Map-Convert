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
        let (hdrForExport, tonemapped_sdrimage) = exportsGainMap
            ? gainMapImages(from: hdr_image, sourceURL: url_hdr, outputColorSpace: sdr_color_space)
            : (hdr_image, makeSDRBase(from: hdr_image))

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
    
    private func gainMapImages(from image: CIImage, sourceURL: URL, outputColorSpace: CFString) -> (hdr: CIImage, sdr: CIImage) {
        let peak = peakHeadroom(of: image)
        let headroomSteps: Float = highlightAdjustment > 0 ? 0.12 : 0.08
        let headroomScale = exp2(headroomSteps * highlightAdjustment)
        let minimumTargetHeadroom: Float = 4.25
        let maximumTargetHeadroom: Float = 5.45
        guard min(image.contentHeadroom, peak) > minimumTargetHeadroom else {
            let hdr = imageWithMeasuredHeadroom(image, from: sourceURL, peak: peak)
            let base = makeSDRBase(from: hdr)
            guard highlightAdjustment != 0, hdr.contentHeadroom > 1 else { return (hdr, base) }
            let target = max(1.01, hdr.contentHeadroom * headroomScale)
            let adjustedHDR = hdr.applyingFilter("CIToneMapHeadroom", parameters: [
                "inputSourceHeadroom": hdr.contentHeadroom, "inputTargetHeadroom": target,
            ])
            return (adjustedHDR, adjustSDRTones(base, source: image, fraction: 0))
        }

        // Keep room for the highlight shoulder even when the input is just above the target.
        let nominalTarget = max(minimumTargetHeadroom, min(maximumTargetHeadroom, 0.96 * peak))
        let target = max(minimumTargetHeadroom, min(nominalTarget * headroomScale, 0.96 * peak))
        let nominalSourceHeadroom = max(image.contentHeadroom, target + 0.55)
        // Adjust the shoulder as well as the peak so the bright region responds across the slider.
        let sourceHeadroom = min(peak, highlightAdjustment > 0
            ? max(target + 0.08, nominalSourceHeadroom - 0.64 * highlightAdjustment)
            : nominalSourceHeadroom * exp2(-0.45 * highlightAdjustment))
        let hdr = image.applyingFilter("CIToneMapHeadroom", parameters: [
            "inputSourceHeadroom": sourceHeadroom, "inputTargetHeadroom": target,
        ])

        let fraction = (nominalTarget - minimumTargetHeadroom) / (maximumTargetHeadroom - minimumTargetHeadroom)
        let sdr = retainHighlightColor(from: image, in: makeSDRBase(from: hdr),
                                       outputColorSpace: outputColorSpace, strength: 0.5 * fraction)
        return (hdr, adjustSDRTones(sdr, source: image, fraction: fraction))
    }

    private func adjustSDRTones(_ image: CIImage, source: CIImage, fraction: Float) -> CIImage {
        // A brighter SDR midtone anchor offsets Preview's gain-map interpolation as HDR headroom rises.
        let gamma = 1 - 0.14 * fraction - 0.045 * highlightAdjustment
        let highlightTrimEV = 0.06 * fraction
        return Converter.sdrToneKernel?.apply(
            extent: image.extent, arguments: [image, source, gamma, highlightTrimEV, 0.60 * highlightAdjustment]
        ) ?? image
    }

    private func retainHighlightColor(from source: CIImage, in sdr: CIImage,
                                      outputColorSpace: CFString, strength: Float) -> CIImage {
        let linearSpaceName: CFString
        let lumaWeights: CIVector
        if CFEqual(outputColorSpace, CGColorSpace.displayP3) {
            linearSpaceName = CGColorSpace.extendedLinearDisplayP3
            lumaWeights = CIVector(x: 0.228975, y: 0.691739, z: 0.079287)
        } else if CFEqual(outputColorSpace, CGColorSpace.itur_2020_sRGBGamma) {
            linearSpaceName = CGColorSpace.extendedLinearITUR_2020
            lumaWeights = CIVector(x: 0.2627, y: 0.6780, z: 0.0593)
        } else if CFEqual(outputColorSpace, CGColorSpace.itur_709) {
            linearSpaceName = CGColorSpace.extendedLinearSRGB
            lumaWeights = CIVector(x: 0.2126, y: 0.7152, z: 0.0722)
        } else {
            return sdr
        }
        guard strength > 0, let linearSpace = CGColorSpace(name: linearSpaceName),
              let original = source.matchedFromWorkingSpace(to: linearSpace),
              let base = sdr.matchedFromWorkingSpace(to: linearSpace),
              let corrected = Converter.highlightColorKernel?.apply(
                extent: sdr.extent, arguments: [original, base, lumaWeights, strength]
              ), let result = corrected.matchedToWorkingSpace(from: linearSpace) else { return sdr }
        return result
    }

    private static let highlightColorKernel = CIColorKernel(source: """
        kernel vec4 retainColor(__sample source, __sample base, vec3 weights, float strength) {
            if (source.a <= 0.0) return base;
            float sourceLuma = dot(source.rgb, weights);
            float baseLuma = dot(base.rgb, weights);
            if (sourceLuma <= source.a || baseLuma <= 0.0) return base;
            float brightest = max(source.r, max(source.g, source.b));
            float scale = min(baseLuma / sourceLuma, source.a / brightest);
            float amount = strength * smoothstep(1.0, 2.0, sourceLuma / source.a);
            return vec4(mix(base.rgb, source.rgb * scale, amount), base.a);
        }
        """)

    // Use one multiplier for all channels so the gain map can reconstruct saturated colors.
    private static let sdrToneKernel = CIColorKernel(source: """
        kernel vec4 adjustSDRTones(__sample pixel, __sample source, float gamma, float highlightTrimEV, float adjustmentEV) {
            if (pixel.a <= 0.0) return pixel;
            float brightest = max(pixel.r, max(pixel.g, pixel.b)) / pixel.a;
            if (brightest <= 0.0) return pixel;
            float lift = pow(min(brightest, 1.0), gamma - 1.0);
            float liftedBrightness = brightest * lift;
            float highlightWeight = smoothstep(0.65, 1.0, liftedBrightness);
            float trim = exp2(-highlightTrimEV * highlightWeight);
            float sourceLuma = dot(source.rgb, vec3(0.2126, 0.7152, 0.0722)) / max(source.a, 0.0001);
            float manualWeight = smoothstep(1.0, 3.5, sourceLuma);
            float manual = exp2(adjustmentEV * manualWeight);
            if (manual > 1.0) manual = min(manual, max(1.0, 1.0 / (liftedBrightness * trim)));
            return vec4(pixel.rgb * (lift * trim * manual), pixel.a);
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
