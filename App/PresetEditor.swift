import SwiftUI
import PhotosUI
import UIKit

struct PresetEditor: View {
    private enum Panel: String, CaseIterable {
        case layout = "Layout"
        case photo = "Photo"
        case style = "Style"

        var icon: String {
            switch self {
            case .layout: return "square.grid.2x2"
            case .photo: return "photo"
            case .style: return "paintpalette"
            }
        }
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Namespace private var tabs
    @State private var overflow: [UUID] = []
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
    private let creating: Bool
    private let onSave: (Preset, Data?, Data?) async throws -> Void

    init(preset: Preset, habits: [Habit], photo: UIImage?, creating: Bool = false,
         onSave: @escaping (Preset, Data?, Data?) async throws -> Void) {
        var value = preset
        value.habitIDs = preset.selected(habits).map(\.id)
        _draft = State(initialValue: value)
        _photo = State(initialValue: photo)
        self.habits = habits
        self.creating = creating
        self.onSave = onSave
    }

    private var validName: String { draft.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var selected: [Habit] { draft.selected(habits) }
    private var available: [Habit] { habits.filter { !$0.archived && !draft.habitIDs.contains($0.id) } }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        if !naming && geo.size.height >= 310 {
                            preview(height: min(geo.size.height * 0.36, size.dimensions.height))
                            sizeOptions
                        }
                        panelOptions
                    }
                    .background(Color.daySurface)

                    Form {
                        switch panel {
                        case .layout: layoutOptions
                        case .photo: photoOptions
                        case .style: styleOptions
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .contentMargins(.top, 12, for: .scrollContent)
                    .scrollDismissesKeyboard(.interactively)
                    .id(panel)
                }
                .background(Color.dayBackground)
            }
            .navigationTitle(creating ? "New widget" : "Edit widget")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.daySurface, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if saving {
                        ProgressView()
                    } else {
                        Button("Save") { commit() }.fontWeight(.semibold)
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
        .tint(Color.dayBlue)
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

    private var panelOptions: some View {
        HStack(spacing: 0) {
            ForEach(Panel.allCases, id: \.self) { choice in
                Button {
                    naming = false
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) { panel = choice }
                } label: {
                    VStack(spacing: 0) {
                        HStack(spacing: 6) {
                            if typeSize <= .large {
                                Image(systemName: choice.icon).accessibilityHidden(true)
                            }
                            Text(choice.rawValue).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(choice == panel ? Color.dayBlue : Color.secondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        ZStack {
                            Color.clear.frame(height: 3)
                            if choice == panel {
                                Capsule().fill(Color.dayBlue)
                                    .frame(width: 46, height: 3)
                                    .matchedGeometryEffect(id: "activePanel", in: tabs)
                            }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(panel == choice ? .isSelected : [])
            }
        }
        .padding(.horizontal, 14)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var sizeOptions: some View {
        HStack(spacing: 0) {
            ForEach(Size.allCases, id: \.self) { choice in
                Button {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.23)) { size = choice }
                } label: {
                    HStack(spacing: 5) {
                        if typeSize <= .large {
                            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                .strokeBorder(lineWidth: 1.5)
                                .frame(width: choice == .small ? 10 : 16, height: choice == .large ? 15 : 10)
                                .accessibilityHidden(true)
                        }
                        Text(choice.rawValue).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(choice == size ? Color.dayBlue : Color.secondary)
                    .padding(.vertical, 7)
                    .padding(.horizontal, 10)
                    .background(choice == size ? Color.dayBlue.opacity(0.12) : Color.clear, in: Capsule())
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(choice.rawValue) preview")
                .accessibilityAddTraits(choice == size ? .isSelected : [])
            }
        }.dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func preview(height: CGFloat) -> some View {
        let base = size.dimensions
        return GeometryReader { geo in
            let scale = min(1, geo.size.width / base.width, height / base.height)
            HabitCanvas(preset: draft, habits: habits, photo: photo, date: Date()) { _, _, glyph in glyph }
                .frame(width: base.width, height: base.height)
                .clipShape(RoundedRectangle(cornerRadius: 27, style: .continuous))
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
        .padding(.top, 12)
        .padding(.bottom, 4)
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
            LabeledContent("Name") {
                TextField("Preset name", text: $draft.name)
                    .focused($naming)
                    .multilineTextAlignment(.trailing)
                    .submitLabel(.done)
                    .onSubmit { naming = false }
            }
            Picker("Design", selection: Binding(get: { draft.style }, set: changeDesign)) {
                ForEach(Layout.allCases, id: \.self) { design in
                    Label(design.rawValue, systemImage: design.designIcon).tag(design)
                }
            }
            .pickerStyle(.menu)
        } footer: {
            if draft.style == .months {
                Text("Tap the title icon to complete or undo today. A dot marks today until you complete it.")
            } else if draft.style == .list {
                Text("The count includes the habits you select here.")
            } else {
                Text("Find this name under Edit Widget → Preset on your Home Screen.")
            }
        }
        .listRowBackground(Color.daySurface)
        Section {
            ForEach(selected) { habit in
                selectedRow(habit)
            }
            if selected.isEmpty {
                Text("Choose at least one habit.").foregroundStyle(.secondary)
            }
        } header: {
            HStack {
                Text("On this widget")
                Spacer()
                Text("\(selected.count) / \(draft.style.limit)").monospacedDigit().foregroundStyle(Color.dayBlue)
            }
            .textCase(nil).font(.subheadline.weight(.semibold))
        }
        .listRowBackground(Color.daySurface)
        if !available.isEmpty {
            Section {
                ForEach(available) { habit in
                    if selected.count < draft.style.limit || draft.style == .months {
                        Button {
                            if draft.style == .months { draft.habitIDs = [habit.id] }
                            else if selected.count < draft.style.limit { draft.habitIDs.append(habit.id) }
                        } label: {
                            availableRow(habit, replacing: draft.style == .months && !selected.isEmpty)
                        }
                    } else {
                        Menu {
                            ForEach(selected) { current in
                                Button("Replace \(current.name)") {
                                    if let index = draft.habitIDs.firstIndex(of: current.id) {
                                        draft.habitIDs[index] = habit.id
                                    }
                                }
                            }
                        } label: {
                            availableRow(habit, replacing: true)
                        }
                    }
                }
            } header: {
                Text("More habits").textCase(nil).font(.subheadline.weight(.semibold))
            }
            .listRowBackground(Color.daySurface)
        }
    }

    // Keep the extra selections when comparing one-, three- and four-habit designs.
    private func changeDesign(_ design: Layout) {
        let all = draft.habitIDs + overflow.filter { !draft.habitIDs.contains($0) }
        draft.useDesign(design)
        draft.habitIDs = Array(all.prefix(design.limit))
        overflow = Array(all.dropFirst(design.limit))
    }

    private func habitTitle(_ habit: Habit) -> some View {
        HStack(spacing: 10) {
            HabitBadge(habit: habit, side: 32)
            Text(verbatim: habit.name).lineLimit(2).foregroundStyle(.primary).multilineTextAlignment(.leading)
        }
    }

    private func availableRow(_ habit: Habit, replacing: Bool) -> some View {
        HStack {
            habitTitle(habit)
            Spacer()
            Image(systemName: replacing ? "arrow.triangle.2.circlepath" : "plus.circle.fill")
                .font(.title3).foregroundStyle(Color.dayBlue).accessibilityHidden(true)
        }
        .frame(minHeight: 40)
        .contentShape(Rectangle())
        .accessibilityLabel(replacing ? "Replace a habit with \(habit.name)" : "Add \(habit.name)")
    }

    private func selectedRow(_ habit: Habit) -> some View {
        HStack(spacing: 2) {
            habitTitle(habit)
            Spacer(minLength: 4)
            if draft.style.limit > 1, let index = draft.habitIDs.firstIndex(of: habit.id) {
                Button {
                    move(habit.id, by: -1)
                } label: {
                    Image(systemName: "chevron.up").frame(width: 36, height: 44).contentShape(Rectangle())
                }
                .disabled(index == 0)
                .accessibilityLabel("Move \(habit.name) earlier")
                Button {
                    move(habit.id, by: 1)
                } label: {
                    Image(systemName: "chevron.down").frame(width: 36, height: 44).contentShape(Rectangle())
                }
                .disabled(index == draft.habitIDs.count - 1)
                .accessibilityLabel("Move \(habit.name) later")
            }
            Button {
                draft.habitIDs.removeAll { $0 == habit.id }
            } label: {
                Image(systemName: "minus.circle")
                    .font(.title3).foregroundStyle(.red)
                    .frame(width: 36, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Remove \(habit.name) from widget")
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
                    .font(.headline)
                    .foregroundStyle(Color.dayBlue)
                    .frame(maxWidth: .infinity, minHeight: 42)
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
        .listRowBackground(Color.daySurface)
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
            .listRowBackground(Color.daySurface)
            Section("Adjustments") {
                slider("Brightness", $draft.brightness, -0.5...0.5, 0.01, percent(draft.brightness))
                slider("Blur", $draft.blur, 0...10, 0.25, String(format: "%.2f", draft.blur))
                Button("Reset crop and adjustments") { resetPhoto() }
            }
            .listRowBackground(Color.daySurface)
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
                            .foregroundStyle(grid.daysShown == count ? Color.dayBlue : Color.secondary)
                            .background(grid.daysShown == count ? Color.dayBlue.opacity(0.13) : Color.clear, in: Capsule())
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
