import Foundation
import ImageIO
import PDFKit
import CoreLocation
import UniformTypeIdentifiers

struct EnField: Equatable { let group: String, key: String, value: String }

struct EnTagRules {
    var year = true, month = false, camera = true, lens = false, location = true, place = false, creator = true, album = false, keywords = true
}

/// Was in Dateien geschrieben werden soll; leer = unverändert lassen.
struct EnMetaEdit {
    var title = "", author = "", keywords = "", copyright = "", date = ""      // Datum: JJJJ-MM-TT HH:MM, bei Musik auch nur JJJJ
    var album = "", genre = "", track = "", comment = ""
    var isEmpty: Bool { (title + author + keywords + copyright + date + album + genre + track + comment).trimmingCharacters(in: .whitespaces).isEmpty }
}

enum EnRemoval: Int { case location = 0, all = 1 }

/// Metadaten aller Art lesen, daraus Tags bilden, in Bilder und PDFs schreiben oder daraus entfernen.
enum EnMetadata {
    private static func fail(_ s: String) -> NSError { NSError(domain: "DOpusMac", code: 1, userInfo: [NSLocalizedDescriptionKey: s]) }

    /// Auswahl samt Ordnerinhalt (ohne Verstecktes), höchstens `limit` Dateien.
    static func expand(_ urls: [URL], limit: Int = 2000, cancelled: () -> Bool = { false }) -> [URL] {
        var out: [URL] = []
        for u in urls {
            var dir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: u.path, isDirectory: &dir) else { continue }
            if !dir.boolValue { out.append(u); continue }
            let e = FileManager.default.enumerator(at: u, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles, .skipsPackageDescendants])
            while let f = e?.nextObject() as? URL {
                if cancelled() || out.count >= limit { break }
                if (try? f.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true { out.append(f) }
            }
        }
        return Array(out.prefix(limit))
    }

    // MARK: Lesen
    private static func text(_ v: Any) -> String {
        if let a = v as? [Any] { return a.map { text($0) }.joined(separator: ", ") }
        if let d = v as? Date { return stamp.string(from: d) }
        if let d = v as? Data { return "(\(d.count) Bytes)" }
        return "\(v)"
    }
    private static let stamp: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm:ss"; return f }()
    private static func properties(_ u: URL) -> [String: Any]? {
        guard let s = CGImageSourceCreateWithURL(u as CFURL, nil), CGImageSourceGetCount(s) > 0 else { return nil }
        return CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [String: Any]
    }
    private static func isMedia(_ u: URL) -> Bool { UTType(filenameExtension: u.pathExtension)?.conforms(to: .audiovisualContent) == true }
    /// Alle Felder einer Datei: EXIF, IPTC, GPS, TIFF …, PDF-Angaben, Musik und Video, sonst Spotlight.
    static func read(_ u: URL) -> [EnField] {
        var out: [EnField] = []
        if u.pathExtension.lowercased() == "pdf", let d = PDFDocument(url: u) {
            out.append(EnField(group: "PDF", key: "Seiten", value: "\(d.pageCount)"))
            for (k, v) in d.documentAttributes ?? [:] { out.append(EnField(group: "PDF", key: "\(k)", value: text(v))) }
        } else if let a = EnAudio.read(u) {
            out = a
        } else if isMedia(u) {
            if let item = MDItemCreateWithURL(nil, u as CFURL), let d = MDItemCopyAttribute(item, kMDItemDurationSeconds) { out.append(EnField(group: "Medium", key: "Dauer (s)", value: text(d))) }
        } else if let p = properties(u) {
            for (k, v) in p {
                if let sub = v as? [String: Any] {
                    let g = k.trimmingCharacters(in: CharacterSet(charactersIn: "{}"))
                    for (k2, v2) in sub { out.append(EnField(group: g, key: k2, value: text(v2))) }
                } else { out.append(EnField(group: "Bild", key: k, value: text(v))) }
            }
        } else if let item = MDItemCreateWithURL(nil, u as CFURL), let names = MDItemCopyAttributeNames(item) as? [String] {
            for n in names where n.hasPrefix("kMDItem") && !n.hasPrefix("kMDItemFS") {
                if let v = MDItemCopyAttribute(item, n as CFString) { out.append(EnField(group: "Spotlight", key: String(n.dropFirst(7)), value: text(v))) }
            }
        }
        return out.sorted { ($0.group, $0.key) < ($1.group, $1.key) }
    }

    static func csv(_ files: [(URL, [EnField])]) -> String {
        func q(_ s: String) -> String {
            // Werte stammen aus fremden Dateien: nicht als Formel auswerten lassen
            let safe = s.first.map { "=+-@\t\r".contains($0) } == true && Double(s) == nil ? "'" + s : s
            return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        var out = "Datei;Gruppe;Feld;Wert\r\n"
        for (u, fields) in files { for f in fields { out += [u.path, f.group, f.key, f.value].map(q).joined(separator: ";") + "\r\n" } }
        return out
    }

    // MARK: Tags
    static func coordinate(_ u: URL) -> CLLocation? {
        guard let g = properties(u)?[kCGImagePropertyGPSDictionary as String] as? [String: Any],
              var la = g[kCGImagePropertyGPSLatitude as String] as? Double, var lo = g[kCGImagePropertyGPSLongitude as String] as? Double else { return nil }
        if g[kCGImagePropertyGPSLatitudeRef as String] as? String == "S" { la = -la }
        if g[kCGImagePropertyGPSLongitudeRef as String] as? String == "W" { lo = -lo }
        return CLLocation(latitude: la, longitude: lo)
    }

    static func tags(_ fields: [EnField], _ r: EnTagRules) -> [String] {
        func first(_ keys: [(String, String)]) -> String? {
            for (g, k) in keys { if let f = fields.first(where: { $0.group == g && $0.key.caseInsensitiveCompare(k) == .orderedSame }) { return f.value } }
            return nil
        }
        var out: [String] = []
        let date = first([("Exif", "DateTimeOriginal"), ("TIFF", "DateTime"), ("Medium", "creationDate"), ("PDF", "CreationDate")])
        if let d = date, d.count >= 7, Int(d.prefix(4)) != nil {
            if r.year { out.append(String(d.prefix(4))) }
            if r.month, let m = Int(d.dropFirst(5).prefix(2)), (1...12).contains(m) { out.append("\(d.prefix(4))-\(d.dropFirst(5).prefix(2))") }
        }
        if r.camera, let m = first([("TIFF", "Model"), ("Medium", "model")]) { out.append(m) }
        if r.lens, let l = first([("Exif", "LensModel")]) { out.append(l) }
        if r.location, fields.contains(where: { $0.group == "GPS" && $0.key == "Latitude" }) { out.append("Mit Ort") }
        if r.creator, let a = first([("Medium", "artist"), ("PDF", "Author"), ("TIFF", "Artist"), ("Spotlight", "Authors"), ("Medium", "author")]) { out.append(a) }
        if r.album {
            if let a = first([("Medium", "albumName")]) { out.append(a) }
            if let g = first([("Medium", "type"), ("Spotlight", "MusicalGenre")]) { out.append(g) }
        }
        if r.keywords, let k = first([("IPTC", "Keywords"), ("PDF", "Keywords"), ("Spotlight", "Keywords")]) { out += k.components(separatedBy: ",") }
        var seen = Set<String>()
        return out.map { $0.components(separatedBy: .newlines).joined(separator: " ").replacingOccurrences(of: ",", with: " ").trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0.count <= 80 && seen.insert($0.lowercased()).inserted }
    }

    /// Ortsname zu Koordinaten; sendet sie an Apples Kartendienst. Nur aus dem Hintergrund aufrufen.
    static func placeNames(_ l: CLLocation) -> [String] {
        final class Box { var names: [String] = [] }
        let box = Box(), done = DispatchSemaphore(value: 0)
        CLGeocoder().reverseGeocodeLocation(l) { p, _ in box.names = [p?.first?.locality, p?.first?.country].compactMap { $0 }; done.signal() }
        _ = done.wait(timeout: .now() + 10)
        return box.names
    }

    // MARK: Schreiben
    static let writable = ["jpg", "jpeg", "png", "tif", "tiff", "psd", "pdf"] + EnAudio.extensions
    static func canWrite(_ u: URL) -> Bool { writable.contains(u.pathExtension.lowercased()) }

    /// Schreibt über eine Zwischendatei. Ohne `copy` ersetzt das Ergebnis die Datei, das Original kommt in den Papierkorb.
    private static func replace(_ u: URL, copy: Bool, _ write: (URL) throws -> Void) throws -> URL {
        let fm = FileManager.default
        guard canWrite(u) else { throw fail("Format wird nur gelesen") }
        guard !EnArchive.contains(u) else { throw fail("Archive sind nur lesbar") }
        if (try? u.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true { throw fail("Verknüpfung wird nicht geändert") }
        let tmp = u.deletingLastPathComponent().appendingPathComponent(".dopus-\(UUID().uuidString).\(u.pathExtension)")
        defer { try? fm.removeItem(at: tmp) }
        try write(tmp)
        let tags = EnMeta.tags(u)
        if !tags.isEmpty { try? EnMeta.setTags(tags, tmp) }
        if let created = (try? fm.attributesOfItem(atPath: u.path))?[.creationDate] { try? fm.setAttributes([.creationDate: created], ofItemAtPath: tmp.path) }
        let target = copy ? EnOps.freeName(u.deletingLastPathComponent().appendingPathComponent(u.deletingPathExtension().lastPathComponent + " bearbeitet." + u.pathExtension)) : u
        if !copy { try fm.trashItem(at: u, resultingItemURL: nil) }
        try fm.moveItem(at: tmp, to: target)
        return target
    }

    /// Bilddaten bleiben unverändert (kein Neukomprimieren), nur die Metadaten werden neu geschrieben.
    private static func copyImage(_ u: URL, to out: URL, _ options: (CGImageSource) -> [CFString: Any]) throws {
        guard let src = CGImageSourceCreateWithURL(u as CFURL, nil), let type = CGImageSourceGetType(src),
              let dst = CGImageDestinationCreateWithURL(out as CFURL, type, CGImageSourceGetCount(src), nil) else { throw fail("Bild nicht lesbar") }
        var error: Unmanaged<CFError>?
        if !CGImageDestinationCopyImageSource(dst, src, options(src) as CFDictionary, &error) {
            throw fail(error?.takeRetainedValue().localizedDescription ?? "Schreiben nicht möglich")
        }
    }
    private static func pdf(_ u: URL, to out: URL, _ change: (inout [AnyHashable: Any]) -> Void) throws {
        guard let d = PDFDocument(url: u) else { throw fail("PDF nicht lesbar") }
        guard !d.isEncrypted, !d.isLocked else { throw fail("Geschützte PDF wird nicht geändert") }
        var a = d.documentAttributes ?? [:]; change(&a); d.documentAttributes = a
        guard d.write(to: out) else { throw fail("PDF nicht schreibbar") }
    }

    static func write(_ e: EnMetaEdit, to u: URL, copy: Bool) throws -> URL {
        func clean(_ s: String) -> String { s.trimmingCharacters(in: .whitespaces) }
        let title = clean(e.title), author = clean(e.author), copyright = clean(e.copyright)
        let words = e.keywords.split(separator: ",").map { clean(String($0)) }.filter { !$0.isEmpty }
        if EnAudio.extensions.contains(u.pathExtension.lowercased()) {
            var set = ["title": title, "artist": author, "albumName": clean(e.album), "type": clean(e.genre), "track": clean(e.track),
                       "comment": clean(e.comment), "copyright": copyright, "creationDate": clean(e.date)].filter { !$0.value.isEmpty }
            if let d = set["creationDate"], d.range(of: #"^\d{4}(-\d{2}-\d{2}( \d{2}:\d{2})?)?$"#, options: .regularExpression) == nil { throw fail("Datum bitte als JJJJ oder JJJJ-MM-TT") }
            if !words.isEmpty && set["comment"] == nil && set.isEmpty { set["comment"] = words.joined(separator: ", ") }
            guard !set.isEmpty else { throw fail("Kein passendes Feld für Musik und Video") }
            return try replace(u, copy: copy) { try EnAudio.write(u, to: $0, set: set) }
        }
        var date: Date?
        if !clean(e.date).isEmpty {
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm"; f.isLenient = false
            guard let d = f.date(from: clean(e.date)) else { throw fail("Datum bitte als JJJJ-MM-TT HH:MM") }
            date = d
        }
        return try replace(u, copy: copy) { out in
            if u.pathExtension.lowercased() == "pdf" {
                try pdf(u, to: out) { a in
                    if !title.isEmpty { a[PDFDocumentAttribute.titleAttribute] = title }
                    if !author.isEmpty { a[PDFDocumentAttribute.authorAttribute] = author }
                    if !words.isEmpty { a[PDFDocumentAttribute.keywordsAttribute] = words }
                    if let d = date { a[PDFDocumentAttribute.creationDateAttribute] = d }
                }
                return
            }
            guard !(title + author + copyright).isEmpty || !words.isEmpty || date != nil else { throw fail("Kein passendes Feld für Bilder") }
            try copyImage(u, to: out) { _ in
                let m = CGImageMetadataCreateMutable()
                func set(_ dict: CFString, _ key: CFString, _ value: Any) { CGImageMetadataSetValueMatchingImageProperty(m, dict, key, value as CFTypeRef) }
                if !title.isEmpty { set(kCGImagePropertyIPTCDictionary, kCGImagePropertyIPTCObjectName, title) }
                if !author.isEmpty { set(kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFArtist, author) }
                if !copyright.isEmpty { set(kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFCopyright, copyright) }
                if !words.isEmpty { set(kCGImagePropertyIPTCDictionary, kCGImagePropertyIPTCKeywords, words) }
                if let d = date {
                    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy:MM:dd HH:mm:ss"
                    set(kCGImagePropertyExifDictionary, kCGImagePropertyExifDateTimeOriginal, f.string(from: d))
                }
                return [kCGImageDestinationMetadata: m, kCGImageDestinationMergeMetadata: true]
            }
        }
    }

    static func remove(_ what: EnRemoval, from u: URL, copy: Bool) throws -> URL {
        let isPDF = u.pathExtension.lowercased() == "pdf"
        if isPDF && what == .location { throw fail("PDF hat keinen Aufnahmeort") }
        return try replace(u, copy: copy) { out in
            if EnAudio.extensions.contains(u.pathExtension.lowercased()) { try EnAudio.write(u, to: out, set: nil, removeLocation: what == .location); return }
            if isPDF { try pdf(u, to: out) { $0 = [:] }; return }
            try copyImage(u, to: out) { src in
                if what == .location {
                    return [kCGImageDestinationMetadata: CGImageSourceCopyMetadataAtIndex(src, 0, nil) ?? CGImageMetadataCreateMutable(),
                            kCGImageMetadataShouldExcludeGPS: true]
                }
                let m = CGImageMetadataCreateMutable()
                // Die Ausrichtung gehört zum Bild, sonst stünden Hochformate quer
                if let o = properties(u)?[kCGImagePropertyOrientation as String] {
                    CGImageMetadataSetValueMatchingImageProperty(m, kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFOrientation, o as CFTypeRef)
                }
                return [kCGImageDestinationMetadata: m, kCGImageMetadataShouldExcludeGPS: true, kCGImageMetadataShouldExcludeXMP: true]
            }
        }
    }
}
