import Foundation
import CryptoKit

/// Archive wie Ordner: Inhalt in einen Zwischenordner entpacken und dort blättern. Nur lesen, es wird nichts zurückgeschrieben.
enum EnArchive {
    static let extensions = ["zip", "tar", "gz", "tgz", "bz2", "tbz", "xz", "txz", "7z"]
    static let base = FileManager.default.temporaryDirectory.appendingPathComponent("dopus-archive-\(getpid())")
    private static var roots: [String: URL] = [:]          // Zwischenordner → Archiv (nur Hauptthread)

    static func isArchive(_ u: URL) -> Bool { extensions.contains(u.pathExtension.lowercased()) }

    /// Entpackt (im Hintergrund aufrufen). bsdtar verweigert Pfade mit „..“ und führt nicht über Verknüpfungen hinaus.
    static func extract(_ archive: URL) throws -> URL {
        let v = try archive.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        let key = "\(archive.path)|\(v.contentModificationDate?.timeIntervalSince1970 ?? 0)|\(v.fileSize ?? 0)"
        let hash = SHA256.hash(data: Data(key.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
        let dir = base.appendingPathComponent(hash).appendingPathComponent(archive.lastPathComponent)
        if FileManager.default.fileExists(atPath: dir.path) { return dir }
        let part = dir.appendingPathExtension("teil")
        try? FileManager.default.removeItem(at: part)
        try FileManager.default.createDirectory(at: part, withIntermediateDirectories: true)
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/bsdtar")
        p.arguments = ["-xf", archive.path, "-C", part.path]
        let err = Pipe(); p.standardError = err; p.standardOutput = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
        try p.run()
        let message = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        if p.terminationStatus != 0 {
            try? FileManager.default.removeItem(at: part)
            throw NSError(domain: "DOpusMac", code: Int(p.terminationStatus), userInfo: [NSLocalizedDescriptionKey: "Archiv nicht lesbar: " + message.prefix(300)])
        }
        try FileManager.default.moveItem(at: part, to: dir)
        return dir
    }

    static func register(_ dir: URL, _ archive: URL) { roots[dir.path] = archive }
    /// Das Archiv, in dem `u` liegt, samt Zwischenordner.
    static func containing(_ u: URL) -> (dir: URL, archive: URL)? {
        guard u.path.hasPrefix(base.path) else { return nil }
        return roots.first { u.path == $0.key || u.path.hasPrefix($0.key + "/") }.map { (URL(fileURLWithPath: $0.key), $0.value) }
    }
    static func contains(_ u: URL) -> Bool { u.path.hasPrefix(base.path) }
    /// Was in den Einstellungen gemerkt wird: nie ein Zwischenordner.
    static func persistable(_ u: URL) -> URL { containing(u)?.archive.deletingLastPathComponent() ?? u }
    static func cleanUp() { try? FileManager.default.removeItem(at: base) }
}
