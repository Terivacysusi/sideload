import SwiftUI
import UIKit

struct PresetsPage: View {
    @EnvironmentObject private var model: DayframeModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var tab: Int
    @State private var editing: Preset?
    @State private var removing: Preset?
    @State private var openImage: UIImage?
    @State private var loading: UUID?
    @State private var choosing = false
    @State private var editMode: EditMode = .inactive

    private var canCreate: Bool { model.library.habits.contains { !$0.archived } }

    var body: some View {
        List {
            if model.library.presets.isEmpty {
                ContentUnavailableView {
                    Label("No widgets yet", systemImage: "rectangle.grid.1x2")
                } description: {
                    Text(canCreate ? "Pick a design and add your habits." : "Create a habit in Journal to get started.")
                } actions: {
                    newButton
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            } else {
                galleryHeader
                    .listRowInsets(EdgeInsets(top: 2, leading: 20, bottom: 6, trailing: 20))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                ForEach(model.library.presets) { preset in
                    PresetTile(preset: preset, loading: loading == preset.id, reordering: editMode.isEditing) {
                        open(preset)
                    } duplicate: {
                        var copy = preset
                        copy.id = UUID()
                        copy.name = model.library.uniquePresetName("\(preset.name) copy")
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
                    .listRowInsets(EdgeInsets(top: 0, leading: 18, bottom: editMode.isEditing ? 4 : 22, trailing: 18))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
                .onMove { from, to in model.change { $0.presets.move(fromOffsets: from, toOffset: to) } }
                if !editMode.isEditing {
                    VStack(spacing: 15) {
                        newButton
                        NavigationLink { SetupGuide() } label: {
                            Label("Add to Home Screen", systemImage: "iphone")
                                .font(.subheadline.weight(.medium))
                                .frame(maxWidth: .infinity)
                                .foregroundStyle(Color.dayBlue)
                        }
                        .buttonStyle(.plain)
                        Text("Automatic follows the first preset. To pin a specific one, hold a Home Screen widget and choose Edit Widget → Preset.")
                            .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .padding(.bottom, 24)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
            }
        }
        .environment(\.editMode, $editMode)
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.dayBackground)
        .navigationTitle("Widgets")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if editMode.isEditing {
                    Button("Done") { toggleReorder() }.fontWeight(.semibold)
                } else {
                    NavigationLink { SetupGuide() } label: {
                        Label("How to add a widget", systemImage: "questionmark.circle")
                    }
                    Button(action: create) {
                        Label("New widget", systemImage: "plus.circle.fill").font(.title2)
                    }
                }
            }
        }
        .disabled(loading != nil)
        .refreshable { model.refresh(reload: true) }
        .sheet(isPresented: $choosing) { NewWidgetSheet() }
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
        .onDisappear { editMode = .inactive }
    }

    private var galleryHeader: some View {
        HStack {
            Text(editMode.isEditing ? "Drag to reorder" : "Saved presets")
                .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            Spacer()
            if !editMode.isEditing && model.library.presets.count > 1 {
                Button(action: toggleReorder) {
                    Label("Reorder", systemImage: "arrow.up.arrow.down")
                        .font(.subheadline.weight(.medium)).frame(minHeight: 44)
                }
                .buttonStyle(.borderless)
            }
        }
    }

    private var newButton: some View {
        Button(action: create) {
            Label(canCreate ? "New widget" : "Add a habit", systemImage: "plus")
                .font(.headline).frame(maxWidth: .infinity, minHeight: 32)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.roundedRectangle(radius: 15))
    }

    private func toggleReorder() {
        withAnimation(reduceMotion ? nil : .snappy) {
            editMode = editMode.isEditing ? .inactive : .active
        }
    }

    private func create() {
        guard canCreate else { tab = 1; return }
        choosing = true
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

private extension Library {
    func uniquePresetName(_ base: String) -> String {
        var name = base
        var number = 2
        while presets.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            name = "\(base) \(number)"
            number += 1
        }
        return name
    }
}

extension Layout {
    var designIcon: String {
        switch self {
        case .classic: return "checklist"
        case .quad: return "square.grid.2x2.fill"
        case .months: return "calendar"
        case .list: return "tray.full.fill"
        }
    }

    var designSummary: String {
        switch self {
        case .classic: return "Check off up to four habits"
        case .quad: return "Four habits with daily history"
        case .months: return "Four months for one habit"
        case .list: return "Up to three habits and a daily total"
        }
    }
}

// In the design picker, the whole sample selects a layout. Only saved widgets
// contain live completion buttons.
private struct NewWidgetSheet: View {
    @EnvironmentObject private var model: DayframeModel
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Preset?

    var body: some View {
        if let selected {
            PresetEditor(preset: selected, habits: model.library.habits, photo: nil, creating: true) { value, jpeg, original in
                try await model.save(value, jpeg: jpeg, original: original)
            }
        } else {
            NavigationStack {
                ScrollView {
                    LazyVStack(spacing: 24) {
                        ForEach([Layout.list, .months, .quad, .classic], id: \.self) { design in
                            designButton(design)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                }
                .background(Color.dayBackground)
                .navigationTitle("Choose a design")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                }
            }
            .presentationDragIndicator(.visible)
        }
    }

    private func designButton(_ design: Layout) -> some View {
        let active = model.library.habits.filter { !$0.archived }
        let own = active.filter { $0.id != Habit.starterID || $0.name != "Daily habit" }
        let candidates = !design.fullWidth || own.isEmpty ? active : own
        let ids = design == .months ? candidates.prefix(Layout.list.limit).suffix(1).map(\.id)
            : candidates.prefix(design.limit).map(\.id)
        var sample = Preset(name: model.library.uniquePresetName(design.rawValue), habitIDs: ids)
        sample.useDesign(design)
        let preset = sample
        return Button { selected = preset } label: {
            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 12) {
                    Image(systemName: design.designIcon)
                        .font(.headline).foregroundStyle(Color.dayBlue)
                        .frame(width: 36, height: 36)
                        .background(Color.dayBlue.opacity(0.11), in: RoundedRectangle(cornerRadius: 11))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(design.rawValue).font(.headline)
                        Text(design.designSummary).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 2)
                    Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.secondary)
                }
                HabitCanvas(preset: preset, habits: active, photo: nil, date: model.date) { _, _, glyph in glyph }
                    .mediumPreview()
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(design.rawValue). \(design.designSummary)")
    }
}

private extension View {
    func mediumPreview() -> some View {
        aspectRatio(338.0 / 158.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 27, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 27, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                    .allowsHitTesting(false)
            }
    }
}

private struct PresetTile: View {
    @EnvironmentObject private var model: DayframeModel
    let preset: Preset
    let loading: Bool
    let reordering: Bool
    let edit: () -> Void
    let duplicate: () -> Void
    let makeDefault: () -> Void
    let remove: () -> Void
    @State private var photo: UIImage?
    @State private var failed = false
    @State private var reading = false
    private var automatic: Bool { model.library.presets.first?.id == preset.id }

    private var details: String {
        let count = preset.selected(model.library.habits).count
        let habits = count == 1 ? "1 habit" : "\(count) habits"
        return preset.name == preset.style.rawValue ? habits : "\(preset.style.rawValue) · \(habits)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                Button(action: edit) {
                    HStack(spacing: 11) {
                        Image(systemName: preset.style.designIcon)
                            .font(.headline)
                            .foregroundStyle(Color.dayBlue)
                            .frame(width: 38, height: 38)
                            .background(Color.dayBlue.opacity(0.11), in: RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(preset.name).font(.headline).lineLimit(2)
                            HStack(spacing: 4) {
                                if automatic {
                                    Text("Automatic").foregroundStyle(Color.dayBlue).fontWeight(.medium)
                                    Text("·")
                                }
                                Text(details).lineLimit(2)
                            }
                            .font(.caption).foregroundStyle(.secondary)
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        if loading || reading {
                            ProgressView().controlSize(.small)
                        } else if !reordering {
                            Image(systemName: "slider.horizontal.3")
                                .foregroundStyle(Color.dayBlue).frame(width: 38, height: 44)
                                .accessibilityHidden(true)
                        }
                    }.frame(minHeight: 48).contentShape(Rectangle())
                }
                .accessibilityHint("Edit this preset")
                .allowsHitTesting(!reordering)
                if !reordering { actions }
            }
            if !reordering {
                HabitCanvas(preset: preset, habits: model.library.habits, photo: photo,
                            date: model.date, photoPrepared: true) { habit, done, glyph in
                    Button { model.toggle(habit, done: done) } label: { glyph }.buttonStyle(.plain)
                }
                .mediumPreview()
                if failed {
                    Label("Photo unavailable. Edit this preset to replace it.", systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }.buttonStyle(.plain)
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

    private var actions: some View {
        Menu {
            Button("Edit preset", systemImage: "pencil", action: edit)
            Button("Duplicate", systemImage: "plus.square.on.square", action: duplicate)
            if !automatic {
                Button("Make automatic", systemImage: "arrow.up.to.line", action: makeDefault)
            }
            Button("Delete preset", systemImage: "trash", role: .destructive, action: remove)
        } label: {
            Image(systemName: "ellipsis")
                .font(.headline.bold()).foregroundStyle(.secondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Actions for \(preset.name)")
    }
}
