import AppIntents
import SwiftUI
import WidgetKit

private struct HabitPhotoView: View {
    let entry: HabitEntry

    var body: some View {
        Group {
            if let preset = entry.preset {
                VStack(spacing: 0) {
                    if let issue = entry.photoIssue {
                        Label(issue, systemImage: "photo.badge.exclamationmark")
                            .font(.caption2.bold()).foregroundStyle(.white)
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 20)
                            .background(Color.black)
                    }
                    HabitCanvas(preset: preset, habits: entry.habits, photo: entry.photo,
                                date: entry.date, photoPrepared: true) { habit, done, glyph in
                        Button(intent: SetHabit(habit, done: !done, date: entry.date)) {
                            glyph
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("\(done ? "Undo" : "Complete") \(habit.name)"))
                    }
                }
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "checkmark.circle").font(.title2)
                    Text(entry.message ?? "Open the app.")
                        .font(.subheadline.weight(.medium)).multilineTextAlignment(.center)
                }
                .foregroundStyle(.white).padding()
            }
        }
        // In accented appearances iOS may replace this fallback with its material.
        // Keep the user's photo as a full-color image above that layer.
        .containerBackground(for: .widget) { Color(red: 0.09, green: 0.21, blue: 0.20) }
    }
}

struct HabitWidget: Widget {
    // Keep the existing Home Screen identity across sideloaded updates.
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "CounterTest", intent: ChooseHabitPreset.self, provider: HabitProvider()) { entry in
            HabitPhotoView(entry: entry)
        }
        .configurationDisplayName("Habit photo")
        .description("Choose Siste 4 måneder, Alle vaner, Classic or Quad Heatmap in Edit Widget → Preset.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
        .containerBackgroundRemovable(true)
    }
}

private struct AccessoryHabitView: View {
    @Environment(\.widgetFamily) private var family
    let entry: HabitEntry

    @ViewBuilder var body: some View {
        Group {
            if let habit = entry.habits.first {
                let done = habit.history.days.contains(History.key(entry.date))
                let streak = habit.history.streak(entry.date)
                let symbol = done ? "checkmark.circle.fill" : "circle"
                if family == .accessoryInline {
                    Label("\(habit.name) · \(streak)", systemImage: symbol)
                } else {
                    Button(intent: SetHabit(habit, done: !done, date: entry.date)) {
                        if family == .accessoryCircular {
                            ZStack {
                                AccessoryWidgetBackground()
                                VStack(spacing: 0) {
                                    Image(systemName: symbol).font(.headline)
                                    Text("\(streak)").font(.caption.bold())
                                }
                            }
                        } else {
                            HStack {
                                Image(systemName: symbol).font(.title2)
                                VStack(alignment: .leading) {
                                    Text(habit.name).font(.headline).lineLimit(1)
                                    Text("Streak · \(streak)").font(.caption)
                                }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("\(done ? "Undo" : "Complete") \(habit.name), streak \(streak)"))
                }
            } else {
                Text("Open app").font(.caption)
            }
        }
        .privacySensitive()
        .containerBackground(for: .widget) { Color.clear }
    }
}

struct FirstHabitWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "StaticTest", intent: ChooseHabitPreset.self, provider: HabitProvider()) { entry in
            AccessoryHabitView(entry: entry)
        }
        .configurationDisplayName("First habit")
        .description("Track the first active habit of a saved preset.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

@main
struct HabitWidgets: WidgetBundle {
    var body: some Widget {
        HabitWidget()
        FirstHabitWidget()
    }
}
