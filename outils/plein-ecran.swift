// Une fenêtre noire en plein écran, à soi, pendant N secondes : le fond du contrôle « app en plein écran ».
// Elle ne montre rien d'autre que du noir, donc le film de l'écran pris au-dessus ne contient que Bristol.
// Usage : swiftc -O outils/plein-ecran.swift -o /tmp/plein-ecran && /tmp/plein-ecran 30
import AppKit
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let w = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 800, height: 500), styleMask: [.titled, .resizable, .closable], backing: .buffered, defer: false)
w.backgroundColor = .black
w.collectionBehavior = [.fullScreenPrimary]
w.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps: true)
let duree = Double(CommandLine.arguments[1]) ?? 8
DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { w.toggleFullScreen(nil) }
DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { print("plein écran :", w.styleMask.contains(.fullScreen), w.frame, "active :", app.isActive) }
DispatchQueue.main.asyncAfter(deadline: .now() + duree) { w.toggleFullScreen(nil) }
DispatchQueue.main.asyncAfter(deadline: .now() + duree + 2) { exit(0) }
app.run()
