import SwiftUI
import PhotosUI
import UIKit

struct PresetEditor: View {
    private enum Panel: String, CaseIterable {
        case layout = "Layout"
        case photo = "Photo"
        case style = "Style"
    }

    private enum Size: String, CaseIterable {
        case small = "Small"
        case medium = "Medium"
        case large = "Large"

        var dimensions: CGSize {
            switch self {
            case .small: return CGSize(width: 158, height: 158)
            case .medium: return CGSize(width: 338, height: 158)
            case .large: return CGSize(width: 338, height: 354)
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @State private var draft: Preset
    @State private var photo: UIImage?
    @State private var jpeg: Data?
    @State private var source: Data?
    @State private var pickerItem: PhotosPickerItem?
    @State private var errorMessage: String?
    @State private var saving = false
    @State private var panel: Panel = .layout
    @State private var size: Size = .medium
    @State private var dragStart: CGPoint?
    @State private var zoomStart: Double?
    @FocusState private var naming: Bool
    private let habits: [Habit]
    private let onSave: (Preset, Data?, Data?) async throws -> Void

    init(preset: Preset, habits: [Habit], photo: UIImage?,
         onSave: @escaping (Preset, Data?, Data?) async throws -> Void) {
        var value = preset
        value.habitIDs = preset.selected(habits).map(\.id)
        _draft = State(initialValue: value)
        _photo = State(initialValue: photo)
        self.habits = habits
        self.onSave = onSave
    }

    private var validName: String { draft.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var selected: [Habit] { draft.selected(habits) }
    private var available: [Habit] { habits.filter { !$0.archived && !draft.habitIDs.contains($0.id) } }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                VStack(spacing: 0) {
                    if !naming && geo.size.height >= 310 {
                        preview(height: min(geo.size.height * 0.4, size.dimensions.height))
                        sizeOptions
                    }
                    Picker("Widget settings", selection: $panel) {
                        ForEach(Panel.allCases, id: \.self) { choice in
                            Text(choice.rawValue).tag(choice)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .onChange(of: panel) { _, _ in naming = false }

                    Form {
                        switch panel {
                        case .layout: layoutOptions
                        case .photo: photoOptions
                        case .style: styleOptions
                        }
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .id(panel)
                }
                .background(Color(uiColor: .systemGroupedBackground))
            }
            .navigationTitle("Widget editor")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if saving {
                        ProgressView()
                    } else {
                        Button("Save") { commit() }
                            .disabled(validName.isEmpty || selected.isEmpty || pickerItem != nil)
                    }
                }
            }
            .alert("Couldn’t update widget", isPresented: Binding(
                get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
        .disabled(saving)
        .interactiveDismissDisabled(saving)
        .tint(.teal)
        .task(id: pickerItem) {
            guard let item = pickerItem else { return }
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    throw ImageTools.ImportError.unavailable
                }
                let bytes = try await ImageTools.widgetJPEG(from: data)
                try Task.checkCancellation()
                guard let decoded = UIImage(data: bytes) else { throw ImageTools.ImportError.unsupported }
                source = data
                jpeg = bytes
                photo = decoded
                draft.photoID = UUID()
                resetPhoto()
            } catch {
                if !Task.isCancelled { errorMessage = error.localizedDescription }
            }
            if !Task.isCancelled { pickerItem = nil }
        }
    }

    private func commit() {
        guard !saving, pickerItem == nil, !validName.isEmpty, !selected.isEmpty else { return }
        saving = true
        var value = draft
        value.name = validName
        Task { @MainActor in
            do {
                try await onSave(value, jpeg, source)
                dismiss()
            } catch {
                saving = false
                errorMessage = error.localizedDescription
            }
        }
    }

    private var sizeOptions: some View {
        HStack(spacing: 4) {
            ForEach(Size.allCases, id: \.self) { choice in
                Button {
                    size = choice
                } label: {
                    Text(choice.rawValue)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(choice == size ? Color.primary : Color.secondary)
                        .padding(.vertical, 6)
                        .padding(.horizontal, 12)
                        .background(choice == size ? Color.teal.opacity(0.16) : .clear, in: Capsule())
                }
                .accessibilityLabel("\(choice.rawValue) preview")
                .accessibilityAddTraits(choice == size ? .isSelected : [])
            }
        }
    }

    private func preview(height: CGFloat) -> some View {
        let base = size.dimensions
        return GeometryReader { geo in
            let scale = min(1, geo.size.width / base.width, height / base.height)
            HabitCanvas(preset: draft, habits: habits, photo: photo, date: Date()) { _, _, glyph in glyph }
                .frame(width: base.width, height: base.height)
                .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
                .shadow(color: .black.opacity(0.10), radius: 6, y: 3)
                .scaleEffect(scale)
                .frame(width: base.width * scale, height: base.height * scale)
                .contentShape(Rectangle())
                .gesture(panGesture(in: base, scale: max(0.01, scale)))
                .simultaneousGesture(zoomGesture)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(height: height)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func panGesture(in base: CGSize, scale: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { event in
                guard let image = photo, image.size.width > 0, image.size.height > 0 else { return }
                let start = dragStart ?? CGPoint(x: draft.panX, y: draft.panY)
                dragStart = start
                let fit = max(base.width / image.size.width, base.height / image.size.height) * CGFloat(draft.zoom)
                let dx = (image.size.width * fit - base.width) * scale / 2
                let dy = (image.size.height * fit - base.height) * scale / 2
                if dx > 0.5 { draft.panX = Double(min(1, max(-1, start.x + event.translation.width / dx))) }
                if dy > 0.5 { draft.panY = Double(min(1, max(-1, start.y + event.translation.height / dy))) }
            }
            .onEnded { _ in dragStart = nil }
    }

    private var zoomGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                guard photo != nil else { return }
                let start = zoomStart ?? draft.zoom
                zoomStart = start
                draft.zoom = min(4, max(1, start * Double(value.magnification)))
            }
            .onEnded { _ in zoomStart = nil }
    }

    @ViewBuilder private var layoutOptions: some View {
        Section {
            TextField("Preset name", text: $draft.name)
                .focused($naming)
                .submitLabel(.done)
                .onSubmit { naming = false }
            Picker("Design", selection: Binding(get: { draft.style }, set: { draft.useDesign($0) })) {
                ForEach(Layout.allCases, id: \.self) { design in
                    Text(design.rawValue).tag(design)
                }
            }
        } footer: {
            if draft.style == .months {
                Text("Tap the icon next to the name on the widget to complete or undo today. A dot marks today until you complete it.")
            } else if draft.style == .list {
                Text("The count tracks today’s completions for the habits you choose below.")
            } else {
                Text("Choose this preset in Edit Widget on your Home Screen. Add the size you prefer there.")
            }
        }
        Section {
            ForEach(selected) { habit in
                selectedRow(habit)
            }
            if selected.isEmpty {
                Text("Choose at least one habit.").foregroundStyle(.secondary)
            }
        } header: {
            Text("On this widget · \(selected.count) of \(draft.style.limit)")
        }
        if !available.isEmpty {
            Section("More habits") {
                ForEach(available) { habit in
                    Button {
                        if draft.style == .months { draft.habitIDs = [habit.id] }
                        else if selected.count < draft.style.limit { draft.habitIDs.append(habit.id) }
                    } label: {
                        Label(habit.name, systemImage: draft.style == .months ? "arrow.triangle.2.circlepath" : "plus.circle")
                    }
                    .disabled(draft.style != .months && selected.count >= draft.style.limit)
                }
            }
        }
    }

    private func selectedRow(_ habit: Habit) -> some View {
        HStack {
            Button {
                draft.habitIDs.removeAll { $0 == habit.id }
            } label: {
                Image(systemName: "minus.circle").foregroundStyle(.red)
            }
            .accessibilityLabel("Remove \(habit.name) from widget")
            Text(habit.name).lineLimit(2)
            Spacer()
            if draft.style.limit > 1, let index = draft.habitIDs.firstIndex(of: habit.id) {
                Button {
                    move(habit.id, by: -1)
                } label: {
                    Image(systemName: "chevron.up").frame(width: 30, height: 34)
                }
                .disabled(index == 0)
                .accessibilityLabel("Move \(habit.name) earlier")
                Button {
                    move(habit.id, by: 1)
                } label: {
                    Image(systemName: "chevron.down").frame(width: 30, height: 34)
                }
                .disabled(index == draft.habitIDs.count - 1)
                .accessibilityLabel("Move \(habit.name) later")
            }
        }
        .buttonStyle(.borderless)
    }

    private func move(_ id: UUID, by delta: Int) {
        guard let index = draft.habitIDs.firstIndex(of: id),
              draft.habitIDs.indices.contains(index + delta) else { return }
        draft.habitIDs.swapAt(index, index + delta)
    }

    @ViewBuilder private var photoOptions: some View {
        Section {
            PhotosPicker(selection: $pickerItem, matching: .images) {
                Label(draft.photoID == nil ? "Choose photo" : "Replace photo", systemImage: "photo.on.rectangle")
            }
            if pickerItem != nil {
                ProgressView("Preparing photo")
            }
            if draft.photoID != nil {
                if photo == nil {
                    Text("Photo unavailable. Replace it or remove it to use the background color.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Button("Remove photo", role: .destructive) {
                    pickerItem = nil
                    source = nil
                    jpeg = nil
                    photo = nil
                    draft.photoID = nil
                    resetPhoto()
                }
            }
            colorRow("Background", $draft.background)
        } footer: {
            Text("The original stays in this app. Other apps with access to the same Keychain group can read the widget copy.")
        }
        if photo != nil {
            Section {
                slider("Zoom", $draft.zoom, 1...4, 0.01, String(format: "%.2f×", draft.zoom))
                slider("Horizontal", $draft.panX, -1...1, 0.01, percent(draft.panX))
                slider("Vertical", $draft.panY, -1...1, 0.01, percent(draft.panY))
            } header: {
                Text("Crop")
            } footer: {
                Text("Drag or pinch on the preview. Zoom in for more room to move the photo.")
            }
            Section("Adjustments") {
                slider("Brightness", $draft.brightness, -0.5...0.5, 0.01, percent(draft.brightness))
                slider("Blur", $draft.blur, 0...10, 0.25, String(format: "%.2f", draft.blur))
                Button("Reset crop and adjustments") { resetPhoto() }
            }
        }
    }

    private func resetPhoto() {
        draft.panX = 0
        draft.panY = 0
        draft.zoom = 1
        draft.brightness = 0
        draft.blur = 0
        dragStart = nil
        zoomStart = nil
    }

    @ViewBuilder private var styleOptions: some View {
        if draft.style == .quad { heatmapOptions }
        if draft.style == .months {
            Section("Calendar") {
                colorRow("Empty cells", $draft.empty)
                slider("Empty cell opacity", $draft.emptyOpacity, 0...1, 0.01, percent(draft.emptyOpacity))
            }
        }
        Section("Text") {
            colorRow("Text color", $draft.text)
            slider("Size", $draft.textSize, 10...24, 1, "\(Int(draft.textSize)) pt")
            Toggle("Bold", isOn: $draft.bold)
            Toggle("Text shadow", isOn: $draft.shadow)
        }
        Section("Check buttons") {
            colorRow("Accent", $draft.accent)
            if !draft.style.fullWidth {
                slider("Size", $draft.buttonSize, 16...36, 1, "\(Int(draft.buttonSize)) pt")
                Toggle("Square buttons", isOn: $draft.squareButtons)
            }
            Toggle("Animate completion", isOn: Binding(
                get: { draft.animationsOn }, set: { draft.animateChanges = $0 }
            ))
        }
        Section("Dividers") {
            colorRow("Line color", $draft.divider)
            slider("Opacity", $draft.dividerOpacity, 0...1, 0.01, percent(draft.dividerOpacity))
        }
        if draft.style != .months {
            Section("Streak") {
                Toggle("Show streak", isOn: $draft.showStreak)
                if draft.showStreak {
                    Toggle("Show flame", isOn: $draft.showFlame)
                    if draft.style == .classic {
                        slider("Column width", $draft.streakWidth, 0.1...0.3, 0.01, percent(draft.streakWidth))
                    }
                }
            }
        }
    }

    private func setDays(_ value: Int?) {
        if size == .medium { draft.mediumDays = value }
        else { draft.displayDays = value }
    }

    private func setGrid(_ columns: Int, _ rows: Int) {
        if size == .medium {
            draft.mediumColumns = columns
            draft.mediumRows = rows
        } else {
            draft.weeks = columns
            draft.gridRows = rows
        }
        setDays(nil)
    }

    private var heatmapOptions: some View {
        let medium = size == .medium
        let grid = draft.grid(medium: medium)
        let limit = medium ? 28 : 112
        let choices = medium ? [7, 14, 21, 28] : [7, 14, 21, 28, 60, 90]
        return Section {
            Stepper("Days shown · \(grid.daysShown)", value: Binding<Int>(
                get: { grid.daysShown }, set: { setDays($0) }
            ), in: 1...limit)
            Slider(value: Binding<Double>(
                get: { Double(grid.daysShown) }, set: { setDays(Int($0.rounded())) }
            ), in: 1...Double(limit), step: 1)
            .accessibilityLabel("Days shown")
            .accessibilityValue("\(grid.daysShown)")
            HStack {
                ForEach(choices, id: \.self) { count in
                    Button {
                        setDays(count)
                    } label: {
                        Text(String(count))
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .background(grid.daysShown == count ? Color.teal.opacity(0.18) : Color.clear, in: Capsule())
                    }.accessibilityLabel("\(count) days")
                }
            }
            .buttonStyle(.borderless)
            DisclosureGroup("Custom grid") {
                Stepper("Columns · \(grid.columns)", value: Binding<Int>(
                    get: { grid.columns }, set: { setGrid($0, grid.rows) }
                ), in: 3...min(14, limit / grid.rows))
                Stepper("Rows · \(grid.rows)", value: Binding<Int>(
                    get: { grid.rows }, set: { setGrid(grid.columns, $0) }
                ), in: 1...min(8, limit / grid.columns))
                if grid.displayDays != nil {
                    Button("Use \(grid.columns) × \(grid.rows) grid instead") { setDays(nil) }
                }
                if medium {
                    Button("Reset to 28 days") { setGrid(14, 2) }
                }
                Text("Changing rows or columns sets the day count to fit that grid.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            slider("Gap", Binding(get: { draft.cellGap }, set: { draft.gridGap = $0 }),
                   0...4, 0.1, String(format: "%.1f pt", draft.cellGap))
            colorRow("Empty cells", $draft.empty)
            slider("Empty cell opacity", $draft.emptyOpacity, 0...1, 0.01, percent(draft.emptyOpacity))
        } header: {
            Text(medium ? "Heatmap · Medium" : "Heatmap · Small and large")
        } footer: {
            Text(medium
                 ? "Show up to 28 days including today. Today is at the top left, with older days to the right."
                 : "Small and large widgets share a day count. Today appears at the bottom right.")
        }
        .id(medium)
    }

    private func percent(_ value: Double) -> String {
        "\(Int((value * 100).rounded()))%"
    }

    private func slider(_ name: String, _ value: Binding<Double>, _ bounds: ClosedRange<Double>,
                        _ step: Double, _ formatted: String) -> some View {
        VStack(spacing: 4) {
            LabeledContent(name, value: formatted).monospacedDigit()
            Slider(value: value, in: bounds, step: step)
                .accessibilityLabel(name)
                .accessibilityValue(formatted)
        }
    }

    private func colorRow(_ label: String, _ hex: Binding<String>) -> some View {
        ColorPicker(label, selection: Binding<Color>(
            get: { Color(hex: hex.wrappedValue) },
            set: { color in
                var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 0
                guard UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &alpha) else { return }
                let rgb = [r, g, b].map { Int((max(0, min(1, $0)) * 255).rounded()) }
                hex.wrappedValue = String(format: "#%02X%02X%02X", rgb[0], rgb[1], rgb[2])
            }
        ), supportsOpacity: false)
    }
}
