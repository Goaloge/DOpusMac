import AppKit

/// Spaltenansicht wie im Finder. Sie zeigt ab dem Ordner des Listers nach rechts; die Markierung wird an die
/// (verborgene) Tabelle weitergegeben, damit alle Befehle wie gewohnt arbeiten.
final class EnColumnView: NSBrowser, NSBrowserDelegate {
    private(set) var root = URL(fileURLWithPath: "/")
    private var cache: [String: [NSURL]] = [:]
    var showHidden = false
    var picked: ((_ folder: URL, _ names: [String]) -> Void)?
    var opened: (() -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        delegate = self; target = self; action = #selector(clicked); doubleAction = #selector(double)
        allowsMultipleSelection = true; allowsEmptySelection = true; hasHorizontalScroller = true; isTitled = false
        columnResizingType = .userColumnResizing; setDefaultColumnWidth(190); minColumnWidth = 150
    }
    required init?(coder: NSCoder) { fatalError() }

    func show(_ u: URL) { root = u; cache = [:]; loadColumnZero() }
    /// Der Lister steht in `u`: Spalten behalten, wenn sie schon dazu passen, sonst dort neu beginnen.
    func sync(_ u: URL) {
        let folder = pickedURLs.first?.deletingLastPathComponent()
        if lastColumn >= 0 && (folder?.path == u.path || folder == nil && root.path == u.path) { refresh() } else { show(u) }
    }
    /// Neu einlesen, ohne die Spalten zu schließen.
    func refresh() {
        // Markierte Pfade merken: Neuladen vergisst sie
        var marked: [[String]] = []
        if lastColumn >= 0 {
            for c in 0...lastColumn {
                marked.append((selectedRowIndexes(inColumn: c) ?? []).compactMap { (item(atRow: $0, inColumn: c) as? NSURL)?.path })
            }
        }
        cache = [:]
        loadColumnZero()
        for (c, paths) in marked.enumerated() where !paths.isEmpty && c <= lastColumn {
            let list = children(parentForItems(inColumn: c))
            let rows = IndexSet(list.indices.filter { paths.contains(list[$0].path ?? "") })
            if rows.isEmpty { break }
            selectRowIndexes(rows, inColumn: c)
        }
    }

    private func children(_ item: Any?) -> [NSURL] {
        let u = (item as? NSURL) as URL? ?? root
        if let c = cache[u.path] { return c }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: u.path)) ?? []
        let list = names.filter { showHidden || !$0.hasPrefix(".") }.map { u.appendingPathComponent($0) }
            .sorted { a, b in
                let x = EnColumnView.isFolder(a), y = EnColumnView.isFolder(b)
                return x != y ? x : a.lastPathComponent.localizedStandardCompare(b.lastPathComponent) == .orderedAscending
            }.map { $0 as NSURL }
        cache[u.path] = list
        return list
    }
    static func isFolder(_ u: URL) -> Bool {
        let v = try? u.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        return v?.isDirectory == true && v?.isPackage != true
    }
    func browser(_ b: NSBrowser, numberOfChildrenOfItem item: Any?) -> Int { children(item).count }
    func browser(_ b: NSBrowser, child index: Int, ofItem item: Any?) -> Any { children(item)[index] }
    func browser(_ b: NSBrowser, isLeafItem item: Any?) -> Bool { !((item as? NSURL).map { EnColumnView.isFolder($0 as URL) } ?? true) }
    func rootItem(for browser: NSBrowser) -> Any? { root as NSURL }
    func browser(_ b: NSBrowser, objectValueForItem item: Any?) -> Any? { (item as? NSURL)?.lastPathComponent }
    func browser(_ b: NSBrowser, willDisplayCell cell: Any, atRow row: Int, column: Int) {
        guard let c = cell as? NSBrowserCell, let u = item(atRow: row, inColumn: column) as? NSURL, let path = u.path else { return }
        let icon = NSWorkspace.shared.icon(forFile: path); icon.size = NSSize(width: 16, height: 16); c.image = icon
    }

    var pickedURLs: [URL] {
        let c = selectedColumn
        guard c >= 0 else { return [] }
        return (selectedRowIndexes(inColumn: c) ?? []).compactMap { (item(atRow: $0, inColumn: c) as? NSURL) as URL? }
    }
    @objc private func clicked() {
        let u = pickedURLs
        guard let first = u.first else { return }
        picked?(first.deletingLastPathComponent(), u.map { $0.lastPathComponent })
    }
    @objc private func double() { if let u = pickedURLs.first, !EnColumnView.isFolder(u) { opened?() } }
}
