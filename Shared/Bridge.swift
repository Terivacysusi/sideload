import Foundation
import Security

// Only this app's service and the two known legacy accounts are queried.
struct Bridge {
    let group: String
    var service = "com.widgettest.demo.dayframe.v1"
    var legacy: Bridge { Bridge(group: group, service: "com.widgettest.demo.v2.probe.4") }

    static func resolve() throws -> Bridge {
        if let host = Signing.pair.0, let ext = Signing.pair.1,
           let shared = host.keys.intersection(ext.keys).sorted().first {
            return Bridge(group: shared)
        }
        // Some systems don't allow the extension to inspect the parent binary.
        if Bundle.main.bundleURL.pathExtension == "appex", let ext = Signing.pair.1 {
            for id in ext.keys.sorted() {
                let b = Bridge(group: id)
                if (try? b.fetch("index")) != nil || (try? b.legacy.fetch("habit")) != nil { return b }
            }
        }
        throw StorageError("Shared storage unavailable. Open Dayframe after unlocking. Check that both targets are signed with the same account and extensions are enabled.")
    }

    func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account,
         kSecAttrAccessGroup as String: group,
         kSecAttrSynchronizable as String: false]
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
