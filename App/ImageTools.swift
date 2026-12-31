import Foundation
import ImageIO
import UIKit

/// Keep the full source in the app. Only send the bounded, orientation-corrected
/// derivative to the widget. Framing and effects are reversible preset settings.
enum ImageTools {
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
