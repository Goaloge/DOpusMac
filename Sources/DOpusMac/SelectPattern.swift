import Foundation

extension AppState {
    /// Tiny-Button S / Select (Screenshot des Nutzers, Handbuch „Select“): Anfrage „Selektions-Muster eingeben“ mit Umschalter
    /// Name / Datum / Schutzbits / Kommentar und Alle Einträge / Nur Dateien / Nur Verzeichnisse.
    func selectPattern() {
        guard let s = Dialogs.state else { return }
        var q = Requester(title: "Selektions-Muster eingeben", lines: ["Selektions-Muster eingeben"], input: "*", buttons: ["Weiter", "Abbrechen"])
        q.cyc = [["Name", "Datum", "Schutzbits", "Kommentar"], ["Alle Einträge", "Nur Dateien", "Nur Verzeichnisse"]]
        let r = Dialogs.run(s, q)
        guard r.result == 0, let pat = r.input else { return }
        let l = src
        for (i, e) in l.entries.enumerated() {
            if r.cycI[1] == 1 && e.isDir { continue }
            if r.cycI[1] == 2 && !e.isDir { continue }
            if SelectMatch.matches(pat, mode: r.cycI[0], e, l) { l.selected.insert(i) }
        }
        updateStatus()
    }
}

enum SelectMatch {
    static func matches(_ pat: String, mode: Int, _ e: Entry, _ l: Lister) -> Bool {
        switch mode {
        case 0: return fnmatch(pat.lowercased(), e.name.lowercased(), 0) == 0
        case 1: return dateMatch(pat, e.date)
        case 2: return protMatch(pat, Fmt.text("Schutzbits", e, side: 0, dir: l.url))
        default:
            let c = Fmt.text("Kommentar", e, side: 0, dir: l.url).trimmingCharacters(in: .whitespaces)
            return pat.isEmpty ? c.isEmpty : fnmatch(pat.lowercased(), c.lowercased(), 0) == 0
        }
    }

    /// Schutzbits „hsparwed“: Buchstabe = muss gesetzt sein, „-“ davor = darf nicht gesetzt sein
    static func protMatch(_ pat: String, _ bits: String) -> Bool {
        let order = Array("hsparwed"), b = Array(bits.filter { !$0.isWhitespace })
        func isSet(_ c: Character) -> Bool { guard let k = order.firstIndex(of: c), k < b.count else { return false }; return b[k] != "-" }
        var neg = false
        for c in pat.lowercased() {
            if c == "-" { neg = true; continue }
            guard order.contains(c) else { neg = false; continue }
            if isSet(c) == neg { return false }
            neg = false
        }
        return true
    }

    static func parse(_ s: String) -> (Date, Bool)? {   // (Datum, hatZeit)
        let t = s.trimmingCharacters(in: .whitespaces).lowercased()
        let cal = Calendar.current, now = Date()
        switch t {
        case "today", "heute": return (cal.startOfDay(for: now), false)
        case "yesterday", "gestern": return (cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: now))!, false)
        default: break
        }
        for f in ["dd-MMM-yy", "dd-MMM-yyyy", "dd-MMM-yy HH:mm:ss", "dd-MMM-yyyy HH:mm:ss", "HH:mm:ss"] {
            let df = DateFormatter(); df.locale = Locale(identifier: "en_US_POSIX"); df.dateFormat = f
            if let d = df.date(from: s.trimmingCharacters(in: .whitespaces)) {
                if f == "HH:mm:ss" {
                    let c = cal.dateComponents([.hour, .minute, .second], from: d)
                    return (cal.date(bySettingHour: c.hour!, minute: c.minute!, second: c.second!, of: now)!, true)
                }
                return (d, f.contains("HH"))
            }
        }
        return nil
    }

    /// Einzelnes Datum: Eintrag muss am selben Tag liegen (mit Uhrzeit: auf die Sekunde); „von > bis“: Bereich, eine Seite darf fehlen
    static func dateMatch(_ pat: String, _ d: Date) -> Bool {
        let cal = Calendar.current
        let parts = pat.components(separatedBy: ">")
        if parts.count == 2 {
            let lo = parts[0].trimmingCharacters(in: .whitespaces).isEmpty ? Date.distantPast : parse(parts[0])?.0
            let hiP = parts[1].trimmingCharacters(in: .whitespaces).isEmpty ? nil : parse(parts[1])
            guard let lo else { return false }
            let hi = hiP.map { cal.date(byAdding: .day, value: $0.1 ? 0 : 1, to: $0.0)! } ?? Date()
            return d >= lo && d <= hi
        }
        guard let (t, hasTime) = parse(pat) else { return false }
        return hasTime ? abs(d.timeIntervalSince(t)) < 1 : cal.isDate(d, inSameDayAs: t)
    }
}
