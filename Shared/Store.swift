import Foundation

struct StorageError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

// Each version owns immutable chunks. The small index is committed last so interrupted
// transfers cannot overwrite a working preset. Small libraries live in the index itself.
enum Store {
    static let group = "group.com.widgettest.demo"
    private struct Index: Codable {
        var version: UUID
        var payload: Data?
        var count: Int
    }
    private struct Legacy: Decodable { var history: History }
    private static let block = 3000

    private static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try encoder.encode(value)
    }

    private static func stage(_ data: Data, key: String, bridge: Bridge) throws -> Int {
        var count = 0
        do {
            for i in stride(from: 0, to: data.count, by: block) {
                let bytes = data.subdata(in: i..<min(i + block, data.count))
                let name = "\(key).\(count)"
                guard try bridge.insert(bytes, account: name) else { throw StorageError("Already saved. Try again.") }
                count += 1
                guard try bridge.fetch(name) == bytes else { throw StorageError("Storage verification failed.") }
            }
            return count
        } catch {
            discard(key, count, bridge)
            throw error
        }
    }

    private static func discard(_ key: String, _ count: Int, _ bridge: Bridge) {
        guard count >= 0 && count <= 4096 else { return }
        for i in 0..<count { bridge.discard("\(key).\(i)") }
    }

    private static func unpack(_ key: String, _ count: Int, _ bridge: Bridge) throws -> Data {
        guard (1...4096).contains(count) else { throw CocoaError(.fileReadCorruptFile) }
        var result = Data()
        for i in 0..<count {
            guard let piece = try bridge.fetch("\(key).\(i)") else {
                throw StorageError("Shared data incomplete. Refresh the widget or reopen Dayframe.")
            }
            result.append(piece)
        }
        return result
    }

    static func photo(_ id: UUID) throws -> Data {
        let bridge = try Bridge.resolve()
        let key = "image." + id.uuidString
        guard let header = try bridge.fetch(key), let size = Int(String(decoding: header, as: UTF8.self)),
              (1...240000).contains(size) else { throw StorageError("Missing widget photo. Choose the photo again.") }
        let bytes = try unpack(key, (size + block - 1) / block, bridge)
        guard bytes.count == size else { throw StorageError("Incomplete photo. Choose the photo again.") }
        return bytes
    }

    static func savePhoto(_ data: Data, id: UUID) throws {
        let bridge = try Bridge.resolve()
        let key = "image." + id.uuidString
        guard (1...240000).contains(data.count) else { throw StorageError("Photo exceeds the widget size limit.") }
        let count = try stage(data, key: key, bridge: bridge)
        do {
            guard try bridge.insert(Data(String(data.count).utf8), account: key) else {
                throw StorageError("This photo ID already exists.")
            }
        } catch {
            discard(key, count, bridge)
            throw error
        }
    }

    static func removePhoto(_ id: UUID) {
        let key = "image." + id.uuidString
        guard let b = try? Bridge.resolve(), let raw = try? b.fetch(key),
              let size = Int(String(decoding: raw, as: UTF8.self)), (1...240000).contains(size) else { return }
        discard(key, (size + block - 1) / block, b)
        b.discard(key)
    }

    static func oldPhoto() -> Data? { try? Bridge.resolve().legacy.fetch("thumbnail") }

    // Keep the build 4 test streak, without copying an old private image automatically.
    private static func initial(_ b: Bridge) throws -> Library {
        var first = Habit(id: Habit.starterID, name: "Daily habit")
        if let raw = try b.legacy.fetch("habit") {
            first.history = try PropertyListDecoder().decode(Legacy.self, from: raw).history
            if let key = first.history.days.min(),
               let start = History.calendar.date(from: DateComponents(year: key / 10000, month: key / 100 % 100, day: key % 100)) {
                first.createdAt = min(first.createdAt, start)
            }
        }
        let classic = Preset(id: UUID(uuidString: "4899B038-5323-4131-9E91-EAF439ABB7E6")!, name: "Every day", habitIDs: [first.id])
        let quad = Preset(id: UUID(uuidString: "16712F55-64CF-49DB-85A8-3292A78FBB63")!, name: "My weeks", style: .quad, habitIDs: [first.id])
        return Library(habits: [first], presets: [classic, quad])
    }

    private static func load(_ b: Bridge) throws -> (Library, Index?) {
        for _ in 0..<4 {
            guard let raw = try b.fetch("index") else { return (try initial(b), nil) }
            let index = try PropertyListDecoder().decode(Index.self, from: raw)
            do {
                let data = try index.payload ?? unpack(index.version.uuidString, index.count, b)
                let value = try PropertyListDecoder().decode(Library.self, from: data)
                return (value, index)
            } catch {
                if try b.fetch("index") == raw { throw error }
            }
        }
        throw StorageError("Storage is busy. Please refresh.")
    }

    static func read() throws -> Library { try load(Bridge.resolve()).0 }

    struct WidgetSnapshot {
        let preset: Preset
        let habits: [Habit]
        let bytes: Data?
    }

    // A replacement publishes the new preset before retiring the old photo's
    // chunks. If those disappear mid-read, retry against the current preset.
    // A deleted pin must never borrow another preset's picture.
    static func widgetSnapshot(pinned: String?, includePhoto: Bool) throws -> WidgetSnapshot? {
        func selected(_ library: Library) -> Preset? {
            guard let pinned else { return library.presets.first }
            return library.presets.first { $0.id.uuidString == pinned }
        }
        var library = try read()
        guard var preset = selected(library) else { return nil }
        var bytes: Data?
        if includePhoto, let id = preset.photoID, !preset.selected(library.habits).isEmpty {
            bytes = try? photo(id)
            let current = try read()
            guard let updated = selected(current) else { return nil }
            if updated.photoID != id || bytes == nil {
                bytes = nil
                if let newID = updated.photoID, !updated.selected(current.habits).isEmpty {
                    bytes = try? photo(newID)
                }
            }
            library = current
            preset = updated
        }
        return WidgetSnapshot(preset: preset, habits: preset.selected(library.habits), bytes: bytes)
    }

    @discardableResult
    static func update(_ edit: (inout Library) throws -> Void) throws -> Library {
        let b = try Bridge.resolve()
        for _ in 0..<5 {
            let (current, old) = try load(b)
            var value = current
            try edit(&value)
            if old != nil && current == value { return current }
            value.revision += 1
            let data = try encode(value)
            guard data.count <= block * 4096 else { throw StorageError("Library too large. Export a backup.") }
            let version = UUID()
            let inline = data.count <= 2600
            let count = inline ? 0 : try stage(data, key: version.uuidString, bridge: b)
            let raw = try encode(Index(version: version, payload: inline ? data : nil, count: count))
            do {
                if try b.publish(raw, replacing: old?.version, version: version) {
                    if let old { discard(old.version.uuidString, old.count, b) }
                    return value
                }
            } catch {
                discard(version.uuidString, count, b)
                throw error
            }
            discard(version.uuidString, count, b)
        }
        throw StorageError("A widget just changed. Refresh and try again.")
    }

    static func complete(id: UUID, done: Bool, day: Int) throws {
        try update { try $0.mark(id: id, done: done, day: day, today: History.key(.now)) }
    }
}
