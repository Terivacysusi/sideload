import WidgetKit
import SwiftUI
import AppIntents

struct TestEntry: TimelineEntry {
    let date: Date
    let count: Int
}
struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> TestEntry { TestEntry(date: .now, count: 0) }
    func getSnapshot(in context: Context, completion: @escaping (TestEntry) -> Void) { completion(entry()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<TestEntry>) -> Void) {
        completion(Timeline(entries: [entry()], policy: .never))
    }
    private func entry() -> TestEntry { TestEntry(date: .now, count: UserDefaults.standard.integer(forKey: "count")) }
}
struct IncrementIntent: AppIntent {
    static var title: LocalizedStringResource = "Increment counter"
    func perform() async throws -> some IntentResult {
        let defaults = UserDefaults.standard
        defaults.set(defaults.integer(forKey: "count") + 1, forKey: "count")
        WidgetCenter.shared.reloadTimelines(ofKind: "CounterTest")
        return .result()
    }
}
struct StaticView: View {
    @Environment(\.widgetFamily) var family
    var body: some View {
        Group {
            if family == .accessoryCircular {
                Image(systemName: "checkmark.circle").font(.title)
            } else if family == .accessoryInline {
                Label("Widget OK", systemImage: "checkmark")
            } else {
                VStack(alignment: .leading) {
                    Image(systemName: "checkmark.seal").font(.title)
                    Text("WidgetTest").font(.headline)
                    Text("Static widget OK").font(.caption)
                }
            }
        }.containerBackground(for: .widget) { Color.clear }
    }
}
struct StaticTest: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "StaticTest", provider: Provider()) { _ in StaticView() }
            .configurationDisplayName("Static test")
            .description("Tests Home Screen and Lock Screen widgets.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}
struct CounterTest: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CounterTest", provider: Provider()) { entry in
            VStack {
                Text("Counter test").font(.headline)
                Text("\(entry.count)").font(.largeTitle.bold())
                Button(intent: IncrementIntent()) { Label("Add 1", systemImage: "plus") }
            }.containerBackground(for: .widget) { Color.clear }
        }.configurationDisplayName("Interactive test")
            .description("Tap Add 1 to test App Intents.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
@main struct TestBundle: WidgetBundle {
    var body: some Widget { StaticTest(); CounterTest(); HabitWidget() }
}
