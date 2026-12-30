import Foundation
import Testing

@testable import BristolCoeur

/// Les limites que l'app ne franchit pas : rien sur l'autre en entretien, rien sur la voix de l'autre, aucun nom sur la carte.
@Suite struct CadreTests {
    @Test func unTitreDEntretienFaitUnEntretien() throws {
        func type(_ titre: String, _ qui: String, _ t: TypeAppel = .prospect) -> TypeAppel {
            Preparation(titre: titre, interlocuteur: qui, type: t).type
        }
        #expect(type("Entretien · développeur", "Hugo") == .entretien)
        #expect(type("Premier échange", "Hugo, recruteur") == .entretien)
        #expect(type("Premier échange", "Sonia, directrice RH", .client) == .entretien)
        #expect(type("Point avec la DRH", "") == .entretien)
        #expect(type("Premier échange", "Léa, chasseuse de têtes") == .entretien)
        #expect(type("Candidature freelance", "Hugo", .autre) == .entretien)
        #expect(type("Premier échange", "Claire, gérante") == .prospect)
        #expect(type("Le rhum de Marie", "Marie") == .prospect)
        #expect(TypeAppel.lire("RH") == .entretien)
        let lue = try JSONDecoder().decode(
            Preparation.self, from: Data(#"{"titre": "Entretien Vitalab", "interlocuteur": "Hugo", "type": "prospect"}"#.utf8))
        #expect(lue.type == .entretien)
    }

    @Test func uneFicheNeSertQuAUnAppelEtAucuneAutreNeLaRemplace() throws {
        let dossier = try dossierTemporaire()
        defer { try? FileManager.default.removeItem(at: dossier) }
        let url = dossier.appendingPathComponent(FichePreparee.nom)
        #expect(FichePreparee.lire(url) == .aucune)
        #expect(FichePreparee.aucune.preparation.type == .autre)
        #expect(FichePreparee.aucune.avertissement == "Appel démarré sans fiche : pas d'objectifs, humeur de l'échange coupée.")
        try Data("{ pas du json".utf8).write(to: url)
        #expect(FichePreparee.lire(url).preparation == .libre())
        #expect(FichePreparee.lire(url).avertissement?.hasPrefix("Fiche illisible (prochain-appel.json)") == true)
        // Une vraie fiche.
        try Data(#"{"titre": "Atelier Durand", "type": "prospect"}"#.utf8).write(to: url)
        let prete = FichePreparee.lire(url)
        #expect(prete.preparation.type == .prospect)
        #expect(prete.avertissement == nil)
        #expect(prete.ligne() == "Fiche prête : Atelier Durand (prospect)")
        let paris = TimeZone(identifier: "Europe/Paris")!
        #expect(FichePreparee.prete(prete.preparation, ecrite: unMatin).ligne(aujourdHui: unMatin + 200_000, fuseau: paris).contains(", écrite le "))
        // L'appel démarre : la fiche part avec lui, le suivant n'en a pas.
        let appel = dossier.appendingPathComponent("appel", isDirectory: true)
        try FileManager.default.createDirectory(at: appel, withIntermediateDirectories: true)
        let rangee = FichePreparee.ranger(url, dans: appel)
        #expect(rangee)
        #expect(FichePreparee.lire(url) == .aucune)
        #expect(FileManager.default.fileExists(atPath: appel.appendingPathComponent("fiche.json").path))
    }

    /// Un appel de prospection où tout a été lu : objections, intérêt, note du conseiller.
    func appelLu() -> Seance {
        var s = seance(fiche([budget], type: .prospect), conseiller: true)
        s.dire(toi(0, 3, "Voilà ce que je vous propose."))
        s.dire(eux(4, 7, "Franchement, c'est trop cher pour nous."))
        _ = s.recevoir(.suggestion(Suggestion(texte: "Objection : demande à quoi elle compare", genre: .objection)), a: 9)
        s.avancer(jusqua: 20)
        s.dire(eux(21, 24, "Mais ça m'intéresse quand même."))
        return s
    }

    @Test func cEstUnEntretienEffaceToutCeQuiAEteLu() {
        var s = appelLu()
        #expect(s.humeur.signaux.count == 2)
        #expect(s.notes.releves.count >= 1)
        #expect(s.journal.contains { $0.texte.contains("trop cher") })
        let effets = s.recevoir(.commande(.entretien), a: 25)
        #expect(s.preparation.type == .entretien)
        #expect(s.humeur.coupure == .entretien)
        #expect(s.humeur.historique.isEmpty && s.humeur.signaux.isEmpty)
        #expect(s.notes.releves.isEmpty)
        #expect(!s.notes.historique.contains { $0.texte.contains("Objection") })
        #expect(s.notes.affichee?.genre != .signalInteret)
        #expect(!s.journal.contains { $0.texte.contains("trop cher") || $0.texte.contains("Objection") || $0.texte.contains("intérêt : ") })
        #expect(journal(effets).contains { $0.hasPrefix("c'est un entretien") })
        // Et plus rien n'est lu ensuite.
        s.dire(eux(30, 33, "C'est hors budget."))
        _ = s.recevoir(.suggestion(Suggestion(texte: "Objection : parle du délai")), a: 35)
        s.avancer(jusqua: 45)
        _ = s.recevoir(.commande(.fin), a: 60)
        #expect(s.humeur.signaux.isEmpty)
        #expect(!s.textes.contains { $0.contains("Objection") })
        let b = BilanChiffre(s)
        #expect(b.type == .entretien)
        #expect(b.humeur.coupure == CoupureHumeur.entretien.phrase)
        #expect(!b.moments.contains { $0.genre == .objection || $0.genre == .interet })
        let bilan = Bilan.rediger(s, date: unMatin)
        #expect(!bilan.contains("Objection :"))
        #expect(!bilan.contains("signe d'intérêt :"))
    }

    @Test func leRejeuDuJournalEffaceAussi() {
        let evenements: [Horodate] = [
            Horodate(0, .commande(.annonceFaite)),
            Horodate(7, .parole(eux(4, 7, "Franchement, c'est trop cher pour nous."))),
            Horodate(9, .suggestion(Suggestion(texte: "Objection : demande à quoi elle compare", genre: .objection))),
            Horodate(24, .parole(eux(21, 24, "Mais ça m'intéresse quand même."))),
            Horodate(25, .commande(.entretien)),
            Horodate(33, .parole(eux(30, 33, "C'est hors budget."))),
        ]
        let s = Seance.rebatir(fiche(type: .prospect), conseillerPresent: false, evenements: evenements)
        #expect(s.preparation.type == .entretien)
        #expect(s.humeur.coupure == .entretien)
        #expect(s.humeur.signaux.isEmpty && s.humeur.historique.isEmpty && s.notes.releves.isEmpty)
        #expect(!s.journal.contains { $0.texte.contains("trop cher") || $0.texte.contains("Objection") })
        #expect(s.paroles.count == 3)
    }

    @Test func enEntretienLeConseillerNeReleveAucuneObjection() throws {
        #expect(!Consignes.direct(pour: .entretien).contains("objection et comment"))
        #expect(!Consignes.direct(pour: .entretien).contains("|objection|"))
        #expect(Consignes.direct(pour: .prospect).contains("|objection|"))
        func genres(_ t: TypeAppel) -> [String] {
            let p = Consignes.schema(pour: t)["properties"] as? [String: Any]
            return (p?["genre"] as? [String: Any])?["enum"] as? [String] ?? []
        }
        #expect(genres(.entretien) == ["question", "fait", "chiffre", "rappel"])
        #expect(genres(.prospect) == ["question", "objection", "fait", "chiffre", "rappel"])
        // Et s'il en envoie une quand même, elle ne passe pas.
        var s = seance(fiche(type: .entretien), conseiller: true)
        s.dire(eux(0, 3, "Le tarif nous paraît au-dessus de la grille."))
        s.avancer(jusqua: 3.8)
        _ = s.recevoir(.conseil(ReponseConseil(note: Suggestion(texte: "Objection : le tarif", genre: .objection)), demande: 1), a: 5)
        s.avancer(jusqua: 12)
        #expect(s.textes.isEmpty)
        #expect(s.journal.contains { $0.texte == "note écartée (en entretien) : l'app ne relève pas d'objection" })
    }

    @Test func leCompteRenduNeParlePasDeLEtatDeLAutre() {
        #expect(Redaction.consignes.contains("Tu ne dis rien de l'humeur, du ton, de l'émotion"))
    }

    @Test func laVoixDeLAutreNEstJamaisMesuree() throws {
        var s = seance()
        _ = s.recevoir(.mesureVoix(FenetreVoix(voix: .eux, debut: 0, fin: 25, hauteur: 220)), a: 25)
        #expect(s.trac.fenetres.isEmpty)
        // Sans casque, le micro entend le haut-parleur : une phrase « Toi » dite pendant qu'il parle peut être la sienne.
        _ = s.recevoir(.activite(.eux, parle: true), a: 30.3)
        _ = s.recevoir(.activite(.eux, parle: false), a: 40.5)
        _ = s.recevoir(.parole(toi(30, 40, phrase(28))), a: 41)
        _ = s.recevoir(.mesureVoix(FenetreVoix(debut: 30, fin: 40, hauteur: 220)), a: 41.2)
        #expect(s.trac.fenetres.isEmpty)
        // Même chose quand c'est la transcription qui le dit.
        s.dire(eux(50, 60, "Alors voilà comment nous travaillons depuis deux ans."))
        _ = s.recevoir(.mesureVoix(FenetreVoix(debut: 52, fin: 58, hauteur: 220)), a: 61)
        #expect(s.trac.fenetres.isEmpty)
        // Quand sa piste est coupée, on ne sait pas s'il parle : rien n'est mesuré.
        _ = s.recevoir(.piste(.eux, vivante: false), a: 70)
        _ = s.recevoir(.mesureVoix(FenetreVoix(debut: 71, fin: 81, hauteur: 120)), a: 81)
        _ = s.recevoir(.piste(.eux, vivante: true), a: 90)
        _ = s.recevoir(.mesureVoix(FenetreVoix(debut: 80, fin: 92, hauteur: 120)), a: 92)
        #expect(s.trac.fenetres.isEmpty)
        // Seul à parler : mesuré.
        _ = s.recevoir(.mesureVoix(FenetreVoix(debut: 100, fin: 110, hauteur: 120)), a: 110)
        #expect(s.trac.fenetres.count == 1)
        // Un journal d'avant, sans le champ « voix », se relit.
        let vieux = try JSONDecoder().decode(FenetreVoix.self, from: Data(#"{"debut": 1, "fin": 4, "debit": 170}"#.utf8))
        #expect(vieux == FenetreVoix(debut: 1, fin: 4, debit: 170))
    }

    @Test func laRepriseRespecteCeQuiAEteCoupeDepuis() {
        let evenements = [Horodate(7, .parole(eux(4, 7, "C'est trop cher pour nous.")))]
        func reprise(journal: Bool, actuel: Bool) -> Seance {
            var r = Reglages(); r.humeur = journal; r.trac = journal
            var a = Reglages(); a.humeur = actuel; a.trac = actuel
            let i = Magasin.Interrompue(
                dossier: racine, debut: unMatin, preparation: fiche(type: .prospect), evenements: evenements, conseillerPresent: false,
                reglages: r)
            return i.rebatir(conseillerPresent: false, reglages: a)
        }
        #expect(reprise(journal: true, actuel: false).humeur.coupure == .reglage)
        #expect(!reprise(journal: true, actuel: false).reglages.trac)
        #expect(reprise(journal: false, actuel: true).humeur.coupure == .reglage)
        #expect(reprise(journal: true, actuel: true).humeur.signaux.count == 1)
    }

    @Test func aucunNomSurLaCarte() {
        let a = Anonymat(interlocuteur: "Hugo Martin, gérant de Vitalab")
        #expect(a.noms.map(\.texte) == ["Hugo Martin", "Vitalab", "Martin", "Hugo"])
        #expect(a.retirer("Le budget d'Hugo") == "Le budget de l'autre")
        #expect(a.retirer("Savoir ce qu'Hugo décide") == "Savoir ce que l'autre décide")
        #expect(a.retirer("Hugo Martin signe") == "L'autre signe")
        #expect(a.retirer("Le délai de Vitalab") == "Le délai de l'entreprise")
        #expect(a.retirer("Appeler M. Martin") == "Appeler l'autre")
        #expect(a.retirer("LE BUDGET DE VITALAB") == "LE BUDGET DE l'entreprise")
        #expect(a.retirer("Hugolin et Martine") == "Hugolin et Martine")
        #expect(Anonymat(interlocuteur: "Dr Martin").retirer("Relancer Dr Martin") == "Relancer l'autre")
        #expect(Anonymat(interlocuteur: "Un prospect").noms.isEmpty)
        #expect(Anonymat(interlocuteur: "").retirer("Budget") == "Budget")

        let objectif = Objectif(id: "budget", texte: "Le budget d'Hugo chez Vitalab", rappel: "le budget")
        var s = Seance(
            Preparation(titre: "Point", interlocuteur: "Hugo Martin, gérant de Vitalab", type: .prospect, objectifs: [objectif]),
            conseillerPresent: false)
        s.dire(eux(0, 4, "C'est trop cher."))
        let carte = Carte(BilanChiffre(s), date: nil)
        #expect(carte.objectifs.map(\.texte) == ["Le budget de l'autre chez l'entreprise"])
        let tout = carte.lignes.joined(separator: "\n")
        for nom in ["Hugo", "Martin", "Vitalab"] { #expect(!tout.contains(nom), "\(nom)") }
    }

    @Test func leTypeCorrigeApresCoupVideLaCarteDeLHumeur() throws {
        var s = seance(fiche([budget], type: .prospect))
        s.dire(toi(0, 40, "Vous aviez prévu quel budget pour ce projet ?"))
        s.dire(eux(41, 70, "On a prévu autour de trois mille euros, ça m'intéresse."))
        s.dire(eux(71, 75, "Vous commencez quand ?"))
        _ = s.recevoir(.commande(.fin), a: 80)
        let data = try #require(BilanChiffre(s).json())
        let texte = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\"type\" : \"prospect\"", with: "\"type\" : \"entretien\"")
        let corrige = try JSONDecoder().decode(BilanChiffre.self, from: Data(texte.utf8))
        #expect(corrige.type == .entretien)
        let c = Carte(corrige, date: nil)
        #expect(c.humeur == .coupee("Coupée : en entretien, l'app ne calcule ni humeur, ni objection, ni signe d'intérêt."))
        #expect(!c.raisons.contains { $0.texte.contains("Échange") })
        // 10 − 3 − 1, puis +3 pour l'objectif et +1 pour l'absence de long monologue.
        #expect(c.note == "10")
        // Un type inconnu ne montre rien non plus.
        let autre = try JSONDecoder().decode(
            BilanChiffre.self, from: Data(texte.replacingOccurrences(of: "\"type\" : \"entretien\"", with: "\"type\" : \"visite\"").utf8))
        #expect(Carte(autre, date: nil).humeur == .coupee("Coupée : la fiche ne dit pas quel type d'appel c'est."))
    }

    @Test func leBilanSeRelitMemeAvecUnChampEnMoins() throws {
        let minimal = try JSONDecoder().decode(BilanChiffre.self, from: Data(#"{"duree": 60, "type": "Prospect", "titre": "Essai"}"#.utf8))
        #expect(minimal.type == .prospect)
        #expect(minimal.tics.total == 0)
        #expect(Carte(minimal, date: nil).note == nil)
        #expect(throws: BilanChiffre.Erreur.tropRecent(9)) {
            try JSONDecoder().decode(BilanChiffre.self, from: Data(#"{"duree": 60, "version": 9}"#.utf8))
        }
    }

    @Test func lePrenomNEstNiUnArticleNiUnTitre() {
        for qui in ["Un prospect", "Une cliente", "Le gérant", "L'équipe achats", "Dr Martin", "Me Durand", "Madame Petit", "M. Petit", ""] {
            #expect(Depliee.prenom(qui) == "Eux", "\(qui)")
        }
        #expect(Depliee.prenom("Claire, gérante") == "Claire")
        #expect(Depliee.prenom("Jean-Marc Petit") == "Jean-Marc")
    }
}

/// Le temps qu'Antonin parle sans rendre la parole, dans les cas qui trompaient l'ancien calcul.
@Suite struct MonologueTests {
    @Test func dixQuestionsEtDesReponsesCourtesNeFontPasUnMonologue() {
        var s = seance()
        for k in 0..<10 {
            let t = Double(k) * 13
            s.dire(toi(t, t + 10, "Et est-ce que c'est vous qui décidez de ce genre de projet ?"))
            s.dire(eux(t + 10.5, t + 11.5, "Oui."))
        }
        _ = s.recevoir(.commande(.fin), a: 135)
        #expect(s.montree("Rends-lui la parole") == nil)
        #expect(s.plusLongMonologue == 10)
    }

    @Test func uneAttenteNEstPasUnMonologue() {
        var s = seance()
        s.dire(toi(0, 2, "Attendez, je cherche le document."))
        s.dire(toi(125, 130, "Voilà, je l'ai retrouvé."))
        _ = s.recevoir(.commande(.fin), a: 135)
        #expect(s.montree("Rends-lui la parole") == nil)
        #expect(s.plusLongMonologue == 5)
    }

    @Test func laReponsePasEncoreTranscriteNEstPasComptee() {
        // Comme en vrai : la voix d'abord, le texte deux à quatre secondes plus tard, parfois dans le désordre.
        var s = seance()
        _ = s.recevoir(.activite(.toi, parle: true), a: 0)
        _ = s.recevoir(.activite(.toi, parle: false), a: 40)
        _ = s.recevoir(.activite(.eux, parle: true), a: 41)
        s.avancer(jusqua: 65)
        #expect(s.montree("Rends-lui la parole") == nil)
        _ = s.recevoir(.activite(.eux, parle: false), a: 66)
        _ = s.recevoir(.activite(.toi, parle: true), a: 67)
        s.avancer(jusqua: 69)
        _ = s.recevoir(.parole(eux(41, 66, "Alors chez nous les commandes arrivent par le site et par téléphone.")), a: 69)
        _ = s.recevoir(.parole(toi(0, 40, "Voilà comment je travaille avec mes clients.")), a: 70)
        s.avancer(jusqua: 90)
        _ = s.recevoir(.activite(.toi, parle: false), a: 90)
        _ = s.recevoir(.parole(toi(67, 90, "Je vois, et je vous propose de commencer par là.")), a: 93)
        s.avancer(jusqua: 95)
        #expect(s.montree("Rends-lui la parole") == nil)
        _ = s.recevoir(.commande(.fin), a: 100)
        #expect(s.plusLongMonologue == 40)
        #expect(s.debutPlusLongMonologue == 0)
    }

    @Test func uneDeuxiemeFoisLAlerteRevient() {
        var s = seance()
        s.dire(toi(0, 70, "Je vous explique comment je travaille, étape par étape."))
        s.dire(eux(71, 80, "D'accord, je comprends très bien votre façon de faire."))
        s.avancer(jusqua: 200)
        s.dire(toi(200, 270, "Et maintenant je vous explique la suite, étape par étape."))
        #expect(s.textes.filter { $0 == "Rends-lui la parole." }.count == 2)
    }

    @Test func uneCoupureOuUnePauseCoupeLeMonologue() {
        func t(_ de: Double, _ a: Double, _ mots: Int? = nil) -> Monologue.Tour { Monologue.Tour(de: de, a: a, mots: mots) }
        let m = Monologue.suite(toi: [t(0, 30), t(40, 60)], eux: [], questions: [], phrases: [], trous: [(de: 31, a: 39)], motsReponse: 4)
        #expect(m.map(\.duree) == [30, 20])
        // Huit secondes de silence le finissent, trois non.
        let silence = Monologue.suite(toi: [t(0, 30), t(33, 60), t(69, 80)], eux: [], questions: [], phrases: [], trous: [], motsReponse: 4)
        #expect(silence.map(\.duree) == [57, 11])
        // Un « d'accord » au milieu n'est pas une réponse.
        let accord = Monologue.suite(toi: [t(0, 30), t(32, 60)], eux: [t(30.5, 31, 2)], questions: [], phrases: [30], trous: [], motsReponse: 4)
        #expect(accord.map(\.duree) == [58])
    }
}

/// La même commande dans l'app, avec ses fichiers.
@MainActor @Suite struct EntretienDansLesFichiersTests {
    @Test func lesNotesEcritesDansNotesMdSontRetireesAussi() throws {
        let dossier = try dossierTemporaire()
        defer { try? FileManager.default.removeItem(at: dossier) }
        let e = try Magasin(racine: dossier).ouvrir(fiche(type: .prospect), date: unMatin)
        let p = Pilote(seance: Seance(fiche(type: .prospect), conseillerPresent: false), debut: unMatin, ecriture: e, notesExternes: true, horloge: { 60 })
        p.recevoir(.commande(.annonceFaite))
        p.recevoir(.suggestion(Suggestion(texte: "Objection : demande à quoi elle compare", genre: .objection)))
        #expect(lire(e.notes).contains("Objection : demande"))
        p.recevoir(.commande(.entretien))
        #expect(!lire(e.notes).contains("Objection"))
        #expect(p.seance.preparation.type == .entretien)
    }
}
