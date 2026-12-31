import WidgetKit
import AppIntents
import SwiftUI
import UIKit

struct SetHabit: AppIntent {
    static var title: LocalizedStringResource = "Set test habit"
    static var openAppWhenRun = false
    @Parameter(title: "Completed") var done: Bool
    @Parameter(title: "Day") var day: Int
    init() {}
    init(done: Bool, day: Int) {
        self.done = done
        self.day = day
    }
    func perform() async throws -> some IntentResult {
        defer { WidgetCenter.shared.reloadTimelines(ofKind: Store.kind) }
        _ = try Store().complete(done, day: day, writer: "Widget")
        return .result()
    }
}

struct HabitEntry: TimelineEntry {
    let date: Date
    let record: Record?
    let label: String
}

struct HabitProvider: TimelineProvider {
    func placeholder(in context: Context) -> HabitEntry {
        HabitEntry(date: .now, record: Record(), label: "Preview")
    }
    func load() -> HabitEntry {
        let store = Store()
        do {
            return HabitEntry(date: .now, record: try store.read(), label: store.scope)
        } catch {
            return HabitEntry(date: .now, record: nil, label: error.localizedDescription)
        }
    }
    func getSnapshot(in context: Context, completion: @escaping (HabitEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : load())
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<HabitEntry>) -> Void) {
        let entry = load()
        guard let record = entry.record,
              let midnight = History.calendar.dateInterval(of: .day, for: entry.date)?.end else {
            completion(Timeline(entries: [entry], policy: .after(entry.date.addingTimeInterval(300))))
            return
        }
        let next = HabitEntry(date: midnight, record: record, label: entry.label)
        completion(Timeline(entries: [entry, next], policy: .after(midnight)))
    }
}

struct HabitWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Store.kind, provider: HabitProvider()) { entry in
            Group {
                if let r = entry.record {
                    let day = History.key(entry.date)
                    let done = r.history.days.contains(day)
                    VStack(spacing: 5) {
                        Text("Habit V2 - build 4").font(.headline)
                        Text("\(r.history.streak(entry.date)) day streak")
                            .contentTransition(.numericText())
                        Button(intent: SetHabit(done: !done, day: day)) {
                            Label(done ? "Undo" : "Complete", systemImage: done ? "checkmark.circle.fill" : "circle")
                                .font(.subheadline.bold()).frame(minHeight: 44)
                        }.buttonStyle(.plain)
                        Text("\(entry.label) · \(r.writer) \(r.revision)").font(.caption2)
                    }
                    .lineLimit(1).minimumScaleFactor(0.65)
                    .foregroundStyle(r.white ? Color.white : Color.black)
                    .padding(8)
                } else {
                    Text("Read failed\n\(entry.label)").font(.caption).padding()
                }
            }
            .containerBackground(for: .widget) {
                if let data = entry.record?.photo, let photo = UIImage(data: data) {
                    GeometryReader { proxy in
                        Image(uiImage: photo).resizable().scaledToFill()
                            .frame(width: proxy.size.width, height: proxy.size.height).clipped()
                    }
                } else {
                    Color.gray
                }
            }
        }
        .configurationDisplayName("Habit V2 - build 4")
        .description("Compare the storage label and revision with the app.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}
