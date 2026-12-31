import Foundation
import CoreGraphics
import ImageIO

let p3 = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)!
print("file,headroom,visible_pixels,Y_at_limit,any_channel_at_limit,percent_Y,percent_any_channel")
for path in CommandLine.arguments.dropFirst() {
    let url = URL(fileURLWithPath: path)
    let src = CGImageSourceCreateWithURL(url as CFURL, nil)!
    let options = [kCGImageSourceDecodeRequest: kCGImageSourceDecodeToHDR,
                   kCGImageSourceShouldCacheImmediately: true] as CFDictionary
    let image = CGImageSourceCreateImageAtIndex(src, 0, options)!
    let w = image.width, h = image.height
    for target: Float in [2, 4, 6, 8, 12, 16] {
        autoreleasepool {
            let format = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue |
                CGBitmapInfo.floatComponents.rawValue
            let bitmap = CGContext(data: nil, width: w, height: h, bitsPerComponent: 16, bytesPerRow: 0,
                                   space: p3, bitmapInfo: format)!
            precondition(bitmap.setEDRTargetHeadroom(target))
            precondition(bitmap.draw(image, in: CGRect(x: 0,y: 0,width: w,height: h), by: .default, options: nil))
            var total = 0, bright = 0, clipped = 0
            let limit = target * 0.999
            for y in 0..<h {
                let row = bitmap.data!.advanced(by: y * bitmap.bytesPerRow).assumingMemoryBound(to: SIMD4<Float16>.self)
                for x in 0..<w {
                    let p = SIMD4<Float>(row[x])
                    if p.w <= 0 { continue }
                    total += 1
                    if p.x * 0.228975 + p.y * 0.691739 + p.z * 0.079286 >= limit { bright += 1 }
                    if max(p.x, p.y, p.z) >= limit { clipped += 1 }
                }
            }
            print("\(url.lastPathComponent),\(target),\(total),\(bright),\(clipped),\(Double(bright)*100/Double(total)),\(Double(clipped)*100/Double(total))")
        }
    }
}
