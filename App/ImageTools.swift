import Foundation
import ImageIO
import UIKit

/// Keep the full source in the app. Only send the bounded, orientation-corrected
/// derivative to the widget. Framing and effects are reversible preset settings.
enum ImageTools {
    // Sample only the processed crop, before text and controls are drawn. A
    // monochrome source is valid, so this result never triggers a repair.
    static func containsColor(_ photo: UIImage) -> Bool? {
        let side = 48
        let format = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        guard let image = photo.cgImage, let rgb = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                                      bytesPerRow: side * 4, space: rgb, bitmapInfo: format),
              let data = context.data else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        return withExtendedLifetime(context) {
            let pixels = data.assumingMemoryBound(to: UInt8.self)
            var colored = 0
            for i in stride(from: 0, to: side * side * 4, by: 4) {
                let r = pixels[i], g = pixels[i + 1], b = pixels[i + 2]
                if max(r, g, b) - min(r, g, b) > 12 { colored += 1 }
            }
            return colored >= 6
        }
    }

    enum ImportError: LocalizedError {
        case unavailable, unsupported

        var errorDescription: String? {
            switch self {
            case .unavailable:
                return "Photos could not load this image. Check that the original is available on your phone."
            case .unsupported:
                return "Couldn’t prepare this image for the widget. Please try a different photo."
            }
        }
    }

    nonisolated static func widgetJPEG(from sourceData: Data) async throws -> Data {
        guard let source = CGImageSourceCreateWithData(sourceData as CFData, nil) else {
            throw ImportError.unsupported
        }
        for edge in [1200, 1000, 840, 640, 480] {
            try Task.checkCancellation()
            let options: [CFString: Any] = [
                kCGImageSourceThumbnailMaxPixelSize: edge,
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true
            ]
            guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
                throw ImportError.unsupported
            }
            let image = UIImage(cgImage: cg)
            for quality in [CGFloat(0.94), 0.86, 0.75, 0.65] {
                try Task.checkCancellation()
                if let bytes = image.jpegData(compressionQuality: quality), bytes.count < 240_000 {
                    return bytes
                }
            }
        }
        throw ImportError.unsupported
    }
}
