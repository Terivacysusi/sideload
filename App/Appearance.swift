import SwiftUI
import UIKit

extension Color {
    static let dayBackground = Color.dual(0xF4F5F9, 0x0E1015)
    static let daySurface = Color.dual(0xFFFFFF, 0x1B1E26)
    static let dayBlue = Color.dual(0x2167EB, 0x5C9AFF)

    static func dual(_ light: Int, _ dark: Int) -> Color {
        Color(uiColor: UIColor { traits in
            let c = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(c >> 16 & 255) / 255, green: CGFloat(c >> 8 & 255) / 255,
                           blue: CGFloat(c & 255) / 255, alpha: 1)
        })
    }
}

extension DayPart {
    var icon: String {
        switch self {
        case .anytime: return "clock"
        case .morning: return "sunrise.fill"
        case .afternoon: return "sun.max.fill"
        case .evening: return "moon.stars.fill"
        }
    }
}

enum HabitLook {
    static let swatches: [(name: String, color: Color)] = [
        ("Blue", .dayBlue), ("Violet", .dual(0x8051D9, 0xAD8AFF)),
        ("Rose", .dual(0xD53D7E, 0xFF71A5)), ("Red", .dual(0xDC453D, 0xFF7468)),
        ("Orange", .dual(0xD46B08, 0xFFAC50)), ("Green", .dual(0x198652, 0x51D594)),
        ("Teal", .dual(0x00888A, 0x48D3CE)), ("Sky", .dual(0x0D88BD, 0x5CCBFF))
    ]

    static let symbols: [(name: String, icon: String)] = [
        ("Goal", "target"), ("Book", "book.fill"), ("Exercise", "dumbbell.fill"),
        ("Walk", "figure.walk"), ("Run", "figure.run"), ("Bike", "bicycle"),
        ("Water", "drop.fill"), ("Meal", "fork.knife"), ("Coffee", "cup.and.saucer.fill"),
        ("Sleep", "bed.double.fill"), ("Meditation", "figure.mind.and.body"), ("Plant", "leaf.fill"),
        ("Writing", "pencil.and.outline"), ("Music", "music.note"), ("Art", "paintpalette.fill"),
        ("Heart", "heart.fill"), ("Medicine", "pills.fill"), ("Smile", "face.smiling"),
        ("Study", "graduationcap.fill"), ("Work", "briefcase.fill"), ("Focus", "timer"),
        ("Sun", "sun.max.fill"), ("Moon", "moon.stars.fill"), ("Star", "star.fill")
    ]

    static func suggestion(_ name: String) -> (String, Int)? {
        let words = Set(name.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init))
        let matches: [([String], Int, Int)] = [
            (["read", "book", "lese", "les"], 1, 1), (["run", "running", "løpe"], 4, 4),
            (["gym", "exercise", "workout", "train", "trene"], 2, 3), (["walk", "steps", "gå"], 3, 5),
            (["water", "hydrate", "vann"], 6, 7), (["eat", "breakfast", "lunch", "dinner"], 7, 4),
            (["sleep", "rest", "bed", "sove"], 9, 1), (["meditate", "meditation", "yoga", "stretch"], 10, 6),
            (["write", "journal", "skrive"], 12, 2), (["practice", "piano", "music"], 13, 2),
            (["study", "review", "learn", "lære"], 18, 0),
            (["focus", "work"], 20, 6)
        ]
        if let row = matches.first(where: { !words.isDisjoint(with: $0.0) }) {
            return (symbols[row.1].icon, row.2)
        }
        return nil
    }
}

extension Habit {
    var symbolName: String {
        if let symbol, HabitLook.symbols.contains(where: { $0.icon == symbol }) { return symbol }
        return HabitLook.suggestion(name)?.0 ?? "target"
    }
    var tintIndex: Int {
        if let colorIndex, HabitLook.swatches.indices.contains(colorIndex) { return colorIndex }
        if id == Habit.starterID { return 0 }
        return HabitLook.suggestion(name)?.1 ?? Int(id.uuid.0) % HabitLook.swatches.count
    }
    var tintColor: Color { HabitLook.swatches[tintIndex].color }
}

struct HabitBadge: View {
    let habit: Habit
    var side: CGFloat = 42
    var body: some View {
        Image(systemName: habit.symbolName)
            .font(.system(size: side * 0.45, weight: .semibold))
            .foregroundStyle(habit.tintColor)
            .frame(width: side, height: side)
            .background(habit.tintColor.opacity(0.14), in: RoundedRectangle(cornerRadius: side * 0.32, style: .continuous))
            .accessibilityHidden(true)
    }
}
