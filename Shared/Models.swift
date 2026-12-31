import Foundation
import CoreGraphics

struct Habit: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var createdAt = Date()
    var archived = false
    var history = History()
}

enum Layout: String, Codable, CaseIterable { case classic = "Classic", quad = "Quad Heatmap" }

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

    func grid(medium: Bool) -> Preset {
        guard medium else { return self }
        var grid = self
        grid.weeks = min(14, max(3, mediumColumns ?? 7))
        grid.gridRows = min(8, max(1, mediumRows ?? 4), 28 / grid.weeks)
        grid.displayDays = mediumDays.map { min(28, max(1, $0)) }
        return grid
    }

    // Distribute partial weeks between the rows, keeping the whole width in use.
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
        habitIDs.compactMap { id in habits.first { $0.id == id && !$0.archived } }
    }
}

// Fit the longest row and all rows with one side length. Extra room goes into
// the intervals between indicators, never into the aspect ratio of a day.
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
        var frames = [CGRect]()
        frames.reserveCapacity(lengths.reduce(0, +))
        for (row, count) in lengths.enumerated() {
            let y = rows == 1 ? (height - side) / 2 : (height - side) * CGFloat(row) / (rows - 1)
            for column in 0..<count {
                let x = count == 1 ? (width - side) / 2 : (width - side) * CGFloat(column) / CGFloat(count - 1)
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
}
extension Library {
    mutating func mark(id: UUID, done: Bool, day: Int, today: Int) throws {
        guard day == today else { throw StorageError("The day has changed. Try again.") }
        guard let pos = habits.firstIndex(where: { $0.id == id && !$0.archived }) else {
            throw StorageError("This habit is no longer active.")
        }
        if done { habits[pos].history.days.insert(day) }
        else { habits[pos].history.days.remove(day) }
    }
}
