import AppKit

// Warteschlange: Kopier- und Verschiebeaufträge laufen nacheinander, lassen sich anhalten, abbrechen und entfernen.

final class EnJob {
    let title: String
    private let lock = NSLock()
    private var stop = false
    var running = false          // nur auf dem Hauptthread
    var detail = ""              // nur auf dem Hauptthread
    init(_ title: String) { self.title = title }
    var cancelled: Bool { lock.lock(); defer { lock.unlock() }; return stop }
    func cancel() { lock.lock(); stop = true; lock.unlock(); EnJobs.wake() }
    /// Wartet, solange angehalten ist; true = abbrechen. Nur im Hintergrund aufrufen.
    func checkpoint() -> Bool { EnJobs.wait(self); return cancelled }
}

enum EnJobs {
    private static let gate = NSCondition()
    private static var halted = false
    static private(set) var list: [EnJob] = []          // nur auf dem Hauptthread
    static var changed: () -> Void = {}
    static var paused: Bool { gate.lock(); defer { gate.unlock() }; return halted }
    static func setPaused(_ p: Bool) { gate.lock(); halted = p; gate.broadcast(); gate.unlock(); changed() }
    static func wake() { gate.lock(); gate.broadcast(); gate.unlock() }
    static func wait(_ j: EnJob) {
        gate.lock(); while halted && !j.cancelled { gate.wait() }; gate.unlock()
    }
    static func add(_ j: EnJob) { list.append(j); changed() }
    static func remove(_ j: EnJob) {
        list.removeAll { $0 === j }
        if list.isEmpty { gate.lock(); halted = false; gate.unlock() }      // keine Pause ohne Aufträge
        changed()
    }
    static func cancelCurrent() { list.first { $0.running }?.cancel() }
    static func cancelAll() { list.forEach { $0.cancel() } }
    static var lines: [String] {
        list.map { j in (j.cancelled ? "wird abgebrochen  " : j.running ? (paused ? "angehalten  " : "läuft  ") : "wartet  ") + j.title + (j.detail.isEmpty ? "" : "  ·  " + j.detail) }
    }
}

/// Kopieren mit copyfile(3): lässt sich auch mitten in großen Dateien und Ordnern anhalten und abbrechen.
enum EnCopy {
    private final class Context {
        let check: () -> Bool, report: (String, Int64) -> Void
        var aborted = false, failed: Int32 = 0, last = Date.distantPast
        init(_ c: @escaping () -> Bool, _ r: @escaping (String, Int64) -> Void) { check = c; report = r }
    }
    /// `to` darf noch nicht existieren. Bei Abbruch oder Fehler bleibt dort nichts Halbes zurück.
    static func copy(_ from: URL, _ to: URL, check: @escaping () -> Bool, report: @escaping (String, Int64) -> Void) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: to.path) { throw CocoaError(.fileWriteFileExists) }
        let ctx = Context(check, report)
        if check() { throw CocoaError(.userCancelled) }
        let state = copyfile_state_alloc()
        defer { copyfile_state_free(state) }
        let callback: copyfile_callback_t = { what, stage, state, src, _, raw in
            let ctx = Unmanaged<Context>.fromOpaque(raw!).takeUnretainedValue()
            if stage == COPYFILE_ERR || what == COPYFILE_RECURSE_ERROR { ctx.failed = errno; return COPYFILE_QUIT }
            if ctx.check() { ctx.aborted = true; return COPYFILE_QUIT }
            if what == COPYFILE_COPY_DATA && stage == COPYFILE_PROGRESS && Date().timeIntervalSince(ctx.last) > 0.2 {
                var n: off_t = 0
                copyfile_state_get(state, UInt32(COPYFILE_STATE_COPIED), &n)
                ctx.last = Date(); ctx.report(src.map { URL(fileURLWithPath: String(cString: $0)).lastPathComponent } ?? "", Int64(n))
            }
            return COPYFILE_CONTINUE
        }
        copyfile_state_set(state, UInt32(COPYFILE_STATE_STATUS_CB), unsafeBitCast(callback, to: UnsafeRawPointer.self))
        copyfile_state_set(state, UInt32(COPYFILE_STATE_STATUS_CTX), Unmanaged.passUnretained(ctx).toOpaque())
        let flags = copyfile_flags_t(COPYFILE_ALL | COPYFILE_RECURSIVE | COPYFILE_NOFOLLOW | COPYFILE_CLONE)
        let rc = withExtendedLifetime(ctx) { copyfile(from.path, to.path, state, flags) }
        let code = errno
        if rc != 0 || ctx.aborted || ctx.failed != 0 {
            if code != EEXIST { try? fm.removeItem(at: to) }        // unser eigenes Teilstück
            if ctx.aborted { throw CocoaError(.userCancelled) }
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(ctx.failed != 0 ? ctx.failed : code))
        }
    }
}

/// Konfliktfenster: beide Dateien nebeneinander.
enum EnConflictDialog {
    enum Choice { case replace, skip, keepBoth, cancel, newer }

    static func isNewer(_ a: URL, than b: URL) -> Bool { date(a) > date(b) }
    private static func values(_ u: URL) -> URLResourceValues? {
        var f = u; f.removeAllCachedResourceValues()
        return try? f.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey])
    }
    private static func date(_ u: URL) -> Date { values(u)?.contentModificationDate ?? .distantPast }

    /// Kurzer Vergleich in Worten, z. B. „Quelle ist neuer · gleich groß · Inhalt verschieden“.
    static func summary(_ from: URL, _ to: URL) -> String {
        let a = values(from), b = values(to)
        if a?.isDirectory == true || b?.isDirectory == true {
            return a?.isDirectory == b?.isDirectory ? "Beim Ersetzen wandert der ganze Zielordner in den Papierkorb." : "Ordner gegen Datei"
        }
        let d = date(from).timeIntervalSince(date(to)), s = a?.fileSize ?? 0, t = b?.fileSize ?? 0
        var parts = [abs(d) < 2 ? "gleich alt" : d > 0 ? "Quelle ist neuer" : "Ziel ist neuer",
                     s == t ? "gleich groß" : s > t ? "Quelle ist größer" : "Ziel ist größer"]
        if s != t { parts.append("Inhalt verschieden") }
        else if s <= 200_000_000 { parts.append(FileManager.default.contentsEqual(atPath: from.path, andPath: to.path) ? "Inhalt gleich" : "Inhalt verschieden") }
        return parts.joined(separator: " · ")
    }

    private static func column(_ head: String, _ u: URL) -> NSView {
        let v = values(u), size = v?.isDirectory == true ? "Ordner · \((try? FileManager.default.contentsOfDirectory(atPath: u.path))?.count ?? 0) Objekte"
            : ByteCountFormatter.string(fromByteCount: Int64(v?.fileSize ?? 0), countStyle: .file)
        let image = NSImageView(); image.image = NSWorkspace.shared.icon(forFile: u.path); image.imageScaling = .scaleProportionallyUpOrDown
        if ["png", "jpg", "jpeg", "gif", "heic", "tiff"].contains(u.pathExtension.lowercased()), let i = NSImage(contentsOf: u) { image.image = i }
        image.widthAnchor.constraint(equalToConstant: 80).isActive = true; image.heightAnchor.constraint(equalToConstant: 80).isActive = true
        let title = NSTextField(labelWithString: head); title.font = .boldSystemFont(ofSize: 12)
        let lines = [size, EnPane.df.string(from: date(u)), u.deletingLastPathComponent().path].map { t -> NSTextField in
            let l = NSTextField(labelWithString: t); l.font = .systemFont(ofSize: 11); l.lineBreakMode = .byTruncatingMiddle; l.toolTip = t
            l.widthAnchor.constraint(lessThanOrEqualToConstant: 200).isActive = true; return l
        }
        let s = NSStackView(views: [title, image] + lines); s.orientation = .vertical; s.spacing = 3
        s.widthAnchor.constraint(equalToConstant: 200).isActive = true
        return s
    }

    static func run(_ from: URL, _ to: URL) -> (Choice, forAll: Bool) {
        let a = NSAlert(); a.messageText = "„\(to.lastPathComponent)“ ist im Ziel schon vorhanden"
        a.informativeText = summary(from, to)
        let pair = NSStackView(views: [column("Quelle", from), column("Ziel", to)]); pair.alignment = .top; pair.spacing = 16
        pair.frame = NSRect(x: 0, y: 0, width: 416, height: 170); a.accessoryView = pair
        let choices: [(String, Choice)] = [("Beide behalten", .keepBoth), ("Ersetzen", .replace), ("Nur wenn neuer", .newer), ("Überspringen", .skip), ("Abbrechen", .cancel)]
        choices.forEach { a.addButton(withTitle: $0.0) }
        a.buttons.last?.keyEquivalent = "\u{1b}"
        a.showsSuppressionButton = true; a.suppressionButton?.title = "Für alle weiteren"
        let i = a.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
        return (choices.indices.contains(i) ? choices[i].1 : .cancel, a.suppressionButton?.state == .on)
    }
}
