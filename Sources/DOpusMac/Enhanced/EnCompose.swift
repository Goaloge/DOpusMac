import AppKit

/// Wo die Module rund um die Lister stehen und wie breit sie sind.
struct EnArrange: Codable, Equatable {
    var treeRight = false, treeWidth = 200.0
    var sideLeft = false, sideWidth = 260.0          // Vorschau und Metadaten
    var stackLeft = false, stackWidth = 320.0
    var modules: [String]? = nil, modLeft: Bool? = nil, modWidth: Double? = nil
    var moduleList: [String] { modules ?? [] }
    static let modRange = 220.0...600.0
    static let treeRange = 120.0...500.0, sideRange = 230.0...600.0, stackRange = 240.0...500.0
    var checked: EnArrange {
        func fit(_ v: Double, _ r: ClosedRange<Double>) -> Double { min(r.upperBound, max(r.lowerBound, v)) }
        var a = self
        a.treeWidth = fit(treeWidth, EnArrange.treeRange); a.sideWidth = fit(sideWidth, EnArrange.sideRange); a.stackWidth = fit(stackWidth, EnArrange.stackRange)
        a.modWidth = modWidth.map { fit($0, EnArrange.modRange) }
        return a
    }
}

/// „Fenster zusammensetzen“: alle Module an einer Stelle; Änderungen sieht man sofort.
final class EnComposeWindow: NSObject {
    unowned let c: EnController
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 420), styleMask: [.titled, .closable], backing: .buffered, defer: false)
    private var checks: [(NSButton, WritableKeyPath<EnSettings, Bool>)] = []
    private var sides: [(NSPopUpButton, WritableKeyPath<EnArrange, Bool>)] = []
    private var widths: [(NSSlider, WritableKeyPath<EnArrange, Double>)] = []
    private var mods: [(NSButton, String)] = []
    private let modSide = NSPopUpButton(), modWidth = NSSlider(value: 280, minValue: EnArrange.modRange.lowerBound, maxValue: EnArrange.modRange.upperBound, target: nil, action: nil)

    init(_ c: EnController) {
        self.c = c
        super.init()
        window.title = "Fenster zusammensetzen"; window.isReleasedWhenClosed = false
        func check(_ t: String, _ k: WritableKeyPath<EnSettings, Bool>) -> NSButton {
            let b = NSButton(checkboxWithTitle: t, target: self, action: #selector(changed)); checks.append((b, k)); return b
        }
        func side(_ k: WritableKeyPath<EnArrange, Bool>) -> NSPopUpButton {
            let p = NSPopUpButton(); p.addItems(withTitles: ["Links", "Rechts"]); p.target = self; p.action = #selector(changed); sides.append((p, k)); return p
        }
        func width(_ k: WritableKeyPath<EnArrange, Double>, _ r: ClosedRange<Double>) -> NSSlider {
            let s = NSSlider(value: r.lowerBound, minValue: r.lowerBound, maxValue: r.upperBound, target: self, action: #selector(changed))
            s.isContinuous = false; s.widthAnchor.constraint(equalToConstant: 180).isActive = true; widths.append((s, k)); return s
        }
        func head(_ t: String) -> NSTextField { let l = NSTextField(labelWithString: t); l.font = .boldSystemFont(ofSize: 12); return l }
        let none = NSGridCell.emptyContentView
        let grid = NSGridView(views: [
            [head("Modul"), head("Seite"), head("Breite")],
            [check("Ordnerbaum", \.showTree), side(\.treeRight), width(\.treeWidth, EnArrange.treeRange)],
            [check("Vorschau", \.showPreview), side(\.sideLeft), width(\.sideWidth, EnArrange.sideRange)],
            [check("Metadaten", \.showMeta), NSTextField(labelWithString: "(teilt sich den Platz mit der Vorschau)"), none],
            [check("Datei-Stack", \.showStack), side(\.stackLeft), width(\.stackWidth, EnArrange.stackRange)],
            [check("Zwei Lister", \.dual), check("übereinander", \.vertical), none],
            [check("Je Lister ein Baum", \.dualTree), none, none],
            [check("Werkzeugbereich unten", \.showUtility), none, none],
            [check("Werkzeugleiste oben", \.showToolbar), check("Umschalter-Leiste", \.showViewBar), none]])
        mods = enModuleNames.map { id, title in (NSButton(checkboxWithTitle: title, target: self, action: #selector(changed)), id) }
        modSide.addItems(withTitles: ["Links", "Rechts"]); modSide.target = self; modSide.action = #selector(changed)
        modWidth.target = self; modWidth.action = #selector(changed); modWidth.isContinuous = false; modWidth.widthAnchor.constraint(equalToConstant: 180).isActive = true
        grid.addRow(with: [head("Zusatzmodule"), modSide, modWidth])
        for (b, _) in mods { grid.addRow(with: [b]) }
        grid.rowSpacing = 10; grid.columnSpacing = 16
        grid.row(at: 3).mergeCells(in: NSRange(location: 1, length: 2))
        let buttons = NSStackView(views: [NSButton(title: "Standardanordnung", target: self, action: #selector(reset)),
                                          NSButton(title: "Als Layout speichern …", target: self, action: #selector(saveLayout))])
        let v = NSStackView(views: [grid, buttons]); v.orientation = .vertical; v.alignment = .leading; v.spacing = 20
        v.edgeInsets = NSEdgeInsets(top: 16, left: 16, bottom: 16, right: 16); v.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView(); content.addSubview(v); window.contentView = content
        NSLayoutConstraint.activate([v.topAnchor.constraint(equalTo: content.topAnchor), v.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            v.leadingAnchor.constraint(equalTo: content.leadingAnchor), v.trailingAnchor.constraint(equalTo: content.trailingAnchor)])
        grid.setContentHuggingPriority(.required, for: .vertical); grid.setContentHuggingPriority(.required, for: .horizontal)
        content.layoutSubtreeIfNeeded(); window.setContentSize(v.fittingSize)
        window.center()
    }
    func show() { sync(); window.makeKeyAndOrderFront(nil) }
    private func sync() {
        for (b, k) in checks { b.state = c.settings[keyPath: k] ? .on : .off }
        for (p, k) in sides { let flag = c.settings.arrange[keyPath: k]; p.selectItem(at: (k == \EnArrange.treeRight ? flag : !flag) ? 1 : 0) }
        for (s, k) in widths { s.doubleValue = c.settings.arrange[keyPath: k] }
        let a = c.settings.arrange
        for (b, id) in mods { b.state = a.moduleList.contains(id) ? .on : .off }
        modSide.selectItem(at: a.modLeft == true ? 0 : 1); modWidth.doubleValue = a.modWidth ?? 280
    }
    @objc private func changed() {
        var s = c.settings
        for (b, k) in checks { s[keyPath: k] = b.state == .on }
        for (p, k) in sides { let right = p.indexOfSelectedItem == 1; s.arrange[keyPath: k] = k == \EnArrange.treeRight ? right : !right }
        for (sl, k) in widths { s.arrange[keyPath: k] = sl.doubleValue.rounded() }
        s.arrange.modules = mods.filter { $0.0.state == .on }.map { $0.1 }
        s.arrange.modLeft = modSide.indexOfSelectedItem == 0; s.arrange.modWidth = modWidth.doubleValue.rounded()
        c.settings = s; c.save(); c.apply(); sync()
    }
    @objc private func reset() {
        let d = EnSettings()
        for (_, k) in checks { c.settings[keyPath: k] = d[keyPath: k] }
        c.settings.arrange = EnArrange(); c.save(); c.apply(); sync()
    }
    @objc private func saveLayout() { c.run("SaveLayout") }
}
