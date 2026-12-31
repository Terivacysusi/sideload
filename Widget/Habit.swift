import AppIntents
import SwiftUI
import UIKit
import WidgetKit

// Widgets pin the ID, never the display name or current position in the app.
struct WidgetPreset: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Preset"
    static var defaultQuery = WidgetPresetQuery()
    static let automatic = WidgetPreset(id: "first", title: "Automatic", detail: "First preset in the app")

    let id: String
    let title: String
    let detail: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: "\(detail)")
    }
}

struct WidgetPresetQuery: EntityQuery {
    func suggestedEntities() async throws -> [WidgetPreset] {
        let presets = try Store.read().presets
        return [WidgetPreset.automatic] + presets.map {
            WidgetPreset(id: $0.id.uuidString, title: $0.name, detail: $0.style.rawValue)
        }
    }

    func entities(for identifiers: [String]) async throws -> [WidgetPreset] {
        let choices = try await suggestedEntities()
        return identifiers.map { id in
            choices.first(where: { $0.id == id }) ??
                WidgetPreset(id: id, title: "Deleted preset", detail: "Choose a new preset")
        }
    }

    func defaultResult() async -> WidgetPreset? { .automatic }
}

struct ChooseHabitPreset: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Choose Habit Preset"
    static var description = IntentDescription("Pick an arrangement saved in the app.")
    @Parameter(title: "Preset") var preset: WidgetPreset?
}

struct SetHabit: AppIntent {
    static var title: LocalizedStringResource = "Update Today's Habit"
    static var openAppWhenRun = false
    static var isDiscoverable = false

    @Parameter(title: "Habit") var habitID: String
    @Parameter(title: "Completed") var done: Bool
    @Parameter(title: "Day") var day: Int

    init() {}
    init(_ habit: Habit, done: Bool, date: Date) {
        self.habitID = habit.id.uuidString
        self.done = done
        self.day = History.key(date)
    }

    func perform() async throws -> some IntentResult {
        // A second tap from a stale snapshot must not flip today's value back.
        defer { WidgetCenter.shared.reloadAllTimelines() }
        if day == History.key(.now), let id = UUID(uuidString: habitID) {
            try Store.complete(id: id, done: done, day: day)
        }
        return .result()
    }
}

struct HabitEntry: TimelineEntry {
    var date: Date
    var preset: Preset?
    var habits: [Habit] = []
    var photo: UIImage?
    var message: String?
    var photoIssue: String?
}

struct HabitProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> HabitEntry {
        let habit = Habit(name: "Daily habit")
        return HabitEntry(date: .now, preset: Preset(name: "Classic", habitIDs: [habit.id]), habits: [habit])
    }

    private func load(_ configuration: ChooseHabitPreset, context: Context) -> HabitEntry {
        let date = Date()
        do {
            let id = configuration.preset?.id ?? WidgetPreset.automatic.id
            let automatic = id == WidgetPreset.automatic.id
            let home = [WidgetFamily.systemSmall, .systemMedium, .systemLarge].contains(context.family)
            guard let snapshot = try Store.widgetSnapshot(pinned: automatic ? nil : id, includePhoto: home) else {
                let message = automatic ? "Open the app to create a preset." : "Choose another preset in Edit Widget."
                return HabitEntry(date: date, message: message)
            }
            guard !snapshot.habits.isEmpty else {
                return HabitEntry(date: date, message: "Add a habit to this preset in the app.")
            }

            var entry = HabitEntry(date: date, preset: snapshot.preset, habits: snapshot.habits)
            if home, snapshot.preset.photoID != nil {
                if let data = snapshot.bytes {
                    let scale = context.environmentVariants.displayScale?.max() ?? 2
                    entry.photo = WidgetPhoto.prepare(data, preset: snapshot.preset, size: context.displaySize, scale: scale)
                    if entry.photo == nil { entry.photoIssue = "Photo unreadable · Check photos in Settings" }
                } else {
                    entry.photoIssue = "Photo unavailable · Check photos in Settings"
                }
            }
            return entry
        } catch {
            return HabitEntry(date: date, message: "Unlock and open the app. Storage error \((error as NSError).code).")
        }
    }

    func snapshot(for configuration: ChooseHabitPreset, in context: Context) async -> HabitEntry {
        load(configuration, context: context)
    }

    func timeline(for configuration: ChooseHabitPreset, in context: Context) async -> Timeline<HabitEntry> {
        let current = load(configuration, context: context)
        if current.message != nil {
            return Timeline(entries: [current], policy: .after(current.date.addingTimeInterval(900)))
        }

        let calendar = History.calendar
        guard let midnight = calendar.dateInterval(of: .day, for: current.date)?.end else {
            return Timeline(entries: [current], policy: .atEnd)
        }
        // The next day is already rendered even if the system defers the refresh.
        var tomorrow = current
        tomorrow.date = midnight
        let refresh = current.photoIssue == nil ? midnight : min(midnight, current.date.addingTimeInterval(900))
        return Timeline(entries: [current, tomorrow], policy: .after(refresh))
    }
}
