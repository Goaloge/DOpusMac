import AppKit

/// ARC EXT: markierte Archive in das Zielverzeichnis entpacken; die Ausgabe erscheint wie im Original in einem
/// Fenster „Directory Opus Output“ (Screenshot des Nutzers). Mac: zip über unzip, tar-Varianten über tar.
final class OutputWin {
    static var current: OutputWin?
    var lines: [String] = []
    var running = false
    var proc: Process?
    static let x = 21, y = 11, w = 593, h = 178, rows = 20, cols = 71
    func add(_ s: String) {
        for raw in s.split(separator: "\n", omittingEmptySubsequences: false) {
            var l = String(raw).replacingOccurrences(of: "\t", with: " ")
            repeat { lines.append(String(l.prefix(OutputWin.cols))); l = String(l.dropFirst(OutputWin.cols)) } while !l.isEmpty
        }
    }
    func close() { if running { proc?.terminate() }; OutputWin.current = nil }
}

enum ArcExt {
    static func command(_ a: URL, to d: URL) -> (String, [String])? {
        let n = a.lastPathComponent.lowercased()
        if n.hasSuffix(".zip") || n.hasSuffix(".jar") { return ("/usr/bin/unzip", ["-o", a.path, "-d", d.path]) }
        if ["tar", "tgz", "tar.gz", "tar.bz2", "tbz2", "tar.xz", "txz"].contains(where: { n.hasSuffix("." + $0) }) { return ("/usr/bin/tar", ["-xvf", a.path, "-C", d.path]) }
        if n.hasSuffix(".gz") || n.hasSuffix(".bz2") { return ("/usr/bin/tar", ["-xvf", a.path, "-C", d.path]) }
        return nil
    }
    /// Synchron; ruft onLine für jede Ausgabezeile; liefert Erfolg
    static func extract(_ a: URL, to d: URL, process: ((Process) -> Void)? = nil, onLine: (String) -> Void) -> Bool {
        guard let (exe, args) = command(a, to: d) else { onLine("Kein Entpacker für '\(a.lastPathComponent)' vorhanden."); return false }
        let p = Process(); p.executableURL = URL(fileURLWithPath: exe); p.arguments = args
        let pipe = Pipe(); p.standardOutput = pipe; p.standardError = pipe
        do { try p.run() } catch { onLine(error.localizedDescription); return false }
        process?(p)
        let h = pipe.fileHandleForReading
        var buf = Data()
        while true {
            let chunk = h.availableData
            if chunk.isEmpty { break }
            buf.append(chunk)
            while let r = buf.firstIndex(of: 10) {
                onLine(String(decoding: buf[buf.startIndex..<r], as: UTF8.self)); buf.removeSubrange(buf.startIndex...r)
            }
        }
        if !buf.isEmpty { onLine(String(decoding: buf, as: UTF8.self)) }
        p.waitUntilExit()
        return p.terminationStatus == 0
    }
}

extension AppState {
    func arcExt() {
        let ns = names2()
        guard !ns.isEmpty else { opusError("Nichts ausgewählt"); return }
        let from = src.url, to = dst.url
        let w = OutputWin(); w.running = true
        w.add("Directory Opus Archive Extract (unzip/tar)"); w.add("Copyright (c) Apple Inc. – Entpacker des Systems"); w.add("")
        OutputWin.current = w
        DispatchQueue.global().async {
            for n in ns {
                DispatchQueue.main.async { w.add("Extracting from archive '\(n)':"); Dialogs.view?.needsDisplay = true }
                let ok = ArcExt.extract(from.appendingPathComponent(n), to: to, process: { w.proc = $0 }) { l in
                    DispatchQueue.main.async { w.add(" " + l); Dialogs.view?.needsDisplay = true }
                }
                DispatchQueue.main.async { w.add(ok ? "" : "Fehler beim Entpacken von '\(n)'."); w.add("") }
            }
            DispatchQueue.main.async {
                w.running = false; w.add("Fertig. (Return oder Schließgadget schließt das Fenster)")
                self.dst.read(); Dialogs.view?.needsDisplay = true
            }
        }
    }
}

extension Renderer {
    func drawOutput(_ o: OutputWin) {
        let x = OutputWin.x, y = OutputWin.y, w = OutputWin.w, h = OutputWin.h
        fill(x, y, w, h, Pen.blue)
        fill(x + 2, y + 10, w - 18, h - 18, Pen.grey)
        fill(x + 2, y + 10, w - 18, 1, Pen.black)
        text("Directory Opus Output", x + 20, y + 1, fg: Pen.black)
        fill(x + 5, y + 2, 9, 6, Pen.white)
        fill(x + 5, y + 2, 9, 1, Pen.black); fill(x + 5, y + 7, 9, 1, Pen.black); fill(x + 5, y + 2, 1, 6, Pen.black); fill(x + 13, y + 2, 1, 6, Pen.black)
        fill(x + w - 40, y, 2, 9, Pen.black); fill(x + w - 20, y, 2, 9, Pen.black)
        for (bx, bw) in [(x + w - 35, 13), (x + w - 15, 9)] {
            fill(bx, y + 2, bw, 5, Pen.white)
            fill(bx, y + 2, bw, 1, Pen.black); fill(bx, y + 6, bw, 1, Pen.black); fill(bx, y + 2, 1, 5, Pen.black); fill(bx + bw - 1, y + 2, 1, 5, Pen.black)
        }
        // Größenänderungs-Gadget unten rechts
        fill(x + w - 14, y + h - 9, 10, 7, Pen.white)
        let shown = o.lines.suffix(OutputWin.rows)
        for (i, l) in shown.enumerated() { text(l, x + 5, y + 11 + i * 8, fg: Pen.black) }
        if !o.running || true {
            let last = shown.last ?? ""
            fill(x + 5 + last.count * L.font, y + 11 + (shown.count - 1) * 8, L.font, L.font, Pen.tan)
        }
    }
}
