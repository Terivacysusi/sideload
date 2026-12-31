import Foundation
import Security

// Temporary, explicit cross-target test. No credentials or other services are queried.
struct Bridge {
    let group: String
    static let service = "com.widgettest.demo.v2.probe.4"
    static let current: Bridge? = {
        if let app = Signing.pair.0, let ext = Signing.pair.1,
           let shared = app.keys.intersection(ext.keys).sorted().first {
            return Bridge(group: shared)
        }
        // An extension may be unable to inspect the host. Look only for our test record.
        if Bundle.main.bundleURL.pathExtension == "appex", let ext = Signing.pair.1 {
            for key in ext.keys.sorted() {
                let b = Bridge(group: key)
                if (try? b.fetch("habit")) != nil { return b }
            }
        }
        return nil
    }()

    func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: Self.service,
         kSecAttrAccount as String: account,
         kSecAttrAccessGroup as String: group,
         kSecAttrSynchronizable as String: false]
    }

    func check(_ status: OSStatus) throws {
        if status != errSecSuccess {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status),
                          userInfo: [NSLocalizedDescriptionKey: "Keychain error \(status)"])
        }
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

    func save(_ data: Data?, _ account: String) throws {
        let q = query(account)
        guard let data else {
            let status = SecItemDelete(q as CFDictionary)
            if status != errSecItemNotFound { try check(status) }
            return
        }
        let values = [kSecValueData as String: data]
        let status = SecItemUpdate(q as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            var add = q
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            try check(SecItemAdd(add as CFDictionary, nil))
        } else {
            try check(status)
        }
        guard try fetch(account) == data else { throw CocoaError(.fileReadCorruptFile) }
    }

    func transaction(_ writer: String?, edit: (inout Record) throws -> Void) throws -> Record {
        var record = Record()
        let before = try fetch("habit")
        if let before { record = try PropertyListDecoder().decode(Record.self, from: before) }
        let oldPhoto = try fetch("thumbnail")
        record.photo = oldPhoto
        if let writer {
            try edit(&record)
            record.writer = writer
            record.revision += 1
            let image = record.photo
            record.photo = nil
            let encoded = try PropertyListEncoder().encode(record)
            guard try fetch("habit") == before else { throw POSIXError(.EBUSY) }
            if image != oldPhoto { try save(image, "thumbnail") }
            try save(encoded, "habit")
            record.photo = image
        }
        return record
    }
}
