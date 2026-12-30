import AppKit
import BristolCoeur

/// La régie : le menu de l'app. Il s'ouvre sous l'encoche (clic sur l'encoche, ou l'app relancée depuis Spotlight).
/// L'icône de la barre des menus n'est plus posée d'office : la barre d'Antonin est pleine (28/12/2026). Elle revient
/// par la ligne « Icône dans la barre des menus » de ce même menu.
@MainActor
final class Regie: NSObject, NSMenuDelegate {
    private var element: NSStatusItem?
    static let cleIcone = "iconeBarreDesMenus"
    var iconeVoulue: Bool { UserDefaults.standard.bool(forKey: Self.cleIcone) }
    private let menu = NSMenu()
    private weak var application: Application?
    private static let nomDePlace = "bristol"

    init(application: Application) {
        self.application = application
        // Une icône neuve se range à gauche de toutes les autres : sur un Mac à encoche dont la barre est pleine, elle
        // tombe derrière l'encoche et ne se voit pas (28/12/2026). On lui donne donc une place près du bord droit la
        // première fois ; ensuite macOS retient celle où Antonin la glisse (⌘ + glisser).
        let place = "NSStatusItem Preferred Position \(Self.nomDePlace)"
        if UserDefaults.standard.object(forKey: place) == nil { UserDefaults.standard.set(260.0, forKey: place) }
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
        poserIcone()
        rafraichir()
    }

    /// Pose ou retire l'icône de la barre des menus, selon le choix d'Antonin.
    private func poserIcone() {
        if iconeVoulue, element == nil {
            let nouvelle = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            nouvelle.autosaveName = Self.nomDePlace
            nouvelle.menu = menu
            nouvelle.button?.toolTip = "Bristol"
            element = nouvelle
        } else if !iconeVoulue, let ancienne = element {
            NSStatusBar.system.removeStatusItem(ancienne)
            element = nil
        }
    }

    /// Vrai pendant que le menu est ouvert sous l'encoche : un second clic ne l'ouvre pas deux fois.
    private var ouvert = false

    /// Ouvre le menu : par l'icône si elle est là, sinon sous l'encoche. Sans icône, c'est par lui qu'on atteint tout,
    /// « Quitter » et les autorisations compris.
    func ouvrirLeMenu() {
        if let bouton = element?.button { bouton.performClick(nil); return }
        guard !ouvert, let lieu = Placement.lieu() else { return }
        ouvert = true
        defer { ouvert = false }
        menuNeedsUpdate(menu)
        NSApp.activate(ignoringOtherApps: true)
        let haut = lieu.ecran.frame.maxY - lieu.haut - 2
        menu.popUp(positioning: nil, at: NSPoint(x: lieu.ecran.frame.midX - menu.size.width / 2, y: haut), in: nil)
    }

    /// L'icône dit d'un coup d'œil si un appel est suivi.
    func rafraichir() {
        let manque = application.map { !($0.verification?.pret ?? true) || $0.attenteDeMacOS != nil } ?? false
        element?.button?.image = Self.icone(enAppel: application?.enAppel ?? false, manque: manque)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let application else { return }
        if let pilote = application.pilote, application.enAppel {
            pendantLAppel(pilote.seance, demo: application.enDemo)
        } else {
            auRepos(application)
        }
        if let message = application.message {
            menu.addItem(.separator())
            information(message)
        }
        if !application.raccourcisRefuses.isEmpty {
            information("Raccourcis déjà pris ailleurs : " + application.raccourcisRefuses.joined(separator: ", "))
        }
        menu.addItem(.separator())
        for cle in Interrupteurs.Cle.allCases {
            let ligne = action(cle.titre, #selector(basculerInterrupteur(_:)))
            ligne.state = application.interrupteur(cle) ? .on : .off
            ligne.representedObject = cle.rawValue
        }
        let icone = action("Icône dans la barre des menus", #selector(basculerIcone))
        icone.state = iconeVoulue ? .on : .off
        menu.addItem(.separator())
        action("Ouvrir le dossier des appels", #selector(ouvrirDossier))
        if !application.enAppel { action("Supprimer le dernier appel…", #selector(supprimerDernier)) }
        // La carte de fin : l'image du dernier appel terminé. Éteinte tant qu'aucun appel n'a laissé de bilan chiffré.
        action("Ouvrir le bilan du dernier appel", #selector(ouvrirCarte)).isEnabled = application.dossierDuDernierAppel != nil
        action("Manuel", #selector(ouvrirManuel)).isEnabled = application.options.manuel != nil
        menu.addItem(.separator())
        action(application.enAppel ? "Terminer l'appel et quitter" : "Quitter Bristol", #selector(quitter), touche: "q", modificateurs: [.command])
    }

    // MARK: Les deux menus

    private func auRepos(_ application: Application) {
        // D'abord ce qui empêche de suivre un appel, et le geste à faire : c'est la première chose à lire.
        if let question = application.attenteDeMacOS {
            information("macOS attend ta réponse : " + question)
            information("Réponds « Autoriser » à sa fenêtre : Bristol continue tout seul.")
            action("Annuler", #selector(annuler)).isEnabled = application.enPreparation
        } else if application.enPreparation {
            information("Je prépare l'écoute : micro, son du Mac, transcription…")
            action("Annuler", #selector(annuler))
        } else if let verification = application.verification, !verification.pret {
            information("Bristol n'est pas prêt à suivre un appel")
            for manque in verification.manques {
                information(manque.constat)
                if let geste = manque.geste { information("    → " + geste) }
            }
            if verification.aDemander { action("Demander les autorisations à macOS", #selector(demanderAutorisations)) }
            if application.transcriptionManque {
                // Sans ce modèle, l'écoute ne transcrit rien. Rien ne se télécharge sans ce clic.
                action("Installer la transcription en français…", #selector(installerTranscription)).isEnabled = !application.installation
            }
            action("Vérifier à nouveau", #selector(recontroler))
        } else if application.verification != nil {
            information("Prêt à suivre un appel")
        } else {
            information("Aucun appel en cours")
        }
        menu.addItem(.separator())
        if let propose = application.suiviPropose {
            // L'heure d'un rendez-vous préparé : la même question que sous l'encoche.
            information("Proposé : " + Texte.couper(propose, a: 60))
            action("Suivre cet appel", #selector(accepterProposition), touche: "s")
            action("Pas cet appel", #selector(ecarterProposition))
            menu.addItem(.separator())
        }
        let ecoute = action("Suivre un appel", #selector(demarrer))
        ecoute.isEnabled = !application.enPreparation
        if !Application.ecouteCompilee {
            ecoute.isEnabled = false
            ecoute.title = "Suivre un appel (écoute non compilée dans cette version)"
        }
        // Quelle fiche servira : la mauvaise fiche, c'est le mauvais type d'appel.
        if let fiche = application.ligneDeLaFiche { information(fiche) }
        action("Préparer le prochain appel", #selector(preparer)).isEnabled = application.options.ficheModele != nil
        action("Rejouer l'appel d'essai", #selector(rejouer))
        if let interrompu = application.appelInterrompu {
            menu.addItem(.separator())
            information("Appel interrompu : " + Texte.couper(interrompu.preparation.titre, a: 44))
            action("Le reprendre", #selector(reprendre)).isEnabled = Application.ecouteCompilee
            action("Le clore et écrire son bilan", #selector(clore))
        }
    }

    private func pendantLAppel(_ seance: Seance, demo: Bool) {
        let etat = EtatSeance(seance)
        let temps = Affiche.temps(ecoule: etat.t, reste: etat.reste).texte
        information(Texte.couper(etat.titre, a: 44) + " · " + temps + (demo ? " (rejoué)" : ""))
        information("Micro : " + Self.piste(coupee: etat.toiCoupe, parle: etat.toiParle) + " · Autre côté : " + Self.piste(coupee: etat.euxCoupe, parle: etat.euxParle))
        information("Conseiller : " + (application?.conseillerServeur ?? Self.conseiller(etat.conseiller)))
        if !etat.annoncee { information("Transcription pas encore annoncée") }
        if let coupee = etat.humeurCoupee {
            // En entretien, ou sans type d'appel sur la fiche, rien n'est lu de l'autre : l'app le dit.
            information(coupee)
        } else if let humeur = etat.humeur {
            // D'après les mots seulement, jamais la voix, et toujours avec la raison.
            information("Humeur de l'échange : \(humeur.etat.mot), \(Texte.couper(humeur.raison, a: 44))")
        }
        if let conseil = etat.trac { information("Conseil sur ta voix : \(conseil.texte) \(conseil.raison)") }

        if !etat.objectifs.isEmpty {
            menu.addItem(.separator())
            for (rang, objectif) in etat.objectifs.enumerated() {
                let ligne = action(objectif.texte, #selector(basculerObjectif(_:)), touche: "\(rang + 1)")
                ligne.state = objectif.atteint ? .on : .off
                ligne.tag = rang
            }
        }

        menu.addItem(.separator())
        action("Masquer la note", #selector(masquer), touche: " ").isEnabled = etat.note != nil
        action("Demander une note maintenant", #selector(aide), touche: "n")
        if !etat.annoncee { action("J'ai annoncé la transcription", #selector(annonceFaite), touche: "t") }
        // La fiche s'est trompée de type : coupe l'humeur et efface ce qui en a été lu, sans retour possible pour cet appel.
        if seance.preparation.type != .entretien { action("C'est un entretien (coupe et efface l'humeur)", #selector(entretien)) }
        menu.addItem(.separator())
        action(etat.enPause ? "Reprendre l'écoute" : "Mettre en pause", #selector(pause), touche: "p")
        action("Terminer l'appel", #selector(terminer), touche: "f")
        if !demo, Application.ecouteCompilee { action("Relancer l'écoute (casque branché, son perdu)", #selector(relancer)) }
    }

    private static func piste(coupee: Bool, parle: Bool) -> String {
        coupee ? "coupé" : parle ? "parle" : "à l'écoute"
    }

    private static func conseiller(_ etat: Seance.EtatConseiller) -> String {
        switch etat {
        case .absent: return "absent (pas de clé API) : les règles de l'app seules"
        case .pret: return "prêt"
        case .muet(let raison): return "muet (\(raison))"
        }
    }

    // MARK: Fabrique des lignes

    @discardableResult
    private func information(_ texte: String) -> NSMenuItem {
        let ligne = NSMenuItem(title: texte, action: nil, keyEquivalent: "")
        ligne.isEnabled = false
        menu.addItem(ligne)
        return ligne
    }

    /// Une ligne cliquable. Les raccourcis affichés sont ceux qui marchent partout (Contrôle + Option).
    @discardableResult
    private func action(
        _ titre: String, _ selecteur: Selector, touche: String = "", modificateurs: NSEvent.ModifierFlags = [.control, .option]
    ) -> NSMenuItem {
        let ligne = NSMenuItem(title: titre, action: selecteur, keyEquivalent: touche)
        ligne.keyEquivalentModifierMask = touche.isEmpty ? [] : modificateurs
        ligne.target = self
        ligne.isEnabled = true
        menu.addItem(ligne)
        return ligne
    }

    // MARK: Actions

    @objc private func demarrer() { application?.demarrerEcoute(origine: "menu « Suivre un appel »") }
    @objc private func supprimerDernier() { application?.supprimerLeDernierAppel() }
    @objc private func accepterProposition() { application?.accepterLaProposition() }
    @objc private func ecarterProposition() { application?.ecarterLaProposition() }
    @objc private func rejouer() { application?.rejouer() }
    @objc private func reprendre() { application?.reprendreInterrompu() }
    @objc private func clore() { application?.cloreInterrompu() }
    @objc private func masquer() { application?.commander(.masquer) }
    @objc private func aide() { application?.commander(.aide) }
    @objc private func annonceFaite() { application?.commander(.annonceFaite) }
    @objc private func entretien() { application?.commander(.entretien) }
    @objc private func pause() { application?.basculerPause() }
    @objc private func terminer() { application?.terminerAppel() }
    @objc private func relancer() { application?.relancerEcoute() }
    @objc private func quitter() { application?.quitter() }
    @objc private func basculerObjectif(_ ligne: NSMenuItem) { application?.basculer(objectif: ligne.tag) }

    @objc private func ouvrirManuel() { application?.ouvrirManuel() }
    @objc private func preparer() { application?.preparerProchainAppel() }
    @objc private func installerTranscription() { application?.installerTranscription() }
    @objc private func basculerInterrupteur(_ ligne: NSMenuItem) {
        guard let cle = (ligne.representedObject as? String).flatMap(Interrupteurs.Cle.init) else { return }
        application?.basculer(interrupteur: cle)
    }
    @objc private func basculerIcone() {
        UserDefaults.standard.set(!iconeVoulue, forKey: Self.cleIcone)
        poserIcone()
        rafraichir()
        application?.dire(iconeVoulue ? nil : "Sans icône : un clic sur l'encoche rouvre ce menu.")
    }
    @objc private func ouvrirCarte() { application?.ouvrirDerniereCarte() }
    @objc private func annuler() { application?.annulerPreparation() }
    @objc private func demanderAutorisations() { application?.demanderLesAutorisations() }
    @objc private func recontroler() { application?.recontroler() }
    @objc private func ouvrirDossier() { application?.ouvrirDossierDesAppels() }

    // MARK: Icône

    /// Le personnage de l'icône, vu de face : sa tête descend du haut de la barre, avec ses deux yeux. Au repos, un
    /// contour et les yeux pleins ; pendant un appel, la tête pleine et les yeux ouverts dedans. Un point à côté : il
    /// lui manque quelque chose pour suivre un appel, son menu dit quoi.
    static func icone(enAppel: Bool, manque: Bool = false) -> NSImage {
        let image = NSImage(size: NSSize(width: 19, height: 16), flipped: false) { _ in
            // La tête : plate en haut (elle sort de l'encoche), ronde en bas.
            let tete = NSBezierPath()
            tete.move(to: NSPoint(x: 2.2, y: 14.6))
            tete.line(to: NSPoint(x: 14.8, y: 14.6))
            tete.line(to: NSPoint(x: 14.8, y: 8.3))
            tete.curve(to: NSPoint(x: 8.5, y: 2), controlPoint1: NSPoint(x: 14.8, y: 4.8), controlPoint2: NSPoint(x: 12, y: 2))
            tete.curve(to: NSPoint(x: 2.2, y: 8.3), controlPoint1: NSPoint(x: 5, y: 2), controlPoint2: NSPoint(x: 2.2, y: 4.8))
            tete.close()
            let yeux = NSBezierPath()
            yeux.appendOval(in: NSRect(x: 5.1, y: 6.6, width: 2.6, height: 4.2))
            yeux.appendOval(in: NSRect(x: 9.3, y: 6.6, width: 2.6, height: 4.2))
            NSColor.black.set()
            if enAppel {
                // Les yeux sont découpés dans la tête pleine.
                tete.append(yeux)
                tete.windingRule = .evenOdd
                tete.fill()
            } else {
                tete.lineWidth = 1.3
                tete.stroke()
                yeux.fill()
            }
            if manque, !enAppel { NSBezierPath(ovalIn: NSRect(x: 15, y: 1, width: 4, height: 4)).fill() }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = enAppel ? "Bristol, appel en cours" : manque ? "Bristol, pas prêt" : "Bristol"
        return image
    }
}
