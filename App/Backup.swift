import SwiftUI
import UniformTypeIdentifiers
import ImageIO

private struct DayframeDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let bytes: Data

    init(_ bytes: Data) { self.bytes = bytes }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        bytes = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }
}

private struct LibraryArchive: Codable {
    let format: Int
    var library: Library
    var photos: [String: Data]
    static let maxBytes = 32 * 1024 * 1024

    static func make() throws -> Data {
        var archive = Self(format: 1, library: try Store.read(), photos: [:])
        var bytes = 0
        for id in Set(archive.library.presets.compactMap(\.photoID)) {
            let photo = try Store.photo(id)
            bytes += photo.count
            guard bytes <= maxBytes * 3 / 4 else { throw StorageError("Photos exceed the 32 MB backup limit.") }
            archive.photos[id.uuidString] = photo
        }
        try archive.validate()
        let data = try JSONEncoder().encode(archive)
        guard data.count <= maxBytes else { throw StorageError("Backup exceeds the 32 MB limit.") }
        return data
    }

    private func validate() throws {
        let invalid = StorageError("Invalid or unsupported Dayframe backup. No changes were made.")
        let ids = Set(library.habits.map(\.id))
        guard format == 1, ids.count == library.habits.count, ids.count <= 2000,
              library.presets.count <= 500, Set(library.presets.map(\.id)).count == library.presets.count,
              Set(library.presets.compactMap { $0.photoID?.uuidString }) == Set(photos.keys) else { throw invalid }

        func validName(_ name: String) -> Bool {
            !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && name.utf8.count <= 4096
        }
        let calendar = History.calendar
        var total = 0
        for habit in library.habits {
            total += habit.history.days.count
            guard total <= 250_000, validName(habit.name),
                  (habit.symbol?.utf8.count ?? 0) <= 128,
                  (-62_135_596_800...253_402_300_799).contains(habit.createdAt.timeIntervalSince1970) else { throw invalid }
            for day in habit.history.days {
                guard (10_101...99_991_231).contains(day),
                      let date = calendar.date(from: DateComponents(year: day / 10_000, month: day / 100 % 100, day: day % 100)),
                      History.key(date, calendar) == day else { throw invalid }
            }
        }
        for p in library.presets {
            guard validName(p.name), p.habitIDs.count <= p.style.limit, Set(p.habitIDs).count == p.habitIDs.count,
                  Set(p.habitIDs).isSubset(of: ids), (1...4).contains(p.zoom), (-1...1).contains(p.panX),
                  (-1...1).contains(p.panY), (-0.5...0.5).contains(p.brightness), (0...10).contains(p.blur),
                  (0...1).contains(p.dividerOpacity), (0...1).contains(p.emptyOpacity),
                  (10...24).contains(p.textSize), (16...36).contains(p.buttonSize),
                  (0.099...0.301).contains(p.streakWidth), (3...14).contains(p.weeks),
                  (1...8).contains(p.gridRows ?? 3), (0...4).contains(p.gridGap ?? 1.4),
                  (1...112).contains(p.displayDays ?? 18), (1...28).contains(p.mediumDays ?? 28),
                  (3...14).contains(p.mediumColumns ?? 7), (1...8).contains(p.mediumRows ?? 4),
                  (p.mediumColumns ?? 7) * (p.mediumRows ?? 4) <= 28 else { throw invalid }
            for hex in [p.text, p.accent, p.background, p.divider, p.empty] {
                guard hex.utf8.count == 7, hex.first == "#", hex.dropFirst().allSatisfy({ $0.isHexDigit }) else { throw invalid }
            }
        }
        for photo in photos.values {
            guard (1...240_000).contains(photo.count),
                  let source = CGImageSourceCreateWithData(photo as CFData, nil),
                  let type = CGImageSourceGetType(source), (type as String) == UTType.jpeg.identifier,
                  let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let w = info[kCGImagePropertyPixelWidth] as? Int,
                  let h = info[kCGImagePropertyPixelHeight] as? Int,
                  (1...1200).contains(w), (1...1200).contains(h),
                  CGImageSourceCreateImageAtIndex(source, 0, nil) != nil else { throw invalid }
        }
    }

    static func restore(_ url: URL) throws {
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        guard let data = try file.read(upToCount: maxBytes + 1), data.count <= maxBytes else {
            throw StorageError("Choose a Dayframe JSON backup up to 32 MB.")
        }
        let archive = try JSONDecoder().decode(Self.self, from: data)
        try archive.validate()
        var copy = archive.library
        var ids: [UUID: UUID] = [:]
        for i in copy.habits.indices {
            let id = UUID()
            ids[copy.habits[i].id] = id
            copy.habits[i].id = id
        }
        var staged: [UUID: UUID] = [:]
        do {
            for i in copy.presets.indices {
                var preset = copy.presets[i]
                preset.id = UUID()
                preset.habitIDs = preset.habitIDs.compactMap { ids[$0] }
                if let oldID = preset.photoID, let bytes = archive.photos[oldID.uuidString] {
                    if staged[oldID] == nil {
                        let fresh = UUID()
                        try Store.savePhoto(bytes, id: fresh)
                        staged[oldID] = fresh
                    }
                    preset.photoID = staged[oldID]
                }
                copy.presets[i] = preset
            }
            try Store.update { destination in
                destination.habits.append(contentsOf: copy.habits)
                var used = Set(destination.presets.map { $0.name.lowercased() })
                for var preset in copy.presets {
                    let base = preset.name
                    var suffix = 2
                    while !used.insert(preset.name.lowercased()).inserted {
                        preset.name = "\(base) (\(suffix))"
                        suffix += 1
                    }
                    destination.presets.append(preset)
                }
            }
        } catch {
            for id in staged.values { Store.removePhoto(id) }
            throw error
        }
    }
}

struct BackupSection: View {
    let onChange: () -> Void
    @State private var document: DayframeDocument?
    @State private var exporting = false
    @State private var importing = false
    @State private var working = false
    @State private var status: String?

    init(onChange: @escaping () -> Void) { self.onChange = onChange }

    var body: some View {
        Section {
            Button { export() } label: {
                Label("Export backup", systemImage: "square.and.arrow.up")
            }
            Button { importing = true } label: {
                Label("Import as new copies", systemImage: "square.and.arrow.down")
            }
            if working { ProgressView("Updating backup") }
            if let status { Text(status).font(.callout) }
        } header: {
            Text("Backup")
        } footer: {
            Text("Keep the unencrypted JSON private. It includes habits, history, settings and widget images. Original photos stay in the app. Imports add copies and leave existing entries untouched.")
        }
        .disabled(working)
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "Dayframe") { result in
            document = nil
            switch result {
            case .success: status = "Backup exported."
            case .failure(let error): status = error.localizedDescription
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url): restore(url)
            case .failure(let error): status = error.localizedDescription
            }
        }
    }

    private func export() {
        guard !working else { return }
        status = nil
        working = true
        Task { @MainActor in
            defer { working = false }
            do {
                let bytes = try await Task.detached(priority: .userInitiated) { try LibraryArchive.make() }.value
                document = DayframeDocument(bytes)
                exporting = true
            } catch { status = error.localizedDescription }
        }
    }

    private func restore(_ url: URL) {
        guard !working else { return }
        status = nil
        working = true
        Task { @MainActor in
            defer { working = false }
            do {
                try await Task.detached(priority: .userInitiated) { try LibraryArchive.restore(url) }.value
                onChange()
                status = "Backup imported as new copies."
            } catch { status = error.localizedDescription }
        }
    }
}
