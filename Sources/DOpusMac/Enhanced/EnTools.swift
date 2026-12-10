import Foundation
import CryptoKit

// Logik der Werkzeuge: Mehrfach-Umbenennen, Synchronisieren, Duplikate. Ohne Oberfläche, im Selbsttest geprüft.

struct EnRenameRule {
    var find = "", replace = "", regex = false
    var template = "{name}"          // {name} {n} {date}; die Endung bleibt erhalten
    var start = 1, digits = 2
    var letterCase = 0               // 0 unverändert, 1 klein, 2 GROSS
}

struct EnRenameItem {
    let url: URL
    let newName: String
    let problem: String?             // nil = in Ordnung
    var changed: Bool { newName != url.lastPathComponent }
}

enum EnRename {
    static func preview(_ files: [URL], _ rule: EnRenameRule) -> [EnRenameItem] {
        let fm = FileManager.default
        let df = DateFormatter(); df.dateFormat = "yyyy-MM-dd"
        var bad: String?
        let re = rule.regex && !rule.find.isEmpty ? try? NSRegularExpression(pattern: rule.find) : nil
        if rule.regex && !rule.find.isEmpty && re == nil { bad = "Ungültiger Ausdruck" }
        let names = files.enumerated().map { i, u -> String in
            var isDir: ObjCBool = false
            _ = fm.fileExists(atPath: u.path, isDirectory: &isDir)
            let ext = isDir.boolValue ? "" : u.pathExtension
            var base = ext.isEmpty ? u.lastPathComponent : u.deletingPathExtension().lastPathComponent
            if let re = re { base = re.stringByReplacingMatches(in: base, range: NSRange(base.startIndex..., in: base), withTemplate: rule.replace) }
            else if !rule.find.isEmpty && !rule.regex { base = base.replacingOccurrences(of: rule.find, with: rule.replace) }
            let date = (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
            let number = String(format: "%0*d", max(1, min(9, rule.digits)), rule.start + i)
            var out = "", rest = Substring(rule.template.isEmpty ? "{name}" : rule.template)
            while !rest.isEmpty {
                if rest.hasPrefix("{name}") { out += base; rest = rest.dropFirst(6) }
                else if rest.hasPrefix("{n}") { out += number; rest = rest.dropFirst(3) }
                else if rest.hasPrefix("{date}") { out += df.string(from: date); rest = rest.dropFirst(6) }
                else { out.append(rest.removeFirst()) }
            }
            if rule.letterCase == 1 { out = out.lowercased() } else if rule.letterCase == 2 { out = out.uppercased() }
            return ext.isEmpty ? out : out + "." + ext
        }
        // Ziele dürfen sich nicht doppeln und nichts treffen, was nicht selbst umbenannt wird
        let targets = zip(files, names).map { $0.deletingLastPathComponent().appendingPathComponent($1).path.lowercased() }
        var count: [String: Int] = [:]; targets.forEach { count[$0, default: 0] += 1 }
        let moving = Set(zip(files, names).filter { $0.lastPathComponent != $1 }.map { $0.0.path.lowercased() })
        return files.indices.map { i in
            let u = files[i], n = names[i], t = u.deletingLastPathComponent().appendingPathComponent(n)
            var problem = bad
            if n.isEmpty || n == "." || n == ".." || n.contains("/") || n.hasPrefix(".") && !u.lastPathComponent.hasPrefix(".") { problem = "Ungültiger Name" }
            else if count[targets[i]]! > 1 { problem = "Name doppelt" }
            else if n.lowercased() != u.lastPathComponent.lowercased() && fm.fileExists(atPath: t.path) && !moving.contains(targets[i]) { problem = "Existiert schon" }
            return EnRenameItem(url: u, newName: n, problem: problem)
        }
    }

    /// Erst auf Zwischennamen, dann auf die Zielnamen: so geht auch Tauschen. Bei einem Fehler wird alles zurückgenommen.
    static func apply(_ items: [EnRenameItem]) -> EnResult {
        var r = EnResult()
        if let p = items.first(where: { $0.problem != nil }) { r.errors = ["\(p.url.lastPathComponent): \(p.problem!)"]; return r }
        let todo = items.filter { $0.changed }
        let temps = todo.map { $0.url.deletingLastPathComponent().appendingPathComponent(".dopus-\(UUID().uuidString)") }
        let steps = zip(todo, temps).map { (from: $0.url, to: $1) }
            + zip(todo, temps).map { (from: $1, to: $0.url.deletingLastPathComponent().appendingPathComponent($0.newName)) }
        for s in steps {
            do { try FileManager.default.moveItem(at: s.from, to: s.to); r.done.append(s) }
            catch {
                r.errors = [error.localizedDescription] + EnOps.undo(r.done).errors; r.done = []
                break
            }
        }
        return r
    }
}

enum EnSyncMode: Int { case update, both, mirror }
enum EnSyncAction: String { case toDest = "→ kopieren", toSource = "← kopieren", trash = "Im Ziel in den Papierkorb", conflict = "Konflikt (bleibt)" }

struct EnSyncItem {
    let path: String                 // relativ zu beiden Ordnern
    let action: EnSyncAction
    let reason: String
}

enum EnSync {
    private struct Entry { let isDir: Bool; let size: Int; let date: Date }

    /// Alle Einträge unterhalb von `root`; nil, wenn etwas nicht gelesen werden konnte.
    private static func scan(_ root: URL, hidden: Bool, cancelled: () -> Bool) -> [String: Entry]? {
        var failed = false, out: [String: Entry] = [:]
        let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]
        var options: FileManager.DirectoryEnumerationOptions = [.producesRelativePathURLs]
        if !hidden { options.insert(.skipsHiddenFiles) }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: root.path, isDirectory: &isDir), isDir.boolValue,
              (try? FileManager.default.contentsOfDirectory(atPath: root.path)) != nil,
              let e = FileManager.default.enumerator(at: root.resolvingSymlinksInPath(), includingPropertiesForKeys: keys, options: options, errorHandler: { _, _ in failed = true; return true }) else { return nil }
        while let u = e.nextObject() as? URL {
            if cancelled() { return nil }
            guard let v = try? u.resourceValues(forKeys: Set(keys)) else { failed = true; continue }
            let package = v.isPackage == true && v.isDirectory == true
            if package { e.skipDescendants() }
            out[u.relativePath] = Entry(isDir: v.isDirectory == true && !package && v.isSymbolicLink != true, size: v.fileSize ?? 0, date: v.contentModificationDate ?? .distantPast)
        }
        return failed ? nil : out
    }

    /// Vorschau. nil, wenn ein Ordner nicht vollständig lesbar ist (dann wird nichts angefasst) oder beide ineinander liegen.
    static func compare(_ source: URL, _ dest: URL, mode: EnSyncMode, content: Bool = false, hidden: Bool = false, cancelled: () -> Bool = { false }) -> [EnSyncItem]? {
        if EnOps.isInside(source, dest) || EnOps.isInside(dest, source) { return nil }
        guard let a = scan(source, hidden: hidden, cancelled: cancelled), let b = scan(dest, hidden: hidden, cancelled: cancelled) else { return nil }
        var out: [EnSyncItem] = [], covered: [String] = []
        for path in Set(a.keys).union(b.keys).sorted() {
            if cancelled() { return nil }
            if covered.contains(where: { path.hasPrefix($0 + "/") }) { continue }     // ganzer Ordner ist schon erfasst
            switch (a[path], b[path]) {
            case (let x?, nil):
                out.append(EnSyncItem(path: path, action: .toDest, reason: "nur in der Quelle")); if x.isDir { covered.append(path) }
            case (nil, let y?):
                if mode == .both { out.append(EnSyncItem(path: path, action: .toSource, reason: "nur im Ziel")) }
                else if mode == .mirror { out.append(EnSyncItem(path: path, action: .trash, reason: "nicht in der Quelle")) }
                if y.isDir { covered.append(path) }
            case (let x?, let y?):
                if x.isDir && y.isDir { continue }
                if x.isDir != y.isDir { out.append(EnSyncItem(path: path, action: .conflict, reason: "Ordner gegen Datei")); covered.append(path); continue }
                let age = x.date.timeIntervalSince(y.date)
                let same = x.size == y.size && (content ? FileManager.default.contentsEqual(atPath: source.appendingPathComponent(path).path, andPath: dest.appendingPathComponent(path).path) : abs(age) <= 2)
                if same { continue }
                if mode == .mirror { out.append(EnSyncItem(path: path, action: .toDest, reason: "verschieden")) }
                else if age > 2 { out.append(EnSyncItem(path: path, action: .toDest, reason: "Quelle neuer")) }
                else if age < -2 {
                    if mode == .both { out.append(EnSyncItem(path: path, action: .toSource, reason: "Ziel neuer")) }
                    else { out.append(EnSyncItem(path: path, action: .conflict, reason: "Ziel neuer")) }
                } else { out.append(EnSyncItem(path: path, action: .conflict, reason: "gleich alt, verschieden")) }
            default: break
            }
        }
        return out
    }

    /// Führt die Vorschau aus. Ersetztes und Überzähliges geht in den Papierkorb.
    static func run(_ items: [EnSyncItem], _ source: URL, _ dest: URL, progress: (Int, String) -> Void = { _, _ in }, cancelled: () -> Bool = { false }) -> EnResult {
        let fm = FileManager.default
        var r = EnResult()
        // Ist ein Ordner inzwischen weg (Laufwerk getrennt), wird nichts angefasst
        guard fm.fileExists(atPath: source.path), fm.fileExists(atPath: dest.path) else { r.errors = ["Quelle oder Ziel ist nicht mehr da"]; return r }
        for (i, it) in items.enumerated() where it.action != .conflict {
            if cancelled() { break }
            progress(i, it.path)
            let from = (it.action == .toSource ? dest : source).appendingPathComponent(it.path)
            let to = (it.action == .toSource ? source : dest).appendingPathComponent(it.path)
            do {
                if it.action == .trash {
                    // nur, wenn es in der Quelle wirklich nicht (wieder) vorhanden ist
                    if fm.fileExists(atPath: from.path) { continue }
                    var t: NSURL?; try fm.trashItem(at: to, resultingItemURL: &t); r.done.append((to, t as URL? ?? to)); continue
                }
                guard fm.fileExists(atPath: from.path) else { r.errors.append("\(it.path): Vorlage fehlt"); continue }
                try fm.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
                // erst vollständig daneben kopieren, dann tauschen: ein Abbruch lässt das alte Ziel stehen
                let tmp = to.deletingLastPathComponent().appendingPathComponent(".dopus-\(UUID().uuidString)")
                do {
                    try fm.copyItem(at: from, to: tmp)
                    if fm.fileExists(atPath: to.path) { try fm.trashItem(at: to, resultingItemURL: nil) }
                    try fm.moveItem(at: tmp, to: to)
                } catch { try? fm.removeItem(at: tmp); throw error }
                r.done.append((from, to))
            } catch { r.errors.append("\(it.path): \(error.localizedDescription)") }
        }
        return r
    }
}

enum EnDuplicates {
    static func hash(_ u: URL) -> String? {
        guard let h = try? FileHandle(forReadingFrom: u) else { return nil }
        defer { try? h.close() }
        var sha = SHA256()
        while true {
            let done: Bool? = autoreleasepool {
                guard let d = try? h.read(upToCount: 1 << 20) else { return true }
                if d.isEmpty { return true }
                sha.update(data: d); return false
            }
            if done != false { break }
        }
        return sha.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Gruppen inhaltsgleicher Dateien, größte zuerst. Leere Dateien, Verknüpfungen und Pakete zählen nicht.
    static func find(_ roots: [URL], hidden: Bool = false, cancelled: () -> Bool = { false }) -> [[URL]] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .fileResourceIdentifierKey]
        var options: FileManager.DirectoryEnumerationOptions = [.skipsPackageDescendants]
        if !hidden { options.insert(.skipsHiddenFiles) }
        var bySize: [Int: [URL]] = [:], seen = Set<String>()
        for root in roots {
            guard let e = FileManager.default.enumerator(at: root.resolvingSymlinksInPath(), includingPropertiesForKeys: keys, options: options) else { continue }
            while let u = e.nextObject() as? URL {
                if cancelled() { return [] }
                guard let v = try? u.resourceValues(forKeys: Set(keys)), v.isRegularFile == true, let s = v.fileSize, s > 0 else { continue }
                // dieselbe Datei (zweimal erreichbar oder harter Verweis) nur einmal
                if let id = v.fileResourceIdentifier, !seen.insert("\(id)").inserted { continue }
                bySize[s, default: []].append(u)
            }
        }
        var groups: [[URL]] = []
        for (_, files) in bySize.sorted(by: { $0.key > $1.key }) where files.count > 1 {
            var byHash: [String: [URL]] = [:]
            for f in files { if cancelled() { return [] }; if let h = hash(f) { byHash[h, default: []].append(f) } }
            groups += byHash.values.filter { $0.count > 1 }.map { $0.sorted { $0.path < $1.path } }.sorted { $0[0].path < $1[0].path }
        }
        return groups
    }

    /// Darf gelöscht werden? Aus jeder Gruppe muss eine Datei bleiben, die noch denselben Inhalt hat.
    static func safeToTrash(_ groups: [[URL]], marked: Set<URL>) -> [URL]? {
        var out: [URL] = []
        for g in groups {
            let doomed = g.filter { marked.contains($0) }
            if doomed.isEmpty { continue }
            guard let kept = g.first(where: { !marked.contains($0) && hash($0) != nil }), let h = hash(kept), doomed.allSatisfy({ hash($0) == h }) else { return nil }
            out += doomed
        }
        return out
    }
}
