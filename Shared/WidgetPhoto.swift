import Accelerate
import ImageIO
import UIKit

// Use the same aspect-fill rectangle for live editing and timeline rendering.
// Pan is a fraction of the available travel, measured from the center.
enum WidgetPhoto {
    static func placement(of source: CGSize, in size: CGSize, preset: Preset) -> CGRect {
        let fit = max(size.width / max(1, source.width), size.height / max(1, source.height))
        let scale = fit * CGFloat(min(4, max(1, preset.zoom)))
        let w = source.width * scale
        let h = source.height * scale
        let x = (size.width - w) * (1 - CGFloat(min(1, max(-1, preset.panX)))) / 2
        let y = (size.height - h) * (1 - CGFloat(min(1, max(-1, preset.panY)))) / 2
        return CGRect(x: x, y: y, width: w, height: h)
    }

    // Archive just the visible pixels. The photo is always a single opaque RGB image,
    // even when the user wants zoom, brightness or blur. Never flatten the controls.
    nonisolated static func prepare(_ data: Data, preset: Preset, size: CGSize, scale: CGFloat) -> UIImage? {
        guard size.width.isFinite, size.height.isFinite, size.width >= 1, size.height >= 1,
              scale.isFinite, scale > 0 else { return nil }
        let density = min(scale, 3, 1200 / max(size.width, size.height),
                          (1_100_000 / (size.width * size.height)).squareRoot())
        guard density.isFinite, density > 0 else { return nil }
        let width = max(1, Int((size.width * density).rounded()))
        let height = max(1, Int((size.height * density).rounded()))
        let pixels = CGSize(width: width, height: height)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue |
                                          CGBitmapInfo.byteOrder32Big.rawValue) else { return nil }
        let drawn = autoreleasepool { () -> Bool in
            guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return false }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1200,
                kCGImageSourceShouldCacheImmediately: true
            ]
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return false }
            let frame = placement(of: CGSize(width: image.width, height: image.height), in: pixels, preset: preset)
            // Core Graphics uses a bottom-left origin. The editor uses a top-left origin.
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: frame.minX, y: pixels.height - frame.maxY,
                                           width: frame.width, height: frame.height))
            return true
        }
        guard drawn else { return nil }
        let brightness = min(0.5, max(-0.5, preset.brightness))
        let radius = CGFloat(min(10, max(0, preset.blur))) * density
        if brightness != 0 || radius > 0 {
            guard adjust(context, brightness: brightness, radius: radius) else { return nil }
        }
        guard let image = context.makeImage() else { return nil }
        return UIImage(cgImage: image, scale: density, orientation: .up).withRenderingMode(.alwaysOriginal)
    }

    // Only allocate scratch space for explicit adjustments. Use a shared lookup
    // table across the three color channels and keep edges opaque when blurring.
    private static func adjust(_ context: CGContext, brightness: Double, radius: CGFloat) -> Bool {
        guard let bytes = context.data else { return false }
        let length = context.height * context.bytesPerRow
        guard let scratch = malloc(length) else { return false }
        defer { free(scratch) }
        var input = vImage_Buffer(data: bytes, height: vImagePixelCount(context.height),
                                  width: vImagePixelCount(context.width), rowBytes: context.bytesPerRow)
        var output = input
        output.data = scratch
        if brightness != 0 {
            let offset = Int((brightness * 255).rounded())
            let values = (0...255).map { UInt8(clamping: $0 + offset) }
            let alpha = (0...255).map { UInt8($0) }
            guard vImageTableLookUp_ARGB8888(&input, &output, alpha, values, values, values,
                                             vImage_Flags(kvImageNoFlags)) == kvImageNoError else { return false }
            swap(&input, &output)
        }
        if radius > 0 {
            let kernel = UInt32(max(1, Int(radius.rounded())) * 2 + 1)
            for _ in 0..<3 {
                guard vImageBoxConvolve_ARGB8888(&input, &output, nil, 0, 0, kernel, kernel, nil,
                                                 vImage_Flags(kvImageEdgeExtend)) == kvImageNoError else { return false }
                swap(&input, &output)
            }
        }
        if input.data == scratch { memcpy(bytes, scratch, length) }
        return true
    }
}
