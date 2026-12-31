import SwiftUI

// Share the same layout between the preset preview and the interactive widget.
struct HabitListCanvas<Control: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let preset: Preset
    let habits: [Habit]
    let date: Date
    let control: (Habit, Bool, CheckGlyph) -> Control

    private var animate: Bool { preset.animationsOn && !reduced }
    private var ink: Color { Color(hex: preset.text) }
    private var accent: Color { Color(hex: preset.accent) }

    var body: some View {
        let visible = Array(habits.prefix(3))
        let today = History.key(date)
        let completed = visible.filter { $0.history.days.contains(today) }.count
        GeometryReader { proxy in
            let layout = Metrics(size: proxy.size, preset: preset, count: visible.count)
            VStack(spacing: 0) {
                header(layout, completed: completed, total: visible.count)
                ZStack(alignment: .topLeading) {
                    if preset.photoID == nil {
                        UnevenRoundedRectangle(topLeadingRadius: 8 * layout.scale)
                            .fill(Color.white.opacity(0.10))
                            .padding(.leading, layout.gutter)
                    }
                    separators(layout)
                    VStack(spacing: 0) {
                        ForEach(visible) { habit in
                            row(habit, done: habit.history.days.contains(today), layout: layout)
                        }
                    }
                }
            }
            .foregroundStyle(ink)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private func header(_ layout: Metrics, completed: Int, total: Int) -> some View {
        HStack(spacing: layout.inset * 0.75) {
            Image(systemName: "tray.full.fill")
                .resizable()
                .frame(width: 18 * layout.scale, height: 13.33 * layout.scale)
                .accessibilityHidden(true)
            Text(verbatim: "Alle vaner")
                .font(.system(size: layout.title, weight: preset.bold ? .bold : .medium))
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: "\(completed)/\(total)")
                .font(.system(size: layout.detail, weight: .bold))
                .foregroundStyle(ink.opacity(0.60))
                .contentTransition(animate ? .numericText(value: Double(completed)) : .identity)
                .animation(animate ? .easeOut(duration: 0.25) : nil, value: completed)
                .layoutPriority(1)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.65)
        .padding(.horizontal, layout.inset)
        .frame(height: layout.header)
        .accessibilityElement(children: .combine)
    }

    private func separators(_ layout: Metrics) -> some View {
        Path { path in
            for slot in 1..<layout.count {
                let y = CGFloat(slot) * layout.row
                path.move(to: CGPoint(x: layout.gutter, y: y))
                path.addLine(to: CGPoint(x: layout.width, y: y))
            }
        }
        .stroke(Color(hex: preset.divider).opacity(preset.dividerOpacity),
                style: StrokeStyle(lineWidth: layout.scale, dash: [4 * layout.scale, 3 * layout.scale]))
        .allowsHitTesting(false)
    }

    private func row(_ habit: Habit, done: Bool, layout: Metrics) -> some View {
        let glyph = CheckGlyph(preset: preset, habit: habit, done: done, target: layout.target)
        return HStack(spacing: 0) {
            if preset.showStreak {
                streak(habit.history.streak(date), layout: layout)
            }
            Text(verbatim: habit.name)
                .font(.system(size: layout.detail, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .allowsTightening(true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, layout.inset * 1.08)
                .padding(.trailing, 4 * layout.scale)
                .offset(y: layout.scale)
            control(habit, done, glyph)
                .foregroundStyle(done ? accent : ink)
                .padding(.trailing, layout.inset / 2)
                .offset(y: layout.scale)
        }
        .frame(width: layout.width, height: layout.row)
    }

    private func streak(_ count: Int, layout: Metrics) -> some View {
        HStack(spacing: layout.scale * 5.5) {
            if preset.showFlame {
                Image(systemName: "flame.fill")
                    .resizable()
                    .frame(width: 10.67 * layout.scale, height: 14 * layout.scale)
            }
            Text(verbatim: String(count))
                .font(.system(size: layout.detail, weight: .black, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.45)
                .contentTransition(animate ? .numericText(value: Double(count)) : .identity)
                .animation(animate ? .easeOut(duration: 0.25) : nil, value: count)
        }
        .foregroundStyle(count > 0 ? accent : ink.opacity(0.60))
        .padding(.leading, 10 * layout.scale)
        .padding(.horizontal, 3 * layout.scale)
        .frame(width: layout.gutter)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(count) day streak"))
    }

    // Three habits match the medium design. Shorter lists share the available height.
    private struct Metrics {
        let count: Int
        let width, scale, title, detail, header, row, inset, gutter, target: CGFloat

        init(size: CGSize, preset: Preset, count: Int) {
            self.count = max(1, count)
            let compact = size.width < 230
            let wide = size.width > size.height * 1.35
            let s = min(size.width / (compact ? 222 : wide ? 344 : 292), size.height / 162)
            width = size.width
            scale = s
            title = CGFloat(preset.textSize) * s
            detail = 0.95 * title
            header = (compact ? 44 : 37.33) * s
            row = (size.height - header) / CGFloat(self.count)
            inset = (compact ? 10 : 16) * s
            gutter = preset.showStreak ? (compact ? 54 : 64) * s : 0
            target = min(row - s, (compact ? 46 : 40) * s)
        }
    }
}

struct ListCheckSymbol: View {
    let done: Bool
    let target: CGFloat

    var body: some View {
        ZStack {
            if done {
                Circle()
                Image(systemName: "checkmark")
                    .font(.system(size: target * 0.42, weight: .heavy))
                    .foregroundStyle(Color.black.opacity(0.82))
            } else {
                Circle().strokeBorder(lineWidth: target * 0.10).opacity(0.16)
                let edge = target * 0.31
                Path { path in
                    path.move(to: CGPoint(x: 0, y: edge / 2))
                    path.addLine(to: CGPoint(x: edge, y: edge / 2))
                    path.move(to: CGPoint(x: edge / 2, y: 0))
                    path.addLine(to: CGPoint(x: edge / 2, y: edge))
                }
                .stroke(style: StrokeStyle(lineWidth: target * 0.10, lineCap: .round))
                .frame(width: edge, height: edge)
                .opacity(0.80)
            }
        }
        .frame(width: target * 0.817, height: target * 0.817)
        .frame(width: target, height: target)
        .contentShape(Rectangle())
    }
}
