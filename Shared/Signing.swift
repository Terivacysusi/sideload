import Foundation

// Diagnostic only. OS container access remains authoritative.
// Read the XML entitlement slot in our thin arm64 builds. Never log identifiers.
struct Signing {
    let groups: Set<String>
    let keys: Set<String>

    static func inspect(_ url: URL?) -> Signing? {
        guard let url, let d = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        func word(_ i: Int, little: Bool = false) -> Int {
            guard i >= 0, i + 4 <= d.count else { return -1 }
            let n = d.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: i, as: UInt32.self) }
            return Int(little ? UInt32(littleEndian: n) : UInt32(bigEndian: n))
        }
        let count = word(16, little: true)
        guard word(0) == 0xcffaedfe, (1...4096).contains(count) else { return nil }
        var pos = 32
        for _ in 0..<count {
            let size = word(pos + 4, little: true)
            guard size >= 8, pos + size <= d.count else { return nil }
            defer { pos += size }
            guard word(pos, little: true) == 29 else { continue }
            let base = word(pos + 8, little: true)
            let slots = word(base + 8)
            guard word(base) == 0xfade0cc0, (1...256).contains(slots) else { return nil }
            for i in 0..<slots where word(base + 12 + i * 8) == 5 {
                let start = base + word(base + 16 + i * 8)
                let end = start + word(start + 4)
                guard word(start) == 0xfade7171, end > start + 8, end <= d.count else { return nil }
                var xml = d.subdata(in: start + 8..<end)
                while xml.last == 0 { xml.removeLast() }
                guard let dict = (try? PropertyListSerialization.propertyList(from: xml, format: nil)) as? [String: Any] else { return nil }
                var keys = Set(dict["keychain-access-groups"] as? [String] ?? [])
                if let id = dict["application-identifier"] as? String { keys.insert(id) }
                return Signing(groups: Set(dict["com.apple.security.application-groups"] as? [String] ?? []),
                               keys: keys.filter { !$0.contains("*") })
            }
        }
        return nil
    }

    static let pair: (Signing?, Signing?) = {
        let main = Bundle.main
        let isWidget = main.bundleURL.pathExtension == "appex"
        let host = isWidget ? main.bundleURL.deletingLastPathComponent().deletingLastPathComponent() : main.bundleURL
        let ext = isWidget ? main.bundleURL : host.appendingPathComponent("PlugIns/WidgetTestExtension.appex")
        return (inspect(Bundle(url: host)?.executableURL), inspect(Bundle(url: ext)?.executableURL))
    }()

    static var common: Set<String> {
        guard let app = pair.0, let widget = pair.1 else { return [] }
        return app.groups.intersection(widget.groups)
    }

    static var summary: String {
        guard let app = pair.0, let widget = pair.1 else {
            return "Signature check incomplete. App XML: " + (pair.0 == nil ? "unknown" : "read") +
                ", widget XML: " + (pair.1 == nil ? "unknown" : "read")
        }
        let match = common.contains(Store.group) ? "original" : (common.isEmpty ? "none" : "renamed")
        let key = app.keys.isDisjoint(with: widget.keys) ? "none" : "candidate"
        return "Signed groups: app \(app.groups.count), widget \(widget.groups.count). Match: \(match). Shared keychain ID: \(key)."
    }
}
