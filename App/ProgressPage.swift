import SwiftUI

private enum ReportPeriod: String, CaseIterable {
    case week = "Week"
    case month = "Month"

    func dates(containing date: Date) -> [Date] {
        let calendar = History.calendar
        let first = self == .week ? calendar.monday(of: date) : calendar.dateInterval(of: .month, for: date)?.start ?? date
        let count = self == .week ? 7 : calendar.range(of: .day, in: .month, for: first)?.count ?? 0
        return (0..<count).compactMap { calendar.date(byAdding: .day, value: $0, to: first) }
    }

    func title(_ start: Date, _ end: Date) -> String {
        if self == .month { return start.formatted(.dateTime.month(.wide).year()) }
        let sameYear = History.calendar.isDate(start, equalTo: end, toGranularity: .year)
        let from = sameYear ? start.formatted(.dateTime.month(.abbreviated).day())
            : start.formatted(.dateTime.month(.abbreviated).day().year())
        return from + " – " + end.formatted(.dateTime.month(.abbreviated).day().year())
    }
}

private struct ReportPicker: View {
    let period: ReportPeriod
    let dates: [Date]
    let earliest: Date
    let today: Date
    @Binding var anchor: Date?

    var body: some View {
        if let first = dates.first, let last = dates.last {
            HStack(spacing: 0) {
                arrow("chevron.left", label: "Previous \(period.rawValue.lowercased())") {
                    anchor = History.calendar.date(byAdding: .day, value: -1, to: first)
                }
                .disabled(first <= earliest)
                Spacer(minLength: 0)
                Button { anchor = nil } label: {
                    HStack(spacing: 5) {
                        Text(period.title(first, last))
                            .font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                            .lineLimit(1).minimumScaleFactor(0.74)
                        if last < today {
                            Image(systemName: "arrow.uturn.forward.circle.fill").foregroundStyle(Color.dayBlue)
                        }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Jump to today")
                Spacer(minLength: 0)
                arrow("chevron.right", label: "Next \(period.rawValue.lowercased())") {
                    let next = History.calendar.date(byAdding: .day, value: 1, to: last)
                    anchor = next == period.dates(containing: today).first ? nil : next
                }
                .disabled(last >= today)
            }
        }
    }

    private func arrow(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.subheadline.weight(.bold))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel(Text(label))
    }
}

private struct Score {
    var complete = 0
    var due = 0
    var fraction: Double { due > 0 ? Double(complete) / Double(due) : 0 }
    var percent: String {
        due > 0 ? fraction.formatted(.percent.precision(.fractionLength(0))) : "–"
    }

    mutating func record(_ done: Bool) {
        due += 1
        if done { complete += 1 }
    }
}

// All rates use the same denominator. A new habit cannot miss a date before
// its first day, and the rest of the current week or month isn't due yet.
private struct Report {
    struct Row: Identifiable {
        let habit: Habit
        let score: Score
        var id: UUID { habit.id }
    }
    var total = Score()
    var daily: [Score]
    var rows: [Row] = []

    init(habits: [Habit], dates: [Date], today: Date) {
        daily = Array(repeating: Score(), count: dates.count)
        let keys = dates.map { History.key($0) }
        for habit in habits {
            let start = habit.startDay
            var score = Score()
            for i in dates.indices where dates[i] >= start && dates[i] <= today {
                let done = habit.history.days.contains(keys[i])
                score.record(done)
                daily[i].record(done)
                total.record(done)
            }
            if score.due > 0 { rows.append(Row(habit: habit, score: score)) }
        }
    }
}

struct ProgressPage: View {
    @EnvironmentObject private var model: DayframeModel
    @State private var period: ReportPeriod = .week
    @State private var anchor: Date?
    @State private var detail: Habit?

    var body: some View {
        let habits = model.library.habits.filter { !$0.archived }
        let today = History.calendar.startOfDay(for: model.date)
        let dates = period.dates(containing: anchor ?? today)
        let report = Report(habits: habits, dates: dates, today: today)
        ScrollView {
            if habits.isEmpty {
                ContentUnavailableView("No active habits", systemImage: "chart.bar.fill",
                                       description: Text("Add or restore a habit in Journal to see your progress."))
                    .padding(.top, 64)
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("Time period", selection: $period) {
                        ForEach(ReportPeriod.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: period) { _, _ in anchor = nil }

                    VStack(spacing: 4) {
                        ReportPicker(period: period, dates: dates, earliest: habits.map(\.startDay).min() ?? today,
                                     today: today, anchor: $anchor)
                        CompletionChart(dates: dates, report: report)
                            .id(dates)
                            .padding(.horizontal, 18)
                            .padding(.bottom, 18)
                    }
                    .padding(.top, 4)
                    .background(Color.daySurface, in: RoundedRectangle(cornerRadius: 20))

                    Text("By habit").font(.title3.bold()).padding(.top, 6)
                    if report.rows.isEmpty {
                        Text("No habits were scheduled for these dates.").foregroundStyle(.secondary)
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(report.rows) { row in
                                Button { detail = row.habit } label: {
                                    HabitScoreRow(row: row)
                                }
                                .buttonStyle(.plain)
                                if row.id != report.rows.last?.id { Divider().padding(.leading, 76) }
                            }
                        }
                        .background(Color.daySurface, in: RoundedRectangle(cornerRadius: 20))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 28)
            }
        }
        .background(Color.dayBackground)
        .navigationTitle("Progress")
        .refreshable { model.refresh() }
        .sheet(item: $detail) { HabitProgress(habitID: $0.id) }
    }
}

private struct CompletionChart: View {
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    let dates: [Date]
    let report: Report
    @State private var selection: Int?

    var body: some View {
        let index = selection.flatMap { dates.indices.contains($0) ? $0 : nil }
        let score = index.map { report.daily[$0] } ?? report.total
        let title = index.map { dates[$0].formatted(.dateTime.weekday(.abbreviated).month().day()) } ?? "Completion rate"
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(score.percent)
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .foregroundStyle(Color.dayBlue)
                    .lineLimit(1).minimumScaleFactor(0.65)
                    .contentTransition(reducedMotion ? .identity : .numericText(value: score.fraction))
                Spacer(minLength: 0)
                Text("\(score.complete) of \(score.due) check-ins")
                    .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
            }
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(dates.indices, id: \.self) { i in
                    bar(i)
                }
            }
            .frame(height: 105)
            .padding(.top, 14)
            axis
                .padding(.top, 6)
        }
        .animation(reducedMotion ? nil : .easeOut(duration: 0.2), value: selection)
    }

    private func bar(_ index: Int) -> some View {
        let score = report.daily[index]
        let active = selection == index
        let date = dates[index].formatted(date: .abbreviated, time: .omitted)
        return Button {
            selection = active ? nil : index
        } label: {
            ZStack(alignment: .bottom) {
                Capsule().fill(Color.dayBlue.opacity(active ? 0.27 : 0.09))
                Capsule().fill(Color.dayBlue).frame(height: CGFloat(score.fraction) * 105)
            }
            .frame(maxWidth: dates.count == 7 ? 22 : 8)
            .padding(.horizontal, dates.count == 7 ? 2 : 1)
            .opacity(score.due == 0 ? 0.32 : (selection == nil || active ? 1 : 0.46))
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(score.due == 0)
        .accessibilityLabel(Text(date))
        .accessibilityValue(score.due == 0 ? "No habits due" : "\(score.complete) of \(score.due) completed")
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var axis: some View {
        HStack(spacing: 0) {
            if dates.count == 7 {
                ForEach(dates.indices, id: \.self) { i in
                    Text(dates[i].formatted(.dateTime.weekday(.abbreviated)))
                        .frame(maxWidth: .infinity)
                        .foregroundStyle(selection == i ? Color.dayBlue : Color.secondary)
                }
            } else if dates.count > 22 {
                GeometryReader { proxy in
                    let width = proxy.size.width
                    let step = width / CGFloat(dates.count)
                    ForEach([1, 8, 15, 22, dates.count], id: \.self) { day in
                        Text(verbatim: String(day))
                            .frame(width: 24)
                            .position(x: max(6, min(width - 8, (CGFloat(day) - 0.5) * step)), y: 9)
                    }
                }
                .frame(height: 18)
            }
        }
        .font(.caption.weight(.medium)).foregroundStyle(.secondary)
        .lineLimit(1).minimumScaleFactor(0.55)
        .accessibilityHidden(true)
    }
}

private struct HabitScoreRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let row: Report.Row

    var body: some View {
        let tint = row.habit.tintColor
        HStack(spacing: 14) {
            ZStack {
                Circle().stroke(tint.opacity(0.16), lineWidth: 3)
                Circle().trim(from: 0, to: CGFloat(row.score.fraction))
                    .stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: row.habit.symbolName).font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(tint)
            }
            .frame(width: 42, height: 42)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: row.habit.name).font(.headline).lineLimit(2)
                Text("\(row.score.complete) of \(row.score.due) days")
                    .font(.subheadline).foregroundStyle(.secondary)
                if typeSize.isAccessibilitySize {
                    Text(row.score.percent).font(.headline)
                }
            }
            Spacer(minLength: 0)
            if !typeSize.isAccessibilitySize {
                Text(row.score.percent).font(.headline).monospacedDigit().fixedSize()
            }
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
        }
        .padding(17)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct HabitProgress: View {
    @EnvironmentObject private var model: DayframeModel
    @Environment(\.dismiss) private var dismiss
    let habitID: UUID
    @State private var anchor: Date?
    @State private var editing = false

    var body: some View {
        NavigationStack {
            Group {
                if let habit = model.library.habits.first(where: { $0.id == habitID && !$0.archived }) {
                    content(habit)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("Edit") { editing = true }
                            }
                        }
                        .sheet(isPresented: $editing) { HabitEditor(habit: habit) }
                } else {
                    ContentUnavailableView("Habit unavailable", systemImage: "archivebox")
                }
            }
            .navigationTitle("Habit progress")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Done") { dismiss() } }
            }
            .onChange(of: model.library.habits.contains { $0.id == habitID && !$0.archived }) { _, available in
                if !available { dismiss() }
            }
        }
    }

    private func content(_ habit: Habit) -> some View {
        let today = History.calendar.startOfDay(for: model.date)
        let dates = ReportPeriod.month.dates(containing: anchor ?? today)
        let summary = Report(habits: [habit], dates: dates, today: today).total
        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                heading(habit, today: today)
                HStack(alignment: .top, spacing: 4) {
                    metric("Current streak", count: habit.history.streak(today), icon: "flame.fill", color: .orange)
                    metric("Best streak", count: longestStreak(habit.history.days), icon: "trophy.fill", color: .yellow)
                    metric("Check-ins", count: habit.history.days.count, icon: "checkmark.circle.fill", color: habit.tintColor)
                }
                .padding(.vertical, 18)
                .background(Color.daySurface, in: RoundedRectangle(cornerRadius: 20))

                VStack(spacing: 10) {
                    ReportPicker(period: .month, dates: dates, earliest: habit.startDay, today: today, anchor: $anchor)
                    MonthDays(habit: habit, dates: dates, today: today)
                    Divider()
                    HStack {
                        Text("\(summary.complete) of \(summary.due) days")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Spacer()
                        Text(summary.percent).font(.headline.monospacedDigit())
                    }
                    .padding(.horizontal, 6)
                }
                .padding(.horizontal, 12)
                .padding(.top, 6)
                .padding(.bottom, 16)
                .background(Color.daySurface, in: RoundedRectangle(cornerRadius: 20))

                Text("Tap a day to add or undo a check-in.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .padding(.horizontal, 5)
            }
            .padding(16)
        }
        .background(Color.dayBackground)
    }

    private func heading(_ habit: Habit, today: Date) -> some View {
        let done = habit.history.days.contains(History.key(today))
        return HStack(spacing: 14) {
            HabitBadge(habit: habit, side: 56)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: habit.name).font(.title2.bold()).lineLimit(3)
                Text(done ? "Completed today" : "Due today")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button { model.setCompletion(habit, on: today, done: !done) } label: {
                Image(systemName: done ? "checkmark.circle.fill" : "plus.circle")
                    .font(.system(size: 34, weight: .semibold))
                    .frame(width: 44, height: 44)
            }
            .disabled(today < habit.startDay)
            .tint(habit.tintColor)
            .accessibilityLabel(done ? "Undo today" : "Complete today")
        }
    }

    private func metric(_ text: String, count: Int, icon: String, color: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.body).foregroundStyle(color).accessibilityHidden(true)
            Text(verbatim: String(count)).font(.system(.title2, design: .rounded, weight: .bold))
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(text).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func longestStreak(_ keys: Set<Int>) -> Int {
        let calendar = History.calendar
        var best = 0
        var current = 0
        var previous: Int?
        for key in keys.sorted() {
            // Most adjacent dates can be compared directly. Use local calendar
            // arithmetic for month and year boundaries, including leap years.
            var adjacent = previous == key - 1
            if !adjacent, key % 100 == 1,
               let first = calendar.date(from: DateComponents(year: key / 10000, month: key / 100 % 100, day: 1)),
               let last = calendar.date(byAdding: .day, value: -1, to: first) {
                adjacent = previous == History.key(last, calendar)
            }
            current = adjacent ? current + 1 : 1
            best = max(best, current)
            previous = key
        }
        return best
    }
}

private struct MonthDays: View {
    @EnvironmentObject private var model: DayframeModel
    let habit: Habit
    let dates: [Date]
    let today: Date

    var body: some View {
        let calendar = History.calendar
        let offset = ((calendar.component(.weekday, from: dates.first ?? today)) + 5) % 7
        let monday = calendar.monday(of: today)
        let start = habit.startDay
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 7), spacing: 4) {
            ForEach(0..<7, id: \.self) { index in
                let weekday = calendar.date(byAdding: .day, value: index, to: monday) ?? monday
                Text(weekday.formatted(.dateTime.weekday(.narrow)))
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    .frame(height: 23)
                    .accessibilityHidden(true)
            }
            ForEach(0..<offset, id: \.self) { _ in
                Color.clear.aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
            }
            ForEach(dates, id: \.self) { date in
                cell(date, available: date >= start && date <= today)
            }
        }
    }

    private func cell(_ date: Date, available: Bool) -> some View {
        let done = habit.history.days.contains(History.key(date))
        let active = date == today
        let shape = RoundedRectangle(cornerRadius: 9)
        return Button {
            model.setCompletion(habit, on: date, done: !done)
        } label: {
            shape.fill(done ? habit.tintColor.opacity(0.24) : Color.clear)
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    if active { shape.strokeBorder(habit.tintColor, lineWidth: 1.8) }
                    Text(date.formatted(.dateTime.day()))
                        .font(.body.weight(done || active ? .bold : .regular))
                        .foregroundStyle(available ? Color.primary : Color.secondary.opacity(0.47))
                        .lineLimit(1).minimumScaleFactor(0.5)
                        .padding(.bottom, done ? 7 : 0)
                    if done {
                        Image(systemName: "checkmark").font(.system(size: 7, weight: .black))
                            .foregroundStyle(habit.tintColor).frame(maxHeight: .infinity, alignment: .bottom)
                            .padding(.bottom, 3)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!available)
        .accessibilityLabel(Text(date.formatted(date: .long, time: .omitted)))
        .accessibilityValue(available ? (done ? "Completed" : "Not completed") : "Not scheduled")
    }
}
