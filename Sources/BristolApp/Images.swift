import AppKit
import BristolCoeur
import SwiftUI

/// Les images que l'app fabrique elle-même, sans capture d'écran, donc sans autorisation de macOS.
@MainActor
enum Images {
    /// Ce qu'une vue affiche en ce moment, en PNG.
    @discardableResult
    static func photographier(_ vue: NSView, vers url: URL) -> Bool {
        let cadre = vue.bounds
        guard cadre.width > 0, cadre.height > 0, let image = vue.bitmapImageRepForCachingDisplay(in: cadre) else { return false }
        vue.cacheDisplay(in: cadre, to: image)
        return ecrire(image, vers: url)
    }

    /// Une vue dessinée hors écran, en PNG.
    @discardableResult
    static func dessiner<V: View>(_ vue: V, vers url: URL, echelle: CGFloat = 2) -> Bool {
        let moteur = ImageRenderer(content: vue)
        moteur.scale = echelle
        guard let image = moteur.cgImage else { return false }
        return ecrire(NSBitmapImageRep(cgImage: image), vers: url)
    }

    /// Écrit la carte de fin d'appel dans le dossier de l'appel (`carte.png`), ou dans `image` si on en donne une.
    /// Rend l'adresse de l'image, ou `nil` si elle n'a pas pu être écrite. Rien ne s'affiche à l'écran.
    @discardableResult
    static func carte(_ carte: Carte, dans dossier: URL, image: URL? = nil) -> URL? {
        let url = image ?? dossier.appendingPathComponent(Carte.fichier)
        return dessiner(FeuilleCarte(carte: carte), vers: url) ? url : nil
    }

    /// Ce que la casquette noircit dans la barre des menus, à gauche et à droite de l'encoche, en points : la vue
    /// est dessinée hors écran et on regarde la ligne du milieu de la barre. `nil` si le dessin échoue.
    static func emprise(_ affiche: Affiche, encoche: Encoche, depliee: Depliee? = nil) -> (gauche: CGFloat, droite: CGFloat)? {
        let largeur = Placement.taille.width
        let vue = Casquette(affiche: affiche, encoche: encoche, depliee: depliee, anime: false)
            .frame(width: largeur, alignment: .top)
        let moteur = ImageRenderer(content: vue)
        moteur.scale = 1
        guard let image = moteur.cgImage else { return nil }
        let points = NSBitmapImageRep(cgImage: image)
        let ligne = Int(encoche.haut / 2)
        guard ligne < points.pixelsHigh else { return nil }
        let noirs = (0..<points.pixelsWide).filter { (points.colorAt(x: $0, y: ligne)?.alphaComponent ?? 0) > 0.5 }
        guard let premier = noirs.first, let dernier = noirs.last else { return (0, 0) }
        let milieu = CGFloat(points.pixelsWide) / 2
        return (milieu - encoche.largeur / 2 - CGFloat(premier), CGFloat(dernier + 1) - milieu - encoche.largeur / 2)
    }

    private static func ecrire(_ image: NSBitmapImageRep, vers url: URL) -> Bool {
        guard let png = image.representation(using: .png, properties: [:]) else { return false }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try png.write(to: url)
            return true
        } catch {
            return false
        }
    }
}

/// Un état de l'encoche tiré du moteur, avec sa légende.
struct EtatTemoin: Identifiable {
    let id: Int
    let legende: String
    let affiche: Affiche
    /// Ce que la casquette montre dépliée, si cet état est un survol.
    var depliee: Depliee?
}

/// Les états de l'encoche pendant un appel rejoué : rien n'est dessiné à la main, tout sort du moteur.
enum EtatsTemoins {
    static func tirer(du scenario: Scenario) -> [EtatTemoin] {
        var notes: [(t: Double, affiche: Affiche)] = []
        var repos: (t: Double, affiche: Affiche)?
        var attente: (t: Double, affiche: Affiche)?
        var derniere: String?
        // La ligne de repos avec chacun des trois repères de l'humeur, au premier instant sans note.
        var humeurs: [PointHumeur.Etat: (t: Double, affiche: Affiche)] = [:]
        // La casquette dépliée au milieu de l'appel : une fois les deux tiers passés, à la première note à l'écran.
        var survol: (t: Double, affiche: Affiche, depliee: Depliee)?
        var entreDeux: (t: Double, affiche: Affiche, depliee: Depliee)?
        // Au même instant que le survol : ce que la casquette montrerait en pause, et pendant que l'appel se termine.
        var enPause: (affiche: Affiche, depliee: Depliee)?
        var enFin: Depliee?
        let trace = Rejeu.jouer(
            scenario, chronologie: scenario.chronologie, verite: scenario.paroles, duree: scenario.duree,
            observateur: { t, seance in
                let affiche = Affiche(EtatSeance(seance))
                if repos == nil, t >= 12, affiche.note == nil, affiche.fete == nil, !affiche.enAttente { repos = (t, affiche) }
                if let etat = affiche.humeur, humeurs[etat] == nil, affiche.note == nil, affiche.fete == nil { humeurs[etat] = (t, affiche) }
                if attente == nil, affiche.enAttente { attente = (t, affiche) }
                if survol == nil, t >= 0.66 * scenario.duree, affiche.note?.forme == .souffle, !seance.terminee {
                    survol = (t, affiche, Depliee(seance))
                    enFin = Depliee(seance, finEnCours: true)
                    var copie = seance
                    _ = copie.recevoir(.commande(.pause), a: t)
                    enPause = (Affiche(EtatSeance(copie)), Depliee(copie))
                }
                // Puis entre deux notes : la dernière partie est rappelée en haut, en demi-teinte.
                if survol != nil, entreDeux == nil, affiche.note == nil, affiche.fete == nil, !seance.terminee {
                    let depliee = Depliee(seance, epinglee: true)
                    if depliee.rappel != nil { entreDeux = (t, affiche, depliee) }
                }
                let texte = affiche.note?.texte
                if texte != derniere {
                    derniere = texte
                    if texte != nil { notes.append((t, affiche)) }
                }
            })

        var etats: [EtatTemoin] = []
        func ajouter(_ legende: String, _ affiche: Affiche) {
            etats.append(EtatTemoin(id: etats.count, legende: legende, affiche: affiche))
        }

        // L'appel commence : le personnage descend le dire, puis remonte dans le bandeau.
        var ouverture = Seance(scenario.preparation, conseillerPresent: false)
        _ = ouverture.recevoir(.tic, a: 1)
        ajouter("0:01 · l'appel commence : il descend le dire", Affiche(EtatSeance(ouverture)))
        var sansFiche = Seance(.libre(), conseillerPresent: false)
        _ = sansFiche.recevoir(.tic, a: 1)
        ajouter("0:01 · un appel sans fiche se voit aussi", Affiche(EtatSeance(sansFiche)))
        _ = sansFiche.recevoir(.tic, a: 200)
        ajouter("3:20 · appel sans fiche, au repos : le point d'écoute, rien d'autre ne dépasse de l'encoche", Affiche(EtatSeance(sansFiche)))
        if let repos { ajouter("\(Texte.duree(repos.t)) · au repos : le point d'écoute et l'anneau des objectifs, collés à l'encoche", repos.affiche) }
        for n in notes {
            let nature: String
            switch n.affiche.note?.forme {
            case .souffle?: nature = "question à poser : « ? » jaune"
            case .fait?: nature = "fait vérifié : coche verte"
            case .chiffre?: nature = "chiffre : « # » bleu"
            case .objectif?: nature = "objectif atteint"
            case .rappel?: nature = "rappel de l'app"
            case .carton?: nature = "carton"
            case .objection?: nature = "une objection relevée dans ses mots (rond creux)"
            case .interet?: nature = "un signe d'intérêt relevé dans ses mots (rond plein)"
            case .voix?: nature = "conseil sur ta voix (trois barres)"
            case nil: nature = "note"
            }
            ajouter("\(Texte.duree(n.t)) · \(nature)", n.affiche)
        }
        if let attente { ajouter("\(Texte.duree(attente.t)) · une note attend la fin de sa phrase : il lève la main", attente.affiche) }

        // Ce que le conseiller souffle, type par type : une couleur, un signe et un mouvement pour chacun.
        func soufflee(_ ligne: String, _ legende: String) {
            var s = Seance(scenario.preparation, conseillerPresent: false)
            _ = s.recevoir(.commande(.annonceFaite), a: 0)
            _ = s.recevoir(.tic, a: 20)
            switch Soufflee.lire(ligne) {
            case .note(let note)?: _ = s.recevoir(.suggestion(note), a: 20.2)
            case .objectif(let constat)?: _ = s.recevoir(.constat(constat), a: 20.2)
            case nil: break
            }
            _ = s.recevoir(.tic, a: 21.5)
            ajouter(legende, Affiche(EtatSeance(s)))
        }
        soufflee("Demande qui signe le devis", "le conseiller souffle une question : « ? » jaune")
        soufflee("[fait] Leur site répond bien, vérifié à l'instant", "un fait vérifié : coche verte, qui rebondit en arrivant")
        soufflee("[chiffre] 3 000 € annoncés, 2 400 € sur le devis", "un chiffre : « # » bleu, qui bascule en arrivant")
        soufflee("[alerte] Erreur 500 sur tout le site", "une alerte : carton rouge tout de suite, il sursaute")
        if let premier = scenario.preparation.objectifs.first {
            soufflee("[objectif:\(premier.id)] la phrase qui le prouve", "un objectif est coché : il saute de joie, la pastille devient une coche verte")
        }

        for etat in PointHumeur.Etat.allCases {
            guard let h = humeurs[etat] else { continue }
            let forme = etat == .froid ? "jauge vide" : etat == .tiede ? "jauge à moitié" : "jauge pleine"
            ajouter("\(Texte.duree(h.t)) · l'échange \(SyntheseHumeur.Niveau(etat).mot) : la petite jauge à côté du point le dit, le détail se lit en posant la souris", h.affiche)
        }
        // Le même appel déclaré comme un entretien : rien n'est lu de l'autre, aucun repère n'est dessiné.
        var recrutement = scenario
        recrutement.preparation.type = .entretien
        var entretien: (t: Double, affiche: Affiche, depliee: Depliee)?
        _ = Rejeu.jouer(
            recrutement, chronologie: recrutement.chronologie, verite: recrutement.paroles, duree: recrutement.duree,
            observateur: { t, seance in
                let affiche = Affiche(EtatSeance(seance))
                if entretien == nil, t >= 0.7 * scenario.duree, affiche.note == nil, affiche.fete == nil { entretien = (t, affiche, Depliee(seance)) }
            })
        if let entretien { ajouter("\(Texte.duree(entretien.t)) · en entretien : aucun repère d'humeur", entretien.affiche) }

        // Une piste qui ne donne plus rien : le carton tombe tout de suite et l'étiquette remplace la lampe.
        var coupee = Seance(scenario.preparation, conseillerPresent: false)
        _ = coupee.recevoir(.activite(.eux, parle: true), a: 4)
        _ = coupee.recevoir(.activite(.eux, parle: false), a: 9)
        _ = coupee.recevoir(.piste(.eux, vivante: false), a: 40)
        _ = coupee.recevoir(.tic, a: 40.2)
        ajouter("une voix n'arrive plus : le carton sous l'encoche, le témoin passe au jaune", Affiche(EtatSeance(coupee)))

        var pause = Seance(scenario.preparation, conseillerPresent: false)
        _ = pause.recevoir(.tic, a: 30)
        _ = pause.recevoir(.commande(.pause), a: 31)
        ajouter("en pause : deux barres grises à la place du point", Affiche(EtatSeance(pause)))

        let fin = Affiche(EtatSeance(trace.seance), carteEcrite: true)
        ajouter("\(Texte.duree(trace.seance.t)) · fin de l'appel : ses yeux sourient, le bilan est écrit", fin)
        // Hors appel : ce que l'app annonce d'elle-même, à l'ouverture ou quand macOS attend une réponse.
        ajouter("à l'ouverture, s'il manque quelque chose", Affiche(annonce: "Bristol n'est pas prêt", detail: "Il manque : le micro, le son du Mac."))
        ajouter("quand une fenêtre de macOS attend", Affiche(annonce: "macOS te pose une question", detail: "Réponds « Autoriser » : le micro."))

        // La souris se pose sur la casquette : elle se déplie.
        if let survol {
            etats.append(
                EtatTemoin(
                    id: etats.count, legende: "\(Texte.duree(survol.t)) · la souris est dessus : le fil, les objectifs et leur preuve, les touches",
                    affiche: survol.affiche, depliee: survol.depliee))
        }
        if let entreDeux {
            etats.append(
                EtatTemoin(
                    id: etats.count, legende: "\(Texte.duree(entreDeux.t)) · gardée ouverte entre deux notes : la dernière est rappelée en haut",
                    affiche: entreDeux.affiche, depliee: entreDeux.depliee))
        }
        if let entretien {
            etats.append(
                EtatTemoin(
                    id: etats.count, legende: "\(Texte.duree(entretien.t)) · en entretien : la rangée « Humeur » dit qu'elle est coupée, et pourquoi",
                    affiche: entretien.affiche, depliee: entretien.depliee))
        }
        etats.append(
            EtatTemoin(
                id: etats.count, legende: "\(Texte.duree(trace.seance.t)) · la souris est dessus après la fin de l'appel",
                affiche: fin, depliee: Depliee(trace.seance, dossier: true, carte: true)))

        // Avant l'annonce de la transcription, la rangée porte ses cinq touches : c'est le cas le plus serré.
        var debut = Seance(scenario.preparation, conseillerPresent: true)
        _ = debut.recevoir(.parole(Parole(voix: .eux, debut: 2, fin: 5, texte: "Bonjour Antonin, je vous écoute.")), a: 5)
        _ = debut.recevoir(.tic, a: 9)
        etats.append(
            EtatTemoin(
                id: etats.count, legende: "avant l'annonce de la transcription : la rangée a ses cinq touches",
                affiche: Affiche(EtatSeance(debut)), depliee: Depliee(debut)))
        if let survol, let enPause {
            etats.append(
                EtatTemoin(
                    id: etats.count, legende: "\(Texte.duree(survol.t)) · en pause : « Une note » garde sa place, éteinte",
                    affiche: enPause.affiche, depliee: enPause.depliee))
        }
        if let survol, let enFin {
            etats.append(
                EtatTemoin(
                    id: etats.count, legende: "\(Texte.duree(survol.t)) · après « Confirmer », en direct : elle attend les derniers mots",
                    affiche: survol.affiche, depliee: enFin))
        }
        return etats
    }
}

/// La feuille des états : une vignette par état, sous une encoche dessinée.
struct FeuilleEtats: View {
    let etats: [EtatTemoin]
    var colonnes = 3

    /// Les états repliés d'abord, par rangées ; les états dépliés, plus hauts, sur leur propre rangée à la fin.
    private var lignes: [[EtatTemoin]] {
        let replies = etats.filter { $0.depliee == nil }
        let deplies = etats.filter { $0.depliee != nil }
        func rangees(_ liste: [EtatTemoin]) -> [[EtatTemoin]] {
            stride(from: 0, to: liste.count, by: colonnes).map { Array(liste[$0..<min($0 + colonnes, liste.count)]) }
        }
        return rangees(replies) + rangees(deplies)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: "Bristol · les états de l'encoche")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color(red: 0.1, green: 0.1, blue: 0.1))
                Text(verbatim: "Chaque vignette est dessinée par l'app à partir de l'état du moteur pendant l'appel d'essai rejoué. Ce n'est pas une photo d'écran.")
                    .font(.system(size: 12))
                    .foregroundStyle(Color(red: 0.35, green: 0.35, blue: 0.35))
            }
            ForEach(0..<lignes.count, id: \.self) { i in
                HStack(alignment: .top, spacing: 20) {
                    ForEach(lignes[i]) { etat in
                        Vignette(etat: etat)
                    }
                }
            }
        }
        .padding(28)
        .frame(width: 56 + CGFloat(colonnes) * Vignette.largeur + CGFloat(colonnes - 1) * 20, alignment: .leading)
        .background(Color(red: 0.955, green: 0.95, blue: 0.935))
    }
}

private struct Vignette: View {
    static let largeur: CGFloat = 570
    let etat: EtatTemoin

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ZStack(alignment: .top) {
                // Le haut d'un écran : le bureau, la barre des menus, l'encoche.
                Color(red: 0.2, green: 0.22, blue: 0.25)
                VStack(spacing: 0) {
                    ZStack(alignment: .top) {
                        Color(red: 0.13, green: 0.14, blue: 0.16)
                        UnevenRoundedRectangle(
                            cornerRadii: RectangleCornerRadii(topLeading: 0, bottomLeading: 7, bottomTrailing: 7, topTrailing: 0),
                            style: .continuous
                        )
                        .fill(Color.black)
                        .frame(width: 150)
                    }
                    .frame(height: 24)
                    Spacer(minLength: 0)
                }
                // La casquette entoure l'encoche : son bandeau est à la hauteur de la caméra.
                Casquette(affiche: etat.affiche, encoche: Encoche(largeur: 150, haut: 24), depliee: etat.depliee, anime: false)
            }
            .frame(width: Self.largeur, height: etat.depliee == nil ? 128 : 128 + Mesure.corps + 12)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(verbatim: etat.legende)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color(red: 0.2, green: 0.2, blue: 0.2))
                .frame(width: Self.largeur, alignment: .leading)
        }
    }
}
