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
            for style in Layout.allCases {
                let preset = Preset(name: style.rawValue, style: style, habitIDs: habits.map(\.id))
                for size in [CGSize(width: 158, height: 158), CGSize(width: 338, height: 158), CGSize(width: 338, height: 354)] {
                    let view = HabitCanvas(preset: preset, habits: habits, photo: image, date: today) { _, _, glyph in glyph }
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
            log += "Rendered six layouts with a synthetic image.\n"
            let photo = UUID()
            try Store.savePhoto(jpeg, id: photo)
            let bytes = try Store.photo(photo)
            guard bytes == jpeg else { throw StorageError("Photo roundtrip failed") }
            log += "JPEG passed through the simulator Keychain (\(bytes.count) bytes).\n"
            let library = try Store.update { value in
                value.habits = habits
                value.presets = Layout.allCases.map {
                    Preset(name: $0.rawValue, style: $0, habitIDs: habits.map(\.id), photoID: photo)
                }
            }
            guard try Store.read() == library else { throw StorageError("Library roundtrip failed") }
            let id = habits[0].id
            let day = History.key(today)
            guard var quad = library.presets.first(where: { $0.style == .quad }),
                  let sharedImage = UIImage(data: bytes) else {
                throw StorageError("Missing Quad or shared photo fixture")
            }
            quad.displayDays = 17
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
            let b = try Bridge.resolve()
            if try b.publish(Data(), replacing: UUID(), version: UUID()) { throw StorageError("Stale conditional write succeeded") }
            log += "PASS · simulator Keychain roundtrip, completion, undo and stale write rejection."
        } catch {
            log += "FAIL · \(error.localizedDescription)"
        }
        try? log.write(to: report, atomically: true, encoding: .utf8)
    }
}
#endif
