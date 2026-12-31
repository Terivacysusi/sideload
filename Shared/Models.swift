import Foundation
import CoreGraphics

enum DayPart: String, Codable, CaseIterable {
    case anytime = "Anytime", morning = "Morning", afternoon = "Afternoon", evening = "Evening"
}

struct Habit: Codable, Identifiable, Equatable {
    static let starterID = UUID(uuidString: "85D742BA-2E1D-47B9-BB95-5573E42488B5")!
    var id = UUID()
    var name: String
    var createdAt = Date()
    var archived = false
    var history = History()
    var symbol: String?
    var colorIndex: Int?
    var period: DayPart?

    var startDay: Date {
        let calendar = History.calendar
        let created = calendar.startOfDay(for: createdAt)
        guard let first = history.days.min(),
              let earlier = calendar.date(from: DateComponents(year: first / 10000, month: first / 100 % 100,
                                                               day: first % 100)) else { return created }
        return min(earlier, created)
    }
}

extension Calendar {
    func monday(of date: Date) -> Date {
        let day = startOfDay(for: date)
        return self.date(byAdding: .day, value: -((component(.weekday, from: day) + 5) % 7), to: day) ?? day
    }
}

enum Layout: String, Codable, CaseIterable {
    case classic = "Classic", quad = "Quad Heatmap"
    case months = "Siste 4 måneder", list = "Alle vaner"

    var limit: Int {
        switch self {
        case .months: return 1
        case .list: return 3
        case .classic, .quad: return 4
        }
    }

    var fullWidth: Bool { self == .months || self == .list }
    var background: String {
        switch self {
        case .months: return "#181509"
        case .list: return "#10141A"
        case .classic, .quad: return "#193D38"
        }
    }
}

struct Preset: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var style: Layout = .classic
    var habitIDs: [UUID] = []
    var photoID: UUID?
    var zoom: Double = 1
    var panX: Double = 0
    var panY: Double = 0
    var brightness: Double = 0
    var blur: Double = 0
    var background = "#193D38"
    var text = "#FFFFFF"
    var accent = "#ABF4CA"
    var divider = "#FFFFFF"
    var empty = "#FFFFFF"
    var dividerOpacity: Double = 0.32
    var emptyOpacity: Double = 0.24
    var textSize: Double = 16
    var buttonSize: Double = 24
    var streakWidth: Double = 0.18
    var showFlame = true
    var showStreak = true
    var bold = true
    var shadow = false
    var squareButtons = false
    // Preserve the original coding key so existing presets stay readable.
    var weeks = 6
    var gridRows: Int?
    var gridGap: Double?
    // Nil preserves the exact grid saved by earlier versions.
    var displayDays: Int?
    var animateChanges: Bool?
    // A separate medium configuration keeps the compact 28-day limit local to this size.
    var mediumDays: Int?
    var mediumColumns: Int?
    var mediumRows: Int?

    var columns: Int { min(14, max(3, weeks)) }
    var rows: Int { min(8, max(1, gridRows ?? 3)) }
    var cellGap: Double { min(4, max(0, gridGap ?? 1.4)) }
    var daysShown: Int { min(112, max(1, displayDays ?? columns * rows)) }
    var animationsOn: Bool { animateChanges ?? true }

    mutating func useDesign(_ design: Layout) {
        let changed = style != design
        style = design
        habitIDs = Array(habitIDs.prefix(design.limit))
        guard changed, design.fullWidth else { return }
        background = design.background
        accent = "#FFFFFF"
        text = "#FFFFFF"
        empty = "#FFFFFF"
        divider = "#FFFFFF"
        emptyOpacity = 0.15
        dividerOpacity = 0.15
        textSize = 20
        bold = true
        shadow = false
        showStreak = true
        showFlame = true
    }

    struct GridSizing {
        let columns: Int
        let rows: Int
        let displayDays: Int?
        let rowLengths: [Int]
        var daysShown: Int { rowLengths.reduce(0, +) }
    }

    func grid(medium: Bool) -> GridSizing {
        guard medium else {
            return GridSizing(columns: columns, rows: rows, displayDays: displayDays, rowLengths: rowLengths)
        }
        let width = min(14, max(3, mediumColumns ?? 14))
        let height = min(8, max(1, mediumRows ?? 2), 28 / width)
        let exact = mediumDays.map { min(28, max(1, $0)) }
        let lengths: [Int]
        if let n = exact {
            lengths = n <= 12 ? [n] : [(n + 1) / 2, n / 2]
        } else {
            lengths = Array(repeating: width, count: height)
        }
        return GridSizing(columns: width, rows: height, displayDays: exact, rowLengths: lengths)
    }

    // Small and large retain their own day counts and weekly layout.
    var rowLengths: [Int] {
        guard displayDays != nil else { return Array(repeating: columns, count: rows) }
        let n = daysShown
        let target = n.isMultiple(of: 7) ? 7 : columns
        let ideal = n <= 7 ? 1 : (n + target / 2) / target
        let count = min(8, max(1, (n + 13) / 14, ideal))
        return (0..<count).map { n / count + ($0 < n % count ? 1 : 0) }
    }

    func dayKeys(ending date: Date, medium: Bool, calendar: Calendar = History.calendar) -> [Int] {
        let today = calendar.startOfDay(for: date)
        let count = grid(medium: medium).daysShown
        return (0..<count).map { index in
            let offset = medium ? -index : index + 1 - count
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { return 0 }
            return History.key(day, calendar)
        }
    }

    func selected(_ habits: [Habit]) -> [Habit] {
        habitIDs.prefix(style.limit).compactMap { id in habits.first { $0.id == id && !$0.archived } }
    }
}

// Center the grid as one unit. Shorter rows line up with the first column.
struct SquareGrid {
    let size: CGSize
    let lengths: [Int]
    let spacing: Double

    var rects: [CGRect] {
        guard let widest = lengths.max(), widest > 0, lengths.allSatisfy({ $0 > 0 }) else { return [] }
        let width = max(0, size.width)
        let height = max(0, size.height)
        let rows = CGFloat(lengths.count)
        let columns = CGFloat(widest)
        let gap = min(CGFloat(max(0, spacing)), 0.42 * min(width / columns, height / rows))
        let side = min((width - (columns - 1) * gap) / columns, (height - (rows - 1) * gap) / rows)
        let pitch = side + gap
        let left = (width - side - (columns - 1) * pitch) / 2
        let top = (height - side - (rows - 1) * pitch) / 2
        var frames = [CGRect]()
        frames.reserveCapacity(lengths.reduce(0, +))
        for (row, count) in lengths.enumerated() {
            let y = top + CGFloat(row) * pitch
            for column in 0..<count {
                let x = left + CGFloat(column) * pitch
                frames.append(CGRect(x: x, y: y, width: side, height: side))
            }
        }
        return frames
    }
}

struct Library: Codable, Equatable {
    var habits: [Habit] = []
    var presets: [Preset] = []
    var revision = 0
    var installedCalendarAndList: Bool?
}
extension Library {
    // Upgrade once so deleting a template or choosing a custom 7 × 4 grid sticks.
    mutating func installDesigns() {
        guard installedCalendarAndList != true else { return }
        installedCalendarAndList = true
        for i in presets.indices where presets[i].mediumColumns == 7 && presets[i].mediumRows == 4 {
            presets[i].mediumColumns = 14
            presets[i].mediumRows = 2
        }
        // Prefer the user's existing Quad order. Leave their original presets first.
        let quad = presets.first { $0.style == .quad }?.selected(habits) ?? []
        let active = quad + habits.filter { !$0.archived && !quad.contains($0) }
        let personal = active.filter { $0.id != Habit.starterID || $0.name != "Daily habit" }
        let ids = (personal.isEmpty ? active : personal).prefix(Layout.list.limit).map(\.id)
        for design in [Layout.months, .list] where presets.count < 500 {
            var name = design.rawValue
            var suffix = 2
            while presets.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
                name = "\(design.rawValue) \(suffix)"
                suffix += 1
            }
            var preset = Preset(name: name, habitIDs: design == .months ? Array(ids.suffix(1)) : ids)
            preset.useDesign(design)
            presets.append(preset)
        }
    }

    // An explicit calendar edit in the app can correct past days. Widget intents
    // must still go through mark() and reject stale snapshots after midnight.
    mutating func log(id: UUID, done: Bool, on date: Date, now: Date) throws {
        let calendar = History.calendar
        guard let i = habits.firstIndex(where: { $0.id == id && !$0.archived }) else {
            throw StorageError("This habit is no longer active.")
        }
        let selected = calendar.startOfDay(for: date)
        guard selected <= calendar.startOfDay(for: now), selected >= habits[i].startDay else {
            throw StorageError("Choose a day between the start of this habit and today.")
        }
        let start = habits[i].startDay
        if start < calendar.startOfDay(for: habits[i].createdAt) { habits[i].createdAt = start }
        let key = History.key(selected, calendar)
        if done { habits[i].history.days.insert(key) }
        else { habits[i].history.days.remove(key) }
    }

    mutating func mark(id: UUID, done: Bool, day: Int, today: Int) throws {
        guard day == today else { throw StorageError("The day has changed. Try again.") }
        guard let pos = habits.firstIndex(where: { $0.id == id && !$0.archived }) else {
            throw StorageError("This habit is no longer active.")
        }
        if done { habits[pos].history.days.insert(day) }
        else { habits[pos].history.days.remove(day) }
    }
}
