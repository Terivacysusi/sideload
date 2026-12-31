import Foundation

// CLI-only substitute for the Keychain boundary. No app target includes Tests.
struct Bridge {
    struct Item {
        var data: Data
        var label: String?
    }

    static var items: [String: Item] = [:]
    static var beforePublish: (() throws -> Void)?
    static var beforePhotoFetch: (() throws -> Void)?
    static var failNextInsertAt: String?
    var prefix = ""
    var legacy: Bridge { Bridge(prefix: "legacy.") }

    static func resolve() throws -> Bridge { Bridge() }
    func fetch(_ account: String) throws -> Data? {
        if account.hasPrefix("image.") {
            let hook = Self.beforePhotoFetch
            Self.beforePhotoFetch = nil
            try hook?()
        }
        return Self.items[prefix + account]?.data
    }

    func insert(_ data: Data, account: String, label: String? = nil) throws -> Bool {
        let key = prefix + account
        if Self.failNextInsertAt == key {
            Self.failNextInsertAt = nil
            throw StorageError("Injected interruption")
        }
        guard Self.items[key] == nil else { return false }
        Self.items[key] = Item(data: data, label: label)
        return true
    }

    func publish(_ data: Data, replacing old: UUID?, version: UUID) throws -> Bool {
        let hook = Self.beforePublish
        Self.beforePublish = nil
        try hook?()
        let key = prefix + "index"
        guard Self.items[key]?.label == old?.uuidString else { return false }
        Self.items[key] = Item(data: data, label: version.uuidString)
        return true
    }

    func discard(_ account: String) { Self.items.removeValue(forKey: prefix + account) }
}
