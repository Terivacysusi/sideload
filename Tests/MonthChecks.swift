import Foundation

func checkMonthLayouts() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Oslo")!
    calendar.firstWeekday = 1
    func months(_ year: Int, _ month: Int, _ day: Int) -> [MonthLayout] {
        let date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
        return MonthLayout.months(ending: date, calendar: calendar)
    }

    let winter = months(2026, 12, 31)
    precondition(winter.map(\.label) == ["sep", "okt", "nov", "des"])
    precondition(winter.map(\.offset) == [1, 3, 6, 1])
    precondition(winter.map { $0.days.count } == [30, 31, 30, 31])
    precondition(winter[2].offset + winter[2].days.count == 36) // Six weeks
    let end = winter[3].offset + winter[3].days.firstIndex(of: 20261231)!
    precondition(end / 7 == 4 && end % 7 == 3)

    let newYear = months(2027, 1, 1)
    precondition(newYear.map(\.label) == ["okt", "nov", "des", "jan"])
    precondition(newYear.first?.days.first == 20261001)
    precondition(newYear.last?.days.last == 20270131)
    precondition(newYear[2].days == winter[3].days)

    let leap = months(2024, 3, 31)
    precondition(leap[1].offset == 0)
    precondition(leap[2].offset == 3 && leap[2].days.last == 20240229)
    precondition(months(2025, 2, 28).last?.days.last == 20250228)
    // A clock change must never duplicate or skip a local date.
    precondition(leap[3].days == Array(20240301...20240331))
    precondition(newYear[0].days == Array(20261001...20261031))
    print("Month layout checks passed")
}
