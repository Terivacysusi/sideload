import Foundation
import Security

// Only this app's service and the two known legacy accounts are queried.
struct Bridge {
    let group: String
    var service = "com.widgettest.demo.dayframe.v1"
    var legacy: Bridge { Bridge(group: group, service: "com.widgettest.demo.v2.probe.4") }

    static func resolve() throws -> Bridge {
        #if targetEnvironment(simulator) && DEBUG
        if ProcessInfo.processInfo.arguments.contains("-DayframeSmoke") {
            return Bridge(group: "", service: "com.widgettest.demo.simulator.smoke")
        }
        #endif
        if let ext = Signing.pair.1 {
            // If the host is unreadable from an extension, only join an existing store.
            let shared = Signing.pair.0.map { $0.keys.intersection(ext.keys) } ?? []
            let existingOnly = Signing.pair.0 == nil && Bundle.main.bundleURL.pathExtension == "appex"
            let keys = (existingOnly ? ext.keys : shared).sorted()
            let options = keys.map { Bridge(group: $0) }
            if !existingOnly && options.count == 1 { return options[0] }
            for b in options {
                if try b.fetch("index") != nil { return b }
            }
            for b in options {
                if try b.legacy.fetch("habit") != nil { return b }
            }
            if !existingOnly, let first = options.first { return first }
        }
        throw StorageError("Shared storage unavailable. Open Dayframe after unlocking. Check that both targets are signed with the same account and extensions are enabled.")
    }

    func query(_ account: String) -> [String: Any] {
        var attributes: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account,
         kSecAttrAccessGroup as String: group,
         kSecAttrSynchronizable as String: false]
        #if targetEnvironment(simulator) && DEBUG
        if group.isEmpty { attributes.removeValue(forKey: kSecAttrAccessGroup as String) }
        #endif
        return attributes
    }

    func check(_ status: OSStatus) throws {
        guard status != errSecSuccess else { return }
        if status == errSecInteractionNotAllowed { throw StorageError("Unlock your iPhone and try again.") }
        throw StorageError("Keychain error \(status). Check the signing account and tap Refresh.")
    }

    func fetch(_ account: String) throws -> Data? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        try check(status)
        guard let data = item as? Data else { throw CocoaError(.fileReadCorruptFile) }
        return data
    }

    // A version label guards a single update. Competing writers retry from the new index.
    func insert(_ data: Data, account: String, label: String? = nil) throws -> Bool {
        var q = query(account)
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        if let label { q[kSecAttrLabel as String] = label }
        let status = SecItemAdd(q as CFDictionary, nil)
        if status == errSecDuplicateItem { return false }
        try check(status)
        return true
    }

    func publish(_ data: Data, replacing old: UUID?, version: UUID) throws -> Bool {
        guard let old else { return try insert(data, account: "index", label: version.uuidString) }
        var q = query("index")
        q[kSecAttrLabel as String] = old.uuidString
        let values: [String: Any] = [kSecValueData as String: data, kSecAttrLabel as String: version.uuidString]
        let status = SecItemUpdate(q as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound { return false }
        try check(status)
        return true
    }

    func discard(_ account: String) {
        SecItemDelete(query(account) as CFDictionary)
    }
}
