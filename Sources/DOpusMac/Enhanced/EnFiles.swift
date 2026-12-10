import AppKit
import CryptoKit

// Ordnergrößen, Entpacken und Ergänzen von Archiven, neue Dateien, Verknüpfungen und Prüfsummen.

enum EnFiles {
    static func fail(_ s: String) -> NSError { NSError(domain: "DOpusMac", code: 1, userInfo: [NSLocalizedDescriptionKey: s]) }

    /// Summe aller Dateien darunter; Verknüpfungen werden nicht verfolgt. nil bei Abbruch.
    static func folderSize(_ dir: URL, cancelled: () -> Bool = { false }) -> Int? {
        guard let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) else { return 0 }
        var sum = 0
        while let u = e.nextObject() as? URL {
            if cancelled() { return nil }
            let v = try? u.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            if v?.isRegularFile == true { sum += v?.fileSize ?? 0 }
        }
        return sum
    }

    /// Entpackt in einen neuen Ordner unter `dir`, benannt nach dem Archiv. Nichts wird überschrieben.
    static func unpack(_ archive: URL, to dir: URL) throws -> URL {
        let source = try EnArchive.extract(archive)
        var name = archive.deletingPathExtension().lastPathComponent
        if name.hasSuffix(".tar") { name.removeLast(4) }
        let to = EnOps.freeName(dir.appendingPathComponent(name.isEmpty ? "Entpackt" : name))
        try FileManager.default.copyItem(at: source, to: to)
        return to
    }

    private static func tool(_ exe: String, _ args: [String], in dir: URL) throws -> String {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: exe); p.arguments = args; p.currentDirectoryURL = dir
        p.standardOutput = out; p.standardError = out; p.standardInput = FileHandle.nullDevice
        try p.run()
        let d = out.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        let text = String(decoding: d, as: UTF8.self)
        if p.terminationStatus != 0 { throw fail(String(text.suffix(300))) }
        return text
    }

    /// Dateien in ein vorhandenes ZIP legen. Gearbeitet wird an einer Kopie; gleiche Namen werden nicht ersetzt.
    static func add(_ files: [URL], toZip zip: URL) throws {
        guard zip.pathExtension.lowercased() == "zip" else { throw fail("Ergänzen geht nur bei ZIP-Archiven") }
        guard !files.contains(where: { $0.path == zip.path }) else { throw fail("Ein Archiv kann nicht sich selbst aufnehmen") }
        let dir = zip.deletingLastPathComponent()
        let there = Set(try tool("/usr/bin/bsdtar", ["-tf", zip.path], in: dir).split(separator: "\n").map { String($0.split(separator: "/").first ?? "").precomposedStringWithCanonicalMapping.lowercased() })
        var names = there
        for f in files where !names.insert(f.lastPathComponent.precomposedStringWithCanonicalMapping.lowercased()).inserted {
            throw fail("„\(f.lastPathComponent)“ ist im Archiv schon vorhanden")
        }
        let work = try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: zip, create: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let copy = work.appendingPathComponent(zip.lastPathComponent)
        try FileManager.default.copyItem(at: zip, to: copy)
        for f in files { _ = try tool("/usr/bin/zip", ["-r", "-q", "-y", copy.path, "--", f.lastPathComponent], in: f.deletingLastPathComponent()) }
        _ = try FileManager.default.replaceItemAt(zip, withItemAt: copy)
    }

    static func newFile(_ name: String, in dir: URL) throws -> URL {
        let u = dir.appendingPathComponent(name)
        try Data().write(to: u, options: .withoutOverwriting)
        return u
    }
    static func symlink(_ target: URL, in dir: URL) throws {
        try FileManager.default.createSymbolicLink(at: EnOps.freeName(dir.appendingPathComponent(target.lastPathComponent)), withDestinationURL: target)
    }
    static func alias(_ target: URL, in dir: URL) throws {
        let d = try target.bookmarkData(options: .suitableForBookmarkFile, includingResourceValuesForKeys: nil, relativeTo: nil)
        try URL.writeBookmarkData(d, to: EnOps.freeName(dir.appendingPathComponent(target.lastPathComponent + " Alias")))
    }

    struct Sums { var sha256 = "", sha1 = "", md5 = "" }
    static func sums(_ u: URL) throws -> Sums {
        let h = try FileHandle(forReadingFrom: u); defer { try? h.close() }
        var a = SHA256(), b = Insecure.SHA1(), c = Insecure.MD5()
        while true {
            let more = try autoreleasepool { () -> Bool in
                guard let d = try h.read(upToCount: 1 << 20), !d.isEmpty else { return false }
                a.update(data: d); b.update(data: d); c.update(data: d); return true
            }
            if !more { break }
        }
        func hex<S: Sequence>(_ s: S) -> String where S.Element == UInt8 { s.map { String(format: "%02x", $0) }.joined() }
        return Sums(sha256: hex(a.finalize()), sha1: hex(b.finalize()), md5: hex(c.finalize()))
    }
    /// Welche Prüfsumme passt zur eingefügten? Groß/klein und Leerzeichen sind egal.
    static func match(_ pasted: String, _ s: Sums) -> String? {
        let p = pasted.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)
        return p.contains(s.sha256) ? "SHA-256" : p.contains(s.sha1) ? "SHA-1" : p.contains(s.md5) ? "MD5" : nil
    }
}

final class EnChecksumWindow: EnToolWindow, NSTextFieldDelegate {
    private let files: [URL]
    private var sums: [Int: EnFiles.Sums] = [:], errors: [Int: String] = [:]
    private let expected = NSTextField()
    private var closed = false
    init(_ c: EnController, files: [URL]) {
        self.files = files
        super.init(c, title: "Prüfsummen", columns: [("name", "Datei", 160), ("sha256", "SHA-256", 440), ("sha1", "SHA-1", 290), ("md5", "MD5", 230), ("ok", "Vergleich", 90)])
        expected.placeholderString = "Erwartete Prüfsumme hier einfügen (SHA-256, SHA-1 oder MD5)"; expected.delegate = self
        expected.widthAnchor.constraint(equalToConstant: 600).isActive = true
        controls.addArrangedSubview(expected)
        footer.addArrangedSubview(NSButton(title: "SHA-256 kopieren", target: self, action: #selector(copySums)))
        status.stringValue = "Berechne …"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            for (n, u) in files.enumerated() {
                if self?.closed != false { return }
                let r = Result { try EnFiles.sums(u) }
                DispatchQueue.main.async {
                    guard let s = self else { return }
                    switch r { case .success(let v): s.sums[n] = v; case .failure(let e): s.errors[n] = e.localizedDescription }
                    s.summary(); s.table.reloadData()
                }
            }
        }
    }
    override func windowWillClose(_ n: Notification) { closed = true }
    private func summary() {
        if sums.count + errors.count < files.count { return }
        if !expected.stringValue.isEmpty {
            status.stringValue = sums.values.contains { EnFiles.match(expected.stringValue, $0) != nil } ? "Prüfsumme stimmt" : "Keine Datei passt zu dieser Prüfsumme"
        } else if files.count == 2 && sums.count == 2 {
            status.stringValue = sums[0]!.sha256 == sums[1]!.sha256 ? "Beide Dateien sind gleich" : "Die Dateien unterscheiden sich"
        } else { status.stringValue = "\(sums.count) Dateien" + (errors.isEmpty ? "" : ", \(errors.count) nicht lesbar") }
    }
    func controlTextDidChange(_ n: Notification) { summary(); table.reloadData() }
    @objc private func copySums() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(files.indices.compactMap { n in sums[n].map { "\($0.sha256)  \(files[n].lastPathComponent)" } }.joined(separator: "\n"), forType: .string)
    }
    override func numberOfRows(in tableView: NSTableView) -> Int { files.count }
    override func tableView(_ t: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        let id = column!.identifier.rawValue, s = sums[row]
        let text: String
        switch id {
        case "name": text = files[row].lastPathComponent
        case "sha256": text = s?.sha256 ?? errors[row] ?? "…"
        case "sha1": text = s?.sha1 ?? ""
        case "md5": text = s?.md5 ?? ""
        default: text = expected.stringValue.isEmpty ? "" : s.map { EnFiles.match(expected.stringValue, $0) != nil ? "✓ passt" : "✗" } ?? ""
        }
        let l = NSTextField(labelWithString: text); l.lineBreakMode = .byTruncatingMiddle; l.isSelectable = true; l.toolTip = text
        return l
    }
}
