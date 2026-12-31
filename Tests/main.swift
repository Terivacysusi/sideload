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
