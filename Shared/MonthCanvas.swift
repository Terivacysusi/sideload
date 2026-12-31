import Foundation

// Monday is column zero. Each block starts on the first of a real calendar month.
struct MonthLayout {
    let label: String
    let offset: Int
    let days: [Int]
    private static let names = ["jan", "feb", "mar", "apr", "mai", "jun",
                                "jul", "aug", "sep", "okt", "nov", "des"]

    static func months(ending date: Date, calendar: Calendar = History.calendar) -> [MonthLayout] {
        guard let current = calendar.dateInterval(of: .month, for: date)?.start else { return [] }
        return (-3...0).compactMap { delta -> MonthLayout? in
            guard let first = calendar.date(byAdding: .month, value: delta, to: current),
                  let range = calendar.range(of: .day, in: .month, for: first) else { return nil }
            let month = calendar.component(.month, from: first)
            guard (1...12).contains(month) else { return nil }
            let offset = (calendar.component(.weekday, from: first) + 5) % 7
            let prefix = calendar.component(.year, from: first) * 10000 + month * 100
            return MonthLayout(label: names[month - 1], offset: offset, days: range.map { prefix + $0 })
        }
    }
}

#if os(iOS)
import SwiftUI

// The visible mark remains small while the surrounding button has a full hit area.
struct MonthCheckSymbol: View {
    let done: Bool
    let target: CGFloat

    var body: some View {
        let scale = target / 44
        VStack(spacing: 1.1 * scale) {
            Capsule().frame(width: 11.7 * scale, height: 1.2 * scale)
            RoundedRectangle(cornerRadius: 0.55 * scale)
                .frame(width: 8.5 * scale, height: 8.4 * scale)
                .overlay {
                    if done {
                        Image(systemName: "checkmark")
                            .font(.system(size: 6.4 * scale, weight: .heavy))
                            .foregroundStyle(.black)
                    }
                }
            Capsule().frame(width: 11.7 * scale, height: 1.2 * scale)
        }
        .frame(width: target, height: target)
        .contentShape(Rectangle())
    }
}

struct MonthCanvas<Control: View>: View {
    let preset: Preset
    let habit: Habit
    let date: Date
    let control: (Habit, Bool, CheckGlyph) -> Control

    var body: some View {
        let calendar = History.calendar
        let months = MonthLayout.months(ending: date, calendar: calendar)
        let today = History.key(date, calendar)
        GeometryReader { proxy in
            let size = proxy.size
            let wide = size.width > size.height * 1.35
            let small = size.width < 230
            let scale = wide ? min(size.width / 344.67, size.height / 162) : min(size.width / 338, size.height / 338)
            let headerHeight = wide ? size.height * 47 / 162 : (small ? 36 : 48 * scale)
            let margin = (wide ? size.width / 344.67 : scale) * 16
            let spacing = (wide ? size.width / 344.67 : scale) * 8
            let columns = wide ? 4 : 2
            let width = max(1, (size.width - 2 * margin - CGFloat(columns - 1) * spacing) / CGFloat(columns))
            let top = wide ? size.height * 60 / 162 : headerHeight + 6 * scale
            let pitch = (size.height - top - 10 * scale) / CGFloat(4 / columns)
            ZStack(alignment: .topLeading) {
                header(width: size.width, height: headerHeight, scale: scale, small: small,
                       done: habit.history.days.contains(today))
                Color(hex: preset.divider).opacity(preset.dividerOpacity)
                    .frame(width: size.width, height: max(0.5, scale))
                    .offset(y: headerHeight - max(0.5, scale))
                ForEach(months.indices, id: \.self) { i in
                    MonthBlock(month: months[i], preset: preset, habit: habit, today: today,
                               width: width, height: max(1, pitch), scale: scale, wide: wide)
                        .offset(x: margin + CGFloat(i % columns) * (width + spacing),
                                y: top + CGFloat(i / columns) * pitch)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipped()
        }
    }

    private func header(width: CGFloat, height: CGFloat, scale: CGFloat, small: Bool, done: Bool) -> some View {
        let target: CGFloat = 44
        let fontSize = (small ? max(12, scale * 24) : scale * CGFloat(preset.textSize))
        let glyph = CheckGlyph(preset: preset, habit: habit, done: done, target: target)
        let name = Text(verbatim: habit.name)
            .font(.system(size: fontSize, weight: preset.bold ? .bold : .medium))
            .foregroundStyle(Color(hex: preset.text))
            .lineLimit(1).minimumScaleFactor(0.58)
        let period = Text(verbatim: "Siste 4 måneder")
            .font(.system(size: small ? 9 : 17 * scale, weight: .semibold))
            .foregroundStyle(Color(hex: preset.text).opacity(0.60))
            .lineLimit(1).minimumScaleFactor(0.8).layoutPriority(1)
        return ZStack(alignment: .leading) {
            if small {
                VStack(alignment: .leading, spacing: 0) {
                    name
                    period
                }.padding(.leading, 32).padding(.trailing, 10)
            } else {
                HStack(spacing: 4 * scale) {
                    name.frame(maxWidth: .infinity, alignment: .leading)
                    period
                }
                .padding(.leading, 38.67 * scale)
                .padding(.trailing, 14 * scale)
            }
            control(habit, done, glyph)
                .offset(x: (small ? 17 : 22 * scale) - target / 2)
        }
        .frame(width: width, height: height, alignment: .leading)
    }
}

private struct MonthBlock: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let month: MonthLayout
    let preset: Preset
    let habit: Habit
    let today: Int
    let width: CGFloat
    let height: CGFloat
    let scale: CGFloat
    let wide: Bool

    var body: some View {
        let title = wide ? 26 * scale : 22 * scale
        let unit = min(width / 6.8, max(0, height - title) / 5.8)
        let side = unit * 0.8
        let paths = tiles(unit: unit, side: side)
        let marked = habit.history.days.contains(today)
        let empty = Color(hex: preset.empty).opacity(preset.emptyOpacity)
        let accent = Color(hex: preset.accent)
        return VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: month.label)
                .font(.system(size: (wide ? 16 : 17) * scale, weight: .semibold))
                .foregroundStyle(Color(hex: preset.text).opacity(0.60))
                .frame(height: title)
                .offset(y: wide ? -1 * scale : 0)
            ZStack(alignment: .topLeading) {
                paths.empty.fill(empty)
                paths.filled.fill(accent)
                if let rect = paths.current {
                    RoundedRectangle(cornerRadius: side * 0.21)
                        .fill(marked ? accent : empty)
                        .frame(width: side, height: side)
                        .overlay {
                            if !marked {
                                Circle().fill(Color(hex: preset.text))
                                    .frame(width: side * 0.46, height: side * 0.46)
                            }
                        }
                        .offset(x: rect.minX, y: rect.minY)
                        .animation(preset.animationsOn && !reduced ? .easeOut(duration: 0.25) : nil, value: marked)
                }
            }
            .frame(width: width, height: max(0, height - title), alignment: .topLeading)
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(month.label) · \(month.days.filter { habit.history.days.contains($0) }.count)"))
    }

    private func tiles(unit: CGFloat, side: CGFloat) -> (empty: Path, filled: Path, current: CGRect?) {
        var empty = Path()
        var filled = Path()
        var current: CGRect?
        let corners = CGSize(width: side * 0.21, height: side * 0.21)
        for (day, key) in month.days.enumerated() {
            let cell = month.offset + day
            let rect = CGRect(x: CGFloat(cell % 7) * unit, y: CGFloat(cell / 7) * unit,
                              width: side, height: side)
            if key == today { current = rect }
            else if habit.history.days.contains(key) { filled.addRoundedRect(in: rect, cornerSize: corners) }
            else { empty.addRoundedRect(in: rect, cornerSize: corners) }
        }
        return (empty, filled, current)
    }
}
#endif
