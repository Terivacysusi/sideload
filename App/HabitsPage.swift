import SwiftUI

struct HabitsPage: View {
    @EnvironmentObject private var model: DayframeModel
    @State private var editing: Habit?
    @State private var removing: Habit?

    private var active: [Habit] { model.library.habits.filter { !$0.archived } }
    private var archived: [Habit] { model.library.habits.filter(\.archived) }

    var body: some View {
        List {
            Section {
                ForEach(active) { habit in
                    let done = habit.history.days.contains(History.key(model.date))
                    HStack(spacing: 12) {
                        Button { model.toggle(habit, done: done) } label: {
                            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                                .font(.title).foregroundStyle(done ? Color.teal : Color.secondary)
                                .contentTransition(.symbolEffect(.replace))
                                .frame(width: 40, height: 48).contentShape(Rectangle())
                        }.accessibilityLabel(done ? "Undo \(habit.name)" : "Complete \(habit.name)")
                        Button { editing = habit } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(habit.name).font(.headline)
                                Text("\(habit.history.streak(model.date)) day streak · \(habit.history.days.count) total")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }
                        Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .swipeActions {
                        Button("Archive") { archive(habit, true) }.tint(.orange)
                    }
                }
                .onMove { from, to in
                    model.change { lib in
                        let hidden = lib.habits.filter(\.archived)
                        var rows = lib.habits.filter { !$0.archived }
                        rows.move(fromOffsets: from, toOffset: to)
                        lib.habits = rows + hidden
                    }
                }
                Button { editing = Habit(name: "") } label: { Label("New habit", systemImage: "plus.circle.fill") }
            } header: {
                Text(model.date.formatted(.dateTime.weekday(.wide).day().month(.wide)))
            } footer: {
                Text("Tap a name to edit or see history. Add habits to a preset from Widgets.")
            }
            if !archived.isEmpty {
                Section("Archived") {
                    ForEach(archived) { habit in
                        HStack {
                            Text(habit.name)
                            Spacer()
                            Menu {
                                Button("Restore", systemImage: "arrow.uturn.backward") { archive(habit, false) }
                                Button("Delete permanently", systemImage: "trash", role: .destructive) { removing = habit }
                            } label: { Image(systemName: "ellipsis.circle").frame(width: 44, height: 38) }
                        }
                    }
                }
            }
        }
        .navigationTitle("Habits")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { EditButton() }
            ToolbarItem(placement: .topBarTrailing) {
                Button { editing = Habit(name: "") } label: { Label("New habit", systemImage: "plus") }
            }
        }
        .sheet(item: $editing) { habit in HabitDetails(habit: habit) }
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
        .refreshable { model.refresh() }
    }

    func archive(_ habit: Habit, _ flag: Bool) {
        model.change { library in
            if let i = library.habits.firstIndex(where: { $0.id == habit.id }) {
                library.habits[i].archived = flag
            }
        }
    }
}

private struct HabitDetails: View {
    @EnvironmentObject private var model: DayframeModel
    @Environment(\.dismiss) private var dismiss
    let habit: Habit
    @State private var name: String
    @State private var errorText: String?
    @FocusState private var typing: Bool

    init(habit: Habit) {
        self.habit = habit
        _name = State(initialValue: habit.name)
    }
    private var clean: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            List {
                Section("Daily habit") {
                    TextField("Habit name", text: $name)
                        .focused($typing).submitLabel(.done)
                        .onSubmit { if !clean.isEmpty { save() } }
                }
                if let errorText { Text(errorText).foregroundStyle(.red) }
                if !habit.name.isEmpty {
                    Section("Completions") {
                        if habit.history.days.isEmpty { Text("No completed days yet.").foregroundStyle(.secondary) }
                        ForEach(habit.history.days.sorted(by: >), id: \.self) { key in
                            if let date = History.calendar.date(from: DateComponents(year: key / 10000, month: key / 100 % 100, day: key % 100)) {
                                Label(date.formatted(date: .long, time: .omitted), systemImage: "checkmark.circle.fill")
                                    .foregroundStyle(.teal)
                            }
                        }
                    }
                    Section {
                        Button("Archive habit") {
                            do {
                                try model.commit { lib in
                                    if let i = lib.habits.firstIndex(where: { $0.id == habit.id }) {
                                        lib.habits[i].archived = true
                                    }
                                }
                                dismiss()
                            } catch { errorText = error.localizedDescription }
                        }
                    } footer: { Text("Archived habits keep their history and disappear from widgets.") }
                }
            }
            .navigationTitle(habit.name.isEmpty ? "New habit" : "Edit habit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(clean.isEmpty) }
            }
            .onAppear { typing = habit.name.isEmpty }
        }
    }

    private func save() {
        do {
            try model.commit { lib in
                if let index = lib.habits.firstIndex(where: { $0.id == habit.id }) {
                    lib.habits[index].name = clean
                } else {
                    let firstActive = !lib.habits.contains { !$0.archived }
                    lib.habits.append(Habit(id: habit.id, name: clean))
                    if firstActive {
                        for i in lib.presets.indices where lib.presets[i].habitIDs.isEmpty {
                            lib.presets[i].habitIDs = [habit.id]
                        }
                    }
                }
            }
            dismiss()
        } catch { errorText = error.localizedDescription }
    }
}
