import AppKit
import Carbon.HIToolbox

/// Systemweite Tastenkürzel (Carbon `RegisterEventHotKey`, keine Bedienungshilfen-Freigabe nötig).
/// Angemeldet werden: die Hotkeys aus „Hotkeys“, die Tastenkürzel der Knopfbank und „Directory Opus-Tastenkürzel“ (holt das Programm
/// in den Vordergrund). Nur Kombinationen mit Zusatztaste; Schalter „Hotkeys systemweit“ unter System/DOpus-Hotkey.
enum GlobalHotkeys {
    enum Action { case hotkey(HotkeyDef), bank(String), activate }
    private static var refs: [EventHotKeyRef] = []
    private static var actions: [UInt32: Action] = [:]
    private static var installed = false
    private static var signature = ""
    private static var timer: Timer?
    static var failed: [String] = []

    /// Tastencode eines Zeichens im aktuellen Tastaturlayout
    static func keyCode(for ch: String) -> UInt32? {
        guard let src = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
        let want = ch.lowercased()
        return data.withUnsafeBytes { raw -> UInt32? in
            guard let layout = raw.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return nil }
            for code in 0..<128 {
                var dead: UInt32 = 0, len = 0
                var chars = [UniChar](repeating: 0, count: 4)
                let st = UCKeyTranslate(layout, UInt16(code), UInt16(kUCKeyActionDown), 0, UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &len, &chars)
                if st == noErr, len > 0, String(utf16CodeUnits: chars, count: len).lowercased() == want { return UInt32(code) }
            }
            return nil
        }
    }

    /// „CONTROL + LALT + F“ -> (Carbon-Modifikatoren, Tastencode); nil ohne Zusatztaste oder unbekannte Taste
    static func parse(_ combo: String) -> (UInt32, UInt32)? {
        var mods: UInt32 = 0
        let parts = combo.components(separatedBy: " + ")
        guard parts.count >= 2, let last = parts.last else { return nil }
        for p in parts.dropLast() {
            switch p.uppercased() {
            case "CONTROL": mods |= UInt32(controlKey)
            case "LSHIFT", "RSHIFT": mods |= UInt32(shiftKey)
            case "LALT", "RALT": mods |= UInt32(optionKey)
            case "LAMIGA", "RAMIGA": mods |= UInt32(cmdKey)
            default: return nil
            }
        }
        guard mods != 0, let code = keyCode(for: last) else { return nil }
        return (mods, code)
    }

    private static var midMonitor: Any?
    /// „Mittlere Maustaste abfragen“: ein Klick der mittleren Taste in einem anderen Programm holt Directory Opus nach vorn
    /// (globaler Mausmonitor; Mausereignisse brauchen keine Bedienungshilfen-Freigabe, Tastenereignisse schon – dafür dient Carbon).
    static func updateMiddle() {
        let want = Sys.on("midmouse")
        if want, midMonitor == nil {
            midMonitor = NSEvent.addGlobalMonitorForEvents(matching: .otherMouseDown) { e in
                guard e.buttonNumber == 2 else { return }
                DispatchQueue.main.async { fire(0) }
            }
        } else if !want, let m = midMonitor { NSEvent.removeMonitor(m); midMonitor = nil }
    }

    static func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in refresh() }
        refresh()
    }

    /// Meldet die Kürzel neu an, wenn sich etwas geändert hat
    static func refresh() {
        updateMiddle()
        var wanted: [(String, Action)] = []
        if Sys.on("hkGlobal") {
            for h in Hotkeys.defs where !h.key.isEmpty && !h.lines.isEmpty { wanted.append((h.key, .hotkey(h))) }
            for i in 0..<42 {
                if !DefaultBank.lmbKey[i].isEmpty { wanted.append((DefaultBank.lmbKey[i], .bank(DefaultBank.lmbCmd[i]))) }
                if !DefaultBank.rmbKey[i].isEmpty { wanted.append((DefaultBank.rmbKey[i], .bank(DefaultBank.rmbCmd[i]))) }
            }
            if let k = Sys.s["hotkey"], !k.isEmpty { wanted.append((k, .activate)) }
        }
        let sig = wanted.map { $0.0 }.joined(separator: "|")
        guard sig != signature else { return }
        signature = sig
        for r in refs { UnregisterEventHotKey(r) }
        refs = []; actions = [:]; failed = []
        if !installed {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, ev, _ -> OSStatus in
                var id = EventHotKeyID()
                GetEventParameter(ev, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
                DispatchQueue.main.async { GlobalHotkeys.fire(id.id) }
                return noErr
            }, 1, &spec, nil, nil)
            installed = true
        }
        var n: UInt32 = 0
        for (combo, act) in wanted {
            guard let (mods, code) = parse(combo) else { continue }
            n += 1
            var ref: EventHotKeyRef?
            let hid = EventHotKeyID(signature: OSType(0x444F7075), id: n)    // 'DOpu'
            if RegisterEventHotKey(code, mods, hid, GetApplicationEventTarget(), 0, &ref) == noErr, let ref { refs.append(ref); actions[n] = act }
            else { failed.append(combo) }
        }
        if !failed.isEmpty { let m = "Kürzel bereits belegt: " + failed.joined(separator: ", "); DispatchQueue.main.async { Dialogs.state?.status = m } }
    }

    /// Während einer Anfrage, in den Einstellungen oder in einem Viewer laufen Kürzel nicht (sonst würde z. B. das Aufnehmen eines Kürzels es auslösen)
    private static func busy(_ st: AppState) -> Bool {
        st.requester != nil || st.config != nil || st.editLister != nil || DirReq.current != nil || OutputWin.current != nil || ViewerWin.current != nil || PrintWin.current != nil
    }

    static func fire(_ id: UInt32) {
        guard let st = Dialogs.state else { return }
        guard let act = id == 0 ? Action.activate : actions[id] else { return }
        switch act {
        case .activate:
            if let s = IconifyStrip.current { s.restore() }
            NSApp.activate(ignoringOtherApps: true)
            NSApp.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
        case .hotkey(let h): if !busy(st) { st.runHotkey(h) }
        case .bank(let cmd): if !busy(st) { st.runBank(cmd) }
        }
        Dialogs.view?.needsDisplay = true
    }
}
