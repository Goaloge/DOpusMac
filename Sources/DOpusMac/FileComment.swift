import Foundation

/// Dateikommentar am Mac: Finder-Kommentar im erweiterten Attribut com.apple.metadata:kMDItemFinderComment (Binär-Plist mit String).
enum FileComment {
    static let attr = "com.apple.metadata:kMDItemFinderComment"
    static func get(_ u: URL) -> String {
        let n = getxattr(u.path, attr, nil, 0, 0, 0)
        guard n > 0 else { return "" }
        var buf = [UInt8](repeating: 0, count: n)
        guard getxattr(u.path, attr, &buf, n, 0, 0) == n,
              let s = try? PropertyListSerialization.propertyList(from: Data(buf), options: [], format: nil) as? String else { return "" }
        return s
    }
    @discardableResult static func set(_ u: URL, _ text: String) -> Bool {
        if text.isEmpty { return removexattr(u.path, attr, 0) == 0 || errno == ENOATTR }
        guard let d = try? PropertyListSerialization.data(fromPropertyList: text, format: .binary, options: 0) else { return false }
        return d.withUnsafeBytes { setxattr(u.path, attr, $0.baseAddress, d.count, 0, 0) } == 0
    }
}
