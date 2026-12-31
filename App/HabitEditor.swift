import SwiftUI

extension DayframeModel {
    func setArchived(_ habit: Habit, _ archived: Bool) {
        change { library in
            if let i = library.habits.firstIndex(where: { $0.id == habit.id }) {
                library.habits[i].archived = archived
            }
        }
    }
}

struct HabitEditor: View {
    @EnvironmentObject private var model: DayframeModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var typing: Bool
    @State private var draft: Habit
    @State private var issue: String?
    @State private var confirming = false
    private let isNew: Bool
    private var name: String { draft.name.trimmingCharacters(in: .whitespacesAndNewlines) }

    init(habit: Habit) {
        isNew = habit.name.isEmpty
        _draft = State(initialValue: habit)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 23) {
                    HStack(spacing: 14) {
                        HabitBadge(habit: draft, side: 54)
                        TextField("Habit name", text: $draft.name, axis: .vertical)
                            .font(.title3.weight(.semibold))
                            .lineLimit(1...3).focused($typing)
                    }
                    .padding(14)
                    .background(Color.daySurface, in: RoundedRectangle(cornerRadius: 18))
                    timeOfDay
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Color").font(.headline)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 8), spacing: 6) {
                            ForEach(HabitLook.swatches.indices, id: \.self) { i in
                                let sample = HabitLook.swatches[i]
                                Button {
                                    typing = false
                                    draft.colorIndex = i
                                } label: {
                                    Circle().fill(sample.color).aspectRatio(1, contentMode: .fit)
                                        .overlay {
                                            if draft.tintIndex == i {
                                                Image(systemName: "checkmark").font(.subheadline.bold()).foregroundStyle(.white)
                                            }
                                        }
                                        .padding(3)
                                        .overlay(Circle().strokeBorder(draft.tintIndex == i ? sample.color : Color.clear, lineWidth: 1.6))
                                        .frame(maxWidth: 44, minHeight: 42)
                                }
                                .accessibilityLabel(Text(sample.name))
                                .accessibilityAddTraits(draft.tintIndex == i ? .isSelected : [])
                            }
                        }
                    }
                    symbols
                    if !isNew {
                        Button { confirming = true } label: {
                            Label("Archive habit", systemImage: "archivebox")
                                .font(.body.weight(.medium)).frame(maxWidth: .infinity, minHeight: 48)
                                .background(Color.daySurface, in: RoundedRectangle(cornerRadius: 15))
                        }
                    }
                }
                .padding(19)
                .frame(maxWidth: 540)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.dayBackground)
            .navigationTitle(isNew ? "New habit" : "Edit habit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(name.isEmpty)
                }
            }
            .onAppear { typing = isNew }
            .alert("Couldn’t save habit", isPresented: Binding(
                get: { issue != nil }, set: { if !$0 { issue = nil } }
            )) { Button("OK", role: .cancel) {} } message: { Text(issue ?? "") }
            .confirmationDialog("Archive this habit?", isPresented: $confirming, titleVisibility: .visible) {
                Button("Archive") {
                    do {
                        try model.commit { library in
                            if let i = library.habits.firstIndex(where: { $0.id == draft.id }) {
                                library.habits[i].archived = true
                            }
                        }
                        dismiss()
                    } catch { issue = error.localizedDescription }
                }
            } message: {
                Text("This hides the habit from Journal and widgets. You can restore it in Manage habits.")
            }
        }
    }

    private var timeOfDay: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Time of day").font(.headline)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 9) {
                ForEach(DayPart.allCases, id: \.self) { period in
                    let selected = period == (draft.period ?? .anytime)
                    Button {
                        typing = false
                        draft.period = period
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: period.icon).frame(width: 22)
                            Text(period.rawValue).font(.subheadline.weight(.medium))
                                .lineLimit(1).minimumScaleFactor(0.7)
                            Spacer(minLength: 0)
                            if selected { Image(systemName: "checkmark").font(.caption.bold()) }
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: 46)
                        .foregroundStyle(selected ? Color.dayBlue : .primary)
                        .background(selected ? Color.dayBlue.opacity(0.12) : Color.daySurface,
                                    in: RoundedRectangle(cornerRadius: 13))
                    }
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private var symbols: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Icon").font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 6), spacing: 9) {
                ForEach(HabitLook.symbols.indices, id: \.self) { index in
                    let symbol = HabitLook.symbols[index]
                    let selected = draft.symbolName == symbol.icon
                    Button {
                        typing = false
                        draft.symbol = symbol.icon
                    } label: {
                        Image(systemName: symbol.icon).font(.system(size: 19, weight: .medium))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(selected ? Color.white : Color.secondary)
                            .background(selected ? draft.tintColor : Color.clear, in: RoundedRectangle(cornerRadius: 13))
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(Text(symbol.name))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(10).background(Color.daySurface, in: RoundedRectangle(cornerRadius: 18))
        }
    }

    private func save() {
        guard !name.isEmpty else { return }
        guard name.utf8.count <= 4096 else { issue = "Choose a shorter name."; return }
        do {
            try model.commit { lib in
                if let i = lib.habits.firstIndex(where: { $0.id == draft.id }) {
                    lib.habits[i].name = name
                    lib.habits[i].period = draft.period
                    lib.habits[i].colorIndex = draft.tintIndex
                    lib.habits[i].symbol = draft.symbolName
                } else if isNew {
                    var new = draft
                    new.name = name
                    new.symbol = draft.symbolName
                    new.colorIndex = draft.tintIndex
                    new.createdAt = .now
                    let first = !lib.habits.contains { !$0.archived }
                    lib.habits.append(new)
                    if first {
                        for i in lib.presets.indices where lib.presets[i].habitIDs.isEmpty {
                            lib.presets[i].habitIDs = [new.id]
                        }
                    }
                } else { throw StorageError("This habit was deleted.") }
            }
            dismiss()
        } catch { issue = error.localizedDescription }
    }
}

struct ManageHabits: View {
    @EnvironmentObject private var model: DayframeModel
    @Environment(\.dismiss) private var dismiss
    @State private var editing: Habit?
    @State private var removing: Habit?
    private var active: [Habit] { model.library.habits.filter { !$0.archived } }
    private var archived: [Habit] { model.library.habits.filter(\.archived) }

    var body: some View {
        NavigationStack {
            List {
                if !active.isEmpty {
                    Section("Active") {
                        ForEach(active) { habit in
                            HStack(spacing: 12) {
                                HabitBadge(habit: habit, side: 33)
                                Text(verbatim: habit.name)
                                Spacer()
                                Menu {
                                    Button("Edit habit", systemImage: "pencil") { editing = habit }
                                    Button("Archive", systemImage: "archivebox") { model.setArchived(habit, true) }
                                } label: { Image(systemName: "ellipsis.circle").frame(width: 40, height: 40) }
                                .accessibilityLabel(Text("Manage \(habit.name)"))
                            }
                        }
                        .onMove { source, destination in
                            model.change { library in
                                var visible = library.habits.filter { !$0.archived }
                                visible.move(fromOffsets: source, toOffset: destination)
                                library.habits = visible + library.habits.filter(\.archived)
                            }
                        }
                    }
                }
                if !archived.isEmpty {
                    Section("Archived") {
                        ForEach(archived) { habit in
                            HStack {
                                Text(verbatim: habit.name)
                                Spacer()
                                Menu {
                                    Button("Restore", systemImage: "arrow.uturn.backward") { model.setArchived(habit, false) }
                                    Button("Delete permanently", systemImage: "trash", role: .destructive) { removing = habit }
                                } label: { Image(systemName: "ellipsis.circle").frame(width: 44, height: 40) }
                                .accessibilityLabel(Text("Manage \(habit.name)"))
                            }
                        }
                    }
                }
                Button { editing = Habit(name: "") } label: { Label("New habit", systemImage: "plus.circle.fill") }
            }
            .scrollContentBackground(.hidden)
            .background(Color.dayBackground)
            .navigationTitle("Manage habits").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .confirmationAction) { Button("Close") { dismiss() } }
            }
            .sheet(item: $editing) { HabitEditor(habit: $0) }
            .confirmationDialog("Delete habit and all its history?", isPresented: Binding(
                get: { removing != nil }, set: { if !$0 { removing = nil } }
            ), titleVisibility: .visible, presenting: removing) { habit in
                Button("Delete \(habit.name)", role: .destructive) {
                    model.change { lib in
                        lib.habits.removeAll { $0.id == habit.id }
                        for i in lib.presets.indices { lib.presets[i].habitIDs.removeAll { $0 == habit.id } }
                    }
                }
            }
        }
    }
}
