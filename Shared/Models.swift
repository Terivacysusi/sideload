import Foundation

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
    var roundCells = false
    // Preserve the original coding key so existing presets stay readable.
    var weeks = 6
    var gridRows: Int?
    var gridGap: Double?

    var columns: Int { min(14, max(3, weeks)) }
    var rows: Int { min(8, max(1, gridRows ?? 3)) }
    var cellGap: Double { min(4, max(0, gridGap ?? 1.4)) }

    func selected(_ habits: [Habit]) -> [Habit] {
        habitIDs.compactMap { id in habits.first { $0.id == id && !$0.archived } }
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
