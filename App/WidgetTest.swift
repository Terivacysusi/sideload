import SwiftUI
import WidgetKit
import PhotosUI
import ImageIO
import UIKit

@main struct WidgetTestApp: App {
    var body: some Scene { WindowGroup { Trial() } }
}

struct Trial: View {
    @Environment(\.scenePhase) private var phase
    @State private var record: Record?
    @State private var issue: String?
    @State private var selection: PhotosPickerItem?
    @State private var draft: Data?
    @State private var now = Date()
    private let store = Store()

    var body: some View {
        NavigationStack {
            List {
                Section("Build 4 - Storage") {
                    Text(store.scope).bold()
                    if store.scope == "Keychain test" {
                        Text("New test history. Tap Send test, then complete the habit on the widget. Check for Widget and the same revision here.")
                        Button("Send test") { update { try store.transaction("App") { _ in } } }
                        Text("Use a nonprivate test image. The thumbnail is stored in a shared Keychain group on this device until cleared.")
                    } else {
                        Text(Signing.summary).font(.footnote)
                    }
                    if store.scope != "Keychain test" {
                        Text(store.scope == "Group" ? "Compare last writer and revision on both screens." :
                         "App Group unavailable. The widget has separate data and cannot see this photo.")
                    }
                    if let issue { Text(issue).foregroundStyle(.red) }
                    Button("Read again and request widget refresh") {
                        read()
                        WidgetCenter.shared.reloadTimelines(ofKind: Store.kind)
                    }
                }
                if let r = record {
                    let day = History.key(now)
                    let done = r.history.days.contains(day)
                    Section("Daily habit") {
                        Text(now, style: .date)
                        Text("\(r.history.streak(now)) day streak · \(r.writer) \(r.revision)")
                        Button(done ? "Undo today" : "Complete today") {
                            update { try store.complete(!done, day: day, writer: "App") }
                        }
                    }
                    Section("Background") {
                        if let data = draft ?? r.photo, let photo = UIImage(data: data) {
                            Color.clear.aspectRatio(2, contentMode: .fit)
                                .background(Image(uiImage: photo).resizable().scaledToFill())
                                .clipped()
                                .overlay(Text("Daily habit").bold().foregroundStyle(r.white ? Color.white : Color.black))
                                .clipShape(RoundedRectangle(cornerRadius: 20))
                        }
                        PhotosPicker("Choose photo", selection: $selection, matching: .images)
                        if let draft {
                            Button("Apply photo") {
                                update { try store.transaction("App") { $0.photo = draft } }
                                if issue == nil { self.draft = nil }
                            }
                            Button("Discard preview") { self.draft = nil }
                        }
                        if r.photo != nil {
                            Button("Clear test photo") {
                                update { try store.transaction("App") { $0.photo = nil } }
                            }
                        }
                        Button(r.white ? "Use black text" : "Use white text") {
                            update { try store.transaction("App") { $0.white.toggle() } }
                        }
                    }
                }
            }.navigationTitle("WidgetTest V2")
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear {
            read()
            WidgetCenter.shared.reloadAllTimelines()
        }
        .onChange(of: phase) { _, value in if value == .active { read() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            read()
            WidgetCenter.shared.reloadTimelines(ofKind: Store.kind)
        }
        .task(id: selection) {
            guard let item = selection else { return }
            draft = nil
            do {
                guard let bytes = try await item.loadTransferable(type: Data.self),
                      let image = await Self.thumbnail(bytes) else { throw CocoaError(.fileReadCorruptFile) }
                try Task.checkCancellation()
                draft = image
                issue = nil
            } catch {
                if !Task.isCancelled { issue = error.localizedDescription }
            }
            if !Task.isCancelled { selection = nil }
        }
    }

    nonisolated static func thumbnail(_ bytes: Data) async -> Data? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 640
        ]
        guard let source = CGImageSourceCreateWithData(bytes as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let image = UIImage(cgImage: cg)
        for quality in [CGFloat(0.88), 0.72, 0.52, 0.35, 0.2, 0.1] {
            if let jpeg = image.jpegData(compressionQuality: quality), jpeg.count <= 48000 { return jpeg }
        }
        return nil
    }

    func read() {
        now = Date()
        do { record = try store.read(); issue = nil }
        catch { record = nil; issue = error.localizedDescription }
    }

    func update(_ write: () throws -> Record) {
        do {
            record = try write()
            now = Date()
            issue = nil
            WidgetCenter.shared.reloadTimelines(ofKind: Store.kind)
        } catch { issue = error.localizedDescription }
    }
}
