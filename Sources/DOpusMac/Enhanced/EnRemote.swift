import Foundation

// SFTP (über /usr/bin/sftp, nur Anmeldung mit SSH-Schlüssel) und FTP/FTPS (über /usr/bin/curl).

struct EnServer: Codable, Equatable {
    var name = "", kind = "sftp", host = "", port = 0, user = "", path = "", tls = false      // nie ein Passwort
}

struct EnRemoteItem: Equatable {
    let name: String, isDir: Bool, size: Int, date: String
}

struct EnRemoteError: LocalizedError {
    let errorDescription: String?
    init(_ s: String) { errorDescription = s }
}

struct EnRemote {
    var server: EnServer
    var password = ""
    var cancelled: () -> Bool = { false }
    /// Nur für den Selbsttest: sftp direkt mit dem lokalen Serverprogramm statt über das Netz.
    var sftpDirect: String? = nil

    /// Namen vom Server dürfen nie aus dem Zielordner herausführen oder Befehle einschleusen.
    static func safeName(_ n: String) -> Bool {
        !n.isEmpty && n != "." && n != ".." && !n.contains("/") && !n.unicodeScalars.contains { $0.value < 32 || $0.value == 127 }
    }
    static func join(_ dir: String, _ name: String) -> String { dir.isEmpty ? name : (dir.hasSuffix("/") ? dir + name : dir + "/" + name) }

    /// Zeilen im Format von `ls -l` (sftp und die üblichen FTP-Server).
    static func parseList(_ text: String) -> [EnRemoteItem] {
        let re = try! NSRegularExpression(pattern: #"^([-dl])\S*\s+\S+\s+\S+\s+\S+\s+(\d+)\s+(\w{3}\s+\d{1,2}\s+[\d:]+)\s(.+)$"#)
        return text.split(whereSeparator: { $0 == "\n" || $0 == "\r\n" || $0 == "\r" }).compactMap { sub -> EnRemoteItem? in
            let line = String(sub), r = NSRange(line.startIndex..., in: line)
            guard let m = re.firstMatch(in: line, range: r) else { return nil }
            func g(_ i: Int) -> String { String(line[Range(m.range(at: i), in: line)!]) }
            var name = g(4)
            if g(1) == "l", let a = name.range(of: " -> ") { name = String(name[..<a.lowerBound]) }
            guard safeName(name) else { return nil }
            return EnRemoteItem(name: name, isDir: g(1) == "d", size: Int(g(2)) ?? 0, date: g(3))
        }.sorted { $0.isDir != $1.isDir ? $0.isDir : $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func validate() throws {
        let bad = CharacterSet(charactersIn: " /@\"'\\").union(.controlCharacters).union(.newlines)
        guard !server.host.isEmpty, !server.host.hasPrefix("-"), server.host.rangeOfCharacter(from: bad) == nil else { throw EnRemoteError("Ungültiger Servername") }
        guard !server.user.hasPrefix("-"), server.user.rangeOfCharacter(from: bad.subtracting(CharacterSet(charactersIn: "@\\"))) == nil else { throw EnRemoteError("Ungültiger Benutzername") }
    }

    private func start(_ exe: String, _ args: [String], input: String) throws -> String {
        let p = Process(); p.executableURL = URL(fileURLWithPath: exe); p.arguments = args
        let i = Pipe(), o = Pipe(), e = Pipe(); p.standardInput = i; p.standardOutput = o; p.standardError = e
        var env = ProcessInfo.processInfo.environment; env["LC_ALL"] = "C"; p.environment = env
        try p.run()
        i.fileHandleForWriting.write(Data(input.utf8)); try? i.fileHandleForWriting.close()
        var out = Data(), err = Data()
        let group = DispatchGroup()
        DispatchQueue.global().async(group: group) { out = o.fileHandleForReading.readDataToEndOfFile() }
        DispatchQueue.global().async(group: group) { err = e.fileHandleForReading.readDataToEndOfFile() }
        while group.wait(timeout: .now() + 0.2) == .timedOut { if cancelled() { p.terminate() } }
        p.waitUntilExit()
        if cancelled() { throw EnRemoteError("Abgebrochen") }
        if p.terminationStatus != 0 {
            let text = String(decoding: err, as: UTF8.self).split(separator: "\n").filter { !$0.hasPrefix("sftp>") && !$0.hasPrefix("  ") }.suffix(4).joined(separator: "\n")
            throw EnRemoteError(text.isEmpty ? "Fehler \(p.terminationStatus)" : text)
        }
        return String(decoding: out, as: UTF8.self)
    }

    // MARK: SFTP
    static func quote(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\"" }
    private func sftp(_ commands: [String]) throws -> String {
        var args = ["-q", "-b", "-"]
        if let d = sftpDirect { args += ["-D", d, "localhost"] }
        else {
            try validate()
            args += ["-o", "BatchMode=yes", "-o", "ConnectTimeout=15"]
            if server.port > 0 { args += ["-P", String(server.port)] }
            args += ["--", server.user.isEmpty ? server.host : "\(server.user)@\(server.host)"]
        }
        return try start("/usr/bin/sftp", args, input: commands.joined(separator: "\n") + "\n")
    }

    // MARK: FTP
    private func ftpURL(_ path: String, dir: Bool) -> String {
        var allowed = CharacterSet.urlPathAllowed; allowed.remove(charactersIn: ";?#%")
        var enc = path.split(separator: "/").map { $0.addingPercentEncoding(withAllowedCharacters: allowed) ?? "" }.joined(separator: "/")
        if path.hasPrefix("/") { enc = "%2F" + enc }                      // absolut statt ab dem Anmeldeordner
        if dir && !enc.isEmpty { enc += "/" }
        return "ftp://\(server.host):\(server.port > 0 ? server.port : 21)/\(enc)"
    }
    private func curl(_ url: String, _ extra: [(String, String?)] = []) throws -> String {
        try validate()
        func q(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\"" }
        // Alles (auch das Passwort) über die Standardeingabe, damit es in keiner Prozessliste steht
        var config = ["silent", "show-error", "globoff", "connect-timeout = 15", "proto = \"=ftp\"", "url = \(q(url))"]
        if !server.user.isEmpty {
            guard !password.contains("\n"), !password.contains("\r") else { throw EnRemoteError("Ungültiges Passwort") }
            config.append("user = \(q(server.user + ":" + password))")
        }
        if server.tls { config.append("ssl-reqd") }
        config += extra.map { k, v in v.map { "\(k) = \(q($0))" } ?? k }
        return try start("/usr/bin/curl", ["-q", "-K", "-"], input: config.joined(separator: "\n") + "\n")
    }
    private var isFTP: Bool { server.kind == "ftp" }
    private func check(_ paths: String...) throws {
        if paths.contains(where: { $0.unicodeScalars.contains { $0.value < 32 || $0.value == 127 } }) { throw EnRemoteError("Name mit Steuerzeichen") }
    }

    // MARK: Grundbefehle
    func list(_ dir: String) throws -> (dir: String, items: [EnRemoteItem]) {
        try check(dir)
        if isFTP { return (dir, EnRemote.parseList(try curl(ftpURL(dir, dir: true)))) }
        let out = try sftp((dir.isEmpty ? [] : ["cd \(EnRemote.quote(dir))"]) + ["pwd", "ls -lan"])
        let pwd = out.split(separator: "\n").first { $0.hasPrefix("Remote working directory: ") }.map { String($0.dropFirst(26)) }
        return (pwd ?? dir, EnRemote.parseList(out))
    }
    func get(_ path: String, to local: URL) throws {
        try check(path, local.path)
        if isFTP { _ = try curl(ftpURL(path, dir: false), [("output", local.path)]) }
        else { _ = try sftp(["get \(EnRemote.quote(path)) \(EnRemote.quote(local.path))"]) }
    }
    func put(_ local: URL, to path: String) throws {
        try check(path, local.path)
        if isFTP { _ = try curl(ftpURL(path, dir: false), [("upload-file", local.path)]) }
        else { _ = try sftp(["put \(EnRemote.quote(local.path)) \(EnRemote.quote(path))"]) }
    }
    /// FTP-Befehle gelten ab dem Anmeldeordner (vor jedem Verzeichniswechsel).
    private func ftpCommands(_ c: [String]) throws { _ = try curl(ftpURL("", dir: true), c.map { ("quote", $0) } + [("list-only", nil), ("output", "/dev/null")]) }
    func makeDir(_ p: String) throws { try check(p); if isFTP { try ftpCommands(["MKD \(p)"]) } else { _ = try sftp(["mkdir \(EnRemote.quote(p))"]) } }
    func rename(_ a: String, _ b: String) throws { try check(a, b); if isFTP { try ftpCommands(["RNFR \(a)", "RNTO \(b)"]) } else { _ = try sftp(["rename \(EnRemote.quote(a)) \(EnRemote.quote(b))"]) } }
    func removeFile(_ p: String) throws { try check(p); if isFTP { try ftpCommands(["DELE \(p)"]) } else { _ = try sftp(["rm \(EnRemote.quote(p))"]) } }
    func removeDir(_ p: String) throws { try check(p); if isFTP { try ftpCommands(["RMD \(p)"]) } else { _ = try sftp(["rmdir \(EnRemote.quote(p))"]) } }

    // MARK: Ganze Ordner
    /// Lädt `item` aus `dir` in den lokalen Ordner. Vorhandenes bleibt: der neue Name bekommt eine Nummer.
    func download(_ item: EnRemoteItem, in dir: String, to local: URL, progress: (String) -> Void) throws {
        guard EnRemote.safeName(item.name) else { throw EnRemoteError("Unzulässiger Name vom Server") }
        let target = EnOps.freeName(local.appendingPathComponent(item.name)), path = EnRemote.join(dir, item.name)
        try tree(item, path, target, progress, depth: 0)
    }
    private func tree(_ item: EnRemoteItem, _ path: String, _ target: URL, _ progress: (String) -> Void, depth: Int) throws {
        if cancelled() { throw EnRemoteError("Abgebrochen") }
        progress(item.name)
        if !item.isDir {
            let part = target.deletingLastPathComponent().appendingPathComponent(".dopus-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: part) }
            try get(path, to: part)
            try FileManager.default.moveItem(at: part, to: target)
            return
        }
        if depth > 40 { throw EnRemoteError("Ordner zu tief verschachtelt") }
        let children = try list(path).items
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
        for c in children { try tree(c, EnRemote.join(path, c.name), target.appendingPathComponent(c.name), progress, depth: depth + 1) }
    }
    /// Lädt eine Datei oder einen Ordner hoch; in vorhandene Ordner wird hineingemischt, gleichnamige Dateien werden ersetzt.
    func upload(_ local: URL, to dir: String, progress: (String) -> Void) throws {
        if cancelled() { throw EnRemoteError("Abgebrochen") }
        let v = try local.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        if v.isSymbolicLink == true { return }                              // Verknüpfungen nicht verfolgen
        let path = EnRemote.join(dir, local.lastPathComponent)
        progress(local.lastPathComponent)
        if v.isDirectory != true { try put(local, to: path); return }
        if !(try list(dir).items.contains { $0.isDir && $0.name == local.lastPathComponent }) { try makeDir(path) }
        for c in try FileManager.default.contentsOfDirectory(at: local, includingPropertiesForKeys: nil) { try upload(c, to: path, progress: progress) }
    }
    /// Endgültig, auf dem Server gibt es keinen Papierkorb.
    func delete(_ item: EnRemoteItem, in dir: String, progress: (String) -> Void, depth: Int = 0) throws {
        if cancelled() { throw EnRemoteError("Abgebrochen") }
        guard EnRemote.safeName(item.name) else { throw EnRemoteError("Unzulässiger Name vom Server") }
        let path = EnRemote.join(dir, item.name)
        progress(item.name)
        if !item.isDir { try removeFile(path); return }
        if depth > 40 { throw EnRemoteError("Ordner zu tief verschachtelt") }
        for c in try list(path).items { try delete(c, in: path, progress: progress, depth: depth + 1) }
        try removeDir(path)
    }
}
