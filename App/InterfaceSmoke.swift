#if targetEnvironment(simulator) && DEBUG
import SwiftUI
import UIKit

// Only the clean CI simulator starts this sequence. The screenshot window never
// loads device data, the user's photo library or the Home Screen.
@MainActor enum InterfaceSmoke {
    static func run(folder: URL) async throws -> String {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
            throw StorageError("No simulator window scene")
        }
        let calendar = History.calendar
        let now = Date()
        let start = calendar.date(byAdding: .day, value: -48, to: now) ?? now
        var habits = ["Morning walk", "Drink water", "Read a chapter", "Practice piano",
                      "Stretch", "Write in journal"].map { Habit(name: $0, createdAt: start) }
        let slots: [DayPart] = [.morning, .anytime, .morning, .afternoon, .afternoon, .evening]
        for i in habits.indices {
            habits[i].period = slots[i]
            habits[i].symbol = habits[i].symbolName
            habits[i].colorIndex = [4, 7, 1, 2, 6, 0][i]
            for past in 0...48 {
                let done = past == 0 ? i == 0 || i == 2 : ((past * 3 + i * 5) % 11) < 8
                if done, let date = calendar.date(byAdding: .day, value: -past, to: now) {
                    habits[i].history.days.insert(History.key(date))
                }
            }
        }
        let model = DayframeModel()
        try model.commit { library in
            library.habits = habits
            library.presets = [Layout.list, .months, .quad, .classic].map { style in
                var p = Preset(name: style.rawValue, habitIDs: Array(habits.prefix(style.limit).map(\.id)))
                p.useDesign(style)
                return p
            }
        }
        model.refresh()
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.windowLevel = .normal + 1
        defer {
            window.isHidden = true
            window.rootViewController = nil
            UserDefaults.standard.removeObject(forKey: "weeklyJournal")
        }
        func show<Content: View>(_ content: Content, file: String, dark: Bool) async throws {
            let host = UIHostingController(rootView: content.environmentObject(model).tint(Color.dayBlue))
            window.overrideUserInterfaceStyle = dark ? .dark : .light
            window.rootViewController = host
            window.isHidden = false
            host.view.layoutIfNeeded()
            try await Task.sleep(nanoseconds: 550_000_000)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 2
            let png = UIGraphicsImageRenderer(bounds: window.bounds, format: format).pngData { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            guard png.count > 6000 else { throw StorageError("Blank interface capture \(file)") }
            try png.write(to: folder.appendingPathComponent("UI-\(file).png"))
        }
        try await show(RootView(), file: "Journal", dark: true)
        try await show(RootView(), file: "Light", dark: false)
        UserDefaults.standard.set(true, forKey: "weeklyJournal")
        try await show(RootView(), file: "Week", dark: true)
        try await show(RootView(initialTab: 3), file: "Progress", dark: true)
        try await show(HabitProgress(habitID: habits[0].id), file: "Calendar", dark: true)
        try await show(HabitEditor(habit: habits[2]), file: "Habit", dark: true)
        try await show(RootView(initialTab: 0), file: "Widgets", dark: true)
        try await show(RootView(initialTab: 2), file: "Settings", dark: true)
        if let sample = model.library.presets.first {
            try await show(PresetEditor(preset: sample, habits: habits, photo: nil) { _, _, _ in },
                           file: "Editor", dark: true)
        }
        return "Captured Journal in both appearances, week, Progress, calendar, habit, gallery, settings and editor.\n"
    }
}
#endif
