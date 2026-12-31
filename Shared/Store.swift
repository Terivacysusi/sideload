import Foundation
import Darwin

struct Record: Codable {
    var history = History()
    var photo: Data?
    var white = true
    var revision = 0
    var writer = "New"
}

struct Store {
    // Reuse the installed interactive widget identity during the gallery test.
    static let kind = "CounterTest"
    static let group = "group.com.widgettest.demo"
    let root: URL
    let scope: String

    init() {
        let files = FileManager.default
        let renamed = Signing.common.filter { $0 != Self.group && $0.hasPrefix("group.") }
        var location = files.containerURL(forSecurityApplicationGroupIdentifier: Self.group)
        if location == nil, renamed.count == 1, let id = renamed.first {
            location = files.containerURL(forSecurityApplicationGroupIdentifier: id)
        }
        if let container = location {
            root = container
            scope = "Group"
        } else {
            root = files.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            scope = Bridge.current != nil ? "Keychain test" : Bundle.main.bundleURL.pathExtension == "appex" ? "Widget only" : "App only"
        }
    }

    func read() throws -> Record {
        try transaction(nil, edit: { _ in })
    }

    func transaction(_ writer: String?, edit: (inout Record) throws -> Void) throws -> Record {
        if scope == "Keychain test", let bridge = Bridge.current {
            return try bridge.transaction(writer, edit: edit)
        }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let fd = open(root.appendingPathComponent("habit.lock").path, O_CREAT | O_RDWR, 0o600)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { close(fd) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { throw POSIXError(.EBUSY) }
        defer { flock(fd, LOCK_UN) }
        let url = root.appendingPathComponent("habit-v2.plist")
        var value: Record
        do {
            value = try PropertyListDecoder().decode(Record.self, from: Data(contentsOf: url))
        } catch CocoaError.fileReadNoSuchFile {
            value = Record()
        }
        if let writer {
            try edit(&value)
            value.writer = writer
            value.revision += 1
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            try encoder.encode(value).write(to: url, options: .atomic)
        }
        return value
    }

    func complete(_ done: Bool, day: Int, writer: String) throws -> Record {
        try transaction(writer) { record in
            guard day == History.key(.now) else { throw CocoaError(.userCancelled) }
            if done { record.history.days.insert(day) }
            else { record.history.days.remove(day) }
        }
    }
}
