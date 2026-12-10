import AppKit

// Dateioperationen für Enhanced: laufen nacheinander im Hintergrund; nichts wird endgültig gelöscht.

enum EnConflict { case replace, skip, keepBoth, cancel }

struct EnResult {
    var done: [(from: URL, to: URL)] = []
    var errors: [String] = []
}

enum EnOps {
    static let queue = DispatchQueue(label: "dopusmac.enhanced.ops")

    /// Freier Name „x 2.txt“, wenn das Ziel existiert.
    static func freeName(_ url: URL) -> URL {
        let ext = url.pathExtension, base = url.deletingPathExtension().lastPathComponent, dir = url.deletingLastPathComponent()
        var u = url, n = 2
        while FileManager.default.fileExists(atPath: u.path) {
            u = dir.appendingPathComponent(ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)"); n += 1
        }
        return u
    }

    static func isInside(_ child: URL, _ parent: URL) -> Bool {
        let c = child.resolvingSymlinksInPath().standardizedFileURL.path, p = parent.resolvingSymlinksInPath().standardizedFileURL.path
        return c == p || c.hasPrefix(p + "/")
    }

    /// Kopieren oder Verschieben. `conflict` wird nur bei vorhandenem Ziel gefragt; Ersetztes geht in den Papierkorb.
    static func transfer(_ files: [URL], to dir: URL, move: Bool, onlyNewer: Bool = false, verify: Bool = false,
                         conflict: (URL, URL) -> EnConflict, progress: (Int, String) -> Void, cancelled: () -> Bool = { false },
                         copy: (URL, URL) throws -> Void = { try FileManager.default.copyItem(at: $0, to: $1) }) -> EnResult {
        let fm = FileManager.default
        var r = EnResult()
        for (i, from) in files.enumerated() {
            if cancelled() { break }
            progress(i, from.lastPathComponent)
            var to = dir.appendingPathComponent(from.lastPathComponent)
            if isInside(dir, from) { r.errors.append("\(from.lastPathComponent): Ziel liegt im Quellordner"); continue }
            var replace = false
            if fm.fileExists(atPath: to.path) {
                if isInside(to, from) && isInside(from, to) {          // selbes Objekt
                    if move { continue }
                    to = freeName(to)
                } else if onlyNewer {
                    let a = (try? from.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                    let b = (try? to.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                    if a <= b { continue }
                    replace = true
                } else {
                    switch conflict(from, to) {
                    case .replace: replace = true
                    case .skip: continue
                    case .keepBoth: to = freeName(to)
                    case .cancel: return r
                    }
                }
                if replace, isInside(from, to) { r.errors.append("\(from.lastPathComponent): Quelle liegt im Ziel"); continue }
            }
            do {
                var old: NSURL?
                if replace { try fm.trashItem(at: to, resultingItemURL: &old) }
                do {
                    if move { try fm.moveItem(at: from, to: to) } else { try copy(from, to) }
                } catch {
                    if let o = old as URL? { try? fm.moveItem(at: o, to: to) }      // altes Ziel zurückholen
                    throw error
                }
                if verify && !move && !fm.contentsEqual(atPath: from.path, andPath: to.path) { r.errors.append("\(from.lastPathComponent): Prüfung fehlgeschlagen") }
                r.done.append((from, to))
            } catch {
                if (error as? CocoaError)?.code == .userCancelled { break }
                r.errors.append("\(from.lastPathComponent): \(error.localizedDescription)")
            }
        }
        return r
    }

    static func trash(_ files: [URL]) -> EnResult {
        var r = EnResult()
        for f in files {
            var t: NSURL?
            do { try FileManager.default.trashItem(at: f, resultingItemURL: &t); if let u = t as URL? { r.done.append((f, u)) } }
            catch { r.errors.append("\(f.lastPathComponent): \(error.localizedDescription)") }
        }
        EnTrashBin.remember(r.done)
        return r
    }

    /// Verschiebungen zurücknehmen. Überschreibt nie: ist der alte Platz belegt, bleibt die Datei, wo sie ist.
    static func undo(_ done: [(from: URL, to: URL)]) -> EnResult {
        var r = EnResult()
        for (from, to) in done.reversed() {
            if FileManager.default.fileExists(atPath: from.path) { r.errors.append("\(from.lastPathComponent): alter Platz ist belegt"); continue }
            do { try FileManager.default.moveItem(at: to, to: from); r.done.append((to, from)) }
            catch { r.errors.append("\(from.lastPathComponent): \(error.localizedDescription)") }
        }
        return r
    }
}
