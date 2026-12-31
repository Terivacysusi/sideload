import Foundation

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
