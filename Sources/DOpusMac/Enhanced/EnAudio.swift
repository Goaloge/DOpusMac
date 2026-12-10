import Foundation
import AVFoundation

/// Musik- und Videoangaben schreiben: MP3 (ID3), FLAC (Vorbis-Kommentare), WAV und AIFF (Blöcke und ID3), M4A/MP4/MOV (ohne neu zu kodieren).
/// Felder heißen überall gleich, damit Anzeige und Tags nicht vom Format abhängen.
enum EnAudio {
    static let extensions = ["mp3", "flac", "wav", "aif", "aiff", "aifc", "m4a", "m4b", "mp4", "m4v", "mov"]
    private static func fail(_ s: String) -> NSError { NSError(domain: "DOpusMac", code: 1, userInfo: [NSLocalizedDescriptionKey: s]) }

    /// Feldname → ID3-Rahmen, Vorbis-Schlüssel
    private static let keys: [(name: String, id3: String, vorbis: String)] = [
        ("title", "TIT2", "TITLE"), ("artist", "TPE1", "ARTIST"), ("albumName", "TALB", "ALBUM"), ("type", "TCON", "GENRE"),
        ("creationDate", "TYER", "DATE"), ("track", "TRCK", "TRACKNUMBER"), ("comment", "COMM", "COMMENT"), ("copyright", "TCOP", "COPYRIGHT")]

    // MARK: ID3
    private struct Frame { let id: String; let flags: [UInt8]; let body: [UInt8] }
    private struct ID3 { var version: UInt8 = 3; var frames: [Frame] = []; var length = 0 }

    private static func int(_ b: ArraySlice<UInt8>, bits: Int) -> Int { b.reduce(0) { $0 << bits | Int($1) } }
    private static func bytes(_ n: Int, bits: Int) -> [UInt8] { (0..<4).map { UInt8((n >> (bits * (3 - $0))) & ((1 << bits) - 1)) } }

    private static func id3(_ d: [UInt8]) throws -> ID3 {
        var t = ID3()
        guard d.count > 10, Array(d[0..<3]) == Array("ID3".utf8) else { return t }
        let flags = d[5], size = int(d[6..<10], bits: 7)
        t.version = d[3]; t.length = 10 + size + (flags & 0x10 != 0 ? 10 : 0)
        guard t.version == 3 || t.version == 4, flags & 0x80 == 0, t.length <= d.count else { throw fail("Diese ID3-Variante wird nicht geändert") }
        var p = 10
        if flags & 0x40 != 0 { p += t.version == 4 ? int(d[p..<p + 4], bits: 7) : int(d[p..<p + 4], bits: 8) + 4 }
        while p + 10 <= 10 + size, d[p] != 0 {
            let n = int(d[p + 4..<p + 8], bits: t.version == 4 ? 7 : 8)
            guard n >= 0, p + 10 + n <= 10 + size, let id = String(bytes: d[p..<p + 4], encoding: .isoLatin1) else { throw fail("ID3-Angaben sind beschädigt") }
            t.frames.append(Frame(id: id, flags: [d[p + 8], d[p + 9]], body: Array(d[p + 10..<p + 10 + n])))
            p += 10 + n
        }
        return t
    }
    private static func decode(_ b: [UInt8], _ encoding: UInt8) -> String {
        let e: String.Encoding = encoding == 0 ? .isoLatin1 : encoding == 1 ? .utf16 : encoding == 2 ? .utf16BigEndian : .utf8
        return (String(bytes: b, encoding: e) ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "\0\u{FEFF}"))
    }
    private static func value(_ f: Frame) -> String {
        guard f.body.count > 1 else { return "" }
        let enc = f.body[0]
        if f.id != "COMM" { return decode(Array(f.body.dropFirst()), enc) }
        guard f.body.count > 4 else { return "" }                    // Sprache, Kurzbeschreibung, Text
        let rest = Array(f.body.dropFirst(4)), step = enc == 1 || enc == 2 ? 2 : 1
        var i = 0
        while i + step <= rest.count, !rest[i..<i + step].allSatisfy({ $0 == 0 }) { i += step }
        return decode(Array(rest.dropFirst(i + step)), enc)
    }
    private static func frame(_ id: String, _ text: String, version: UInt8) -> Frame {
        let enc: UInt8 = version == 4 ? 3 : 1
        func code(_ s: String) -> [UInt8] { version == 4 ? Array(s.utf8) : [0xFF, 0xFE] + Array(s.data(using: .utf16LittleEndian)!) }
        let zero: [UInt8] = version == 4 ? [0] : [0, 0]
        if id == "COMM" { return Frame(id: id, flags: [0, 0], body: [enc] + Array("deu".utf8) + code("") + zero + code(text)) }
        return Frame(id: id, flags: [0, 0], body: [enc] + code(text))
    }
    private static func v1(_ d: [UInt8]) -> [String: String]? {
        guard d.count >= 128, Array(d[d.count - 128..<d.count - 125]) == Array("TAG".utf8) else { return nil }
        let t = Array(d.suffix(128))
        func s(_ r: Range<Int>) -> String { decode(Array(t[r].prefix { $0 != 0 }), 0).trimmingCharacters(in: .whitespaces) }
        return ["title": s(3..<33), "artist": s(33..<63), "albumName": s(63..<93), "creationDate": s(93..<97), "comment": s(97..<125)].filter { !$0.value.isEmpty }
    }
    private static func mp3(_ d: [UInt8]) throws -> [String: String] {
        var out = v1(d) ?? [:]
        for f in try id3(d).frames {
            let id = f.id == "TDRC" ? "TYER" : f.id
            if let k = keys.first(where: { $0.id3 == id }), !value(f).isEmpty { out[k.name] = value(f) }
        }
        return out
    }
    /// `set`: neue Werte; nil = alle Angaben entfernen.
    private static func mp3(_ d: [UInt8], set: [String: String]?) throws -> [UInt8] {
        var tag = try id3(d)
        var audio = Array(d[tag.length...])
        let old = v1(d)
        if old != nil { audio.removeLast(min(128, audio.count)) }
        guard let new = set else { return audio }
        var values = new
        // Was nur im alten Anhang (ID3v1) steht, mitnehmen
        let have = try mp3(Array(d[0..<tag.length]) + [0])
        for (k, v) in old ?? [:] where have[k] == nil && values[k] == nil { values[k] = v }
        for (name, v) in values.sorted(by: { $0.key < $1.key }) {
            guard let k = keys.first(where: { $0.name == name }) else { continue }
            let id = k.id3 == "TYER" && tag.version == 4 ? "TDRC" : k.id3
            tag.frames.removeAll { $0.id == id || (k.id3 == "TYER" && ($0.id == "TYER" || $0.id == "TDRC")) }
            tag.frames.append(frame(id, v, version: tag.version))
        }
        var body: [UInt8] = []
        for f in tag.frames { body += Array(f.id.utf8) + bytes(f.body.count, bits: tag.version == 4 ? 7 : 8) + f.flags + f.body }
        return Array("ID3".utf8) + [tag.version, 0, 0] + bytes(body.count, bits: 7) + body + audio
    }

    // MARK: FLAC
    private static func flacBlocks(_ d: [UInt8]) throws -> (blocks: [(type: UInt8, body: [UInt8])], audio: Int) {
        guard d.count > 8, Array(d[0..<4]) == Array("fLaC".utf8) else { throw fail("Keine reine FLAC-Datei") }
        var p = 4, out: [(UInt8, [UInt8])] = []
        while true {
            guard p + 4 <= d.count else { throw fail("FLAC ist beschädigt") }
            let n = int(d[p + 1..<p + 4], bits: 8), head = d[p]
            guard p + 4 + n <= d.count else { throw fail("FLAC ist beschädigt") }
            out.append((head & 0x7F, Array(d[p + 4..<p + 4 + n]))); p += 4 + n
            if head & 0x80 != 0 { return (out, p) }
        }
    }
    private static func comments(_ b: [UInt8]) -> (vendor: [UInt8], entries: [String]) {
        var p = 0
        func chunk() -> [UInt8]? {
            guard p + 4 <= b.count else { return nil }
            let n = int(b[p..<p + 4].reversed()[...], bits: 8); p += 4
            guard n >= 0, p + n <= b.count else { return nil }
            defer { p += n }
            return Array(b[p..<p + n])
        }
        let vendor = chunk() ?? []
        var out: [String] = []
        if p + 4 <= b.count {
            let count = int(b[p..<p + 4].reversed()[...], bits: 8); p += 4
            for _ in 0..<min(count, 10000) { guard let c = chunk() else { break }; out.append(String(decoding: c, as: UTF8.self)) }
        }
        return (vendor, out)
    }
    private static func flac(_ d: [UInt8]) throws -> [String: String] {
        var out: [String: String] = [:]
        for b in try flacBlocks(d).blocks where b.type == 4 {
            for e in comments(b.body).entries {
                guard let eq = e.firstIndex(of: "=") else { continue }
                let key = e[..<eq].uppercased(), name = keys.first { $0.vorbis == key }?.name ?? key.lowercased()
                let v = String(e[e.index(after: eq)...])
                out[name] = out[name].map { $0 + ", " + v } ?? v
            }
        }
        return out
    }
    private static func flac(_ d: [UInt8], set: [String: String]?) throws -> [UInt8] {
        var (blocks, audio) = try flacBlocks(d)
        if let new = set {
            let old = blocks.first { $0.type == 4 }.map { comments($0.body) } ?? (Array("DOpusMac".utf8), [])
            let replaced = Set(new.keys.compactMap { n in keys.first { $0.name == n }?.vorbis })
            var entries = old.1.filter { e in !replaced.contains(String(e.prefix { $0 != "=" }).uppercased()) }
            for (name, v) in new.sorted(by: { $0.key < $1.key }) { if let k = keys.first(where: { $0.name == name }) { entries.append(k.vorbis + "=" + v) } }
            func le(_ n: Int) -> [UInt8] { bytes(n, bits: 8).reversed() }
            var body = le(old.0.count) + old.0 + le(entries.count)
            for e in entries { body += le(e.utf8.count) + Array(e.utf8) }
            blocks.removeAll { $0.type == 4 }; blocks.insert((4, body), at: min(1, blocks.count))
        } else { blocks.removeAll { $0.type == 4 || $0.type == 6 } }        // auch das Titelbild
        var out = Array("fLaC".utf8)
        for (i, b) in blocks.enumerated() {
            guard b.body.count < 1 << 24 else { throw fail("Angaben zu groß für FLAC") }
            out += [b.type | (i == blocks.count - 1 ? 0x80 : 0)] + bytes(b.body.count, bits: 8).dropFirst() + b.body
        }
        return out + d[audio...]
    }

    // MARK: WAV und AIFF
    private typealias Chunk = (id: String, body: [UInt8])
    /// WAV zählt Längen mit dem niedrigsten Byte zuerst, AIFF umgekehrt.
    private static let info = ["title": "INAM", "artist": "IART", "albumName": "IPRD", "type": "IGNR", "creationDate": "ICRD", "track": "ITRK", "comment": "ICMT", "copyright": "ICOP"]
    private static let aiffText = ["title": "NAME", "artist": "AUTH", "copyright": "(c) ", "comment": "ANNO"]

    private static func chunks(_ d: [UInt8], from: Int, to: Int, little: Bool) throws -> [Chunk] {
        var p = from, out: [Chunk] = []
        while p + 8 <= to {
            let id = String(bytes: d[p..<p + 4], encoding: .isoLatin1) ?? "????"
            let n = little ? int(d[p + 4..<p + 8].reversed()[...], bits: 8) : int(d[p + 4..<p + 8], bits: 8)
            guard p + 8 + n <= to else { throw fail("Datei ist beschädigt oder zu groß (RF64)") }
            out.append((id, Array(d[p + 8..<p + 8 + n]))); p += 8 + n + (n & 1)
        }
        return out
    }
    private static func pack(_ c: [Chunk], little: Bool) -> [UInt8] {
        var out: [UInt8] = []
        for x in c {
            let n = bytes(x.body.count, bits: 8)
            out += Array(x.id.data(using: .isoLatin1)!) + (little ? n.reversed() : n) + x.body
            if x.body.count & 1 == 1 { out.append(0) }
        }
        return out
    }
    private static func container(_ d: [UInt8]) throws -> (little: Bool, head: [UInt8], chunks: [Chunk]) {
        guard d.count >= 12 else { throw fail("Datei zu kurz") }
        let magic = String(decoding: d[0..<4], as: UTF8.self), kind = String(decoding: d[8..<12], as: UTF8.self)
        let little = magic == "RIFF" && kind == "WAVE"
        guard little || (magic == "FORM" && (kind == "AIFF" || kind == "AIFC")) else { throw fail("Keine WAV- oder AIFF-Datei") }
        return (little, Array(d[8..<12]), try chunks(d, from: 12, to: d.count, little: little))
    }
    private static func isID3(_ c: Chunk) -> Bool { c.id.lowercased() == "id3 " }
    private static func isInfo(_ c: Chunk) -> Bool { c.id == "LIST" && c.body.starts(with: Array("INFO".utf8)) }
    private static func string(_ b: [UInt8]) -> String {
        let b = Array(b.prefix { $0 != 0 })
        return String(bytes: b, encoding: .utf8) ?? String(bytes: b, encoding: .isoLatin1) ?? ""
    }
    private static func wave(_ d: [UInt8]) throws -> [String: String] {
        let c = try container(d)
        var out: [String: String] = [:]
        for x in c.chunks {
            if c.little && isInfo(x) {
                for e in try chunks(x.body, from: 4, to: x.body.count, little: true) {
                    if let name = info.first(where: { $0.value == e.id })?.key, !string(e.body).isEmpty { out[name] = string(e.body) }
                }
            } else if !c.little, let name = aiffText.first(where: { $0.value == x.id })?.key, !string(x.body).isEmpty { out[name] = string(x.body) }
        }
        // ID3 gilt vor den einfachen Blöcken, es kann mehr Zeichen
        for x in c.chunks where isID3(x) { out.merge(try mp3(x.body)) { $1 } }
        return out
    }
    private static func wave(_ d: [UInt8], set: [String: String]?) throws -> [UInt8] {
        var c = try container(d)
        if let new = set {
            var all = try wave(d); all.merge(new) { $1 }
            // ID3 (liest z. B. Musik) und daneben die formateigenen Blöcke
            let old = c.chunks.first(where: isID3)?.body ?? []
            let tag: Chunk = (c.little ? "id3 " : "ID3 ", try mp3(old, set: all))
            c.chunks.removeAll(where: isID3)
            if c.little {
                var entries = try c.chunks.filter(isInfo).flatMap { try chunks($0.body, from: 4, to: $0.body.count, little: true) }
                for (name, id) in info.sorted(by: { $0.key < $1.key }) where all[name] != nil {
                    entries.removeAll { $0.id == id }; entries.append((id, Array(all[name]!.utf8) + [0]))
                }
                c.chunks.removeAll(where: isInfo)
                c.chunks.append(("LIST", Array("INFO".utf8) + pack(entries, little: true)))
            } else {
                for (name, id) in aiffText.sorted(by: { $0.key < $1.key }) where new[name] != nil {
                    c.chunks.removeAll { $0.id == id }; c.chunks.append((id, Array(new[name]!.utf8)))
                }
            }
            c.chunks.append(tag)
        } else {
            let drop = c.little ? ["bext", "iXML", "_PMX"] : ["NAME", "AUTH", "(c) ", "ANNO"]
            c.chunks.removeAll { isID3($0) || (c.little && isInfo($0)) || drop.contains($0.id) }
        }
        let body = c.head + pack(c.chunks, little: c.little)
        guard body.count < Int(UInt32.max) else { throw fail("Datei zu groß") }
        let n = bytes(body.count, bits: 8)
        return Array((c.little ? "RIFF" : "FORM").utf8) + (c.little ? n.reversed() : n) + body
    }

    // MARK: M4A, MP4, MOV
    private final class Box<T> { var value: Result<T, Error>?; }
    private static func wait<T>(_ work: @escaping () async throws -> T) throws -> T {
        let box = Box<T>(), done = DispatchSemaphore(value: 0)
        Task.detached { do { box.value = .success(try await work()) } catch { box.value = .failure(error) }; done.signal() }
        done.wait()
        return try box.value!.get()
    }
    private static func name(of m: AVMetadataItem) -> String? {
        let id = m.identifier?.rawValue ?? ""
        switch id {
        case AVMetadataIdentifier.iTunesMetadataUserGenre.rawValue, AVMetadataIdentifier.iTunesMetadataPredefinedGenre.rawValue, AVMetadataIdentifier.quickTimeMetadataGenre.rawValue: return "type"
        case AVMetadataIdentifier.iTunesMetadataReleaseDate.rawValue: return "creationDate"
        case AVMetadataIdentifier.iTunesMetadataTrackNumber.rawValue: return "track"
        case AVMetadataIdentifier.iTunesMetadataUserComment.rawValue, AVMetadataIdentifier.quickTimeMetadataComment.rawValue: return "comment"
        case AVMetadataIdentifier.iTunesMetadataCopyright.rawValue: return "copyright"
        default: return m.commonKey == .commonKeyCopyrights ? "copyright" : m.commonKey?.rawValue
        }
    }
    private static func isLocation(_ m: AVMetadataItem) -> Bool {
        m.commonKey == .commonKeyLocation || (m.identifier?.rawValue.lowercased().contains("location") ?? false) || (m.identifier?.rawValue.hasSuffix("%A9xyz") ?? false)
    }
    private static func movie(_ u: URL) throws -> [EnField] {
        try wait {
            let asset = AVURLAsset(url: u)
            var out: [EnField] = []
            let d = try await asset.load(.duration)
            if d.seconds.isFinite { out.append(EnField(group: "Medium", key: "Dauer (s)", value: String(format: "%.1f", d.seconds))) }
            for m in try await asset.load(.metadata) {
                let key = isLocation(m) ? "location" : name(of: m) ?? m.identifier?.rawValue ?? ""
                var v = try? await m.load(.stringValue)
                if key == "track", let b = try? await m.load(.dataValue), b.count >= 4 { v = "\(Int(b[2]) << 8 | Int(b[3]))" }
                if let v = v, !v.isEmpty, !key.isEmpty { out.append(EnField(group: "Medium", key: key, value: v)) }
            }
            return out
        }
    }
    private static func movie(_ u: URL, to out: URL, set: [String: String]?, removeLocation: Bool) throws {
        let types: [String: AVFileType] = ["m4a": .m4a, "m4b": .m4a, "mp4": .mp4, "m4v": .m4v, "mov": .mov]
        let quickTime = u.pathExtension.lowercased() == "mov"
        try wait {
            let asset = AVURLAsset(url: u)
            guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough),
                  let type = types[u.pathExtension.lowercased()] else { throw fail("Format nicht schreibbar") }
            var items: [AVMetadataItem] = []
            if set != nil || removeLocation {
                items = try await asset.load(.metadata)
                if removeLocation { items.removeAll { isLocation($0) } }
                let new = set ?? [:]
                items.removeAll { name(of: $0).map { new[$0] != nil } ?? false }
                for (key, value) in new {
                    let id: [String: (AVMetadataIdentifier, AVMetadataIdentifier)] = [
                        "title": (.iTunesMetadataSongName, .quickTimeMetadataTitle), "artist": (.iTunesMetadataArtist, .quickTimeMetadataArtist),
                        "albumName": (.iTunesMetadataAlbum, .quickTimeMetadataAlbum), "type": (.iTunesMetadataUserGenre, .quickTimeMetadataGenre),
                        "creationDate": (.iTunesMetadataReleaseDate, .quickTimeMetadataCreationDate), "comment": (.iTunesMetadataUserComment, .quickTimeMetadataComment),
                        "copyright": (.iTunesMetadataCopyright, .quickTimeMetadataCopyright), "track": (.iTunesMetadataTrackNumber, .iTunesMetadataTrackNumber)]
                    guard let pair = id[key], !(quickTime && key == "track") else { continue }
                    let m = AVMutableMetadataItem(); m.identifier = quickTime ? pair.1 : pair.0
                    if key == "track" {
                        guard let n = UInt16(value.prefix { $0 != "/" }) else { throw fail("Titelnummer bitte als Zahl") }
                        m.value = Data([0, 0, UInt8(n >> 8), UInt8(n & 255), 0, 0, 0, 0]) as NSData
                        m.dataType = kCMMetadataBaseDataType_RawData as String
                    } else { m.value = value as NSString }
                    items.append(m)
                }
            }
            export.metadata = items
            // Leere Liste heißt für AVFoundation „übernehmen“; der Filter hält dann auch die alten Angaben zurück
            if set == nil && !removeLocation { export.metadata = []; export.metadataItemFilter = .forSharing(); export.metadata = [AVMutableMetadataItem()] }
            if removeLocation { export.metadataItemFilter = .forSharing() }
            try await export.export(to: out, as: type)
        }
    }

    // MARK: gemeinsam
    private static let own: [String: (read: ([UInt8]) throws -> [String: String], write: ([UInt8], [String: String]?) throws -> [UInt8])] = [
        "mp3": (mp3, mp3(_:set:)), "flac": (flac, flac(_:set:)), "wav": (wave, wave(_:set:)),
        "aif": (wave, wave(_:set:)), "aiff": (wave, wave(_:set:)), "aifc": (wave, wave(_:set:))]

    static func read(_ u: URL) -> [EnField]? {
        let ext = u.pathExtension.lowercased()
        guard let format = own[ext] else { return extensions.contains(ext) ? try? movie(u) : nil }
        guard let d = try? Data(contentsOf: u, options: .mappedIfSafe), let values = try? format.read([UInt8](d)) else { return nil }
        var out = values.map { EnField(group: "Medium", key: $0.key, value: $0.value) }
        if let f = try? AVAudioFile(forReading: u), f.fileFormat.sampleRate > 0 {
            out.append(EnField(group: "Medium", key: "Dauer (s)", value: String(format: "%.1f", Double(f.length) / f.fileFormat.sampleRate)))
        }
        return out
    }
    /// Schreibt eine geänderte Fassung nach `out`. `set` nil = alles entfernen.
    static func write(_ u: URL, to out: URL, set: [String: String]?, removeLocation: Bool = false) throws {
        if let format = own[u.pathExtension.lowercased()] {
            if removeLocation { throw fail("Hat keinen Aufnahmeort") }
            try Data(format.write([UInt8](try Data(contentsOf: u)), set)).write(to: out)
        } else {
            try movie(u, to: out, set: set, removeLocation: removeLocation)
        }
    }
}
