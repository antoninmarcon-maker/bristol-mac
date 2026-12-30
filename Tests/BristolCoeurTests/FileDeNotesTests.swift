import Testing

@testable import BristolCoeur

/// Le choix du moment d'une note : le cœur du produit.
@Suite struct FileDeNotesTests {
    let r = Reglages()

    func note(_ texte: String, sujet: String = "", source: SourceNote = .conseiller, urgente: Bool = false) -> Suggestion {
        Suggestion(texte: texte, genre: .question, sujet: sujet, source: source, urgente: urgente)
    }

    @Test func uneAlertePasseMemeQuandIlParle() {
        var f = FileDeNotes()
        _ = f.proposer(note("Je n'entends plus l'autre côté.", source: .regle), a: 10, atteints: [], reglages: r)
        let effets = f.avancer(a: 10, toiParle: true, atteints: [], reglages: r)
        #expect(f.affichee?.texte == "Je n'entends plus l'autre côté.")
        #expect(montrees(effets).count == 1)
    }

    @Test func uneNoteDuConseillerAttendQuIlSeTaise() {
        var f = FileDeNotes()
        _ = f.proposer(note("Demande son budget"), a: 10, atteints: [], reglages: r)
        _ = f.avancer(a: 10, toiParle: true, atteints: [], reglages: r)
        #expect(f.affichee == nil)
        _ = f.avancer(a: 14, toiParle: true, atteints: [], reglages: r)
        #expect(f.affichee == nil)
        _ = f.avancer(a: 15, toiParle: false, atteints: [], reglages: r)
        #expect(f.affichee?.texte == "Demande son budget")
        #expect(f.affichee?.retenue == 5)
    }

    @Test func tropTardElleEstJetee() {
        var f = FileDeNotes()
        _ = f.proposer(note("Demande son budget"), a: 10, atteints: [], reglages: r)
        let effets = f.avancer(a: 30.5, toiParle: true, atteints: [], reglages: r)
        #expect(f.nombreEnAttente == 0)
        #expect(journal(effets).contains { $0.contains("trop tard") })
        _ = f.avancer(a: 31, toiParle: false, atteints: [], reglages: r)
        #expect(f.affichee == nil)
        #expect(f.historique.isEmpty)
    }

    @Test func laPlusRecenteRemplaceCelleQuiAttend() {
        var f = FileDeNotes()
        _ = f.proposer(note("Demande son budget"), a: 10, atteints: [], reglages: r)
        let effets = f.proposer(note("Reviens sur les délais de livraison"), a: 12, atteints: [], reglages: r)
        #expect(journal(effets).contains { $0.contains("remplacée") })
        _ = f.avancer(a: 13, toiParle: false, atteints: [], reglages: r)
        #expect(f.affichee?.texte == "Reviens sur les délais de livraison")
        #expect(f.historique.count == 1)
    }

    @Test func jamaisDeuxFoisLaMemeNote() {
        var f = FileDeNotes()
        _ = f.proposer(note("Demande son budget maximum"), a: 0, atteints: [], reglages: r)
        _ = f.avancer(a: 0, toiParle: false, atteints: [], reglages: r)
        let effets = f.proposer(note("Demande le budget maximum"), a: 60, atteints: [], reglages: r)
        #expect(journal(effets).contains { $0.contains("déjà dite") })
        _ = f.avancer(a: 60, toiParle: false, atteints: [], reglages: r)
        #expect(f.historique.count == 1)
    }

    @Test func uneNoteSurUnObjectifAtteintTombe() {
        var f = FileDeNotes()
        let refus = f.proposer(note("Demande son budget", sujet: "budget"), a: 0, atteints: ["budget"], reglages: r)
        #expect(journal(refus).contains { $0.contains("objectif déjà atteint") })

        _ = f.proposer(note("Demande la date de démarrage", sujet: "date"), a: 0, atteints: [], reglages: r)
        _ = f.avancer(a: 0, toiParle: false, atteints: [], reglages: r)
        #expect(f.affichee != nil)
        let effets = f.avancer(a: 2, toiParle: false, atteints: ["date"], reglages: r)
        #expect(f.affichee == nil)
        #expect(effets.contains { if case .retirer(_, let raison) = $0 { return raison == "objectif atteint" } else { return false } })
    }

    @Test func uneNoteTropLongueEstCoupeeProprement() {
        var f = FileDeNotes()
        let longue = "Demande-lui combien de commandes elle traite chaque mois et combien d'heures cela lui prend vraiment"
        _ = f.proposer(note(longue), a: 0, atteints: [], reglages: r)
        _ = f.avancer(a: 0, toiParle: false, atteints: [], reglages: r)
        let texte = f.affichee?.texte ?? ""
        #expect(texte.count <= 60)
        #expect(texte.hasSuffix("…"))
        #expect(!texte.dropLast().hasSuffix(" "))
    }

    @Test func uneNoteVideEstRefusee() {
        var f = FileDeNotes()
        let effets = f.proposer(note("   "), a: 0, atteints: [], reglages: r)
        #expect(journal(effets).contains { $0.contains("vide") })
        #expect(f.nombreEnAttente == 0)
    }

    @Test func deuxNotesDuConseillerSontEspacees() {
        var f = FileDeNotes()
        _ = f.proposer(note("Demande son budget"), a: 0, atteints: [], reglages: r)
        _ = f.avancer(a: 0, toiParle: false, atteints: [], reglages: r)
        _ = f.proposer(note("Reviens sur les délais de livraison"), a: 2, atteints: [], reglages: r)
        _ = f.avancer(a: 4, toiParle: false, atteints: [], reglages: r)
        #expect(f.affichee?.texte == "Demande son budget")
        _ = f.avancer(a: 6, toiParle: false, atteints: [], reglages: r)
        #expect(f.affichee?.texte == "Reviens sur les délais de livraison")
    }

    /// Appel du 28/12 : une note retenue quinze secondes arrivait périmée. Passé huit secondes, elle est jetée.
    @Test func uneNoteRetenueTropLongtempsEstJetee() {
        var f = FileDeNotes()
        _ = f.proposer(note("Demande son budget"), a: 0, atteints: [], reglages: r)
        #expect(f.avancer(a: 7, toiParle: true, atteints: [], reglages: r).isEmpty)
        let effets = f.avancer(a: 9, toiParle: false, atteints: [], reglages: r)
        #expect(f.affichee == nil)
        #expect(effets.contains(.journal("note écartée (trop tard) : Demande son budget")))
    }

    /// Une alerte du conseiller passe tout de suite, même pendant qu'Antonin parle, et garde son genre.
    @Test func uneAlerteSouffleePasseToutDeSuite() {
        guard case .note(let alerte)? = Soufflee.lire("[alerte] Erreur 500 sur tout le site") else { Issue.record("illisible"); return }
        #expect(alerte.genre == .alerte)
        var f = FileDeNotes()
        _ = f.proposer(alerte, a: 0, atteints: [], reglages: r)
        _ = f.avancer(a: 0.2, toiParle: true, atteints: [], reglages: r)
        #expect(f.affichee?.texte == "Erreur 500 sur tout le site")
        #expect(f.affichee?.genre == .alerte)
    }

    @Test func lesLignesSouffleesDisentCeQuEllesSont() {
        #expect(Soufflee.lire("Demande la date") == .note(Suggestion(texte: "Demande la date", genre: .question, source: .externe)))
        #expect(Soufflee.lire("[fait] Le site répond") == .note(Suggestion(texte: "Le site répond", genre: .fait, source: .externe)))
        #expect(Soufflee.lire("[Chiffre] 3 000 € en mars") == .note(Suggestion(texte: "3 000 € en mars", genre: .chiffre, source: .externe)))
        #expect(Soufflee.lire("[objectif:depot] c'est bon, ça fonctionne") == .objectif(Constat(id: "depot", preuve: "c'est bon, ça fonctionne")))
        #expect(Soufflee.lire("[objectif:] rien") == nil)
        // Des crochets qui ne sont pas une marque : la ligne reste une note entière. Une objection ne se souffle pas.
        #expect(Soufflee.lire("[objection] trop cher") == .note(Suggestion(texte: "[objection] trop cher", genre: .question, source: .externe)))
        #expect(Soufflee.lire("   ") == nil)
        #expect(Soufflee.ligne("Erreur 500", genre: .alerte) == "[alerte] Erreur 500")
        #expect(Soufflee.ligne("Demande la date", genre: .question) == "Demande la date")
    }

    @Test func uneNoteResteLisibleAvantDEtreRemplacee() {
        var serre = Reglages()
        serre.ecartNotes = 0
        var f = FileDeNotes()
        _ = f.proposer(note("Demande son budget"), a: 0, atteints: [], reglages: serre)
        _ = f.avancer(a: 0, toiParle: false, atteints: [], reglages: serre)
        _ = f.proposer(note("Reviens sur les délais de livraison"), a: 1, atteints: [], reglages: serre)
        _ = f.avancer(a: 4.9, toiParle: false, atteints: [], reglages: serre)
        #expect(f.affichee?.texte == "Demande son budget")
        _ = f.avancer(a: 5, toiParle: false, atteints: [], reglages: serre)
        #expect(f.affichee?.texte == "Reviens sur les délais de livraison")
    }

    @Test func uneNoteDisparaitSeule() {
        var f = FileDeNotes()
        _ = f.proposer(note("Demande son budget"), a: 0, atteints: [], reglages: r)
        _ = f.avancer(a: 0, toiParle: false, atteints: [], reglages: r)
        _ = f.avancer(a: 13.9, toiParle: false, atteints: [], reglages: r)
        #expect(f.affichee != nil)
        _ = f.avancer(a: 14, toiParle: false, atteints: [], reglages: r)
        #expect(f.affichee == nil)
    }

    @Test func uneReponseDirectePasseToutDeSuite() {
        var f = FileDeNotes()
        _ = f.proposer(note("80 commandes par mois hors décembre", urgente: true), a: 5, atteints: [], reglages: r)
        _ = f.avancer(a: 5, toiParle: true, atteints: [], reglages: r)
        #expect(f.affichee?.texte == "80 commandes par mois hors décembre")
    }

    @Test func uneReponseDirectePasseMemeSurUnObjectifDejaCoche() {
        var f = FileDeNotes()
        _ = f.proposer(note("Budget annoncé : 3 000 €", sujet: "budget", urgente: true), a: 5, atteints: ["budget"], reglages: r)
        _ = f.avancer(a: 5, toiParle: false, atteints: ["budget"], reglages: r)
        #expect(f.affichee?.texte == "Budget annoncé : 3 000 €")
        // Elle a quitté l'écran. Antonin repose la question : la même réponse repasse.
        _ = f.avancer(a: 30, toiParle: false, atteints: ["budget"], reglages: r)
        #expect(f.affichee == nil)
        _ = f.proposer(note("Budget annoncé : 3 000 €", sujet: "budget", urgente: true), a: 40, atteints: ["budget"], reglages: r)
        _ = f.avancer(a: 40, toiParle: false, atteints: ["budget"], reglages: r)
        #expect(f.affichee?.texte == "Budget annoncé : 3 000 €")
    }

    @Test func uneAlerteLaisseLeTempsALaPrecedente() {
        var f = FileDeNotes()
        _ = f.proposer(note("Je n'entends plus l'autre côté.", source: .regle), a: 0, atteints: [], reglages: r)
        _ = f.avancer(a: 0, toiParle: true, atteints: [], reglages: r)
        _ = f.proposer(note("Rends-lui la parole.", source: .regle), a: 1, atteints: [], reglages: r)
        _ = f.avancer(a: 1, toiParle: true, atteints: [], reglages: r)
        #expect(f.affichee?.texte == "Je n'entends plus l'autre côté.")
        _ = f.avancer(a: 3, toiParle: true, atteints: [], reglages: r)
        #expect(f.affichee?.texte == "Rends-lui la parole.")
    }

    @Test func masquerRetireLaNote() {
        var f = FileDeNotes()
        _ = f.proposer(note("Demande son budget"), a: 0, atteints: [], reglages: r)
        _ = f.avancer(a: 0, toiParle: false, atteints: [], reglages: r)
        #expect(f.masquer().count == 1)
        #expect(f.affichee == nil)
        #expect(f.masquer().isEmpty)
    }
}
