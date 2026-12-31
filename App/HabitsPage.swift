import SwiftUI

struct HabitsPage: View {
    @EnvironmentObject private var model: DayframeModel
    @Environment(\.accessibilityReduceMotion) private var reduced
    @AppStorage("weeklyJournal") private var weekly = false
    @State private var selectedDate: Date?
    @State private var filter: DayPart?
    @State private var editing: Habit?
    @State private var inspecting: Habit?
    @State private var calendarOpen = false
    @State private var managing = false
    @State private var hideDone = false
    private var calendar: Calendar { History.calendar }
    private var today: Date { calendar.startOfDay(for: model.date) }
    private var selected: Date { min(today, selectedDate ?? today) }
    private var week: [Date] {
        let first = calendar.monday(of: selected)
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: first) }
    }
    private var active: [Habit] { model.library.habits.filter { !$0.archived } }
    private var matching: [Habit] {
        active.filter { filter == nil || ($0.period ?? .anytime) == filter }
    }
    private var relevant: [Habit] {
        let end = weekly ? min(today, week.last ?? today) : selected
        return matching.filter { $0.startDay <= end }
    }
    private var visible: [Habit] {
        guard hideDone, !weekly else { return relevant }
        let key = History.key(selected)
        return relevant.filter { !$0.history.days.contains(key) }
    }
    private var animation: Animation? { reduced ? nil : .easeOut(duration: 0.23) }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                topLine
                dateStrip
                summary
                let rows = visible
                if rows.isEmpty {
                    empty
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(rows) { habit in
                            habitRow(habit)
                            if habit.id != rows.last?.id {
                                Divider().padding(.leading, weekly ? 16 : 72)
                            }
                        }
                    }
                    .background(Color.daySurface, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
                    .animation(animation, value: rows.map(\.id))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 104)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .background(Color.dayBackground.ignoresSafeArea())
        .overlay(alignment: .bottomTrailing) { addButton }
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { model.refresh() }
        .sheet(item: $editing) { HabitEditor(habit: $0) }
        .sheet(item: $inspecting) { HabitProgress(habitID: $0.id) }
        .sheet(isPresented: $managing) { ManageHabits() }
        .sheet(isPresented: $calendarOpen) { datePicker }
    }

    private var topLine: some View {
        HStack(spacing: 12) {
            Menu {
                Button { filter = nil } label: {
                    Label("All Habits", systemImage: filter == nil ? "checkmark" : "tray.full")
                }
                Divider()
                ForEach(DayPart.allCases, id: \.self) { period in
                    Button { filter = period } label: {
                        Label(period.rawValue, systemImage: filter == period ? "checkmark" : period.icon)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(filter?.rawValue ?? "All Habits")
                        .font(.largeTitle.bold()).tracking(-0.9).lineLimit(1).minimumScaleFactor(0.6)
                    Image(systemName: "chevron.down").font(.subheadline.bold()).foregroundStyle(.secondary)
                }
                .foregroundStyle(.primary)
            }
            .accessibilityHint("Filter by time of day")
            Spacer(minLength: 0)
            Button { withAnimation(animation) { weekly.toggle() } } label: {
                Image(systemName: weekly ? "list.bullet" : "calendar.day.timeline.left")
                    .frame(width: 36, height: 44)
            }
            .accessibilityLabel(weekly ? "Show day" : "Show week")
            Menu {
                Picker("View", selection: $weekly) {
                    Label("Day", systemImage: "list.bullet").tag(false)
                    Label("Week", systemImage: "calendar").tag(true)
                }
                if !weekly { Toggle("Hide completed", isOn: $hideDone) }
                Divider()
                Button("Manage habits", systemImage: "slider.horizontal.3") { managing = true }
                Button("Choose date", systemImage: "calendar") { calendarOpen = true }
            } label: {
                Image(systemName: "ellipsis.circle").frame(width: 36, height: 44)
            }
            .accessibilityLabel("Journal options")
        }
        .font(.title3.weight(.medium))
        .buttonStyle(.plain)
        .padding(.leading, 3)
        .padding(.bottom, 15)
    }

    private var dateStrip: some View {
        let scope = matching
        return HStack(spacing: 0) {
            ForEach(week, id: \.self) { day in
                let available = scope.filter { $0.startDay <= day }
                let key = History.key(day)
                let complete = available.filter { $0.history.days.contains(key) }.count
                JournalDay(day: day, selected: selected == day, today: today, count: complete,
                           total: available.count) {
                    withAnimation(animation) {
                        choose(day)
                        if weekly { weekly = false }
                    }
                }
            }
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .simultaneousGesture(DragGesture(minimumDistance: 35).onEnded { value in
            let delta = value.translation
            if abs(delta.width) > abs(delta.height) * 1.6 { moveWeek(delta.width < 0 ? 1 : -1) }
        })
    }

    private var summary: some View {
        let due = matching.filter { $0.startDay <= selected }
        let complete = due.filter { $0.history.days.contains(History.key(selected)) }.count
        return HStack(spacing: 6) {
            Button { calendarOpen = true } label: {
                HStack(spacing: 6) {
                    if weekly, let first = week.first, let last = week.last {
                        Text(first.formatted(.dateTime.month(.abbreviated).day()) + " – " +
                             last.formatted(.dateTime.month(.abbreviated).day()))
                    } else {
                        Text((selected == today ? "Today, " : "") + selected.formatted(.dateTime.month(.abbreviated).day()))
                    }
                    Image(systemName: "chevron.down").font(.caption2.bold())
                }.lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(.primary)
            Spacer(minLength: 0)
            if selected != today {
                Button("Today") { withAnimation(animation) { selectedDate = nil } }
                    .foregroundStyle(Color.dayBlue)
            } else if !weekly && !due.isEmpty {
                Text(verbatim: "\(complete)/\(due.count) done")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(complete == due.count ? Color.green : Color.secondary)
                    .contentTransition(.numericText()).animation(animation, value: complete)
            }
            Button { moveWeek(-1) } label: { Image(systemName: "chevron.left").frame(width: 30, height: 44) }
                .accessibilityLabel("Previous week")
            Button { moveWeek(1) } label: { Image(systemName: "chevron.right").frame(width: 30, height: 44) }
                .disabled(calendar.monday(of: selected) >= calendar.monday(of: today))
                .accessibilityLabel("Next week")
        }
        .buttonStyle(.plain)
        .font(.subheadline.weight(.semibold))
        .padding(.leading, 5)
        .padding(.top, 9)
        .padding(.bottom, 3)
    }

    private func habitRow(_ habit: Habit) -> some View {
        let key = History.key(selected)
        let done = habit.history.days.contains(key)
        let streak = habit.history.streak(weekly ? min(today, week.last ?? today) : selected)
        return VStack(spacing: 9) {
            HStack(spacing: 8) {
                Button { inspecting = habit } label: {
                    HStack(spacing: 13) {
                        HabitBadge(habit: habit, side: weekly ? 32 : 42)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(verbatim: habit.name).font(.body.weight(.semibold))
                                .foregroundStyle(.primary).lineLimit(2).multilineTextAlignment(.leading)
                            HStack(spacing: 5) {
                                if streak > 0 {
                                    Image(systemName: "flame.fill").foregroundStyle(.orange)
                                    Text("\(streak) \(streak == 1 ? "day" : "days")")
                                        .contentTransition(.numericText())
                                    Text("·")
                                }
                                Text((habit.period ?? .anytime) == .anytime ? "Daily" : (habit.period ?? .anytime).rawValue)
                            }
                            .font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        if weekly { Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary) }
                    }.contentShape(Rectangle())
                }
                .accessibilityHint("See habit progress and history")
                if !weekly {
                    Button {
                        model.setCompletion(habit, on: selected, done: !done)
                    } label: {
                        ZStack {
                            Circle().strokeBorder(habit.tintColor.opacity(0.36), lineWidth: 2.5)
                            if done { Circle().fill(habit.tintColor).transition(.scale.combined(with: .opacity)) }
                            Image(systemName: done ? "checkmark" : "plus")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(done ? Color.white : habit.tintColor)
                                .contentTransition(reduced ? .identity : .symbolEffect(.replace))
                        }
                        .frame(width: 34, height: 34)
                        .frame(width: 46, height: 48).contentShape(Rectangle())
                    }
                    .sensoryFeedback(.success, trigger: done) { !$0 && $1 }
                    .accessibilityLabel(Text((done ? "Undo " : "Complete ") + habit.name))
                }
            }
            .animation(animation, value: done)
            if weekly {
                HStack(spacing: 0) {
                    ForEach(week, id: \.self) { day in
                        let valid = day <= today && day >= habit.startDay
                        let marked = habit.history.days.contains(History.key(day))
                        Button {
                            model.setCompletion(habit, on: day, done: !marked)
                        } label: {
                            ZStack {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(marked ? habit.tintColor : habit.tintColor.opacity(valid ? 0.12 : 0.035))
                                if marked {
                                    Image(systemName: "checkmark").font(.subheadline.bold()).foregroundStyle(.white)
                                } else if valid {
                                    Circle().fill(habit.tintColor.opacity(0.5)).frame(width: 5, height: 5)
                                }
                            }
                            .frame(width: 29, height: 29)
                            .frame(maxWidth: .infinity, minHeight: 40).contentShape(Rectangle())
                        }
                        .disabled(!valid)
                        .accessibilityLabel(Text(habit.name + ", " + day.formatted(date: .long, time: .omitted)))
                        .accessibilityValue(marked ? "Completed" : valid ? "Open" : "Unavailable")
                    }
                }
                .padding(.horizontal, -14)
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 14)
        .buttonStyle(.plain)
        .contextMenu {
            Button("Edit habit", systemImage: "pencil") { editing = habit }
            Button("View progress", systemImage: "chart.bar") { inspecting = habit }
            Button("Archive", systemImage: "archivebox") { model.setArchived(habit, true) }
        }
    }

    private var addButton: some View {
        Button {
            var new = Habit(name: "")
            new.period = filter
            editing = new
        } label: {
            Image(systemName: "plus").font(.system(size: 24, weight: .semibold))
                .foregroundStyle(.white).frame(width: 56, height: 56)
                .background(Color.dayBlue.gradient, in: Circle())
                .shadow(color: Color.dayBlue.opacity(0.30), radius: 9, y: 5)
        }
        .accessibilityLabel("New habit")
        .padding(.bottom, 20).padding(.trailing, 22)
    }

    private var empty: some View {
        ContentUnavailableView {
            if !relevant.isEmpty {
                Label("All done", systemImage: "checkmark.circle.fill").foregroundStyle(Color.green)
            } else {
                Label(active.isEmpty ? "Your first habit" : "No habits here", systemImage: "calendar")
            }
        } description: {
            if active.isEmpty { Text("Tap + to add a daily habit.") }
            else if !relevant.isEmpty { Text("You’ve completed every habit in this view.") }
            else { Text("Try another date or time of day.") }
        } actions: {
            if !relevant.isEmpty { Button("Show completed") { hideDone = false } }
            else if !active.isEmpty {
                Button("Show all today") { filter = nil; selectedDate = nil }
            } else if !model.library.habits.isEmpty {
                Button("See archived habits") { managing = true }
            }
        }.padding(.top, 40)
    }

    private var datePicker: some View {
        NavigationStack {
            DatePicker("Journal date", selection: Binding(get: { selected }, set: { choose($0) }),
                       in: ...today, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .padding(.horizontal)
                .navigationTitle("Choose a date").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Today") { selectedDate = nil; calendarOpen = false }
                    }
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { calendarOpen = false } }
                }
        }
        .presentationDetents([.height(460), .large])
    }

    private func choose(_ date: Date) {
        let day = calendar.startOfDay(for: date)
        selectedDate = day >= today ? nil : day
    }

    private func moveWeek(_ delta: Int) {
        if let shifted = calendar.date(byAdding: .day, value: delta * 7, to: selected) {
            withAnimation(animation) { choose(shifted) }
        }
    }
}

private struct JournalDay: View {
    let day: Date
    let selected: Bool
    let today: Date
    let count: Int
    let total: Int
    let select: () -> Void

    var body: some View {
        let future = day > today
        let fraction = total > 0 ? CGFloat(count) / CGFloat(total) : 0
        Button(action: select) {
            VStack(spacing: 9) {
                Text(day.formatted(.dateTime.weekday(.abbreviated)))
                    .font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(day == today ? Color.dayBlue : Color.secondary)
                ZStack {
                    if selected { Circle().fill(Color.dayBlue) }
                    else {
                        Circle().stroke(.secondary.opacity(0.14), lineWidth: 2.4)
                        Circle().trim(from: 0, to: fraction)
                            .stroke(Color.dayBlue, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    Text(day.formatted(.dateTime.day()))
                        .font(.subheadline.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(selected ? Color.white : Color.primary)
                }
                .frame(width: 34, height: 34)
            }
            .frame(maxWidth: .infinity).contentShape(Rectangle())
            .opacity(future ? 0.36 : 1)
        }
        .disabled(future).buttonStyle(.plain)
        .accessibilityLabel(Text(day.formatted(date: .complete, time: .omitted)))
        .accessibilityValue("\(count) of \(total) completed")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
