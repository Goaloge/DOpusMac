import AppKit

/// „Auto-Diskwechsler“ / „Auto-Disklader“ (System/AmigaDOS-Seite „Verzeichnisse“): am Mac die Ereignisse Datenträger ein-/ausgehängt.
/// Auto-Disklader: wird ein Datenträger eingelegt, fragt das Programm, in welches Fenster er gelesen werden soll.
/// Auto-Diskwechsler: zeigt ein Fenster diesen Datenträger (oder einen Ordner darauf), wird es neu eingelesen; beim Auswerfen springt es nach „/“.
enum DiskWatch {
    static func start() {
        let c = NSWorkspace.shared.notificationCenter
        c.addObserver(forName: NSWorkspace.didMountNotification, object: nil, queue: .main) { n in
            guard let u = n.userInfo?["NSWorkspaceVolumeURLKey"] as? URL else { return }
            mounted(u)
        }
        c.addObserver(forName: NSWorkspace.didUnmountNotification, object: nil, queue: .main) { n in
            guard let u = n.userInfo?["NSWorkspaceVolumeURLKey"] as? URL else { return }
            unmounted(u)
        }
    }

    static func mounted(_ vol: URL) {
        guard let s = Dialogs.state else { return }
        if Sys.on("autochg") {
            for l in s.listers where l.url.path == vol.path || l.url.path.hasPrefix(vol.path + "/") { l.read() }
        }
        if Sys.on("autoload"), s.requester == nil, s.config == nil {
            let name = (try? vol.resourceValues(forKeys: [.volumeNameKey]))?.volumeName ?? vol.lastPathComponent
            let r = Dialogs.run(s, Requester(lines: ["Datenträger \"\(name)\" wurde eingelegt.", "In welches Fenster soll er gelesen werden?"], buttons: ["Links", "Rechts", "Abbrechen"]))
            if r.result == 0 || r.result == 1 { s.listers[r.result].enter(vol); s.active = r.result; s.updateStatus() }
        }
        Dialogs.view?.needsDisplay = true
    }

    static func unmounted(_ vol: URL) {
        guard let s = Dialogs.state, Sys.on("autochg") else { return }
        for l in s.listers where l.url.path == vol.path || l.url.path.hasPrefix(vol.path + "/") { l.enter(URL(fileURLWithPath: "/")) }
        Dialogs.view?.needsDisplay = true
    }
}
