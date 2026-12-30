import Foundation
import Testing

@testable import BristolCoeur

/// Le test de bout en bout : un appel entier rejoué, et ce qu'on doit y voir.
@Suite struct RejeuTests {
    let scenario: Scenario

    init() throws {
        scenario = try Scenario(fichier: racine.appendingPathComponent("scenarios/appel-fictif.json"))
    }

    @Test func leScenarioEstBienForme() {
        #expect(scenario.repliques.count == 25)
        #expect(scenario.preparation.objectifs.map(\.id) == ["budget", "decideur", "date"])
        let paroles = scenario.paroles
        #expect(zip(paroles, paroles.dropFirst()).allSatisfy { $0.fin <= $1.debut })
        #expect(scenario.duree > 200 && scenario.duree < 300)
        // Chaque réponse écrite suit une phrase de l'interlocuteur.
        #expect(scenario.reponses.allSatisfy { scenario.repliques.indices.contains($0.apres) && scenario.repliques[$0.apres].voix == .eux })
        // Trois événements par phrase : la voix démarre, s'arrête, puis le texte arrive.
        #expect(scenario.chronologie.count == 75)
        #expect(zip(scenario.chronologie, scenario.chronologie.dropFirst()).allSatisfy { $0.t <= $1.t })
    }

    @Test func lAppelFictifTientToutesSesAttentes() {
        let trace = Rejeu.jouer(scenario)
        let verdict = Verdict(trace, scenario)
        #expect(verdict.reussi, "\(verdict.texte)")
        // Une ligne par attente, plus les neuf règles qui valent pour tout appel (dont : la carte de fin
        // ne nomme pas l'autre).
        #expect(verdict.lignes.count == scenario.attendus.count + 9)
        let s = trace.seance
        #expect(s.terminee)
        #expect(s.annoncee)
        #expect(s.incidents.isEmpty)
        #expect(s.objectifs.atteints == ["budget", "decideur", "date"])
        #expect(s.objectifs.preuves["budget"]?.par == .indices)
        #expect(s.objectifs.preuves["decideur"]?.par == .conseiller)
        #expect(s.paroles.count == 25)
        // Peu de notes : c'est le but. L'étude d'usage en comptait une toutes les cinquante secondes, soit cinq ici au moins.
        let duConseiller = s.notes.historique.filter { $0.source == .conseiller }
        #expect(duConseiller.count == 4, "\(s.notes.historique.map(\.texte))")
        #expect(s.plusLongMonologue > 70)
    }

    @Test func lEntretienFictifProuveQueLHumeurEstCoupee() throws {
        let entretien = try Scenario(fichier: racine.appendingPathComponent("scenarios/entretien-fictif.json"))
        #expect(entretien.preparation.type == .entretien)
        let trace = Rejeu.jouer(entretien, conseiller: false)
        let verdict = Verdict(trace, entretien)
        #expect(verdict.reussi, "\(verdict.texte)")
        #expect(verdict.lignes.contains { $0.ok && $0.quoi == "humeur de l'échange coupée" })
        // Les mêmes mots, dans un appel de prospection, seraient lus : c'est bien le type d'appel qui coupe.
        #expect(trace.seance.paroles.contains { $0.voix == .eux && $0.texte.contains("trop cher") })
        #expect(trace.seance.humeur.signaux.isEmpty)
        #expect(!trace.seance.journal.contains { $0.texte.contains("objection") || $0.texte.contains("humeur") })
    }

    @Test func leRejeuDonneToujoursLeMemeResultat() {
        let a = Rejeu.jouer(scenario)
        let b = Rejeu.jouer(scenario)
        #expect(a.seance.notes.historique == b.seance.notes.historique)
        #expect(a.seance.journal == b.seance.journal)
        #expect(Bilan.rediger(a.seance, date: unMatin) == Bilan.rediger(b.seance, date: unMatin))
    }

    @Test func sansConseillerLesReglesTiennentLEssentiel() {
        let trace = Rejeu.jouer(scenario, conseiller: false)
        let s = trace.seance
        #expect(trace.demandes.isEmpty)
        #expect(s.etatConseiller == .absent)
        #expect(s.notes.historique.allSatisfy { $0.source == .regle })
        #expect(s.montree("Rends-lui la parole") != nil)
        #expect(s.montree("Reste 2 min") != nil)
        #expect(s.montree("Reste 1 min : qui décide") != nil)
        #expect(s.objectifs.atteints == ["budget", "date"])
        #expect(s.montree("Dis que") == nil)
    }

    @Test func uneVoixPerdueEstSignaleeDansLaSeconde() {
        var coupe = scenario
        coupe.pannes = [Scenario.Panne(voix: .eux, de: 100, a: 130)]
        let s = Rejeu.jouer(coupe).seance
        let alerte = s.montree("Je n'entends plus l'autre côté")
        #expect(alerte.map { $0.depuis >= 100 && $0.depuis <= 100.2 } == true)
        let retour = s.montree("J'entends de nouveau")
        #expect(retour.map { $0.depuis >= 130 && $0.depuis <= 131 } == true)
        #expect(s.incidents == [Seance.Incident(voix: .eux, de: 100, a: 130)])
        // La phrase dite pendant la coupure manque, et le bilan le dit.
        #expect(s.paroles.count == 24)
        #expect(Bilan.rediger(s, date: unMatin).contains("Plus de son pour l'autre côté de 1:40 à 2:10 (30 s)."))
    }

    @Test func unConseillerEnPanneNeBloquePasLAppel() {
        var panne = scenario
        panne.reponses = scenario.repliques.indices.map { Scenario.Reponse(apres: $0, delai: 0.5, note: nil, genre: nil, sujet: nil, objectifs: nil, echec: "hors ligne") }
        let s = Rejeu.jouer(panne).seance
        #expect(s.terminee)
        #expect(s.montree("Conseiller muet") != nil)
        if case .muet = s.etatConseiller {} else { Issue.record("le conseiller devrait être muet") }
        #expect(s.notes.historique.allSatisfy { $0.source == .regle })
        #expect(s.montree("Rends-lui la parole") != nil)
        // Après trois échecs, les demandes s'espacent : on n'insiste pas à chaque phrase.
        #expect(s.demandes < 10)
    }

    @Test func uneReponseTropLenteEstAbandonnee() {
        var lent = scenario
        lent.reponses = scenario.reponses.map { r in
            var r = r
            if r.apres == 13 { r.delai = 13 }
            return r
        }
        let s = Rejeu.jouer(lent).seance
        #expect(s.journal.contains { $0.texte.contains("abandonnée") })
        // Sa note arrive trop tard pour être utile : elle n'est pas montrée.
        #expect(s.journal.contains { $0.texte.hasPrefix("note écartée (trop tard) : Un devis") })
        #expect(s.montree("devis sous") == nil)
        // Son constat sert quand même : cocher un objectif ne dérange personne.
        #expect(s.objectifs.preuves["decideur"]?.par == .conseiller)
        // Un seul retard ne rend pas le conseiller muet, et la note suivante passe.
        #expect(s.etatConseiller == .pret)
        #expect(s.montree("300 ou 80") != nil)
    }
}

struct RedacteurFixe: Redacteur {
    var texte: String
    var nom: String { "essai" }
    func rediger(consignes: String, demande: String) async throws -> String { texte }
}

/// Le conseiller du scénario, sans délai : pour faire tourner le pilote avec une horloge simulée.
struct ConseillerImmediat: Conseiller {
    let scenario: Scenario
    var nom: String { "essai" }
    func conseiller(_ demande: DemandeConseil) async throws -> ReponseConseil { try scenario.reponse(pour: demande).resultat.get() }
}

@MainActor func attendre(_ quoi: String, _ condition: @MainActor () -> Bool) async {
    for _ in 0..<2000 {
        if condition() { return }
        try? await Task.sleep(nanoseconds: 1_000_000)
    }
    Issue.record("toujours pas : \(quoi)")
}

@MainActor @Suite struct PiloteTests {
    let scenario: Scenario
    let dossier: URL
    let magasin: Magasin

    init() throws {
        scenario = try Scenario(fichier: racine.appendingPathComponent("scenarios/appel-fictif.json"))
        dossier = try dossierTemporaire()
        magasin = Magasin(racine: dossier)
    }

    @Test func unAppelEntierLaisseUnDossierComplet() async throws {
        defer { try? FileManager.default.removeItem(at: dossier) }
        let ecriture = try magasin.ouvrir(scenario.preparation, date: unMatin)
        var maintenant = 0.0
        let pilote = Pilote(
            seance: Seance(scenario.preparation), debut: unMatin, conseiller: ConseillerImmediat(scenario: scenario),
            redacteur: RedacteurFixe(texte: "## Résumé\nUn appel.\n## Décisions\nAucune\n## Suites\n- Devis demain.\n## Pour le mail de suivi\n- Vouvoiement."),
            ecriture: ecriture, horloge: { maintenant })
        var fini = false
        var compteRendu: Result<URL, ErreurConseil>?
        pilote.surFin = { _ in fini = true }
        pilote.surCompteRendu = { compteRendu = $0 }

        var file = scenario.chronologie[...]
        while maintenant <= scenario.duree {
            while let h = file.first, h.t <= maintenant {
                file.removeFirst()
                pilote.recevoir(h.e)
            }
            pilote.tic()
            // Le conseiller répond hors du fil principal : on attend sa réponse avant d'avancer l'horloge.
            await attendre("la réponse du conseiller") { pilote.latences.count == pilote.seance.demandes }
            maintenant = ((maintenant + 0.25) * 100).rounded() / 100
        }
        pilote.recevoir(.commande(.fin))
        #expect(fini)
        await attendre("le compte rendu") { compteRendu != nil }

        let s = pilote.seance
        #expect(s.terminee)
        #expect(s.objectifs.atteints == ["budget", "decideur", "date"])
        #expect(s.demandes > 4)

        // Les fichiers que le skill lit.
        let lignes = lire(ecriture.feed).split(separator: "\n").map(String.init)
        #expect(lignes.first == "# Réunion · 18 déc. 2026 à 10:39")
        #expect(lignes.filter { $0.contains("] Toi: ") || $0.contains("] Eux: ") }.count == 25)
        #expect(lignes.last?.hasPrefix("— Fin de la réunion (") == true)
        #expect(lire(ecriture.transcript) == lire(ecriture.feed))
        #expect(lire(ecriture.notes).split(separator: "\n").map(String.init) == s.notes.historique.map(\.texte))
        #expect(lire(ecriture.bilan).contains("- [x] Budget"))
        #expect(compteRendu == .success(ecriture.summary))
        #expect(lire(ecriture.summary).contains("## Pour le mail de suivi"))
        #expect(magasin.historique().first?.aUnCompteRendu == true)
        #expect(ecriture.erreurs.isEmpty)

        // Le journal rejoué redonne la même séance : c'est ce qui permet de reprendre après une coupure.
        let lu = try Journal.lire(ecriture.journal)
        #expect(lu.entete.preparation == scenario.preparation)
        let rebatie = Seance.rebatir(lu.entete.preparation, conseillerPresent: true, evenements: lu.evenements)
        #expect(rebatie.terminee)
        #expect(rebatie.notes.historique == s.notes.historique)
        #expect(rebatie.objectifs.preuves == s.objectifs.preuves)
        #expect(rebatie.paroles == s.paroles)
        #expect(magasin.interrompue() == nil)
    }

    @Test func uneCoupureAuMilieuSeReprendAuMemePoint() async throws {
        defer { try? FileManager.default.removeItem(at: dossier) }
        let ecriture = try magasin.ouvrir(scenario.preparation, date: unMatin)
        var maintenant = 0.0
        let pilote = Pilote(seance: Seance(scenario.preparation, conseillerPresent: false), debut: unMatin, ecriture: ecriture, horloge: { maintenant })
        var file = scenario.chronologie[...]
        while maintenant <= 150 {
            while let h = file.first, h.t <= maintenant {
                file.removeFirst()
                pilote.recevoir(h.e)
            }
            pilote.tic()
            maintenant = ((maintenant + 0.25) * 100).rounded() / 100
        }
        // L'app s'arrête net ici, sans rien fermer.
        let avant = pilote.seance

        let reprise = try #require(magasin.interrompue())
        let rebatie = Seance.rebatir(reprise.preparation, conseillerPresent: false, evenements: reprise.evenements)
        #expect(rebatie.notes.historique == avant.notes.historique)
        #expect(rebatie.notes.affichee == avant.notes.affichee)
        #expect(rebatie.objectifs.preuves == avant.objectifs.preuves)
        #expect(rebatie.paroles == avant.paroles)
        #expect(rebatie.annoncee == avant.annoncee)

        // La suite de l'appel continue dans le même dossier, et finit comme si de rien n'était.
        let suite = Pilote(seance: rebatie, debut: reprise.debut, ecriture: try magasin.reprendre(reprise), horloge: { maintenant })
        while maintenant <= scenario.duree {
            while let h = file.first, h.t <= maintenant {
                file.removeFirst()
                suite.recevoir(h.e)
            }
            suite.tic()
            maintenant = ((maintenant + 0.25) * 100).rounded() / 100
        }
        suite.recevoir(.commande(.fin))
        #expect(suite.seance.paroles.count == 25)
        #expect(suite.seance.objectifs.atteints == ["budget", "date"])
        #expect(lire(ecriture.feed).split(separator: "\n").filter { $0.hasPrefix("[") }.count == 25)
        #expect(magasin.interrompue() == nil)
        #expect(magasin.dossiers().count == 1)
    }

    @Test func enPauseRienNEstEcritNullePart() async throws {
        defer { try? FileManager.default.removeItem(at: dossier) }
        let ecriture = try magasin.ouvrir(fiche(), date: unMatin)
        var maintenant = 0.0
        var s = Seance(fiche(), conseillerPresent: false)
        _ = s.recevoir(.commande(.annonceFaite), a: 0)
        let pilote = Pilote(seance: s, debut: unMatin, ecriture: ecriture, horloge: { maintenant })

        pilote.recevoir(.parole(eux(1, 4, "Ceci est dit avant la pause.")), a: 4.5)
        pilote.recevoir(.commande(.pause), a: 10)
        // Dite avant la pause, transcrite pendant : gardée.
        pilote.recevoir(.parole(eux(6, 9, "Encore une phrase d'avant la pause.")), a: 10.5)
        // Dites pendant la pause : aucune trace, même transcrites après la reprise.
        pilote.recevoir(.activite(.eux, parle: true), a: 11)
        pilote.recevoir(.parole(eux(11, 14, "Le mot de passe du coffre est tournesol.")), a: 14.5)
        pilote.recevoir(.commande(.reprise), a: 20)
        pilote.recevoir(.parole(eux(15, 18, "Tournesol, je répète, tournesol.")), a: 20.5)
        pilote.recevoir(.parole(eux(21, 24, "On reprend où on en était.")), a: 24.5)
        maintenant = 25
        pilote.recevoir(.commande(.fin))

        #expect(pilote.seance.paroles.count == 3)
        for url in [ecriture.journal, ecriture.feed, ecriture.transcript, ecriture.notes, ecriture.bilan, ecriture.chiffre, ecriture.fiche] {
            #expect(!lire(url).lowercased().contains("tournesol"), "\(url.lastPathComponent)")
        }
        #expect(lire(ecriture.transcript).contains("Encore une phrase d'avant la pause."))
        // Rejoué, le journal redonne les mêmes phrases.
        let lu = try Journal.lire(ecriture.journal)
        let rebatie = Seance.rebatir(fiche(), conseillerPresent: false, evenements: lu.evenements)
        #expect(rebatie.paroles == pilote.seance.paroles)
        #expect(rebatie.terminee)
    }

    @Test func lesNotesDuSkillPassentParLaMemeFile() async throws {
        defer { try? FileManager.default.removeItem(at: dossier) }
        let ecriture = try magasin.ouvrir(fiche(), date: unMatin)
        var maintenant = 0.0
        var s = Seance(fiche(), conseillerPresent: false)
        _ = s.recevoir(.commande(.annonceFaite), a: 0)
        let pilote = Pilote(seance: s, debut: unMatin, ecriture: ecriture, notesExternes: true, horloge: { maintenant })
        func avancer(jusqua fin: Double) {
            while maintenant < fin {
                maintenant = ((maintenant + 0.25) * 100).rounded() / 100
                pilote.tic()
            }
        }
        func souffler(_ texte: String) throws {
            let f = try FileHandle(forWritingTo: ecriture.notes)
            try f.seekToEnd()
            try f.write(contentsOf: Data(texte.utf8))
            try f.close()
        }

        // Antonin parle : la note du skill attend.
        pilote.recevoir(.activite(.toi, parle: true), a: 2)
        avancer(jusqua: 3)
        try souffler("Demande son budget maximum\n")
        avancer(jusqua: 6)
        #expect(pilote.seance.notes.affichee == nil)
        #expect(pilote.seance.notes.nombreEnAttente == 1)

        // Il se tait : elle apparaît, sans être réécrite dans le fichier.
        maintenant = 8
        pilote.recevoir(.activite(.toi, parle: false))
        avancer(jusqua: 10)
        #expect(pilote.seance.notes.affichee?.texte == "Demande son budget maximum")
        #expect(pilote.seance.notes.affichee?.source == .externe)
        #expect(lire(ecriture.notes) == "Demande son budget maximum\n")

        // Une ligne écrite en deux fois n'est lue qu'une fois complète.
        try souffler("Vérifie le chiffre de")
        avancer(jusqua: 13)
        try souffler(" trois cents\n")
        avancer(jusqua: 40)
        #expect(pilote.seance.notes.historique.map(\.texte) == ["Demande son budget maximum", "Vérifie le chiffre de trois cents"])
    }

    @Test func sansConseillerBrancheUneDemandeEchoueProprement() {
        var maintenant = 0.0
        let pilote = Pilote(seance: seance(conseiller: true), debut: unMatin, horloge: { maintenant })
        pilote.recevoir(.commande(.aide))
        #expect(pilote.seance.demandes == 1)
        #expect(pilote.seance.journal.contains { $0.texte == "conseiller : aucun conseiller branché" })
        maintenant = 5
        pilote.recevoir(.commande(.fin))
        #expect(pilote.seance.terminee)
        pilote.recevoir(.tic)
        #expect(pilote.seance.t == 5)
    }
}
