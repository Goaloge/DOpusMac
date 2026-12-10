import AppKit
import ImageIO

// Stapel-Bildbearbeitung: Größe, Format und Drehung für viele Bilder auf einmal.

struct EnImageJob {
    static let formats: [(title: String, uti: String, ext: String)] = [("Wie bisher", "", ""), ("JPEG", "public.jpeg", "jpg"),
        ("PNG", "public.png", "png"), ("HEIC", "public.heic", "heic"), ("TIFF", "public.tiff", "tiff")]
    static let inputs: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "gif", "bmp", "webp", "psd", "cr2", "cr3", "nef", "arw", "dng", "raf", "orf", "rw2"]
    var format = 0, maxEdge = 0, turn = 0          // turn: Vierteldrehungen im Uhrzeigersinn
    var quality = 0.85, replace = false

    var changes: Bool { format != 0 || maxEdge > 0 || turn % 4 != 0 }
    static func handles(_ u: URL) -> Bool { inputs.contains(u.pathExtension.lowercased()) }

    /// Zielformat und Endung. Was sich nicht so zurückschreiben lässt (RAW, WebP, BMP, PSD), wird JPEG.
    func output(for u: URL) -> (uti: String, ext: String) {
        if format > 0 { return (EnImageJob.formats[format].uti, EnImageJob.formats[format].ext) }
        let e = u.pathExtension.lowercased()
        let same = ["jpg": "public.jpeg", "jpeg": "public.jpeg", "png": "public.png", "heic": "public.heic", "tif": "public.tiff", "tiff": "public.tiff", "gif": "com.compuserve.gif"]
        if let t = same[e] { return (t, u.pathExtension) }
        return ("public.jpeg", "jpg")
    }
    /// Neuer Name; ohne „ersetzen“ bekommt er den Zusatz „ bearbeitet“, vorhandene Dateien werden nie überschrieben.
    func target(for u: URL) -> URL {
        let base = u.deletingPathExtension().lastPathComponent + (replace ? "" : " bearbeitet")
        let t = u.deletingLastPathComponent().appendingPathComponent(base + "." + output(for: u).ext)
        return replace && t.path == u.path ? t : EnOps.freeName(t)
    }
    static func size(of u: URL) -> (w: Int, h: Int)? {
        guard let s = CGImageSourceCreateWithURL(u as CFURL, nil), let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any],
              let w = p[kCGImagePropertyPixelWidth] as? Int, let h = p[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return (p[kCGImagePropertyOrientation] as? Int ?? 1) > 4 ? (h, w) : (w, h)
    }
    func resultSize(_ w: Int, _ h: Int) -> (w: Int, h: Int) {
        let long = max(w, h), f = maxEdge > 0 && maxEdge < long ? Double(maxEdge) / Double(long) : 1     // nie vergrößern
        let a = max(1, Int((Double(w) * f).rounded())), b = max(1, Int((Double(h) * f).rounded()))
        return turn % 2 == 0 ? (a, b) : (b, a)
    }

    private static func rotate(_ img: CGImage, _ turn: Int) -> CGImage? {
        let w = img.width, h = img.height, side = turn % 2 == 1
        let space = img.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
        guard let c = CGContext(data: nil, width: side ? h : w, height: side ? w : h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.translateBy(x: CGFloat(c.width) / 2, y: CGFloat(c.height) / 2)
        c.rotate(by: -CGFloat(turn) * .pi / 2)
        c.draw(img, in: CGRect(x: -CGFloat(w) / 2, y: -CGFloat(h) / 2, width: CGFloat(w), height: CGFloat(h)))
        return c.makeImage()
    }
    /// JPEG kennt keine Durchsichtigkeit: auf Weiß legen, sonst wird sie schwarz.
    private static func onWhite(_ img: CGImage) -> CGImage? {
        let space = img.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
        guard let c = CGContext(data: nil, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let r = CGRect(x: 0, y: 0, width: img.width, height: img.height)
        c.setFillColor(CGColor(gray: 1, alpha: 1)); c.fill(r); c.draw(img, in: r)
        return c.makeImage()
    }

    struct Failure: Error { let text: String }
    /// Erst vollständig daneben schreiben, dann das Original (nur bei „ersetzen“) in den Papierkorb legen.
    @discardableResult func run(_ u: URL) throws -> URL {
        let fm = FileManager.default
        guard let src = CGImageSourceCreateWithURL(u as CFURL, nil), let size = EnImageJob.size(of: u) else { throw Failure(text: "kein lesbares Bild") }
        let out = output(for: u)
        let raw = ["cr2", "cr3", "nef", "arw", "dng", "raf", "orf", "rw2", "tif", "tiff"].contains(u.pathExtension.lowercased())
        if CGImageSourceGetCount(src) > 1 && (!raw || u.pathExtension.lowercased().hasPrefix("tif")) && !["heic", "heif"].contains(u.pathExtension.lowercased()) {
            throw Failure(text: "mehrere Einzelbilder, bleibt unverändert")
        }
        let long = max(size.w, size.h)
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                     kCGImageSourceThumbnailMaxPixelSize: maxEdge > 0 ? min(maxEdge, long) : long]
        let main = CGImageSourceGetPrimaryImageIndex(src)
        guard var img = CGImageSourceCreateThumbnailAtIndex(src, main, opts as CFDictionary) else { throw Failure(text: "konnte nicht gelesen werden") }
        if turn % 4 != 0 { guard let r = EnImageJob.rotate(img, turn % 4) else { throw Failure(text: "Drehen fehlgeschlagen") }; img = r }
        if out.uti == "public.jpeg" && ![.none, .noneSkipFirst, .noneSkipLast].contains(img.alphaInfo) {
            guard let f = EnImageJob.onWhite(img) else { throw Failure(text: "Umwandeln fehlgeschlagen") }; img = f
        }
        // Aufnahmedaten mitnehmen; die Ausrichtung steckt jetzt in den Pixeln
        var props = CGImageSourceCopyPropertiesAtIndex(src, main, nil) as? [CFString: Any] ?? [:]
        props[kCGImagePropertyOrientation] = 1
        props[kCGImagePropertyPixelWidth] = nil; props[kCGImagePropertyPixelHeight] = nil
        if var t = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] { t[kCGImagePropertyTIFFOrientation] = 1; props[kCGImagePropertyTIFFDictionary] = t }
        props[kCGImageDestinationLossyCompressionQuality] = quality
        let tmp = u.deletingLastPathComponent().appendingPathComponent(".dopus-\(UUID().uuidString).\(out.ext)")
        defer { try? fm.removeItem(at: tmp) }
        guard let dst = CGImageDestinationCreateWithURL(tmp as CFURL, out.uti as CFString, 1, nil) else { throw Failure(text: "Format kann hier nicht geschrieben werden") }
        CGImageDestinationAddImage(dst, img, props as CFDictionary)
        guard CGImageDestinationFinalize(dst) else { throw Failure(text: "Schreiben fehlgeschlagen") }
        let to = target(for: u)
        if replace { try fm.trashItem(at: u, resultingItemURL: nil) }
        try fm.moveItem(at: tmp, to: to)
        return to
    }
}

final class EnImageWindow: EnToolWindow, NSTextFieldDelegate {
    private let files: [URL]
    private var sizes: [(w: Int, h: Int)?] = []
    private var notes: [Int: String] = [:]
    private let format = NSPopUpButton(), turn = NSPopUpButton(), quality = NSPopUpButton()
    private let edge = NSTextField()
    private let replace = NSButton(checkboxWithTitle: "Originale ersetzen (sie kommen in den Papierkorb)", target: nil, action: nil)
    private var go: NSButton!
    private var done = false

    init(_ c: EnController, files: [URL]) {
        self.files = files
        super.init(c, title: "Bilder bearbeiten", columns: [("name", "Bild", 260), ("old", "Bisher", 110), ("new", "Ergebnis", 260), ("note", "Hinweis", 150)])
        sizes = files.map { EnImageJob.size(of: $0) }
        format.addItems(withTitles: EnImageJob.formats.map { $0.title })
        turn.addItems(withTitles: ["Nicht drehen", "90° rechts", "180°", "90° links"])
        quality.addItems(withTitles: ["Qualität hoch", "Qualität mittel", "Qualität klein"])
        for p in [format, turn, quality] { p.target = self; p.action = #selector(refresh) }
        replace.target = self; replace.action = #selector(refresh)
        edge.placeholderString = "unverändert"; edge.setAccessibilityLabel("Längste Seite in Pixeln"); edge.delegate = self
        edge.widthAnchor.constraint(equalToConstant: 100).isActive = true
        controls.addArrangedSubview(NSStackView(views: [label("Längste Seite"), edge, label("Pixel     Format"), format, quality, turn]))
        controls.addArrangedSubview(replace)
        go = button("Anwenden", #selector(run)); footer.addArrangedSubview(go)
        refresh()
    }
    private var job: EnImageJob {
        EnImageJob(format: format.indexOfSelectedItem, maxEdge: max(0, Int(edge.stringValue) ?? 0), turn: turn.indexOfSelectedItem,
                   quality: [0.9, 0.75, 0.55][max(0, quality.indexOfSelectedItem)], replace: replace.state == .on)
    }
    func controlTextDidChange(_ n: Notification) { refresh() }
    @objc private func refresh() {
        done = false; notes = [:]; table.reloadData()
        status.stringValue = "\(files.count) \(files.count == 1 ? "Bild" : "Bilder")"; go.isEnabled = job.changes && !files.isEmpty
    }
    @objc private func run() {
        let j = job, list = files
        guard j.changes, !c.busy else { status.stringValue = "Erst die laufende Aktion abwarten"; return }
        if j.replace && !confirm("\(list.count) Originale ersetzen?", "Die bisherigen Dateien kommen in den Papierkorb.", "Ersetzen") { return }
        go.isEnabled = false; c.begin()
        // Läuft auch zu Ende gemeldet, wenn das Fenster inzwischen zu ist
        DispatchQueue.global(qos: .userInitiated).async {
            var ok = 0, errors: [Int: String] = [:]
            for (i, u) in list.enumerated() {
                if self.c.cancelFlag { break }
                autoreleasepool {
                    do { try j.run(u); ok += 1 } catch { errors[i] = (error as? EnImageJob.Failure)?.text ?? error.localizedDescription }
                }
                DispatchQueue.main.async { self.status.stringValue = "\(i + 1) von \(list.count) …" }
            }
            DispatchQueue.main.async {
                self.c.end(); self.done = true; self.notes = errors
                for i in list.indices where errors[i] == nil && i < ok + errors.count { self.notes[i] = "fertig" }
                self.table.reloadData()
                let text = "\(ok) von \(list.count) bearbeitet" + (errors.isEmpty ? "" : ", \(errors.count) nicht")
                self.status.stringValue = text      // Meldung steht im Fenster, kein zusätzlicher Dialog
                EnController.all.forEach { $0.refresh() }; if !EnController.all.contains(where: { $0 === self.c }) { self.c.refresh() }
            }
        }
    }
    override func numberOfRows(in t: NSTableView) -> Int { files.count }
    override func tableView(_ t: NSTableView, viewFor col: NSTableColumn?, row: Int) -> NSView? {
        let u = files[row], s = sizes[row], j = job
        switch col!.identifier.rawValue {
        case "name": return cell(u.lastPathComponent)
        case "old": return cell(s.map { "\($0.w) × \($0.h)" } ?? "?", .secondaryLabelColor)
        case "new":
            guard j.changes, !done, let s = s else { return cell("") }
            let n = j.resultSize(s.w, s.h)
            return cell("\(n.w) × \(n.h)  \(j.output(for: u).ext.uppercased())")
        default:
            let note = notes[row] ?? ""
            return cell(note, note == "fertig" ? .secondaryLabelColor : .systemRed)
        }
    }
}
