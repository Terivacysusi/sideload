import SwiftUI
import WidgetKit
import UIKit

@main
struct DayframeApp: App {
    @AppStorage("appearance") private var appearance = "System"
    @StateObject private var model = DayframeModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .tint(.dayBlue)
                .preferredColorScheme(appearance == "System" ? nil : appearance == "Dark" ? .dark : .light)
                .onAppear { model.refresh(reload: true) }
                #if targetEnvironment(simulator) && DEBUG
                .task {
                    if ProcessInfo.processInfo.arguments.contains("-DayframeSmoke") {
                        await SimulatorSmoke.run()
                    }
                }
                #endif
                .onChange(of: phase) { _, next in
                    if next == .active { model.refresh() }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                    model.refresh(reload: true)
                }
        }
    }
}

enum Originals {
    static func url(_ id: UUID) throws -> URL {
        let folder = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: true)
        return folder.appendingPathComponent(id.uuidString + ".source")
    }

    static func remove(_ id: UUID) {
        Store.removePhoto(id)
        if let url = try? url(id) { try? FileManager.default.removeItem(at: url) }
    }

    // Create a fresh copy before switching any references, including duplicate presets.
    static func repair(_ id: UUID) async throws {
        let source = try url(id)
        guard FileManager.default.fileExists(atPath: source.path) else {
            throw StorageError("No original is available. Replace this photo in the editor.")
        }
        let bytes = try Data(contentsOf: source, options: .mappedIfSafe)
        let jpeg = try await ImageTools.widgetJPEG(from: bytes)
        let fresh = UUID()
        try Store.savePhoto(jpeg, id: fresh)
        do {
            try bytes.write(to: url(fresh), options: [.atomic, .completeFileProtection])
            try Store.update { library in
                guard library.presets.contains(where: { $0.photoID == id }) else {
                    throw StorageError("Preset changed during repair. Try again.")
                }
                for index in library.presets.indices where library.presets[index].photoID == id {
                    library.presets[index].photoID = fresh
                }
            }
        } catch {
            remove(fresh)
            throw error
        }
        remove(id)
    }
}

@MainActor
final class DayframeModel: ObservableObject {
    @Published private(set) var library = Library()
    @Published private(set) var date = Date()
    @Published private(set) var ready = false
    @Published var issue: String?
    @Published var invalidation = UUID()

    func refresh(reload: Bool = false) {
        do {
            let value = try Store.read()
            library = value.installedCalendarAndList == true ? value : try Store.update { $0.installDesigns() }
            date = Date()
            ready = true
            if reload {
                invalidation = UUID()
                WidgetCenter.shared.reloadAllTimelines()
            }
        } catch { issue = error.localizedDescription }
    }

    func commit(_ edit: (inout Library) throws -> Void) throws {
        library = try Store.update(edit)
        date = Date()
        WidgetCenter.shared.reloadAllTimelines()
    }

    func change(_ edit: (inout Library) throws -> Void) {
        do { try commit(edit) }
        catch { issue = error.localizedDescription }
    }

    func toggle(_ habit: Habit, done: Bool) {
        let day = History.key(date)
        change { try $0.mark(id: habit.id, done: !done, day: day, today: History.key(.now)) }
    }

    func setCompletion(_ habit: Habit, on day: Date, done: Bool) {
        change { try $0.log(id: habit.id, done: done, on: day, now: .now) }
    }

    func save(_ preset: Preset, jpeg: Data?, original: Data?) async throws {
        let prior = library.presets.first { $0.id == preset.id }?.photoID
        try await Task.detached(priority: .userInitiated) {
            var staged: UUID?
            do {
                if let jpeg, let id = preset.photoID {
                    guard id != prior else { throw StorageError("Pick that photo again.") }
                    try Store.savePhoto(jpeg, id: id)
                    staged = id
                    if let original { try original.write(to: Originals.url(id), options: [.atomic, .completeFileProtection]) }
                }
                let saved = try Store.update { value in
                    guard !preset.selected(value.habits).isEmpty else { throw StorageError("Select an active habit.") }
                    if value.presets.contains(where: { $0.id != preset.id && $0.name.caseInsensitiveCompare(preset.name) == .orderedSame }) {
                        throw StorageError("Choose a different preset name so you can find it in Edit Widget.")
                    }
                    if let index = value.presets.firstIndex(where: { $0.id == preset.id }) {
                        value.presets[index] = preset
                    } else { value.presets.append(preset) }
                }
                if let prior, !saved.presets.contains(where: { $0.photoID == prior }) { Originals.remove(prior) }
            } catch {
                if let staged { Originals.remove(staged) }
                throw error
            }
        }.value
        refresh(reload: true)
    }

    func delete(_ preset: Preset) {
        do {
            try commit { lib in lib.presets.removeAll { $0.id == preset.id } }
            if let photo = preset.photoID, !library.presets.contains(where: { $0.photoID == photo }) {
                Task.detached { Originals.remove(photo) }
            }
        } catch { issue = error.localizedDescription }
    }
}

struct RootView: View {
    @EnvironmentObject private var model: DayframeModel
    @State private var tab = 1

    init(initialTab: Int = 1) {
        _tab = State(initialValue: initialTab)
    }

    var body: some View {
        Group {
            if model.ready {
                TabView(selection: $tab) {
                    NavigationStack { HabitsPage() }
                        .tabItem { Label("Journal", systemImage: "checklist") }.tag(1)
                    NavigationStack { ProgressPage() }
                        .tabItem { Label("Progress", systemImage: "chart.bar.fill") }.tag(3)
                    NavigationStack { PresetsPage(tab: $tab) }
                        .tabItem { Label("Widgets", systemImage: "square.grid.2x2.fill") }.tag(0)
                    NavigationStack { SettingsPage() }
                        .tabItem { Label("Settings", systemImage: "gearshape") }.tag(2)
                }
            } else {
                ContentUnavailableView {
                    Label("Open shared library", systemImage: "lock")
                } description: {
                    Text("Unlock this phone and use the same signing account for Dayframe and its widget.")
                } actions: {
                    Button("Try again") { model.refresh(reload: true) }.buttonStyle(.borderedProminent)
                }
            }
        }
        .alert("Dayframe", isPresented: Binding(get: { model.issue != nil }, set: { if !$0 { model.issue = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(model.issue ?? "") }
    }
}

struct SetupGuide: View {
    var body: some View {
        List {
            Section("On the Home Screen") {
                Label("Tap + in Journal to add a habit.", systemImage: "1.circle")
                Label("Edit a preset in Widgets. Choose the habits, a photo and the layout, then save.", systemImage: "2.circle")
                Label("Touch and hold the Home Screen, choose Edit, then Add Widget. Search for Dayframe and add Habit photo.", systemImage: "3.circle")
                Label("Touch and hold the widget, choose Edit Widget, then pick a preset. Automatic follows your first preset.", systemImage: "4.circle")
            }
            Section("Using Dayframe") {
                Text("Add another copy to use a different photo or group of habits. Tap any checkmark to undo today's completion.")
                Text("In Siste 4 måneder, tap the icon beside the habit name to complete today or undo it. A dot marks today until you complete it.")
                Text("Alle vaner shows up to three selected habits. Tap a plus to check one off. Your streak stays active today if you completed yesterday and resets after a missed day.")
                Text("Quad shows today at the top left on medium and the bottom right on small and large. Choose how many days to show in Style.")
                Text("If the old test widget stays visible after updating, remove just that widget and add Habit photo again.")
                Text("If a photo looks gray on the Home Screen, use Check and repair photos in Settings. It checks the colors in the medium crop. If the crop has color, compare the widget in the standard Light or Dark Home Screen appearance.")
            }
        }
        .navigationTitle("Add a widget").navigationBarTitleDisplayMode(.inline)
    }
}

private struct SettingsPage: View {
    @EnvironmentObject private var model: DayframeModel
    @AppStorage("appearance") private var appearance = "System"
    @State private var managing = false
    @State private var notice: String?
    @State private var checking = false

    var body: some View {
        List {
            Section("Preferences") {
                Picker(selection: $appearance) {
                    ForEach(["System", "Light", "Dark"], id: \.self) { Text($0).tag($0) }
                } label: { setting("Appearance", "circle.lefthalf.filled", .indigo) }
                Button { managing = true } label: { setting("Manage habits", "checklist", .dayBlue) }
            }
            Section("Widgets") {
                NavigationLink { SetupGuide() } label: { setting("Add a widget", "rectangle.stack.badge.plus", .green) }
                Button {
                    model.refresh(reload: true)
                    if model.issue == nil { notice = "Refresh requested." }
                } label: { setting("Refresh all widgets", "arrow.clockwise", .orange) }
                Button {
                    checkPhotos()
                } label: { setting(checking ? "Checking photos…" : "Check and repair photos", "photo.stack", .pink) }
                .disabled(checking)
                if let notice { Text(notice).font(.footnote).foregroundStyle(.secondary) }
                DisclosureGroup {
                    Text("Touch and hold the wallpaper, then choose Edit → Customize. Compare your widget in the standard Dark or Light appearance. Tinted and Clear can change the colors of icons and widgets.")
                        .font(.subheadline).foregroundStyle(.secondary)
                } label: { setting("Why is my photo gray?", "circle.grid.2x2.fill", .purple) }
            }
            BackupSection { model.refresh(reload: true) }
            Section("Storage") {
                LabeledContent("Library revision", value: String(model.library.revision))
                Text("Habit data and resized photos live in a device-only Keychain group. Other apps signed for the same access group may read them. Original photos selected here stay in the app. No Dayframe server is used.")
                Text("Export a backup before deleting the app or changing your signing account. Keep the extension enabled when you re-sign.")
                LabeledContent("Dayframe", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "")
            }.font(.footnote)
        }
        .scrollContentBackground(.hidden)
        .background(Color.dayBackground)
        .navigationTitle("Settings")
        .sheet(isPresented: $managing) { ManageHabits() }
    }

    private func setting(_ title: String, _ icon: String, _ color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 30, height: 30).background(color.gradient, in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            Text(title).foregroundStyle(Color.primary)
        }
        .frame(minHeight: 38)
    }

    func checkPhotos() {
        checking = true
        let presets = model.library.presets.filter { $0.photoID != nil }
        Task {
            notice = await Task.detached {
                var notes: [String] = []
                var repaired = Set<UUID>()
                for p in presets {
                    guard let id = p.photoID, !repaired.contains(id) else { continue }
                    do {
                        let bytes = try Store.photo(id)
                        guard UIImage(data: bytes) != nil else { throw StorageError("Image could not be decoded.") }
                        guard let preview = WidgetPhoto.prepare(bytes, preset: p,
                                                              size: CGSize(width: 338, height: 158), scale: 2) else {
                            notes.append("\(p.name) · Saved photo is readable but the widget crop failed.")
                            continue
                        }
                        let status: String
                        switch ImageTools.containsColor(preview) {
                        case true?: status = "Color detected in medium crop"
                        case false?: status = "Medium crop looks gray"
                        case nil: status = "Medium crop readable"
                        }
                        notes.append("\(p.name) · \(status)")
                    } catch {
                        let failure = error.localizedDescription
                        do {
                            try await Originals.repair(id)
                            repaired.insert(id)
                            notes.append("\(p.name) · Rebuilt from the original")
                        } catch {
                            notes.append("\(p.name) · \(failure) \(error.localizedDescription)")
                        }
                    }
                }
                return notes.isEmpty ? "No photos assigned." : notes.joined(separator: "\n")
            }.value
            model.refresh(reload: true)
            checking = false
        }
    }
}
