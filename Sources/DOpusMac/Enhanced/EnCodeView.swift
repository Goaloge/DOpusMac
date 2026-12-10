import AppKit

/// Vorschau für Quelltext mit Farben. Bewusst einfach: Kommentare, Zeichenketten, Zahlen, Schlüsselwörter.
final class EnCodeView: NSScrollView {
    private let text = NSTextView()
    static let limit = 200_000

    private static let slash = ["swift", "c", "h", "m", "mm", "cpp", "hpp", "cc", "java", "kt", "js", "jsx", "ts", "tsx", "go", "rs", "cs", "php", "css", "scss", "json"]
    private static let hash = ["py", "rb", "sh", "zsh", "bash", "yml", "yaml", "toml", "ini", "conf", "pl", "r", "mk"]
    private static let markup = ["html", "htm", "xml", "plist", "svg", "vue"]
    private static let dash = ["sql", "lua"]
    static func handles(_ u: URL) -> Bool { (slash + hash + markup + dash).contains(u.pathExtension.lowercased()) }

    private static let words = "abstract as async await bool break case catch char class const continue def default defer do double elif else end enum export extends extension false final finally float fn for from func function guard if impl implements import in init int interface is let match mod mut new nil none not null of or override package pass private protocol public raise return self static string struct super switch then this throw throws trait true try type typealias typeof var void where while with yield and SELECT FROM WHERE INSERT INTO UPDATE DELETE CREATE TABLE JOIN ON ORDER BY GROUP AND OR NOT NULL"

    /// Bereiche mit ihrer Art: 1 Kommentar, 2 Zeichenkette, 3 Zahl, 4 Schlüsselwort.
    static func highlight(_ s: String, ext: String) -> [(NSRange, Int)] {
        let e = ext.lowercased()
        let comment = markup.contains(e) ? #"<!--[\s\S]*?-->"# : hash.contains(e) ? #"#[^\n]*"# : dash.contains(e) ? #"--[^\n]*"# : #"//[^\n]*|/\*[\s\S]*?\*/"#
        let keyword = markup.contains(e) ? #"</?[A-Za-z][\w:-]*|/?>"# : "\\b(?:" + words.split(separator: " ").joined(separator: "|") + ")\\b"
        let pattern = "(\(comment))|(\"(?:\\\\.|[^\"\\\\\\n])*\"|'(?:\\\\.|[^'\\\\\\n])*')|(\\b\\d+(?:\\.\\d+)?\\b)|(\(keyword))"
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        return re.matches(in: s, range: NSRange(location: 0, length: (s as NSString).length)).compactMap { m in
            (1...4).first { m.range(at: $0).location != NSNotFound }.map { (m.range, $0) }
        }
    }

    init() {
        super.init(frame: .zero)
        hasVerticalScroller = true; hasHorizontalScroller = true; borderType = .bezelBorder
        text.isEditable = false; text.isRichText = true
        text.isVerticallyResizable = true; text.isHorizontallyResizable = true
        text.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        text.textContainer?.widthTracksTextView = false
        text.textContainer?.containerSize = text.maxSize
        documentView = text
    }
    required init?(coder: NSCoder) { fatalError() }

    /// false, wenn die Datei nicht lesbar ist (dann übernimmt die normale Vorschau).
    func show(_ u: URL) -> Bool {
        guard let h = try? FileHandle(forReadingFrom: u), let data = try? h.read(upToCount: EnCodeView.limit) else { return false }
        try? h.close()
        let s = String(decoding: data, as: UTF8.self)
        let out = NSMutableAttributedString(string: s, attributes: [.font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular), .foregroundColor: NSColor.textColor])
        let colors: [Int: NSColor] = [1: .systemGreen, 2: .systemRed, 3: .systemBlue, 4: .systemPurple]
        for (r, kind) in EnCodeView.highlight(s, ext: u.pathExtension) { out.addAttribute(.foregroundColor, value: colors[kind]!, range: r) }
        text.textStorage?.setAttributedString(out); text.scroll(.zero)
        return true
    }
}
