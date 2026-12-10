import AppKit

// Tastenkürzel als Text („cmd+shift+r“, „f5“), das Enhanced-Menü und Skripte.

enum EnKeys {
    private static let named: [String: String] = ["up": "\u{F700}", "down": "\u{F701}", "left": "\u{F702}", "right": "\u{F703}",
        "delete": "\u{8}", "return": "\r", "space": " ", "esc": "\u{1b}", "tab": "\t", "plus": "+"]
    /// nil = kein gültiges Kürzel. Ohne Befehlstaste oder Ctrl sind nur F-Tasten erlaubt, damit Tippen nichts auslöst.
    static func parse(_ text: String) -> (key: String, mods: NSEvent.ModifierFlags)? {
        let parts = text.lowercased().replacingOccurrences(of: " ", with: "").split(separator: "+", omittingEmptySubsequences: false).map(String.init)
        guard let last = parts.last, !last.isEmpty else { return nil }
        var mods: NSEvent.ModifierFlags = []
        for p in parts.dropLast() {
            switch p {
            case "cmd": mods.insert(.command)
            case "shift": mods.insert(.shift)
            case "alt", "option": mods.insert(.option)
            case "ctrl": mods.insert(.control)
            default: return nil
            }
        }
        let key: String, function: Bool
        if last.count > 1, last.hasPrefix("f"), let n = Int(last.dropFirst()), (1...19).contains(n) { key = String(UnicodeScalar(0xF703 + n)!); function = true }
        else if let k = named[last] { key = k; function = false }
        else if last.count == 1 { key = last; function = false }
        else { return nil }
        return function || mods.contains(.command) || mods.contains(.control) ? (key, mods) : nil
    }
    static func text(_ key: String, _ mods: NSEvent.ModifierFlags) -> String {
        if key.isEmpty { return "" }
        var out: [String] = []
        for (f, n) in [(NSEvent.ModifierFlags.control, "ctrl"), (.option, "alt"), (.shift, "shift"), (.command, "cmd")] where mods.contains(f) { out.append(n) }
        let u = key.unicodeScalars.first!.value
        if (0xF704...0xF716).contains(u) { out.append("f\(u - 0xF703)") }
        else { out.append(named.first { $0.value == key }?.key ?? key) }
        return out.joined(separator: "+")
    }
}

struct EnShortcut {
    let title: String, command: String, standard: String
}

extension EnController {
    /// Alles, dem man eine Taste geben kann.
    static func shortcuts(_ s: EnSettings) -> [EnShortcut] {
        menuEntries.map { EnShortcut(title: $0.0, command: $0.1, standard: EnKeys.text($0.2, $0.3)) }
            + s.userMenu.filter { $0.icon != "-" }.map { EnShortcut(title: $0.title, command: $0.command, standard: "") }
            + s.scripts.keys.sorted().map { EnShortcut(title: "Skript: \($0)", command: scriptCommand($0), standard: "") }
    }
    static func scriptCommand(_ name: String) -> String { "Script NAME=\"\(name)\"" }
    static func key(for e: EnShortcut, _ s: EnSettings) -> String { s.keys[e.command] ?? e.standard }

    /// Menü „Enhanced“ aus den Einstellungen neu aufbauen.
    static func fill(_ m: NSMenu, _ s: EnSettings) {
        m.removeAllItems()
        m.addItem(NSMenuItem(title: "Enhanced-Fenster öffnen", action: #selector(AppDelegate.openEnhanced), keyEquivalent: "e"))
        m.addItem(.separator())
        var used = Set<String>()
        func item(_ title: String, _ cmd: String, _ shortcut: String) -> NSMenuItem {
            // eine Taste gehört nur einem Eintrag; eigene Belegungen gehen vor
            let p = EnKeys.parse(shortcut), id = p.map { EnKeys.text($0.key, $0.mods) } ?? ""
            let free = p != nil && used.insert(id).inserted
            let i = NSMenuItem(title: title, action: #selector(AppDelegate.enhancedCommand(_:)), keyEquivalent: free ? p!.key : "")
            if free { i.keyEquivalentModifierMask = p!.mods }
            i.representedObject = cmd; return i
        }
        let all = shortcuts(s)
        var built: [String: NSMenuItem] = [:]
        for e in all.filter({ s.keys[$0.command] != nil }) + all.filter({ s.keys[$0.command] == nil }) where built[e.command] == nil {
            built[e.command] = item(e.title, e.command, key(for: e, s))
        }
        for e in menuEntries { if let i = built[e.1] { m.addItem(i) } }
        func submenu(_ title: String, _ commands: [(String, String)]) {
            if commands.isEmpty { return }
            let root = NSMenuItem(title: title, action: nil, keyEquivalent: ""), sub = NSMenu(title: title)
            for (t, cmd) in commands {
                if t == "-" { sub.addItem(.separator()); continue }
                // schon vergebener Befehl: zweiter Eintrag ohne Taste
                if let i = built[cmd], i.menu == nil, i.title == t { sub.addItem(i) } else { sub.addItem(item(t, cmd, "")) }
            }
            root.submenu = sub; m.addItem(.separator()); m.addItem(root)
        }
        submenu("Eigene", s.userMenu.map { $0.icon == "-" ? ("-", "") : ($0.title, $0.command) })
        submenu("Skripte", s.scripts.keys.sorted().map { ("Skript: \($0)", scriptCommand($0)) })
    }

    /// Befehle, die eigene Shell-Zeilen ausführen (für die Warnung beim Import).
    static func shellEntries(_ s: EnSettings) -> [String] {
        let runs = (s.buttons + s.contextMenu + s.userMenu).filter { ["Run", "Script", "Shortcut"].contains(EnCommand($0.command)?.name ?? "") }
        return runs.map { "\($0.title): \($0.command)" } + s.scripts.keys.sorted().map { "Skript \($0): \(s.scripts[$0]!.prefix(200))" }
    }

    /// Shell-Text eines Skripts: $@ sind die markierten Dateien, $SOURCE und $DEST die beiden Ordner.
    static func scriptText(_ body: String, source: String, dest: String) -> String {
        "export SOURCE=\(EnCommand.shellQuote(source)) DEST=\(EnCommand.shellQuote(dest))\n" + body
    }
}
