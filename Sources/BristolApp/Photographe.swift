import AppKit
import BristolCoeur
import ScreenCaptureKit

/// Prend les captures d'écran d'un appel : la fenêtre de la visio, jamais l'écran entier (voir `Captures`).
/// Tout reste dans le dossier de l'appel. Sans l'autorisation « Enregistrement de l'écran », il ne fait rien et ne
/// demande rien : c'est Antonin qui la donne, depuis le menu.
@MainActor
final class Photographe {
    let dossier: URL
    let debut: Date
    private(set) var captures: [Captures.Capture] = []
    private var vignettes: [String: [UInt8]] = [:]
    private var reference: [UInt8]?
    private var derniere: Double?
    private var ronde: Task<Void, Never>?
    private var enPause = false
    private var arrete = false
    /// Ce qui a empêché la dernière capture, pour le menu et le journal.
    private(set) var empechement: String?

    init(dossier: URL, debut: Date) {
        self.dossier = dossier
        self.debut = debut
    }

    /// Vrai si macOS autorise déjà Bristol à photographier l'écran. Ne demande rien.
    static var autorise: Bool { CGPreflightScreenCaptureAccess() }

    /// Pose la question de macOS. À n'appeler que sur un geste d'Antonin.
    static func demander() { _ = CGRequestScreenCaptureAccess() }

    private var t: Double { Date().timeIntervalSince(debut) }

    /// Regarde la fenêtre de la visio toutes les cinq secondes : un changement net donne une capture.
    func demarrer() {
        guard ronde == nil, Self.autorise else {
            if !Self.autorise { empechement = "l'enregistrement de l'écran n'est pas autorisé" }
            return
        }
        ronde = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                guard let self, !self.arrete else { return }
                if self.enPause { continue }
                guard let petite = await self.photo(largeur: 96), let vignette = Self.gris(petite) else { continue }
                if let reference = self.reference, Captures.difference(reference, vignette) < Captures.seuilDeChangement { continue }
                let premiere = self.reference == nil
                self.reference = vignette
                // La première vue ne dit pas que l'écran a changé : elle sert seulement de repère.
                if !premiere { await self.capturer(.changement) }
            }
        }
    }

    func pause(_ oui: Bool) { enPause = oui }

    /// Prend une capture maintenant, si elle est permise et pas trop proche de la précédente.
    @discardableResult func capturer(_ raison: Captures.Raison) async -> Bool {
        guard !arrete, !enPause, Self.autorise else {
            if !Self.autorise { empechement = "l'enregistrement de l'écran n'est pas autorisé" }
            return false
        }
        let instant = t
        guard Captures.aPrendre(raison, a: instant, derniere: derniere) else { return false }
        guard let image = await photo(largeur: 1600) else { return false }
        let nom = Captures.nom(a: instant)
        let rep = NSBitmapImageRep(cgImage: image)
        guard let png = rep.representation(using: .png, properties: [:]), (try? png.write(to: dossier.appendingPathComponent(nom))) != nil else {
            empechement = "la capture n'a pas pu être écrite"
            return false
        }
        derniere = instant
        empechement = nil
        captures.removeAll { $0.fichier == nom }
        captures.append(Captures.Capture(t: instant, raison: raison, fichier: nom))
        if let petite = Self.reduire(image, largeur: 96), let vignette = Self.gris(petite) {
            vignettes[nom] = vignette
            reference = vignette
        }
        ecrire()
        return true
    }

    /// Fin de l'appel : les doublons partent, la liste est réécrite.
    func terminer() {
        arrete = true
        ronde?.cancel()
        let tri = Captures.trier(captures, vignettes: vignettes)
        for fichier in tri.retirees { try? FileManager.default.removeItem(at: dossier.appendingPathComponent(fichier)) }
        captures = tri.gardees
        ecrire()
    }

    /// « C'est un entretien » : plus de capture, et celles déjà prises sont effacées.
    func effacer() {
        arrete = true
        ronde?.cancel()
        for capture in captures { try? FileManager.default.removeItem(at: dossier.appendingPathComponent(capture.fichier)) }
        captures = []
        try? FileManager.default.removeItem(at: dossier.appendingPathComponent(Captures.fichier))
    }

    private func ecrire() {
        let url = dossier.appendingPathComponent(Captures.fichier)
        guard !captures.isEmpty else { try? FileManager.default.removeItem(at: url); return }
        let encodeur = JSONEncoder()
        encodeur.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encodeur.encode(captures) { try? data.write(to: url, options: .atomic) }
    }

    /// La fenêtre de la visio, photographiée à cette largeur. `nil` : aucune fenêtre permise à l'écran.
    private func photo(largeur: Int) async -> CGImage? {
        guard let contenu = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true) else {
            empechement = "macOS ne donne pas la liste des fenêtres"
            return nil
        }
        let moi = Bundle.main.bundleIdentifier
        let fenetres = contenu.windows.filter { $0.owningApplication?.bundleIdentifier != moi && $0.windowLayer == 0 }
        let decrites = fenetres.map {
            Captures.Fenetre(
                id: $0.windowID, app: $0.owningApplication?.bundleIdentifier ?? "", titre: $0.title ?? "",
                surface: Double($0.frame.width * $0.frame.height))
        }
        guard let choisie = Captures.fenetreDeVisio(decrites), let fenetre = fenetres.first(where: { $0.windowID == choisie.id }) else {
            empechement = "aucune fenêtre de visio à l'écran"
            return nil
        }
        let reglage = SCStreamConfiguration()
        let rapport = fenetre.frame.height / max(1, fenetre.frame.width)
        reglage.width = largeur
        reglage.height = max(1, Int(Double(largeur) * Double(rapport)))
        reglage.showsCursor = false
        return try? await SCScreenshotManager.captureImage(
            contentFilter: SCContentFilter(desktopIndependentWindow: fenetre), configuration: reglage)
    }

    static func reduire(_ image: CGImage, largeur: Int) -> CGImage? {
        let hauteur = max(1, image.height * largeur / max(1, image.width))
        guard let contexte = CGContext(
            data: nil, width: largeur, height: hauteur, bitsPerComponent: 8, bytesPerRow: largeur, space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return nil }
        contexte.interpolationQuality = .low
        contexte.draw(image, in: CGRect(x: 0, y: 0, width: largeur, height: hauteur))
        return contexte.makeImage()
    }

    /// Les niveaux de gris d'une vignette de 96 × 54, quelle que soit la forme de la fenêtre.
    static func gris(_ image: CGImage) -> [UInt8]? {
        let l = 96, h = 54
        var octets = [UInt8](repeating: 0, count: l * h)
        guard let contexte = CGContext(
            data: &octets, width: l, height: h, bitsPerComponent: 8, bytesPerRow: l, space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return nil }
        contexte.draw(image, in: CGRect(x: 0, y: 0, width: l, height: h))
        return octets
    }
}
