import Foundation

/// ENCRYPT: Passwort-Verschlüsselung (AES-256-CBC, PBKDF2) über /usr/bin/openssl.
/// Datei → Datei.enc (Original bleibt); Datei.enc → Datei (entschlüsseln). Das Passwort geht über stdin, nie über die Kommandozeile.
enum Crypt {
    static func run(_ src: URL, _ dst: URL, password: String, decrypt: Bool) -> Bool {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/openssl")
        p.arguments = ["enc", decrypt ? "-d" : "-e", "-aes-256-cbc", "-pbkdf2", "-salt", "-in", src.path, "-out", dst.path, "-pass", "stdin"]
        let inPipe = Pipe(); p.standardInput = inPipe; p.standardError = FileHandle.nullDevice; p.standardOutput = FileHandle.nullDevice
        do { try p.run() } catch { return false }
        inPipe.fileHandleForWriting.write(Data((password + "\n").utf8)); try? inPipe.fileHandleForWriting.close()
        p.waitUntilExit()
        if p.terminationStatus != 0 { try? FileManager.default.removeItem(at: dst); return false }
        return true
    }
}

extension AppState {
    func encrypt() {
        let ns = names2().filter { n in var d: ObjCBool = false; return FileManager.default.fileExists(atPath: src.url.appendingPathComponent(n).path, isDirectory: &d) && !d.boolValue }
        guard !ns.isEmpty else { opusError("Nichts ausgewählt"); return }
        guard let pw = Dialogs.password(), !pw.isEmpty else { return }
        var ok = 0
        for n in ns {
            let u = src.url.appendingPathComponent(n)
            let dec = n.hasSuffix(".enc")
            let dst = dec ? src.url.appendingPathComponent(String(n.dropLast(4))) : src.url.appendingPathComponent(n + ".enc")
            if FileManager.default.fileExists(atPath: dst.path) { opusError("\(dst.lastPathComponent) existiert bereits"); continue }
            if Crypt.run(u, dst, password: pw, decrypt: dec) { ok += 1 } else { opusError(dec ? "Entschlüsseln von \(n) fehlgeschlagen (falsches Passwort?)" : "Verschlüsseln von \(n) fehlgeschlagen") }
        }
        src.read()
        if ok > 0 { status = "\(ok) Datei(en) \(ns[0].hasSuffix(".enc") ? "entschlüsselt" : "verschlüsselt")" }
    }
}

extension Dialogs {
    static func password() -> String? {
        guard let s = state else { return nil }
        var q = Requester(lines: ["Passwort eingeben"], input: "", buttons: ["Weiter", "Abbrechen"])
        q.secret = true
        let r = run(s, q)
        return r.result == 0 ? r.input : nil
    }
}
