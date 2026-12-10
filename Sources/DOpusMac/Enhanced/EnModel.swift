import AppKit

// Enhanced-Modus: Einstellungen (JSON) und Befehle. Alles, was ein Knopf, eine Taste oder ein Menü tut, ist ein Befehlstext.

struct EnButton: Codable, Equatable {
    var title: String
    var command: String
    var icon: String       // SF-Symbol-Name oder Pfad zu einer Bilddatei; "-" = Trennstrich
    var color: String      // "#RRGGBB" oder "" (ohne Farbfläche)
    init(_ title: String, _ command: String, _ icon: String, _ color: String = "") {
        self.title = title; self.command = command; self.icon = icon; self.color = color
    }
    static let separator = EnButton("", "", "-")
}

/// Der Teil der Einstellungen, der zu einem Fenster gehört und als Layout gespeichert wird.
struct EnLayout: Codable, Equatable {
    var showTree = true, dualTree = false, dual = true, vertical = false
    var showPreview = true, showMeta = false, showUtility = false
    var utilityTab = 0
    var iconView = [false, false]
    var tabs: [[String]] = [["~"], ["~/Downloads"]]
    var frame: [Double] = []          // x, y, Breite, Höhe
    // Später dazugekommen: fehlt es in einem alten Layout, bleibt es, wie es gerade ist
    var showStack: Bool? = true, arrange: EnArrange? = EnArrange()
}

struct EnSettings: Codable, Equatable {
    var buttons: [EnButton] = EnSettings.defaultButtons
    var colors: [String: String] = EnSettings.themes[0].1
    var showTree = true
    var showPreview = true
    var showToolbar = true
    var showLabels = true
    var dual = true
    var vertical = false          // Lister übereinander
    var iconView = [false, false] // je Lister: Symbole statt Details
    var columns = ["size", "date"]
    var showHidden = false
    var layouts: [String: EnLayout] = [:]
    var contextMenu: [EnButton] = []          // zusätzliche Einträge im Rechtsklick-Menü
    var userMenu: [EnButton] = []             // Menü Enhanced → Eigene
    var keys: [String: String] = [:]          // Befehl → Tastenkürzel („“ = keines)
    var scripts: [String: String] = [:]       // Name → Shell-Skript
    var servers: [EnServer] = []
    var folderViews: [String: EnFolderView] = [:]   // Ordnerpfad → gemerkte Ansicht
    var thumbnails = true
    var thumbSize = 64.0
    var showViewBar = true
    var showPathButtons = true
    var dualTree = false          // je Lister ein eigener Ordnerbaum
    var showMeta = false
    var showUtility = false
    var utilityTab = 0
    var showStack = true
    var folderSizes = false
    var columnView = [false, false]
    var arrange = EnArrange()
    var fontSize = 13.0
    var iconSize = 20.0
    var favorites = ["~", "~/Desktop", "~/Documents", "~/Downloads", "/Applications"]
    var tabs: [[String]] = [["~"], ["~/Downloads"]]

    static let colorKeys: [(String, String)] = [("bg", "Listenhintergrund"), ("row", "Wechselzeile"), ("text", "Text"), ("folder", "Ordner"),
        ("sel", "Markierung"), ("selText", "Markierter Text"), ("panel", "Leisten"), ("panelText", "Leistentext"), ("accent", "Quell-Rahmen")]

    static let themes: [(String, [String: String])] = [
        ("Hell", ["bg": "#FFFFFF", "row": "#F5F5F7", "text": "#1D1D1F", "folder": "#1D5FA8", "sel": "#0A6CFF", "selText": "#FFFFFF", "panel": "#ECECF0", "panelText": "#1D1D1F", "accent": "#E87722"]),
        ("Dunkel", ["bg": "#1E1E20", "row": "#252528", "text": "#E6E6EA", "folder": "#7CC0FF", "sel": "#0A5BD8", "selText": "#FFFFFF", "panel": "#2C2C30", "panelText": "#E6E6EA", "accent": "#FF9F0A"]),
        ("Amiga", ["bg": "#AAAAAA", "row": "#A2A2A2", "text": "#000000", "folder": "#FFFFFF", "sel": "#6688BB", "selText": "#FFFFFF", "panel": "#0055AA", "panelText": "#FFFFFF", "accent": "#FF8800"])]

    static let defaultButtons: [EnButton] = [
        EnButton("Zurück", "Back", "chevron.left"), EnButton("Vor", "Forward", "chevron.right"), EnButton("Hoch", "Up", "arrow.up"), .separator,
        EnButton("Kopieren", "Copy", "doc.on.doc"), EnButton("Verschieben", "Move", "arrow.right"), EnButton("Ordner", "MakeDir", "folder.badge.plus"),
        EnButton("Umbenennen", "Rename", "pencil"), EnButton("Löschen", "Delete", "trash"), EnButton("Rückgängig", "Undo", "arrow.uturn.backward"), .separator,
        EnButton("Packen", "Zip", "archivebox"), EnButton("Abgleichen", "Sync", "arrow.triangle.2.circlepath"), EnButton("Vorschau", "TogglePreview", "eye"), EnButton("Ansicht", "ToggleView", "square.grid.2x2"),
        EnButton("Anpassen", "Customize", "gearshape"), EnButton("Retro", "Retro", "gamecontroller", "#E87722")]

    init() {}
    // Fehlende Schlüssel (ältere oder handgeschriebene Dateien) behalten den Standardwert.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { (try? c.decode(T.self, forKey: k)) ?? def }
        let s = EnSettings()
        buttons = v(.buttons, s.buttons); colors = v(.colors, s.colors); showTree = v(.showTree, s.showTree); showPreview = v(.showPreview, s.showPreview)
        showToolbar = v(.showToolbar, s.showToolbar); showLabels = v(.showLabels, s.showLabels); dual = v(.dual, s.dual); vertical = v(.vertical, s.vertical)
        iconView = v(.iconView, s.iconView); columns = v(.columns, s.columns); showHidden = v(.showHidden, s.showHidden); fontSize = v(.fontSize, s.fontSize)
        iconSize = v(.iconSize, s.iconSize); favorites = v(.favorites, s.favorites); tabs = v(.tabs, s.tabs)
        showViewBar = v(.showViewBar, s.showViewBar); showPathButtons = v(.showPathButtons, s.showPathButtons); dualTree = v(.dualTree, s.dualTree)
        showMeta = v(.showMeta, s.showMeta); showUtility = v(.showUtility, s.showUtility); utilityTab = v(.utilityTab, s.utilityTab)
        showStack = v(.showStack, s.showStack); folderSizes = v(.folderSizes, s.folderSizes); columnView = v(.columnView, s.columnView); if columnView.count != 2 { columnView = s.columnView }
        arrange = v(.arrange, s.arrange).checked
        layouts = v(.layouts, s.layouts)
        contextMenu = v(.contextMenu, s.contextMenu); userMenu = v(.userMenu, s.userMenu); keys = v(.keys, s.keys); scripts = v(.scripts, s.scripts)
        servers = v(.servers, s.servers)
        folderViews = v(.folderViews, s.folderViews); thumbnails = v(.thumbnails, s.thumbnails)
        thumbSize = min(256, max(32, v(.thumbSize, s.thumbSize)))
        if iconView.count != 2 { iconView = s.iconView }
        if tabs.count != 2 || tabs.contains(where: { $0.isEmpty }) { tabs = s.tabs }
        fontSize = min(24, max(9, fontSize)); iconSize = min(48, max(14, iconSize))
    }

    var layout: EnLayout {
        get { EnLayout(showTree: showTree, dualTree: dualTree, dual: dual, vertical: vertical, showPreview: showPreview, showMeta: showMeta,
                       showUtility: showUtility, utilityTab: utilityTab, iconView: iconView, tabs: tabs, frame: [], showStack: showStack, arrange: arrange) }
        set {
            showTree = newValue.showTree; dualTree = newValue.dualTree; dual = newValue.dual; vertical = newValue.vertical
            showPreview = newValue.showPreview; showMeta = newValue.showMeta; showUtility = newValue.showUtility; utilityTab = newValue.utilityTab
            showStack = newValue.showStack ?? showStack; arrange = newValue.arrange?.checked ?? arrange
            if newValue.iconView.count == 2 { iconView = newValue.iconView }
            if newValue.tabs.count == 2 && !newValue.tabs.contains(where: { $0.isEmpty }) { tabs = newValue.tabs }
        }
    }
    /// Alles, was für alle Fenster gemeinsam gilt (Knöpfe, Farben, Favoriten, Layouts …)
    var shared: EnSettings { var s = self; s.layout = EnLayout(); return s }

    func color(_ k: String) -> NSColor { NSColor(hex: colors[k] ?? EnSettings.themes[0].1[k] ?? "#000000") }
}

enum EnStore {
    static var dir: URL {
        if let d = ProcessInfo.processInfo.environment["DOPUS_EN_DIR"] { return URL(fileURLWithPath: d) }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("DOpusMac")
    }
    static var file: URL { dir.appendingPathComponent("enhanced.json") }
    static func load(_ url: URL = file) -> EnSettings? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(EnSettings.self, from: $0) }
    }
    static func save(_ s: EnSettings, to url: URL = file) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try e.encode(s).write(to: url, options: .atomic)
    }
    /// Eigene Bilddatei in den Programmordner übernehmen, damit der Knopf sie behält.
    static func importIcon(_ src: URL) throws -> String {
        let d = dir.appendingPathComponent("icons")
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        let dst = d.appendingPathComponent(UUID().uuidString + "." + src.pathExtension)
        try FileManager.default.copyItem(at: src, to: dst)
        return dst.path
    }
}

/// Befehlstext: `Name SCHLÜSSEL=Wert SCHALTER`, Werte mit Leerzeichen in "…".
struct EnCommand: Equatable {
    var name = ""
    var args: [String: String] = [:]
    var flags: Set<String> = []
    static let all = ["Back", "Forward", "Up", "Go", "Reload", "Copy", "Move", "MakeDir", "Rename", "Delete", "Undo", "Zip", "Open", "Reveal",
        "CopyPath", "NewTab", "CloseTab", "ToggleTree", "TogglePreview", "ToggleDual", "ToggleVertical", "ToggleView", "ToggleHidden", "ToggleDualTree", "Flat", "RememberView", "ForgetView", "Label", "Thumbnails", "ToggleMeta", "ToggleUtility", "Queue", "PauseJobs", "CancelJob", "CancelAllJobs", "Search", "Swap", "Duplicate", "BatchRename", "Sync", "Duplicates", "NewWindow", "SaveLayout", "LoadLayout", "DeleteLayout", "Customize", "Retro", "Run", "Script", "Server", "Metadata", "SelectBy", "SizeBrowser", "Terminal", "AddFavorite", "RemoveFavorite", "Shortcuts", "Shortcut", "AddToStack", "Images", "AudioTags", "Watch", "Admin", "Compose", "Module", "FolderSizes", "ToggleColumns", "Extract", "AddToZip", "NewFile", "MakeLink", "MakeAlias", "Checksum", "Share", "AirDrop"]
    init?(_ text: String) {
        var tokens: [String] = [], cur = "", quoted = false, has = false
        for ch in text {
            if ch == "\"" { quoted.toggle(); has = true }
            else if ch == " " && !quoted { if has { tokens.append(cur) }; cur = ""; has = false }
            else { cur.append(ch); has = true }
        }
        if has { tokens.append(cur) }
        guard !quoted, let first = tokens.first, let n = EnCommand.all.first(where: { $0.lowercased() == first.lowercased() }) else { return nil }
        name = n
        for t in tokens.dropFirst() {
            if let i = t.firstIndex(of: "=") { args[t[..<i].uppercased()] = String(t[t.index(after: i)...]) } else { flags.insert(t.uppercased()) }
        }
    }
    static func shellQuote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
    /// {files} {source} {dest} für Run; jeder Wert wird für die Shell geschützt, in einem Durchgang ersetzt.
    static func expand(_ cmd: String, files: [String], source: String, dest: String) -> String {
        let values = ["{files}": files.map(shellQuote).joined(separator: " "), "{source}": shellQuote(source), "{dest}": shellQuote(dest)]
        var out = "", rest = Substring(cmd)
        while !rest.isEmpty {
            if let (k, v) = values.first(where: { rest.hasPrefix($0.key) }) { out += v; rest = rest.dropFirst(k.count) }
            else { out.append(rest.removeFirst()) }
        }
        return out
    }
}

extension NSColor {
    convenience init(hex: String) {
        let v = UInt32(hex.dropFirst(), radix: 16) ?? 0
        self.init(srgbRed: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
    }
    var hexString: String {
        let c = usingColorSpace(.sRGB) ?? .black
        return String(format: "#%02X%02X%02X", Int((c.redComponent * 255).rounded()), Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded()))
    }
}

extension NSAlert {
    /// „Abbrechen“, das auch auf Esc reagiert (von selbst tut das nur ein Knopf namens „Cancel“).
    func addCancel() { addButton(withTitle: "Abbrechen").keyEquivalent = "\u{1b}" }
}
