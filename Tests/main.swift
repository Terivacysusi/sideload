import Foundation
import CoreGraphics

var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(identifier: "America/New_York")!
func date(_ month: Int, _ day: Int) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12))!
}
var h = History()
precondition(h.streak(date(3, 8), calendar) == 0)
h.days = [20260307, 20260308, 20260309]
precondition(h.streak(date(3, 9), calendar) == 3)
h.days.remove(20260309)
precondition(h.streak(date(3, 9), calendar) == 2)
precondition(h.streak(date(3, 10), calendar) == 0)
h.days = [20261031, 20261101, 20261102]
precondition(h.streak(date(11, 2), calendar) == 3)
h.days = [20251231, 20260101]
precondition(h.streak(date(1, 1), calendar) == 2)
let copy = try PropertyListDecoder().decode(History.self, from: PropertyListEncoder().encode(h))
precondition(copy.days == h.days)
print("History checks passed")

func expectFailure(_ work: () throws -> Void) {
    do { try work() } catch { return }
    preconditionFailure("An operation expected to fail succeeded")
}

// Verify that migration preserves the habit and keeps the previous photo private.
struct OldRecord: Codable { let history: History }
let oldData = try PropertyListEncoder().encode(OldRecord(history: h))
let legacy = try Bridge.resolve().legacy
_ = try legacy.insert(oldData, account: "habit")
_ = try legacy.insert(Data([1, 2, 3]), account: "thumbnail")
let first = try Store.update { _ in }
precondition(first.habits[0].history == h)
precondition(first.presets.count == 2 && first.presets.allSatisfy { $0.photoID == nil })
let firstID = first.habits[0].id
let second = Habit(name: "Walk")
let edited = try Store.update { library in
    library.habits[0].name = "Read"
    library.habits.append(second)
    library.presets[1].habitIDs = [second.id, firstID]
}
let saved = try Store.read()
precondition(saved == edited)
precondition(saved.presets[0].selected(saved.habits).map(\.id) == [firstID])
precondition(saved.presets[1].selected(saved.habits).map(\.id) == [second.id, firstID])
precondition(saved.habits[0].name == "Read" && saved.habits[0].history == h)
let archived = try Store.update { $0.habits[1].archived = true }
precondition(archived.presets[1].selected(archived.habits).map(\.id) == [firstID])
let restored = try Store.update { $0.habits[1].archived = false }
precondition(restored.presets[1].selected(restored.habits).first?.id == second.id)

let today = History.key(.now)
expectFailure {
    try Store.update { try $0.mark(id: second.id, done: true, day: 20200101, today: 20200102) }
}
let afterStale = try Store.read()
precondition(afterStale == restored)
try Store.complete(id: second.id, done: true, day: today)
let once = try Store.read()
try Store.complete(id: second.id, done: true, day: today)
let twice = try Store.read()
precondition(once == twice && twice.habits[1].history.days.contains(today))
try Store.complete(id: second.id, done: false, day: today)
let undone = try Store.read()
precondition(!undone.habits[1].history.days.contains(today))

// Exercise the large-library path, injecting a widget write after staging and
// before publication. The editor must repeat its change over the newer snapshot.
let many = (0..<80).map { Habit(name: "Test habit \($0)") }
try Store.update { $0.habits.append(contentsOf: many) }
let indexBefore = Bridge.items["index"]!.label!
precondition(Bridge.items[indexBefore + ".0"] != nil)
Bridge.beforePublish = { try Store.complete(id: second.id, done: true, day: today) }
var attempts = 0
let retried = try Store.update {
    attempts += 1
    $0.presets[1].name = "After conflict"
}
precondition(attempts == 2)
precondition(retried.habits[1].history.days.contains(today))
precondition(retried.presets[1].name == "After conflict")
precondition(Bridge.items[indexBefore + ".0"] == nil)
let finalPrefix = Bridge.items["index"]!.label! + "."
precondition(Bridge.items.keys.allSatisfy { $0 == "index" || $0.hasPrefix("legacy.") || $0.hasPrefix(finalPrefix) })
print("Migration, editing, storage and conflict checks passed")

let a = UUID(), b = UUID()
let bytesA = Data((0..<6123).map { UInt8(truncatingIfNeeded: $0) })
let bytesB = Data(repeating: 0xab, count: 240_000)
let keyA = "image." + a.uuidString
Bridge.failNextInsertAt = keyA + ".1"
expectFailure { try Store.savePhoto(bytesA, id: a) }
precondition(Bridge.items.keys.allSatisfy { !$0.hasPrefix(keyA) })
expectFailure { try Store.savePhoto(Data(), id: a) }
expectFailure { try Store.savePhoto(Data(repeating: 0, count: 240_001), id: a) }
try Store.savePhoto(bytesA, id: a)
try Store.savePhoto(bytesB, id: b)
expectFailure { try Store.savePhoto(bytesB, id: a) }
try Store.update {
    $0.presets[0].photoID = a
    $0.presets[1].photoID = b
}
let two = try Store.read()
let imageA = try Store.photo(two.presets[0].photoID!)
let imageB = try Store.photo(two.presets[1].photoID!)
precondition(imageA == bytesA && imageB == bytesB)
Bridge.items.removeValue(forKey: keyA + ".1")
expectFailure { _ = try Store.photo(a) }
try Store.update { $0.presets[0].photoID = nil }
Store.removePhoto(a)
precondition(Bridge.items.keys.allSatisfy { !$0.hasPrefix(keyA) })
let kept = try Store.photo(b)
precondition(kept == bytesB)
print("Photo storage and preset independence checks passed")
let v6 = try JSONEncoder().encode(Preset(name: "Previous layout", style: .quad))
let migrated = try JSONDecoder().decode(Preset.self, from: v6)
precondition(migrated.columns == 6 && migrated.rows == 3)
var grid = migrated
grid.weeks = 7
grid.gridRows = 4
grid.gridGap = 2.5
let roundTripGrid = try PropertyListDecoder().decode(Preset.self, from: PropertyListEncoder().encode(grid))
precondition(roundTripGrid.rows * roundTripGrid.columns == 28 && roundTripGrid.cellGap == 2.5)
print("Heatmap settings checks passed")

func checkHeatmapDays() throws {
    // Pre-count presets must retain their original dimensions on import.
    let oldData = try JSONEncoder().encode(roundTripGrid)
    var fields = try JSONSerialization.jsonObject(with: oldData) as! [String: Any]
    fields.removeValue(forKey: "displayDays")
    let oldJSON = try JSONSerialization.data(withJSONObject: fields)
    var preset = try JSONDecoder().decode(Preset.self, from: oldJSON)
    precondition(preset.displayDays == nil && preset.daysShown == 28)
    precondition(preset.rowLengths == [7, 7, 7, 7])
    let fresh = Preset(name: "Medium", style: .quad)
    precondition(fresh.grid(medium: true).rowLengths == [14, 14])
    precondition(fresh.grid(medium: false).rowLengths == [6, 6, 6])
    var custom = fresh
    custom.mediumColumns = 7
    custom.mediumRows = 4
    precondition(custom.grid(medium: true).rowLengths == [7, 7, 7, 7])
    custom.mediumColumns = 6
    custom.mediumRows = 3
    precondition(custom.grid(medium: true).daysShown == 18)
    precondition(custom.grid(medium: true).rowLengths == [6, 6, 6])
    custom.mediumDays = 28
    precondition(custom.grid(medium: true).rowLengths == [14, 14])
    custom.mediumDays = nil
    precondition(custom.grid(medium: true).rowLengths == [6, 6, 6])

    let end = date(3, 9)
    for count in 1...112 {
        preset.displayDays = count
        let lengths = preset.rowLengths
        precondition(preset.daysShown == count && lengths.reduce(0, +) == count)
        precondition((1...8).contains(lengths.count))
        precondition(lengths.allSatisfy { (1...14).contains($0) })
        precondition(lengths.max()! - lengths.min()! <= 1)
        preset.mediumDays = count
        let medium = preset.grid(medium: true)
        precondition(medium.daysShown == min(count, 28))
        precondition(medium.rowLengths.reduce(0, +) == min(count, 28))
        let n = min(count, 28)
        precondition(medium.rowLengths == (n <= 12 ? [n] : [(n + 1) / 2, n / 2]))
        let keys = preset.dayKeys(ending: end, medium: true, calendar: calendar)
        precondition(keys.count == min(count, 28) && keys.first == 20260309)
        let other = preset.dayKeys(ending: end, medium: false, calendar: calendar)
        precondition(other.count == count && Array(other.reversed().prefix(28)) == keys)
        for (index, key) in keys.enumerated() {
            let expected = calendar.date(byAdding: .day, value: -index, to: end)!
            precondition(key == History.key(expected, calendar))
        }
    }
    preset.displayDays = 0
    precondition(preset.daysShown == 1)
    preset.displayDays = 113
    precondition(preset.daysShown == 112)
    preset.displayDays = 17
    preset.mediumDays = 20
    let encoded = try PropertyListEncoder().encode(preset)
    let decoded = try PropertyListDecoder().decode(Preset.self, from: encoded)
    precondition(decoded.daysShown == 17 && decoded.rowLengths == preset.rowLengths)
    precondition(decoded.grid(medium: true).daysShown == 20)
    preset.displayDays = nil
    precondition(preset.rowLengths == [7, 7, 7, 7])

    // At local midnight, DST must never skip or duplicate a day.
    preset.displayDays = 3
    preset.mediumDays = 3
    for (boundary, expected) in [(date(3, 9), [20260309, 20260308, 20260307]),
                                 (date(11, 2), [20261102, 20261101, 20261031]),
                                 (date(1, 1), [20260101, 20251231, 20251230])] {
        let midnight = calendar.startOfDay(for: boundary)
        let keys = preset.dayKeys(ending: midnight, medium: true, calendar: calendar)
        precondition(keys == expected)
        let before = preset.dayKeys(ending: midnight.addingTimeInterval(-1), medium: true, calendar: calendar)
        let habit = Habit(name: "Focus")
        var library = Library(habits: [habit])
        let yesterday = expected[1]
        try library.mark(id: habit.id, done: true, day: yesterday, today: yesterday)
        func lit(_ days: [Int]) -> [Bool] { days.map { library.habits[0].history.days.contains($0) } }
        precondition(lit(before) == [true, false, false])
        precondition(lit(keys) == [false, true, false])
        try library.mark(id: habit.id, done: true, day: expected[0], today: expected[0])
        precondition(lit(keys) == [true, true, false])
        try library.mark(id: habit.id, done: false, day: expected[0], today: expected[0])
        precondition(lit(keys) == [false, true, false])
    }
    print("Heatmap count, order, rollover and undo checks passed")
}
try checkHeatmapDays()

func checkSquares(_ size: CGSize, _ lengths: [Int], _ spacing: Double) {
    let rects = SquareGrid(size: size, lengths: lengths, spacing: spacing).rects
    precondition(rects.count == lengths.reduce(0, +))
    let epsilon: CGFloat = 0.00001
    let side = rects[0].width
    precondition(side > 0)
    let widest = CGFloat(lengths.max()!)
    let rows = CGFloat(lengths.count)
    let safeGap = min(CGFloat(spacing), 0.42 * min(size.width / widest, size.height / rows))
    let right = rects.map { $0.maxX }.max()!
    precondition(abs(rects[0].minX - (size.width - right)) < epsilon)
    precondition(abs(rects[0].minY - (size.height - rects.last!.maxY)) < epsilon)
    var offset = 0
    var lastBottom: CGFloat = 0
    for length in lengths {
        let start = rects[offset]
        precondition(start.minY >= lastBottom - epsilon)
        precondition(abs(start.minX - rects[0].minX) < epsilon)
        if offset > 0 { precondition(abs(start.minY - lastBottom - safeGap) < epsilon) }
        for column in 0..<length {
            let cell = rects[offset + column]
            precondition(abs(cell.width - side) < epsilon && abs(cell.height - side) < epsilon)
            precondition(cell.minX >= -epsilon && cell.maxX <= size.width + epsilon)
            precondition(cell.minY >= -epsilon && cell.maxY <= size.height + epsilon)
            precondition(abs(cell.minY - start.minY) < epsilon)
            if column > 0 {
                let gap = cell.minX - rects[offset + column - 1].maxX
                precondition(gap >= -epsilon)
                precondition(abs(gap - safeGap) < epsilon)
            }
        }
        offset += length
        lastBottom = start.maxY
    }
}

func checkAllSquareGrids() {
    // Actual cell areas after the shared renderer reserves headers and padding.
    let small = CGSize(width: 64, height: 37.12)
    let medium = CGSize(width: 145, height: 27.775)
    let large = CGSize(width: 140, height: 110)
    for size in [small, medium, large] {
        let isMedium = size == medium
        var preset = Preset(name: "Tiles", style: .quad)
        for gap in [0.0, 0.1, 1.4, 2.5, 4.0] {
            checkSquares(size, [14, 14], gap)
            checkSquares(size, [6, 6, 5], gap)
            checkSquares(size, [7, 7, 1], gap)
            for count in 1...(isMedium ? 28 : 112) {
                preset.displayDays = count
                preset.mediumDays = count
                let lengths = preset.grid(medium: isMedium).rowLengths
                precondition(lengths.reduce(0, +) == count)
                checkSquares(size, lengths, gap)
            }
        }
    }
    print("Square day cell sizes, spacing and bounds checks passed")
}
checkAllSquareGrids()
checkMonthLayouts()

func checkDesignUpgrade() throws {
    let starter = Habit(id: Habit.starterID, name: "Daily habit")
    let items = ["One", "Two", "Three"].map { Habit(name: $0) }
    let ids = items.map(\.id)
    var original = Preset(name: Layout.list.rawValue, style: .quad, habitIDs: [starter.id] + ids)
    original.mediumColumns = 7
    original.mediumRows = 4
    original.photoID = UUID()
    original.emptyOpacity = 0.44
    var lib = Library(habits: [starter] + Array(items.reversed()), presets: [original])
    let legacy = try PropertyListEncoder().encode(lib)
    lib = try PropertyListDecoder().decode(Library.self, from: legacy)
    lib.installDesigns()
    precondition(lib.presets.count == 3)
    precondition(lib.presets[0].id == original.id && lib.presets[0].photoID == original.photoID)
    precondition(lib.presets[0].emptyOpacity == original.emptyOpacity)
    precondition(lib.presets[0].grid(medium: true).rowLengths == [14, 14])
    precondition(lib.presets[1].style == .months && lib.presets[1].habitIDs == [ids[2]])
    precondition(lib.presets[2].style == .list && lib.presets[2].habitIDs == ids)
    precondition(lib.presets[2].name != original.name)
    precondition(lib.presets.dropFirst().allSatisfy { $0.photoID == nil && $0.accent == "#FFFFFF" })
    lib.presets.removeLast()
    lib.presets[0] = original
    let before = lib
    lib.installDesigns()
    precondition(lib == before)
    var firstLaunch = Library(habits: [starter])
    firstLaunch.installDesigns()
    precondition(firstLaunch.presets.allSatisfy { $0.habitIDs == [starter.id] })
    print("Design upgrade, selection order, preservation and deletion checks passed")
}
try checkDesignUpgrade()

func checkPhotoReplacement() throws {
    let initial = try Store.read()
    let pin = initial.presets[1].id.uuidString
    let newID = UUID()
    try Store.savePhoto(bytesA, id: newID)
    Bridge.beforePhotoFetch = {
        try Store.update { $0.presets[1].photoID = newID }
        Store.removePhoto(b)
    }
    let accessory = try Store.widgetSnapshot(pinned: pin, includePhoto: false)
    precondition(accessory?.bytes == nil && Bridge.beforePhotoFetch != nil)
    let refreshed = try Store.widgetSnapshot(pinned: pin, includePhoto: true)
    precondition(refreshed?.bytes == bytesA && refreshed?.preset.photoID == newID)
    Bridge.beforePhotoFetch = {
        try Store.update { $0.presets.remove(at: 1) }
    }
    let deleted = try Store.widgetSnapshot(pinned: pin, includePhoto: true)
    precondition(deleted == nil)
    Store.removePhoto(newID)
    print("Photo replacement, deleted pin and accessory isolation checks passed")
}
try checkPhotoReplacement()

func checkJournal() throws {
    let c = History.calendar
    func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        c.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }
    let today = day(2027, 1, 3)
    let start = day(2026, 12, 29)
    let monday = c.monday(of: today)
    precondition(History.key(monday, c) == 20261228 && c.monday(of: monday) == monday)
    let old = Habit(name: "Walk", createdAt: start)
    let decoded = try PropertyListDecoder().decode(Habit.self, from: PropertyListEncoder().encode(old))
    precondition(decoded.symbol == nil && decoded.colorIndex == nil && decoded.period == nil)
    var lib = Library(habits: [decoded])
    let previous = day(2027, 1, 2)
    try lib.log(id: old.id, done: true, on: previous, now: today)
    try lib.log(id: old.id, done: true, on: previous, now: today)
    try lib.log(id: old.id, done: true, on: today, now: today)
    precondition(lib.habits[0].history.streak(today, c) == 2)
    try lib.log(id: old.id, done: false, on: previous, now: today)
    precondition(lib.habits[0].history.days == [20270103])
    expectFailure { try lib.log(id: old.id, done: true, on: day(2027, 1, 4), now: today) }
    expectFailure { try lib.log(id: old.id, done: true, on: monday, now: today) }
    expectFailure { try lib.mark(id: old.id, done: true, day: 20270102, today: 20270103) }
    lib.habits[0].history.days.insert(20261228)
    try lib.log(id: old.id, done: false, on: monday, now: today)
    try lib.log(id: old.id, done: true, on: monday, now: today)
    lib.habits[0].period = .morning
    lib.habits[0].symbol = "figure.walk"
    lib.habits[0].colorIndex = 4
    let copied = try JSONDecoder().decode(Library.self, from: JSONEncoder().encode(lib))
    precondition(copied == lib)
    lib.habits[0].archived = true
    expectFailure { try lib.log(id: old.id, done: false, on: today, now: today) }
    print("Journal date boundaries, stale widget rejection, corrections and customization checks passed")
}
try checkJournal()
