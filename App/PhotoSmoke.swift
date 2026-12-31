#if targetEnvironment(simulator) && DEBUG
import SwiftUI
import UIKit

// Exercise the same JPEG, storage, crop and SwiftUI code as a Home Screen photo.
// The simulator draws synthetic bars and never requests access to a photo library.
@MainActor enum PhotoSmoke {
    private static let size = CGSize(width: 336, height: 162)

    static func run(folder: URL) async throws -> String {
        let first = UUID(), replacement = UUID(), mono = UUID()
        defer {
            Store.removePhoto(first)
            Store.removePhoto(replacement)
            Store.removePhoto(mono)
        }
        try await saveBars([.red, .green, .blue], id: first)
        let habits = ["Walk", "Write", "Stretch", "Read"].map { Habit(name: $0) }
        let date = Date()
        var presets = Layout.allCases.map { style in
            var preset = Preset(name: style.rawValue, habitIDs: habits.map(\.id), photoID: first)
            preset.useDesign(style)
            return preset
        }
        for preset in presets {
            let image = try render(preset, habits, date, expected: [0, 1, 2])
            if preset.style == .quad {
                guard let bytes = image.pngData() else { throw StorageError("Cannot encode color check") }
                try bytes.write(to: folder.appendingPathComponent("Photo-Quad.png"))
            }
        }

        guard let i = presets.firstIndex(where: { $0.style == .quad }),
              let independent = presets.first(where: { $0.style == .classic }) else {
            throw StorageError("Missing photo test preset")
        }
        var completed = habits
        completed[0].history.days.insert(History.key(date))
        // Twofold zoom and opposite pans expose different pairs of bars. Applying
        // these transforms again in the live view would move the center sample.
        presets[i].zoom = 2
        presets[i].panX = 0.5
        presets[i].blur = 1.5
        presets[i].brightness = 0.05
        _ = try render(presets[i], completed, date, expected: [0, 1, 1])
        presets[i].panX = -0.5
        _ = try render(presets[i], completed, date, expected: [1, 1, 2])
        try await saveBars([.blue, .red, .green], id: replacement)
        presets[i].photoID = replacement
        _ = try render(presets[i], completed, date, expected: [0, 0, 1])
        _ = try render(independent, completed, date, expected: [0, 1, 2])
        try await saveBars([.white, .gray, .black], id: mono)
        guard let gray = WidgetPhoto.prepare(try Store.photo(mono), preset: independent, size: size, scale: 2),
              ImageTools.containsColor(gray) == false else { throw StorageError("Grayscale detection failed") }
        guard WidgetPhoto.prepare(Data(), preset: independent, size: size, scale: 3) == nil else {
            throw StorageError("Invalid photo accepted")
        }
        try checkPortrait(independent)
        return "RGB photo checks passed for all designs, crop, adjustments, completion, portrait pan, grayscale and replacement.\n"
    }

    private static func checkPortrait(_ preset: Preset) throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 900), format: format)
        let portrait = renderer.jpegData(withCompressionQuality: 0.9) { context in
            for (index, color) in [UIColor.red, .green, .blue].enumerated() {
                color.setFill()
                context.fill(CGRect(x: 0, y: index * 300, width: 400, height: 300))
            }
        }
        var crop = preset
        for (pan, channel) in [(1.0, 0), (0.0, 1), (-1.0, 2)] {
            crop.panY = pan
            guard let image = WidgetPhoto.prepare(portrait, preset: crop, size: size, scale: 2),
                  image.cgImage?.width == 672, image.cgImage?.height == 324 else {
                throw StorageError("Portrait crop dimensions failed")
            }
            try checkBars(image, [channel, channel, channel], stage: "portrait pan \(pan)")
        }
    }

    private static func saveBars(_ colors: [UIColor], id: UUID) async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1008, height: 486), format: format)
        let data = renderer.pngData { context in
            for (i, color) in colors.enumerated() {
                color.setFill()
                context.fill(CGRect(x: CGFloat(i) * 336, y: 0, width: 336, height: 486))
            }
        }
        let jpeg = try await ImageTools.widgetJPEG(from: data)
        try Store.savePhoto(jpeg, id: id)
        guard try Store.photo(id) == jpeg else { throw StorageError("Color photo roundtrip failed") }
    }

    private static func render(_ preset: Preset, _ habits: [Habit], _ date: Date,
                               expected: [Int]) throws -> UIImage {
        guard let id = preset.photoID,
              let photo = WidgetPhoto.prepare(try Store.photo(id), preset: preset, size: size, scale: 3) else {
            throw StorageError("Could not prepare photo for \(preset.name)")
        }
        try checkBars(photo, expected, stage: "prepared \(preset.name)")
        guard ImageTools.containsColor(photo) == true else { throw StorageError("Color detection failed") }
        let view = HabitCanvas(preset: preset, habits: habits, photo: photo, date: date,
                               photoPrepared: true) { _, _, glyph in glyph }
            .frame(width: size.width, height: size.height)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        guard let image = renderer.uiImage else { throw StorageError("Cannot render \(preset.name) photo") }
        try checkBars(image, expected, stage: "rendered \(preset.name)")
        return image
    }

    private static func checkBars(_ image: UIImage, _ expected: [Int], stage: String) throws {
        // Normalize byte order and color space. Read a thin strip above all labels.
        let format = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        guard let input = image.cgImage, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: 60, height: 30, bitsPerComponent: 8,
                                      bytesPerRow: 240, space: space, bitmapInfo: format),
              let data = context.data else { throw StorageError("Cannot sample \(stage)") }
        context.draw(input, in: CGRect(x: 0, y: 0, width: 60, height: 30))
        try withExtendedLifetime(context) {
            let bytes = data.assumingMemoryBound(to: UInt8.self)
            for (bar, channel) in expected.enumerated() {
                let start = (10 + 20 * bar) * 4
                let rgb = (0..<3).map { Int(bytes[start + $0]) }
                let other = max(rgb[(channel + 1) % 3], rgb[(channel + 2) % 3])
                guard rgb[channel] > 165, rgb[channel] - other > 125 else {
                    throw StorageError("Color mismatch in \(stage), sample \(bar) expected channel \(channel), saw \(rgb)")
                }
            }
        }
    }
}
#endif
