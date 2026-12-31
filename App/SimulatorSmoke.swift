#if targetEnvironment(simulator) && DEBUG
import SwiftUI
import UIKit

// A fresh CI simulator only. No real photos, accounts, signing identifiers or user data.
@MainActor enum SimulatorSmoke {
    static func run() async {
        let folder = URL.documentsDirectory.appendingPathComponent("Smoke")
        let report = folder.appendingPathComponent("result.txt")
        var log = ""
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var habits = ["Morning walk", "Read", "Stretch", "Practice piano"].map { Habit(name: $0) }
            let calendar = History.calendar
            let today = Date()
            for i in habits.indices {
                for n in 0..<84 where (n + i) % (3 + i) != 1 {
                    let date = calendar.date(byAdding: .day, value: -n, to: today)!
                    habits[i].history.days.insert(History.key(date))
                }
            }
            let source = LinearGradient(colors: [Color(hex: "#113D4A"), Color(hex: "#326B62"), Color(hex: "#224058")],
                                        startPoint: .topLeading, endPoint: .bottomTrailing)
                .frame(width: 720, height: 540)
            guard let original = ImageRenderer(content: source).uiImage?.pngData() else {
                throw StorageError("Cannot render fixture")
            }
            let jpeg = try await ImageTools.widgetJPEG(from: original)
            guard let image = UIImage(data: jpeg) else { throw StorageError("JPEG decode failed") }
            let presets = Layout.allCases.map { style in
                var preset = Preset(name: style.rawValue, habitIDs: habits.map(\.id))
                preset.useDesign(style)
                return preset
            }
            for preset in presets {
                let style = preset.style
                for size in [CGSize(width: 158, height: 158), CGSize(width: 338, height: 158), CGSize(width: 338, height: 354)] {
                    let view = HabitCanvas(preset: preset, habits: habits, photo: style.fullWidth ? nil : image,
                                           date: today) { _, _, glyph in glyph }
                        .frame(width: size.width, height: size.height)
                    let renderer = ImageRenderer(content: view)
                    renderer.scale = 3
                    guard let data = renderer.uiImage?.pngData(), data.count > 1500 else {
                        throw StorageError("Could not render \(style.rawValue)")
                    }
                    let filename = "\(style.rawValue)-\(Int(size.width))x\(Int(size.height)).png"
                    try data.write(to: folder.appendingPathComponent(filename))
                }
            }
            log += "Rendered all four designs at three widget sizes.\n"
            // Fixed, synthetic data for comparing the three medium layouts on any run date.
            let sampleDay = calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 12))!
            var samples = ["Daily review", "Run 5 km", "Water plants", "Make tea"].map { Habit(name: $0) }
            samples[0].history.days = Set(20261215...20261221)
            samples[1].history.days = Set(20261228...20261230)
            for (style, file) in [(Layout.months, "Calendar"), (.list, "List"), (.quad, "Quad28")] {
                var preset = Preset(name: file, habitIDs: samples.map(\.id))
                preset.useDesign(style)
                for (stage, done) in [("before", false), ("after", true), ("undo", false)] {
                    var sample = Library(habits: samples)
                    try sample.mark(id: samples[0].id, done: done, day: History.key(sampleDay), today: History.key(sampleDay))
                    samples = sample.habits
                    let view = HabitCanvas(preset: preset, habits: samples, photo: nil, date: sampleDay) { _, _, glyph in glyph }
                        .frame(width: 344.67, height: 162)
                        .clipShape(RoundedRectangle(cornerRadius: 29, style: .continuous))
                    let renderer = ImageRenderer(content: view)
                    renderer.scale = 3
                    guard let data = renderer.uiImage?.pngData(), data.count > 1500 else {
                        throw StorageError("Could not render \(file) at \(stage)")
                    }
                    try data.write(to: folder.appendingPathComponent("\(file)-\(stage).png"))
                }
            }
            log += "Rendered calendar, list and 28-day Quad before and after completion and undo.\n"
            let photo = UUID()
            try Store.savePhoto(jpeg, id: photo)
            let bytes = try Store.photo(photo)
            guard bytes == jpeg else { throw StorageError("Photo roundtrip failed") }
            log += "JPEG passed through the simulator Keychain (\(bytes.count) bytes).\n"
            let library = try Store.update { value in
                value.habits = habits
                value.presets = presets.map { preset in
                    var copy = preset
                    copy.photoID = photo
                    return copy
                }
            }
            guard try Store.read() == library else { throw StorageError("Library roundtrip failed") }
            let id = habits[0].id
            let day = History.key(today)
            guard var quad = library.presets.first(where: { $0.style == .quad }),
                  let sharedImage = UIImage(data: bytes) else {
                throw StorageError("Missing Quad or shared photo fixture")
            }
            quad.mediumDays = 17
            var expected = habits
            for (stage, done) in [("before", false), ("after", true), ("undo", false)] {
                try Store.complete(id: id, done: done, day: day)
                let check = try Store.read()
                if done { expected[0].history.days.insert(day) }
                else { expected[0].history.days.remove(day) }
                guard check.habits == expected else {
                    throw StorageError("Unexpected history or unrelated habit change at \(stage)")
                }
                // Render each settled state with the same reference day and shared image.
                let view = HabitCanvas(preset: quad, habits: check.habits, photo: sharedImage, date: today) { _, _, glyph in glyph }
                    .frame(width: 338, height: 158)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 3
                guard let data = renderer.uiImage?.pngData(), data.count > 1500 else {
                    throw StorageError("Could not render 17-day Quad at \(stage)")
                }
                try data.write(to: folder.appendingPathComponent("Quad17-\(stage).png"))
            }
            log += "Rendered 17-day medium Quad before completion, after completion and after undo. Older history and unrelated habits stayed unchanged.\n"
            log += try await PhotoSmoke.run(folder: folder)
            let b = try Bridge.resolve()
            if try b.publish(Data(), replacing: UUID(), version: UUID()) { throw StorageError("Stale conditional write succeeded") }
            log += try await InterfaceSmoke.run(folder: folder)
            log += "PASS · simulator Keychain roundtrip, completion, undo and stale write rejection."
        } catch {
            log += "FAIL · \(error.localizedDescription)"
        }
        try? log.write(to: report, atomically: true, encoding: .utf8)
    }
}
#endif
