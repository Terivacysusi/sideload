import SwiftUI
import UIKit

struct PresetsPage: View {
    @EnvironmentObject private var model: DayframeModel
    @Binding var tab: Int
    @State private var editing: Preset?
    @State private var removing: Preset?
    @State private var openImage: UIImage?
    @State private var loading: UUID?

    var body: some View {
        List {
            Section {
                ForEach(model.library.presets) { preset in
                    PresetTile(preset: preset, loading: loading == preset.id) { open(preset) } duplicate: {
                        var copy = preset
                        copy.id = UUID()
                        copy.name += " copy"
                        open(copy)
                    } makeDefault: {
                        model.change { value in
                            if let index = value.presets.firstIndex(where: { $0.id == preset.id }) {
                                let selected = value.presets.remove(at: index)
                                value.presets.insert(selected, at: 0)
                            }
                        }
                    } remove: {
                        removing = preset
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 18, trailing: 0))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
                .onMove { from, to in model.change { $0.presets.move(fromOffsets: from, toOffset: to) } }
            } header: {
                HStack {
                    Text("Saved presets")
                    Spacer()
                    EditButton().textCase(nil)
                }.padding(.horizontal, -12)
            }
            Section {
                if !model.library.habits.contains(where: { !$0.archived }) {
                    Button("Add a habit first") { tab = 1 }
                } else {
                    Button { create() } label: { Label("New preset", systemImage: "plus.circle.fill") }
                }
                NavigationLink { SetupGuide() } label: { Label("Add to Home Screen", systemImage: "iphone") }
            } footer: {
                Text("Automatic widgets follow the first preset. Choose a saved preset in Edit Widget to pin a different one.")
            }
        }
        .disabled(loading != nil)
        .navigationTitle("Widgets")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { create() } label: { Label("New preset", systemImage: "plus") }
            }
        }
        .refreshable { model.refresh(reload: true) }
        .sheet(item: $editing) { preset in
            PresetEditor(preset: preset, habits: model.library.habits, photo: openImage) { value, jpeg, original in
                try await model.save(value, jpeg: jpeg, original: original)
            }
        }
        .confirmationDialog("Delete this preset?", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }
        ), titleVisibility: .visible, presenting: removing) { preset in
            Button("Delete \(preset.name)", role: .destructive) { model.delete(preset) }
        } message: { _ in
            Text("Habits and history will stay. Widgets pinned to this preset will need a different preset.")
        }
    }

    private func create() {
        let active = model.library.habits.filter { !$0.archived }
        guard !active.isEmpty else { tab = 1; return }
        open(Preset(name: "Preset \(model.library.presets.count + 1)", habitIDs: Array(active.prefix(4).map(\.id))))
    }

    private func open(_ preset: Preset) {
        guard loading == nil else { return }
        openImage = nil
        guard let imageID = preset.photoID else { editing = preset; return }
        loading = preset.id
        Task {
            let data = await Task.detached(priority: .userInitiated) { try? Store.photo(imageID) }.value
            openImage = data.flatMap { UIImage(data: $0) }
            loading = nil
            editing = preset
        }
    }
}

private struct PresetTile: View {
    @EnvironmentObject private var model: DayframeModel
    let preset: Preset
    let loading: Bool
    let edit: () -> Void
    let duplicate: () -> Void
    let makeDefault: () -> Void
    let remove: () -> Void
    @State private var photo: UIImage?
    @State private var failed = false
    @State private var reading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Button(action: edit) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(preset.name).font(.headline).foregroundStyle(.primary)
                        Text(preset.style.rawValue + (model.library.presets.first?.id == preset.id ? "  ·  Automatic" : ""))
                            .font(.caption).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }
                if loading || reading { ProgressView() }
                Button(action: edit) {
                    Image(systemName: "slider.horizontal.3").frame(width: 32, height: 40)
                }.accessibilityLabel("Edit \(preset.name)")
                Menu {
                    Button("Edit preset", systemImage: "pencil", action: edit)
                    Button("Duplicate", systemImage: "plus.square.on.square", action: duplicate)
                    if model.library.presets.first?.id != preset.id {
                        Button("Make automatic", systemImage: "arrow.up.to.line", action: makeDefault)
                    }
                    Button("Delete preset", systemImage: "trash", role: .destructive, action: remove)
                } label: {
                    Image(systemName: "ellipsis.circle").frame(width: 32, height: 40)
                }.accessibilityLabel("Preset actions")
            }
            HabitCanvas(preset: preset, habits: model.library.habits, photo: photo,
                        date: model.date, photoPrepared: true) { habit, done, glyph in
                Button { model.toggle(habit, done: done) } label: { glyph }.buttonStyle(.plain)
            }
            .aspectRatio(2.12, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            if failed {
                Label("Photo missing. Edit the preset to replace it.", systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .task(id: (preset.photoID?.uuidString ?? "") + model.invalidation.uuidString) {
            failed = false
            guard let id = preset.photoID else { photo = nil; reading = false; return }
            reading = true
            let saved = preset
            let prepared = await Task.detached { () -> UIImage? in
                guard let bytes = try? Store.photo(id) else { return nil }
                return WidgetPhoto.prepare(bytes, preset: saved, size: CGSize(width: 338, height: 158), scale: 3)
            }.value
            guard !Task.isCancelled else { return }
            photo = prepared
            failed = photo == nil
            reading = false
        }
    }
}
