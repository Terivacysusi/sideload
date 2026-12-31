import Foundation

struct History: Codable, Equatable {
    var days = Set<Int>()

    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }

    static func key(_ date: Date, _ c: Calendar = calendar) -> Int {
        c.component(.year, from: date) * 10000 +
        c.component(.month, from: date) * 100 + c.component(.day, from: date)
    }

    func streak(_ date: Date, _ c: Calendar = calendar) -> Int {
        var cursor = c.startOfDay(for: date)
        var count = 0
        if !days.contains(Self.key(cursor, c)) {
            guard let previous = c.date(byAdding: .day, value: -1, to: cursor) else { return 0 }
            cursor = previous
        }
        while days.contains(Self.key(cursor, c)) {
            count += 1
            guard let previous = c.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return count
    }
}
