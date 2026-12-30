import Foundation
import Testing

@testable import BristolCoeur

/// Le 18 décembre 2026 à 10:39:05, dans le fuseau de la machine (les fichiers sont écrits en heure locale).
let unMatin = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 10, minute: 39, second: 5))!

@Suite struct MagasinTests {
    let dossier: URL
    let magasin: Magasin

    init() throws {
        dossier = try dossierTemporaire()
        magasin = Magasin(racine: dossier)
    }

    func cible() -> String? { try? FileManager.default.destinationOfSymbolicLink(atPath: dossier.appendingPathComponent("current").path) }

    @Test func uneSeanceALaFormeQueLeSkillConnait() throws {
        defer { try? FileManager.default.removeItem(at: dossier) }
        let e = try magasin.ouvrir(fiche([budget]), date: unMatin)
        #expect(e.dossier.lastPathComponent == "2026-12-18_1039")
        #expect(cible() == "2026-12-18_1039")
        #expect(lire(e.feed) == "# Réunion · 18 déc. 2026 à 10:39\n\n")
        #expect(lire(e.notes).isEmpty)

        e.ecrire(toi(2, 5, "Bonjour Claire."))
        e.ecrire(eux(6.4, 9, "Bonjour Antonin."))
        e.marquer("Pause", a: 70)
        e.marquer("Reprendre", a: 95.5)
        let attendu = """
            # Réunion · 18 déc. 2026 à 10:39

            [10:39:07] Toi: Bonjour Claire.
            [10:39:11] Eux: Bonjour Antonin.
            — Pause (10:40:15) —
            — Reprendre (10:40:40) —

            """
        #expect(lire(e.feed) == attendu)
        #expect(lire(e.transcript) == attendu)
        // Le skill suit l'appel par le lien `current`.
        #expect(lire(dossier.appendingPathComponent("current/agent-feed.md")) == attendu)
        #expect(e.erreurs.isEmpty)
    }

    @Test func lesNotesSontUneParLigne() throws {
        defer { try? FileManager.default.removeItem(at: dossier) }
        let e = try magasin.ouvrir(fiche(), date: unMatin)
        let note = NoteAffichee(texte: "Demande son budget", genre: .question, sujet: "budget", source: .conseiller, proposee: 10, depuis: 12)
        e.ecrire(note)
        #expect(lire(e.notes) == "Demande son budget\n")
        #expect(e.aEcrit(note: "Demande son budget"))
        #expect(!e.aEcrit(note: "Une note venue d'ailleurs"))
    }

    /// Parcours du 29/12/2026 : le dossier des appels n'existe pas encore (premier appel, dossier effacé).
    @Test func leDossierDesAppelsAbsentEstCree() throws {
        let racine = try dossierTemporaire().appendingPathComponent("pas/encore/la")
        let ecriture = try Magasin(racine: racine).ouvrir(fiche(), date: Date(timeIntervalSince1970: 1_800_000_000))
        #expect(FileManager.default.fileExists(atPath: ecriture.journal.path))
    }

    /// Le dossier des appels ne se laisse pas écrire (disque plein, droits retirés) : l'ouverture échoue net, avec
    /// une erreur, au lieu de suivre un appel dont rien ne serait gardé.
    @Test func unDossierDesAppelsQuiRefuseLEcritureEmpecheDeSuivre() throws {
        let racine = try dossierTemporaire()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: racine.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: racine.path) }
        #expect(throws: (any Error).self) { _ = try Magasin(racine: racine).ouvrir(fiche(), date: Date(timeIntervalSince1970: 1_800_000_000)) }
    }

    @Test func deuxSeancesDansLaMemeMinute() throws {
        defer { try? FileManager.default.removeItem(at: dossier) }
        _ = try magasin.ouvrir(fiche(), date: unMatin)
        let seconde = try magasin.ouvrir(fiche(), date: unMatin.addingTimeInterval(20))
        // Jamais de suffixe : le serveur n'envoie que les dossiers nommés AAAA-MM-JJ_HHMM.
        #expect(seconde.dossier.lastPathComponent == "2026-12-18_1040")
        #expect(cible() == "2026-12-18_1040")
        #expect(magasin.dossiers().map(\.lastPathComponent) == ["2026-12-18_1040", "2026-12-18_1039"])
        let troisieme = try magasin.ouvrir(fiche(), date: unMatin.addingTimeInterval(40))
        #expect(troisieme.dossier.lastPathComponent == "2026-12-18_1041")
    }

    @Test func unVraiDossierCurrentNEstJamaisTouche() throws {
        defer { try? FileManager.default.removeItem(at: dossier) }
        let vrai = dossier.appendingPathComponent("current", isDirectory: true)
        try FileManager.default.createDirectory(at: vrai, withIntermediateDirectories: true)
        try "à garder".write(to: vrai.appendingPathComponent("notes.md"), atomically: true, encoding: .utf8)
        #expect(throws: Magasin.Erreur.currentEstUnDossier(vrai.path)) { _ = try magasin.ouvrir(fiche(), date: unMatin) }
        #expect(lire(vrai.appendingPathComponent("notes.md")) == "à garder")
        // Et rien n'a été créé à côté.
        #expect(magasin.dossiers().isEmpty)
    }

    @Test func uneSeanceInterrompueSeReprend() throws {
        defer { try? FileManager.default.removeItem(at: dossier) }
        let preparation = fiche([budget], duree: 600)
        let e = try magasin.ouvrir(preparation, date: unMatin)
        let evenements = [
            Horodate(0, .commande(.annonceFaite)),
            Horodate(1, .activite(.eux, parle: true)),
            Horodate(5, .activite(.eux, parle: false)),
            Horodate(5.5, .parole(eux(1, 5, "On a prévu autour de trois mille euros."))),
            Horodate(8, .suggestion(Suggestion(texte: "Demande qui décide", source: .externe))),
            Horodate(9, .commande(.basculer(objectif: "budget"))),
            Horodate(9.5, .conseil(ReponseConseil(note: nil, constats: [Constat(id: "budget", preuve: "trois mille")]), demande: 1)),
            Horodate(10, .conseilEchoue(demande: 2, raison: "réseau")),
            Horodate(11, .piste(.eux, vivante: false)),
        ]
        for h in evenements { e.consigner(h) }
        // Le Mac s'éteint au milieu d'une écriture : la dernière ligne est coupée.
        let f = try FileHandle(forWritingTo: e.journal)
        try f.seekToEnd()
        try f.write(contentsOf: Data(#"{"e":{"parole":{"_0":{"voix":"eux","deb"#.utf8))
        try f.close()

        let reprise = try #require(magasin.interrompue())
        #expect(reprise.dossier.lastPathComponent == "2026-12-18_1039")
        #expect(reprise.preparation == preparation)
        #expect(abs(reprise.debut.timeIntervalSince(unMatin)) < 1)
        #expect(reprise.evenements == evenements)

        let s = Seance.rebatir(reprise.preparation, conseillerPresent: false, evenements: reprise.evenements)
        #expect(s.t == 11)
        #expect(s.paroles.count == 1)
        #expect(s.estCoupee(.eux))
        #expect(s.annoncee)

        // On continue d'écrire dans le même dossier.
        let suite = try magasin.reprendre(reprise)
        suite.ecrire(eux(30, 33, "Vous m'entendez ?"))
        #expect(lire(e.feed).hasSuffix("[10:39:35] Eux: Vous m'entendez ?\n"))

        // Une séance terminée proprement ne se reprend pas.
        suite.consigner(Horodate(40, .commande(.fin)))
        #expect(magasin.interrompue() == nil)
    }

    @Test func uneLigneCoupeeAuMilieuDUnAccentNeCondamnePasLeJournal() throws {
        defer { try? FileManager.default.removeItem(at: dossier) }
        let e = try magasin.ouvrir(fiche(), date: unMatin)
        e.consigner(Horodate(1, .parole(eux(0, 1, "C'est prévu."))))
        // Le Mac s'éteint au milieu du « é » : seul le premier de ses deux octets est écrit.
        let f = try FileHandle(forWritingTo: e.journal)
        try f.seekToEnd()
        try f.write(contentsOf: Data(#"{"e":{"parole":{"_0":{"texte":"pr"#.utf8) + Data([0xC3]))
        try f.close()
        let reprise = try #require(magasin.interrompue())
        #expect(reprise.evenements.count == 1)
    }

    @Test func laRepriseGardeCeQueLeConseillerAVu() throws {
        defer { try? FileManager.default.removeItem(at: dossier) }
        let decideur = Objectif(id: "decideur", texte: "Qui décide", rappel: "qui décide")
        let preparation = fiche([decideur], duree: 600)
        var reglages = Reglages()
        reglages.humeur = false
        reglages.tics = ["du coup", "bon ben"]
        let e = try magasin.ouvrir(preparation, date: unMatin, conseillerPresent: true, reglages: reglages)
        // Antonin appelle le conseiller, qui coche l'objectif. Puis l'app s'arrête net.
        let evenements = [
            Horodate(0, .commande(.annonceFaite)),
            Horodate(2, .commande(.aide)),
            Horodate(3, .conseil(ReponseConseil(note: nil, constats: [Constat(id: "decideur", preuve: "c'est moi qui signe")]), demande: 1)),
        ]
        for h in evenements { e.consigner(h) }
        let reprise = try #require(magasin.interrompue())
        #expect(reprise.conseillerPresent == true)
        #expect(reprise.reglages == reglages)
        #expect(reprise.dernierInstant == 3)
        // Rebâtie sans clé sous la main : c'est le journal qui dit s'il y avait un conseiller, pas l'état du moment.
        let s = reprise.rebatir(conseillerPresent: false)
        #expect(s.objectifs.atteints == ["decideur"])
        #expect(!s.reglages.humeur)
        #expect(s.humeur.coupure == .reglage)
        #expect(s.reglages.tics == ["du coup", "bon ben"])
    }

    @Test func unJournalSansEnTeteNeSeReprendPas() throws {
        defer { try? FileManager.default.removeItem(at: dossier) }
        let e = try magasin.ouvrir(fiche(), date: unMatin)
        try "n'importe quoi\n".write(to: e.journal, atomically: true, encoding: .utf8)
        #expect(magasin.interrompue() == nil)
        #expect(throws: Magasin.Erreur.journalIllisible(e.journal.path)) { _ = try Journal.lire(e.journal) }
        #expect(Magasin(racine: dossier.appendingPathComponent("absent")).interrompue() == nil)
    }

    @Test func laFinEcritLeBilanPuisLeCompteRendu() throws {
        defer { try? FileManager.default.removeItem(at: dossier) }
        let e = try magasin.ouvrir(fiche([budget]), date: unMatin)
        var s = seance(fiche([budget]))
        s.dire(eux(1, 5, "On a prévu autour de trois mille euros."))
        _ = s.recevoir(.suggestion(Suggestion(texte: "Demande qui décide", source: .externe)), a: 8)
        _ = s.recevoir(.commande(.fin), a: 100)

        e.terminer(s, redige: nil)
        #expect(lire(e.feed).hasSuffix("— Fin de la réunion (10:40) —\n"))
        #expect(lire(e.bilan).hasPrefix("# Bilan · Essai\n"))
        #expect(!FileManager.default.fileExists(atPath: e.summary.path))
        #expect(magasin.historique().first?.aUnCompteRendu == false)

        // Une réponse du modèle qui n'a pas la forme demandée n'est pas écrite.
        e.terminer(s, redige: "Désolé, je ne peux pas résumer cet appel.")
        #expect(!FileManager.default.fileExists(atPath: e.summary.path))

        let redige = "## Résumé\nUn appel.\n\n## Décisions\nAucune\n\n## Suites\n- Envoyer le devis.\n\n## Objectifs\n- Budget : obtenu.\n\n## Pour le mail de suivi\n- Vouvoiement."
        e.terminer(s, redige: redige)
        let resume = lire(e.summary)
        #expect(resume.hasPrefix("# Essai · 18 décembre 2026 à 10:39\n\n## Résumé\nUn appel."))
        #expect(resume.contains("`bilan.md`"))
        // Le repère de fin n'est écrit qu'une fois, même si on termine trois fois.
        #expect(lire(e.feed).components(separatedBy: "Fin de la réunion").count == 2)

        let passee = try #require(magasin.historique().first)
        #expect(passee.dossier == "2026-12-18_1039")
        #expect(passee.titre == "Essai")
        #expect(passee.duree == 100)
        #expect(passee.objectifsAtteints == 1)
        #expect(passee.objectifs == 1)
        #expect(passee.notes == 1)
        #expect(passee.aUnCompteRendu)
        #expect(e.erreurs.isEmpty)
    }

    @Test func lHistoriqueLitAussiUnDossierSansFicheDeSeance() throws {
        defer { try? FileManager.default.removeItem(at: dossier) }
        let ancien = dossier.appendingPathComponent("2026-12-17_0900", isDirectory: true)
        try FileManager.default.createDirectory(at: ancien, withIntermediateDirectories: true)
        try "# Réunion · 17 déc. 2026 à 09:00\n\n[09:00:01] Toi: Bonjour.\n".write(to: ancien.appendingPathComponent("transcript.md"), atomically: true, encoding: .utf8)
        try "## Résumé\n".write(to: ancien.appendingPathComponent("summary.md"), atomically: true, encoding: .utf8)
        try FileManager.default.createDirectory(at: dossier.appendingPathComponent("prep"), withIntermediateDirectories: true)
        _ = try magasin.ouvrir(fiche(), date: unMatin)

        let h = magasin.historique()
        #expect(h.map(\.dossier) == ["2026-12-18_1039", "2026-12-17_0900"])
        #expect(h.last?.titre == "Réunion · 17 déc. 2026 à 09:00")
        #expect(h.last?.aUnCompteRendu == true)
        #expect(h.last?.duree == nil)
        #expect(magasin.historique(limite: 1).count == 1)
    }

    @Test func uneErreurDEcritureNeFaitPasTomberLAppel() throws {
        defer { try? FileManager.default.removeItem(at: dossier) }
        let e = try magasin.ouvrir(fiche(), date: unMatin)
        try FileManager.default.removeItem(at: e.dossier)
        e.ecrire(toi(1, 2, "Bonjour."))
        e.consigner(Horodate(1, .tic))
        #expect(e.erreurs.count >= 2)
    }
}

@Suite struct BilanTests {
    @Test func leBilanNeContientQueDesFaits() {
        let date = Objectif(id: "date", texte: "Date de démarrage", rappel: "la date de démarrage")
        var s = Seance(fiche([budget, date], duree: 600), conseillerPresent: false)
        s.dire(toi(1, 5, "Je fais transcrire l'appel pour mes notes, ça vous va ?"))
        s.dire(eux(6, 10, "Oui. On a prévu autour de trois mille euros."))
        _ = s.recevoir(.piste(.eux, vivante: false), a: 20)
        _ = s.recevoir(.piste(.eux, vivante: true), a: 50)
        _ = s.recevoir(.commande(.fin), a: 65)
        let b = Bilan.rediger(s, date: unMatin)

        #expect(b.hasPrefix("# Bilan · Essai\n\n18 décembre 2026 à 10:39, durée 1:05, avec Personne.\n"))
        #expect(b.contains("- [x] Budget, à 0:06 : « Oui. On a prévu autour de trois mille euros. »"))
        #expect(b.contains("- [ ] Date de démarrage : non suivi (aucun indice sur la fiche, pas de conseiller). À relire dans la transcription, sinon à demander dans le mail de suivi : la date de démarrage."))
        #expect(b.contains("- Part de parole : 50 % pour toi, 50 % en face."))
        #expect(b.contains("- Questions posées : 1 par toi, 0 en face."))
        #expect(b.contains("- Transcription annoncée : oui."))
        #expect(b.contains("- Plus de son pour l'autre côté de 0:20 à 0:50 (30 s). Ce passage manque dans la transcription."))
        #expect(b.contains("## Notes montrées (2)"))
        #expect(b.contains("- 0:20 · alerte · Je n'entends plus l'autre côté."))
    }

    @Test func unAppelVideDonneQuandMemeUnBilan() {
        var s = Seance(.libre(), conseillerPresent: false)
        _ = s.recevoir(.commande(.fin), a: 3)
        let b = Bilan.rediger(s, date: unMatin)
        #expect(b.contains("Aucun objectif n'était fixé."))
        #expect(b.contains("- Part de parole : rien de transcrit."))
        #expect(b.contains("Aucune coupure de son détectée."))
        #expect(b.contains("## Notes montrées (0)\nAucune."))
    }

    @Test func laDemandeDeCompteRenduDitCeQuiManque() {
        var s = Seance(fiche([budget], duree: 600), conseillerPresent: false)
        s.dire(eux(6, 10, "On a prévu autour de trois mille euros."))
        _ = s.recevoir(.piste(.toi, vivante: false), a: 20)
        _ = s.recevoir(.commande(.fin), a: 65)
        let d = Redaction.demande(s, date: unMatin)
        #expect(d.contains("Objectifs de la fiche :\n- Budget (son budget)"))
        #expect(d.contains("Coupure : la voix d'Antonin n'a pas été captée de 0:20 à 1:05."))
        #expect(d.hasSuffix("Transcription :\n[0:06] Eux: On a prévu autour de trois mille euros."))
        #expect(Redaction.estValide("## Résumé\n## Décisions\n## Suites\n## Pour le mail de suivi"))
        #expect(!Redaction.estValide("## Résumé\n## Décisions"))
    }
}
