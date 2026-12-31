import SwiftUI
import UIKit
import WidgetKit

extension Color {
    init(hex: String) {
        let rgb = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        self.init(.sRGB, red: Double((rgb >> 16) & 255) / 255,
                  green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}

// The app and the widget put different actions around the exact same label.
struct CheckGlyph: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.widgetRenderingMode) private var renderingMode
    let preset: Preset
    let habit: Habit
    let done: Bool
    let target: CGFloat

    var body: some View {
        let shape = preset.squareButtons ? "square" : "circle"
        let animate = preset.animationsOn && !reduced
        ZStack {
            switch preset.style {
            case .months where done && renderingMode == .accented:
                Image(systemName: "checkmark.square.fill").font(.system(size: 14, weight: .bold))
            case .list where done && renderingMode == .accented:
                Image(systemName: "checkmark.circle.fill").font(.system(size: target * 0.8, weight: .medium))
            case .months:
                MonthCheckSymbol(done: done, target: target)
                    .foregroundStyle(Color(hex: done ? preset.accent : preset.text))
            case .list:
                ListCheckSymbol(done: done, target: target)
            case .classic, .quad:
                Image(systemName: done ? "checkmark.\(shape).fill" : shape)
                    .font(.system(size: min(CGFloat(preset.buttonSize), target * 0.86), weight: .medium))
                    .foregroundStyle(Color(hex: done ? preset.accent : preset.text))
                    .contentTransition(animate ? .symbolEffect(.replace) : .identity)
            }
        }
        .animation(animate ? .easeOut(duration: 0.25) : nil, value: done)
        .frame(width: target, height: target)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(done ? "Undo \(habit.name)" : "Complete \(habit.name)"))
    }
}

private struct PhotoLayer: View {
    let image: UIImage
    let preset: Preset
    let size: CGSize
    let prepared: Bool

    @ViewBuilder private var photo: some View {
        let source = Image(uiImage: image.withRenderingMode(.alwaysOriginal)).renderingMode(.original).resizable()
        #if compiler(>=6.0)
        if #available(iOS 18.0, *) {
            source.widgetAccentedRenderingMode(.fullColor).widgetAccentable(false)
        } else {
            source
        }
        #else
        source
        #endif
    }

    var body: some View {
        if prepared {
            photo
                .frame(width: size.width, height: size.height)
                .contentTransition(.identity)
                .transaction { $0.animation = nil }
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        } else {
            editorPreview
        }
    }

    @ViewBuilder private var editorPreview: some View {
        let frame = WidgetPhoto.placement(of: image.size, in: size, preset: preset)
        let framed = photo
            .frame(width: frame.width, height: frame.height)
            .offset(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2)
            .frame(width: size.width, height: size.height)
            .clipped()
            .accessibilityHidden(true)
            .allowsHitTesting(false)
        if preset.blur > 0 {
            framed.brightness(preset.brightness).blur(radius: CGFloat(preset.blur), opaque: true)
        } else if preset.brightness != 0 {
            framed.brightness(preset.brightness)
        } else {
            framed
        }
    }
}

struct HabitCanvas<Control: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.widgetRenderingMode) private var renderingMode
    let preset: Preset
    let habits: [Habit]
    let photo: UIImage?
    let date: Date
    var photoPrepared = false
    let control: (Habit, Bool, CheckGlyph) -> Control

    var body: some View {
        let selected = preset.selected(habits)
        GeometryReader { proxy in
            let size = proxy.size
            let inset: CGFloat = preset.style.fullWidth ? 0 : (size.width < 230 ? 9 : (size.height > 220 ? 17 : 12))
            let box = CGSize(width: max(1, size.width - inset * 2), height: max(1, size.height - inset * 2))
            ZStack {
                if let photo {
                    PhotoLayer(image: photo, preset: preset, size: size, prepared: photoPrepared)
                } else if renderingMode == .accented {
                    Color.clear
                } else if preset.background == preset.style.background && preset.style.fullWidth {
                    backdrop
                } else {
                    Color(hex: preset.background)
                }
                Group {
                    if let first = selected.first {
                        switch preset.style {
                        case .classic:
                            classic(selected, box)
                        case .quad:
                            quad(selected, box, medium: size.width > size.height * 1.35)
                        case .months:
                            MonthCanvas(preset: preset, habit: first, date: date, control: control)
                        case .list:
                            HabitListCanvas(preset: preset, habits: selected, date: date, control: control)
                        }
                    } else {
                        Text("Choose habits in the app")
                            .font(.system(size: 15, weight: .semibold))
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(width: box.width, height: box.height)
                .foregroundStyle(Color(hex: preset.text))
                .shadow(color: preset.shadow ? .black.opacity(0.8) :
                            (photo != nil && renderingMode == .accented ? .black.opacity(0.65) : .clear),
                        radius: 2, y: 1)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
    }

    private var backdrop: some View {
        let months = preset.style == .months
        return LinearGradient(colors: [Color(hex: months ? "#201209" : "#141014"),
                                       Color(hex: months ? "#181508" : "#101419"),
                                       Color(hex: months ? "#0D1510" : "#0C151D")],
                              startPoint: .leading, endPoint: .trailing)
            .overlay {
                LinearGradient(colors: [.clear, Color(hex: months ? "#171606" : "#1D1009").opacity(months ? 0.62 : 0.48)],
                               startPoint: .center, endPoint: months ? .bottom : .bottomLeading)
            }
            .allowsHitTesting(false)
    }

    private var divider: Color { Color(hex: preset.divider).opacity(preset.dividerOpacity) }

    private func name(_ habit: Habit, size: CGFloat) -> some View {
        Text(verbatim: habit.name)
            .font(.system(size: min(size, CGFloat(preset.textSize)),
                          weight: preset.bold ? .bold : .medium, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.65).allowsTightening(true)
    }

    private func streak(_ habit: Habit, size: CGFloat) -> some View {
        let count = habit.history.streak(date)
        let animate = preset.animationsOn && !reduced
        return HStack(spacing: 1) {
            if preset.showFlame {
                Image(systemName: "flame.fill").foregroundStyle(Color(hex: preset.accent))
            }
            Text(verbatim: String(count)).monospacedDigit()
                .contentTransition(animate ? .numericText(value: Double(count)) : .identity)
                .animation(animate ? .easeInOut(duration: 0.28) : nil, value: count)
        }
        .font(.system(size: min(size, CGFloat(preset.textSize)), weight: .semibold, design: .rounded))
        .lineLimit(1).minimumScaleFactor(0.48)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(count) day streak"))
    }

    private func check(_ habit: Habit, target: CGFloat) -> some View {
        let done = habit.history.days.contains(History.key(date))
        let glyph = CheckGlyph(preset: preset, habit: habit, done: done, target: target)
        return control(habit, done, glyph)
    }

    private func classic(_ selected: [Habit], _ box: CGSize) -> some View {
        let row = box.height / CGFloat(max(1, selected.count))
        let tap = max(1, min(row, 44, box.width * 0.27))
        let left = max(box.width < 210 ? 27 : 30, box.width * CGFloat(preset.streakWidth))
        return VStack(spacing: 0) {
            ForEach(selected) { habit in
                HStack(spacing: 3) {
                    if preset.showStreak {
                        streak(habit, size: min(row * 0.47, left * 0.43))
                            .frame(width: left, alignment: .leading)
                    }
                    name(habit, size: row * 0.58)
                        .frame(maxWidth: .infinity)
                    check(habit, target: tap)
                }
                .frame(width: box.width, height: row)
                .overlay(alignment: .bottom) {
                    if habit.id != selected.last?.id { divider.frame(height: 0.75) }
                }
            }
        }
    }

    // Stable positions make an empty quadrant usable as open image space.
    private func quad(_ selected: [Habit], _ box: CGSize, medium: Bool) -> some View {
        let w = box.width / 2
        let h = box.height / 2
        let pad: CGFloat = w < 100 ? 3 : 6
        // All four quadrants and the app preview use the same day sequence.
        let keys = preset.dayKeys(ending: date, medium: medium)
        return ZStack(alignment: .topLeading) {
            Color.clear.frame(width: box.width, height: box.height)
            divider.frame(width: 0.75, height: box.height).offset(x: w - 0.375)
            divider.frame(width: box.width, height: 0.75).offset(y: h - 0.375)
            ForEach(selected.indices, id: \.self) { slot in
                quadrant(selected[slot], width: max(1, w - pad * 2), height: max(1, h - pad * 2),
                         keys: keys, medium: medium)
                    .offset(x: CGFloat(slot % 2) * w + pad, y: CGFloat(slot / 2) * h + pad)
            }
        }
    }

    private func quadrant(_ habit: Habit, width: CGFloat, height: CGFloat, keys: [Int], medium: Bool) -> some View {
        let compact = width < 100
        let head = min(height * 0.45, compact ? 24 : 34)
        let target = min(head, width * 0.32)
        let gap = min(4, height * 0.045)
        return VStack(spacing: gap) {
            HStack(spacing: compact ? 1 : 5) {
                name(habit, size: min(head * 0.67, compact ? 11 : 18))
                    .frame(maxWidth: .infinity, alignment: .leading)
                if preset.showStreak {
                    streak(habit, size: min(head * 0.56, compact ? 9 : 14))
                        .frame(maxWidth: width * (compact ? 0.26 : 0.25), alignment: .trailing)
                }
                check(habit, target: target)
            }
            .frame(height: head)
            HeatCells(habit: habit, keys: keys, medium: medium, preset: preset)
                .frame(width: width, height: max(1, height - head - gap))
        }
        .frame(width: width, height: height)
    }
}

// Keep historical days in two paths. Isolate today's cell so its transition never
// resizes the grid, animates the photo or flashes a different day's completion.
private struct HeatCells: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let habit: Habit
    let keys: [Int]
    let medium: Bool
    let preset: Preset

    private struct Grid {
        var blank = Path()
        var done = Path()
        var today = CGRect.zero
    }

    var body: some View {
        GeometryReader { proxy in
            let grid = cells(in: proxy.size)
            let current = medium ? keys.first : keys.last
            let marked = current.map { habit.history.days.contains($0) } ?? false
            let resting = Color(hex: preset.empty).opacity(preset.emptyOpacity)
            let accent = Color(hex: preset.accent)
            ZStack(alignment: .topLeading) {
                grid.blank.fill(resting)
                grid.done.fill(accent)
                todayCell(marked: marked, resting: resting, accent: accent)
                    .frame(width: grid.today.width, height: grid.today.height)
                    .offset(x: grid.today.minX, y: grid.today.minY)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        .accessibilityHidden(true)
    }

    private func todayCell(marked: Bool, resting: Color, accent: Color) -> some View {
        let shape = Rectangle()
        let animate = preset.animationsOn && !reduced
        let reveal = AnyTransition.scale(scale: 0.62).combined(with: .opacity)
        return ZStack {
            shape.fill(resting)
            if marked {
                shape.fill(accent)
                    .transition(animate ? reveal : .identity)
            }
        }
        .animation(animate ? .easeOut(duration: marked ? 0.30 : 0.20) : nil, value: marked)
    }

    private func cells(in size: CGSize) -> Grid {
        let lengths = preset.grid(medium: medium).rowLengths
        let rects = SquareGrid(size: size, lengths: lengths, spacing: preset.cellGap).rects
        let current = medium ? 0 : keys.count - 1
        var grid = Grid()
        for (index, rect) in rects.enumerated() {
            if index == current {
                grid.today = rect
            } else if habit.history.days.contains(keys[index]) {
                grid.done.addRect(rect)
            } else {
                grid.blank.addRect(rect)
            }
        }
        return grid
    }
}
