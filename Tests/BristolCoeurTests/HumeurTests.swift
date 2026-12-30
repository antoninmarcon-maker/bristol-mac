import Foundation
import Testing

@testable import BristolCoeur

/// Une phrase de `n` mots, pour fabriquer un débit connu.
func phrase(_ n: Int) -> String { Array(repeating: "mot", count: n).joined(separator: " ") }

@Suite struct HumeurTests {
    let froid = [eux(0, 5, "C'est trop cher, et je n'ai pas le temps."), eux(6, 9, "On verra plus tard.")]
    let chaud = [eux(0, 5, "Ça m'intéresse, on commence quand ?"), eux(6, 9, "Et comment ça se passe ensuite ?")]

    func lu(_ texte: String) -> [SignalHumeur] { SuiviHumeur(fiche()).lire(eux(0, 3, texte)) }

    @Test func elleEstAllumeePourUnProspectEtDonneSaRaison() {
        var s = seance(fiche(type: .prospect))
        #expect(s.humeur.active)
        #expect(s.humeur.actuelle == nil)
        let effets = s.dire(froid[0])
        let point = s.humeur.actuelle
        #expect(point?.etat == .froid)
        #expect(point?.raison == "Personne dit « trop cher »")
        #expect(s.humeur.signaux.map(\.genre) == [.objection])
        #expect(s.humeur.signaux.first?.sujet == "prix")
        #expect(s.humeur.signaux.first?.t == 0)
        #expect(journal(effets).contains("objection : Personne dit « trop cher »"))
        #expect(journal(effets).contains("humeur de l'échange : se ferme (Personne dit « trop cher »)"))
        #expect(EtatSeance(s).humeur == point)
        #expect(EtatSeance(s).humeurCoupee == nil)

        var c = seance(fiche(type: .client))
        for p in chaud { c.dire(p) }
        #expect(c.humeur.actuelle?.etat == .chaud)
        #expect(c.humeur.signaux.first?.raison == "Personne demande la date de démarrage")
        #expect(c.humeur.signaux.allSatisfy { $0.genre == .interet })
    }

    @Test func troisEtatsEtToujoursUneRaison() {
        var s = seance(fiche(type: .expert))
        s.dire(eux(0, 4, "Bonjour, je vous écoute."))
        #expect(s.humeur.actuelle?.etat == .tiede)
        #expect(s.humeur.actuelle?.raison == "rien de marquant")
        #expect(PointHumeur.Etat.tiede.mot == "neutre")
        s.dire(eux(5, 9, "Vous travaillez avec quels outils ?"))
        #expect(s.humeur.actuelle?.raison == "Personne pose une question")
        #expect(s.humeur.historique.allSatisfy { !$0.raison.isEmpty })
        // Sans prénom sur la fiche, la raison ne devine pas un « il » ou un « elle ».
        let sansNom = SuiviHumeur(Preparation(titre: "Essai", type: .prospect))
        #expect(sansNom.lire(eux(0, 3, "C'est trop cher.")).first?.raison == "L'autre dit « trop cher »")
    }

    @Test func uneNegationNEstPasUneObjection() {
        #expect(lu("Ce n'est pas trop cher.").isEmpty)
        #expect(lu("Je ne trouve pas ça trop cher.").isEmpty)
        #expect(lu("C'est pas du tout trop cher pour nous.").isEmpty)
        #expect(lu("Honnêtement, c'est trop cher.").map(\.genre) == [.objection])
        // La virgule arrête la négation : « je ne sais pas » ne porte pas sur la suite.
        #expect(lu("Je ne sais pas, c'est trop cher.").map(\.genre) == [.objection])
        #expect(lu("Au plus tard en février.").isEmpty)
        #expect(lu("On en reparle plus tard.").first?.sujet == "temps")
        #expect(lu("C'est imparfait.").isEmpty)
        #expect(lu("Je vais réfléchir.").first?.sujet == "report")
    }

    @Test func unSigneDInteretNieDevientUneObjection() {
        #expect(lu("Ça m'intéresse.").map(\.raison) == ["Personne dit « ça m'intéresse »"])
        #expect(lu("Votre profil nous intéresse beaucoup.").map(\.raison) == ["Personne dit « nous intéresse »"])
        let non = lu("Franchement, ça ne m'intéresse pas.")
        #expect(non.map(\.genre) == [.objection])
        #expect(non.first?.raison == "Personne dit « ne m'intéresse pas »")
        #expect(lu("Ça ne me va pas.").first?.raison == "Personne dit « ça ne me va pas »")
        #expect(lu("Pas intéressé.").first?.raison == "Personne dit « pas intéressé »")
        #expect(lu("Ça m'intéresse pas trop.").map(\.genre) == [.objection])
        #expect(lu("Oui, ça me va. Par contre il faut voir le prix.").map(\.genre) == [.interet])
        // « Parfait » nié ne dit rien de net : ni objection, ni signe d'intérêt.
        #expect(lu("Ce n'est pas parfait.").isEmpty)
    }

    @Test func uneQuestionSurLaSuiteEstUnSigneDInteret() {
        #expect(lu("Vous pourriez commencer quand, si on dit oui ?").first?.raison == "Personne demande la date de démarrage")
        #expect(lu("Et quels sont vos tarifs ?").first?.raison == "Personne demande le prix")
        #expect(lu("Et comment ça se passe ensuite ?").first?.raison == "Personne demande comment ça se passe")
        #expect(lu("Vous avez vu le match ?").isEmpty)
    }

    @Test func lHistoriqueDonneLaCourbe() {
        var s = seance(fiche(type: .prospect))
        s.dire(eux(0, 4, "C'est trop cher pour nous."))
        s.dire(eux(100, 104, "Finalement ça me va."))
        s.dire(eux(106, 110, "Oui, bonne idée."))
        #expect(s.humeur.historique.map(\.etat) == [.froid, .tiede, .chaud])
        #expect(s.humeur.historique.map(\.t) == [4, 104, 110])
        // Une objection de plus d'une minute pèse moitié moins : 50 − 9 + 12 + 12.
        #expect(s.humeur.actuelle?.degre == 65)
        #expect(s.humeur.actuelle?.raison == "Personne dit « bonne idée »")
        _ = s.recevoir(.commande(.fin), a: 130)
        // La fin de l'appel ajoute un dernier point, pour que la courbe aille jusqu'au bout.
        #expect(s.humeur.historique.count == 4)
        #expect(s.humeur.historique.last?.t == 130)
        // Les phrases d'Antonin ne sont jamais lues.
        var seul = seance(fiche(type: .prospect))
        seul.dire(toi(0, 4, "Vous trouvez ça trop cher ?"))
        #expect(seul.humeur.signaux.isEmpty)
        #expect(seul.humeur.historique.isEmpty)
    }

    @Test func jamaisEnEntretien() {
        var s = seance(fiche(type: .entretien))
        var effets: [Effet] = []
        for p in froid + [eux(10, 14, "Ça m'intéresse, on commence quand ?")] { effets += s.dire(p) }
        _ = s.recevoir(.commande(.fin), a: 20)
        #expect(s.humeur.coupure == .entretien)
        #expect(!s.humeur.active)
        #expect(s.humeur.actuelle == nil)
        #expect(s.humeur.historique.isEmpty)
        #expect(s.humeur.signaux.isEmpty)
        #expect(!journal(effets).contains { $0.contains("objection") || $0.contains("intérêt") || $0.contains("humeur") })
        #expect(EtatSeance(s).humeur == nil)
        #expect(EtatSeance(s).humeurCoupee == "Humeur de l'échange coupée : en entretien, l'app ne calcule ni humeur, ni objection, ni signe d'intérêt.")
        // Un type absent ou inconnu ne l'autorise pas non plus : dans le doute, rien n'est lu.
        #expect(SuiviHumeur.coupure(pour: .autre) == .typeInconnu)
        #expect(SuiviHumeur.coupure(pour: .prospect) == nil)
        #expect(SuiviHumeur.coupure(pour: .client) == nil)
        #expect(SuiviHumeur.coupure(pour: .expert) == nil)
        #expect(TypeAppel.lire("Entretien") == .entretien)
        #expect(TypeAppel.lire("recrutement") == .entretien)
        #expect(TypeAppel.lire(" Prospect ") == .prospect)
        #expect(TypeAppel.lire("visite") == .autre)
        #expect(TypeAppel.lire(nil) == .autre)
        let lue = try? JSONDecoder().decode(Preparation.self, from: Data(#"{"titre": "Poste", "type": "Entretien d'embauche"}"#.utf8))
        #expect(lue?.type == .entretien)
    }

    @Test func unReglageLaCoupePartoutMaisNeLAllumeJamaisEnEntretien() throws {
        let coupe = try JSONDecoder().decode(Reglages.self, from: Data(#"{"humeur": false}"#.utf8))
        #expect(Reglages().humeur)
        #expect(!coupe.humeur)
        var s = seance(fiche(type: .prospect), reglages: coupe)
        for p in chaud { s.dire(p) }
        #expect(s.humeur.coupure == .reglage)
        #expect(s.humeur.historique.isEmpty)
        #expect(EtatSeance(s).humeurCoupee == "Humeur de l'échange coupée dans tes réglages.")
        var allume = Reglages()
        allume.humeur = true
        #expect(SuiviHumeur.coupure(pour: .entretien, reglages: allume) == .entretien)
        #expect(SuiviHumeur.coupure(pour: .entretien, reglages: coupe) == .entretien)
    }
}

@Suite struct TicsTests {
    @Test func ilsSontComptesDansLesPhrasesDAntoninSeulement() {
        let t = Tics([
            toi(0, 20, "Du coup, euh, en fait je pense que du coup c'est bon. Et voilà."),
            eux(21, 25, "Du coup, du coup, en fait, voilà."),
            toi(26, 36, "En gros, effectivement."),
        ])
        #expect(t.total == 7)
        #expect(t.plusFrequent == Tics.Compte(mot: "du coup", nombre: 2))
        #expect(t.detail.map(\.mot) == ["du coup", "euh", "en fait", "voilà", "en gros", "effectivement"])
        #expect(t.minutesDeParole == 0.5)
        #expect(t.parMinute == 14)
    }

    @Test func lesFauxAmisNeSontPasComptes() {
        let faux = Tics.compter("En fait de budget, voilà comment je travaille : ce genre de projet, vous voyez le tableur.", liste: Tics.liste)
        #expect(faux.isEmpty, "\(faux)")
        let vrais = Tics.compter("Heu, c'était genre trois cents, tu vois. Voilà, bah c'est tout, hein.", liste: Tics.liste)
        #expect(vrais == ["euh": 1, "genre": 1, "tu vois": 1, "voilà": 1, "bah": 1, "hein": 1], "\(vrais)")
        for p in [
            "C'est le sujet du coup de fil.", "On en fait trois cents par mois.", "Qu'est-ce qu'on en fait ?", "Il en fait partie.", "Le voilà.",
            "Nous voilà.", "Vous vendez en gros ou au détail ?", "Comme vous voyez dans le devis.",
        ] {
            let lus = Tics.compter(p, liste: Tics.liste)
            #expect(lus.isEmpty, "\(p) : \(lus)")
        }
        #expect(Tics.compter("Euuh, on part, euhhh, sur ça. En fait, oui.", liste: Tics.liste) == ["euh": 2, "en fait": 1])
        // Un mot ne compte pas pour un autre : « genres », « couple ».
        #expect(Tics.compter("Deux genres de couple.", liste: Tics.liste).isEmpty)
    }

    @Test func sousTrenteSecondesDeParoleLeRythmeNEstPasDonne() {
        let t = Tics([toi(0, 10, "Du coup on y va.")])
        #expect(t.total == 1)
        #expect(t.parMinute == nil)
        #expect(Tics([]).total == 0)
        #expect(Tics([]).plusFrequent == nil)
    }

    @Test func laListeSeRegle() throws {
        let r = try JSONDecoder().decode(Reglages.self, from: Data(#"{"tics": ["bon ben", " voilà ", ""]}"#.utf8))
        #expect(r.tics == ["bon ben", "voilà"])
        #expect(Reglages().tics == Tics.liste)
        var s = seance(reglages: r)
        s.dire(toi(0, 5, "Bon ben du coup on commence. Voilà."))
        #expect(s.tics.detail == [Tics.Compte(mot: "bon ben", nombre: 1), Tics.Compte(mot: "voilà", nombre: 1)])
    }
}

@Suite struct TracTests {
    let r = Reglages()

    /// Un suivi dont la ligne de base est prise : 170 mots par minute sur 24 secondes.
    func pose() -> SuiviTrac {
        var s = SuiviTrac()
        for k in 0..<3 { s.mesurer(FenetreVoix(debut: Double(k) * 10, fin: Double(k) * 10 + 8, debit: 170), reglages: r) }
        return s
    }

    @Test func laLigneDeBaseEstCelleDuDebutDeLAppel() {
        var s = SuiviTrac()
        s.mesurer(FenetreVoix(debut: 0, fin: 8, debit: 160), reglages: r)
        s.mesurer(FenetreVoix(debut: 10, fin: 18, debit: 180), reglages: r)
        #expect(s.base.debit == nil)
        // Rapide dès le début : rien à quoi comparer, donc aucun conseil.
        s.mesurer(FenetreVoix(debut: 20, fin: 28, debit: 170), reglages: r)
        #expect(s.base.debit == 170)
        s.mesurer(FenetreVoix(debut: 30, fin: 38, debit: 300), reglages: r)
        // La base ne bouge plus une fois prise.
        #expect(s.base.debit == 170)
        #expect(s.debitMoyen == 202.5)
        // Le débit du moment ne regarde que les trois dernières phrases mesurées.
        s.mesurer(FenetreVoix(debut: 40, fin: 48, debit: 310), reglages: r)
        s.mesurer(FenetreVoix(debut: 50, fin: 51), reglages: r)
        #expect(s.debitRecent == 260)
    }

    @Test func unDebitPlusRapideQueLaBaseDonneUnConseil() {
        var s = pose()
        s.mesurer(FenetreVoix(debut: 40, fin: 48, debit: 190), reglages: r)
        let rien = s.prendre(a: 48, reglages: r)
        #expect(rien == nil)
        s.mesurer(FenetreVoix(debut: 50, fin: 58, debit: 215), reglages: r)
        let conseil = s.prendre(a: 58.8, reglages: r)
        #expect(conseil?.genre == .accelere)
        #expect(conseil?.texte == "Tu accélères.")
        #expect(conseil?.raison == "220 mots par minute, contre 170 au début")
        // Il n'est rendu qu'une fois, et ne compte comme montré que lorsque la file l'a montré.
        let encore = s.prendre(a: 59, reglages: r)
        #expect(encore == nil)
        #expect(s.conseils.isEmpty)
        let montre = s.montrer("voix.accelere", a: 61)
        #expect(montre?.depuis == 61)
        #expect(s.conseils.map(\.depuis) == [61])
    }

    @Test func jamaisDeuxConseilsRapproches() {
        var s = pose()
        s.mesurer(FenetreVoix(debut: 50, fin: 58, debit: 230), reglages: r)
        _ = s.prendre(a: 58, reglages: r)
        s.montrer("voix.accelere", a: 58)
        s.mesurer(FenetreVoix(debut: 60, fin: 95, debit: 170), reglages: r)
        let tot = s.prendre(a: 95, reglages: r)
        #expect(tot == nil)
        s.mesurer(FenetreVoix(debut: 150, fin: 185, debit: 170), reglages: r)
        let apres = s.prendre(a: 185, reglages: r)
        #expect(apres?.genre == .sansBlanc)
    }

    @Test func parlerDUneTraiteDonneLaisseUnBlanc() {
        var s = SuiviTrac()
        s.mesurer(FenetreVoix(debut: 0, fin: 18, debit: 170), reglages: r)
        let court = s.prendre(a: 18, reglages: r)
        #expect(court == nil)
        s.mesurer(FenetreVoix(debut: 18.5, fin: 36, debit: 170), reglages: r)
        let long = s.prendre(a: 36, reglages: r)
        #expect(long?.texte == "Laisse un blanc.")
        #expect(long?.raison == "36 s d'une traite")
        // Une vraie pause remet le compte à zéro.
        var pause = SuiviTrac()
        pause.mesurer(FenetreVoix(debut: 0, fin: 18, debit: 170), reglages: r)
        pause.mesurer(FenetreVoix(debut: 20, fin: 36, debit: 170), reglages: r)
        let rien = pause.prendre(a: 36, reglages: r)
        #expect(rien == nil)
    }

    @Test func lesSilencesEtLaHauteurSeComparentAussiALaBase() {
        var s = SuiviTrac()
        s.mesurer(FenetreVoix(debut: 0, fin: 12, partSilence: 0.2, hauteur: 120), reglages: r)
        s.mesurer(FenetreVoix(debut: 14, fin: 26, partSilence: 0.2, hauteur: 120), reglages: r)
        #expect(s.base.partSilence == 0.2)
        #expect(s.base.hauteur == 120)
        #expect(s.base.debit == nil)
        s.mesurer(FenetreVoix(debut: 40, fin: 52, partSilence: 0.05, hauteur: 121), reglages: r)
        let silence = s.prendre(a: 52, reglages: r)
        #expect(silence?.texte == "Laisse un blanc.")
        #expect(silence?.raison == "5 % de silence, contre 20 % au début")
        // Deux demi-tons au-dessus de sa propre voix du début : 120 Hz × 1,13.
        s.mesurer(FenetreVoix(debut: 200, fin: 212, partSilence: 0.2, hauteur: 137), reglages: r)
        let hauteur = s.prendre(a: 212, reglages: r)
        #expect(hauteur?.texte == "Ta voix monte.")
        #expect(hauteur?.raison == "2 demi-tons au-dessus de ton début d'appel")
    }

    @Test func laMesureDuSonCompleteLaPhraseSansLaCompterDeuxFois() {
        // La même phrase arrive par sa transcription, puis par le son du micro : une seule phrase, et le passage
        // d'une traite continue d'être compté depuis son vrai début.
        var s = SuiviTrac()
        s.mesurer(FenetreVoix(debut: 0, fin: 18, debit: 170), reglages: r)
        s.mesurer(FenetreVoix(debut: 0, fin: 18, debit: 180, partSilence: 0.1, hauteur: 118), reglages: r)
        #expect(s.fenetres == [FenetreVoix(debut: 0, fin: 18, debit: 180, partSilence: 0.1, hauteur: 118)])
        s.mesurer(FenetreVoix(debut: 18.5, fin: 36, debit: 170), reglages: r)
        let conseil = s.prendre(a: 36, reglages: r)
        #expect(conseil?.raison == "36 s d'une traite")
    }

    @Test func uneMesureFaiteSurLeSonDonneUneFenetre() {
        var m = MesureVoix(echantillons: [], hz: 16000, mots: 30)
        m.duree = 10
        m.tempsDePause = 2
        m.hauteur = 118
        let f = FenetreVoix(m, debut: 40)
        #expect(f.debut == 40 && f.fin == 50)
        #expect(f.debit == 180)
        #expect(f.partSilence == 0.2)
        #expect(f.hauteur == 118)
        // Une phrase de l'autre ne donne jamais de fenêtre, une phrase trop courte ne donne pas de débit.
        #expect(FenetreVoix(enonce: eux(0, 10, phrase(28))) == nil)
        #expect(FenetreVoix(enonce: toi(0, 1, "Oui, d'accord."))?.debit == nil)
        #expect(FenetreVoix(enonce: toi(0, 10, phrase(28)))?.debit == 168)
    }

    @Test func dansLaSeanceLeConseilAttendQuAntoninSeTaise() {
        // En entretien aussi : c'est sa voix à lui, pas celle de l'autre.
        var s = seance(fiche(type: .entretien))
        s.dire(toi(0, 10, phrase(28)))
        s.dire(eux(11, 12, "D'accord, je vois très bien."))
        s.dire(toi(13, 23, phrase(28)))
        #expect(s.trac.base.debit == 168)
        #expect(s.conseilTrac == nil)
        s.dire(eux(24, 25, "D'accord, je vois très bien."))
        s.dire(toi(30, 36, phrase(28)))
        // La phrase vient de finir : il parle peut-être encore, rien ne s'affiche. L'anneau jaune ne s'allume pas non plus.
        #expect(s.conseilTrac == nil)
        #expect(EtatSeance(s).enAttente == 0)
        s.avancer(jusqua: 37)
        #expect(s.conseilTrac?.texte == "Tu accélères.")
        #expect(EtatSeance(s).trac?.genre == .accelere)
        #expect(Affiche(EtatSeance(s)).note == Affiche.Ligne(texte: "Tu accélères.", forme: .voix))
        #expect(s.journal.last?.texte == "conseil de voix : Tu accélères. (280 mots par minute, contre 170 au début)")
        // Une note arrive : le conseil lui laisse l'écran.
        _ = s.recevoir(.suggestion(Suggestion(texte: "Demande son budget", source: .regle)), a: 37.2)
        #expect(s.notes.affichee?.texte == "Demande son budget")
        #expect(s.conseilTrac == nil)
        // Le même conseil ne revient pas de l'appel, et il n'est pas compté parmi les notes.
        s.dire(eux(140, 142, "D'accord, je vois très bien."))
        s.dire(toi(150, 156, phrase(28)))
        s.avancer(jusqua: 160)
        #expect(s.trac.conseils.count == 1)
        #expect(s.textes == ["Demande son budget"])
        #expect(!s.journal.contains { $0.texte.contains("écarté") })
    }

    @Test func leConseilNeSortPasParDessusUneNote() {
        var s = seance(fiche(type: .prospect))
        s.dire(toi(0, 10, phrase(28)))
        s.dire(toi(13, 23, phrase(28)))
        _ = s.recevoir(.suggestion(Suggestion(texte: "Demande son budget", source: .regle)), a: 29)
        s.dire(toi(30, 36, phrase(28)))
        s.avancer(jusqua: 42)
        #expect(s.notes.affichee?.texte == "Demande son budget")
        #expect(s.trac.conseils.isEmpty)
        // La note s'en va à 43 s, à temps : le conseil sort alors.
        s.avancer(jusqua: 43.5)
        #expect(s.conseilTrac?.texte == "Tu accélères.")
    }

    @Test func lesMesuresDuMicroEntrentParUnEvenementEtSeRejouent() throws {
        var s = seance()
        let fenetre = FenetreVoix(debut: 0, fin: 25, partSilence: 0.18, hauteur: 120)
        _ = s.recevoir(.mesureVoix(fenetre), a: 25)
        #expect(s.trac.base.hauteur == 120)
        #expect(s.trac.fenetres == [fenetre])
        let h = Horodate(25, .mesureVoix(fenetre))
        let relu = try JSONDecoder().decode(Horodate.self, from: JSONEncoder().encode(h))
        #expect(relu == h)
        // En pause, rien n'est mesuré ; et le réglage coupe tout.
        _ = s.recevoir(.commande(.pause), a: 30)
        _ = s.recevoir(.mesureVoix(FenetreVoix(debut: 30, fin: 40, hauteur: 200)), a: 40)
        #expect(s.trac.fenetres.count == 1)
        var sans = Reglages()
        sans.trac = false
        var coupe = seance(reglages: sans)
        _ = coupe.recevoir(.mesureVoix(fenetre), a: 25)
        coupe.dire(toi(26, 36, phrase(28)))
        #expect(coupe.trac.fenetres.isEmpty)
    }
}

/// Les objections et les signes d'intérêt à l'écran : la file de notes choisit le moment, comme pour le reste.
@Suite struct RelevesTests {
    @Test func uneObjectionSAfficheQuandAntoninSeTait() throws {
        var s = seance(fiche(type: .prospect))
        s.dire(toi(0, 3, "Voilà ce que je vous propose."))
        s.dire(eux(4, 7, "Franchement, c'est trop cher pour nous."))
        let n = try #require(s.notes.affichee)
        #expect(n.texte == "Objection : Personne dit « trop cher »")
        #expect(n.genre == .signalObjection && n.source == .mesure)
        #expect(Affiche(EtatSeance(s)).note?.forme == .objection)
        // Un relevé n'est pas une note : ni dans l'historique, ni dans ce que le conseiller croit avoir dit.
        #expect(s.textes.isEmpty)
        // Il s'efface au bout de six secondes, et le même sujet ne revient pas.
        s.avancer(jusqua: 13.5)
        #expect(s.notes.affichee == nil)
        s.dire(eux(14, 17, "Vraiment, c'est hors budget."))
        #expect(s.notes.affichee == nil)
        // Un autre sujet, si.
        s.dire(eux(18, 20, "Et puis on verra, honnêtement."))
        #expect(s.notes.affichee?.texte == "Objection : Personne dit « on verra »")
    }

    @Test func rienPendantQuIlParleEtRienDePerime() {
        var s = seance(fiche(type: .prospect))
        s.dire(eux(0, 3, "Ça m'intéresse beaucoup."))
        #expect(s.notes.affichee?.genre == .signalInteret)
        #expect(Affiche(EtatSeance(s)).note?.forme == .interet)
        s.avancer(jusqua: 10)
        // Il parle déjà quand la phrase arrive, et pendant plus de huit secondes : l'objection n'est plus à propos.
        _ = s.recevoir(.activite(.toi, parle: true), a: 10)
        _ = s.recevoir(.parole(eux(8, 9.8, "Mais c'est trop cher.")), a: 10.5)
        #expect(s.notes.affichee == nil)
        s.avancer(jusqua: 19)
        #expect(s.notes.affichee == nil)
        _ = s.recevoir(.activite(.toi, parle: false), a: 19)
        s.avancer(jusqua: 25)
        #expect(s.notes.affichee == nil)
        #expect(s.journal.contains { $0.texte == "signal écarté (trop tard) : Objection : Personne dit « trop cher »" })
        #expect(s.humeur.signaux.count == 2)
    }

    @Test func laNoteDuConseillerPrendLaPlaceDuSignal() {
        var s = seance(fiche(type: .prospect), conseiller: true)
        s.dire(eux(0, 3, "C'est trop cher pour nous, franchement."))
        #expect(s.notes.affichee?.genre == .signalObjection)
        s.avancer(jusqua: 3.8)
        _ = s.recevoir(.conseil(ReponseConseil(note: Suggestion(texte: "Objection : demande à quoi elle compare", genre: .objection)), demande: 1), a: 4)
        // Le signal reste une seconde et demie, le temps d'être aperçu.
        #expect(s.notes.affichee?.genre == .signalObjection)
        s.avancer(jusqua: 4.6)
        #expect(s.notes.affichee?.texte == "Objection : demande à quoi elle compare")
        #expect(Affiche(EtatSeance(s)).note?.forme == .souffle)
    }

    @Test func rienDeLAutreEnEntretien() {
        var s = seance(fiche(type: .entretien))
        s.dire(eux(0, 3, "C'est trop cher, mais ça m'intéresse."))
        s.avancer(jusqua: 6)
        #expect(s.notes.affichee == nil && s.notes.releves.isEmpty)
        #expect(Affiche(EtatSeance(s)).humeur == nil)
        let d = Depliee(s)
        #expect(d.humeur == nil)
        #expect(d.humeurTexte == "coupée : en entretien, ni humeur, ni objection, ni signe d'intérêt")
    }

    @Test func leRepereDeLaLigneDeReposSuitLHumeur() {
        var s = seance(fiche(type: .prospect))
        #expect(Affiche(EtatSeance(s)).humeur == nil)
        s.dire(eux(0, 3, "C'est trop cher pour nous, franchement."))
        #expect(Affiche(EtatSeance(s)).humeur == .froid)
        #expect(Affiche(EtatSeance(s)).phrase.contains("l'échange se ferme"))
        _ = s.recevoir(.piste(.eux, vivante: false), a: 5)
        #expect(Affiche(EtatSeance(s)).humeur == nil)
        _ = s.recevoir(.piste(.eux, vivante: true), a: 6)
        #expect(Affiche(EtatSeance(s)).humeur == .froid)
        _ = s.recevoir(.commande(.pause), a: 7)
        #expect(Affiche(EtatSeance(s)).humeur == nil)
        var coupe = Reglages()
        coupe.humeur = false
        var sans = seance(fiche(type: .prospect), reglages: coupe)
        sans.dire(eux(0, 3, "C'est trop cher pour nous, franchement."))
        #expect(Affiche(EtatSeance(sans)).humeur == nil)
        #expect(sans.notes.releves.isEmpty)
    }

    @Test func leConseillerNePeutPasSeFairePasserPourUnReleve() throws {
        let r = try LectureConseil.lire(#"{"note": "Parle moins vite", "genre": "voix"}"#)
        #expect(r.note?.genre == .question)
        #expect(r.note?.source == .conseiller)
    }
}

@Suite struct BilanChiffreTests {
    let fictif: Scenario
    let entretien: Scenario

    init() throws {
        fictif = try Scenario(fichier: racine.appendingPathComponent("scenarios/appel-fictif.json"))
        entretien = try Scenario(fichier: racine.appendingPathComponent("scenarios/entretien-fictif.json"))
    }

    @Test func lAppelFictifDonneUnBilanComplet() throws {
        let s = Rejeu.jouer(fictif).seance
        let b = BilanChiffre(s)
        #expect(b.type == .prospect)
        #expect(b.objectifs.map(\.atteint) == [true, true, true])
        #expect(b.objectifs.first?.par == "indices")
        #expect(b.tics.total == 6)
        #expect(b.tics.plusFrequent == Tics.Compte(mot: "du coup", nombre: 3))
        #expect(b.humeur.active)
        #expect(b.humeur.coupure == nil)
        #expect(b.humeur.signaux.filter { $0.genre == .objection }.map(\.raison) == ["Claire dit « trop cher »"])
        #expect(b.humeur.signaux.filter { $0.genre == .interet }.count == 3)
        #expect(b.humeur.courbe.map(\.etat).contains(.froid))
        #expect(b.humeur.finale?.etat == .chaud)
        #expect(b.humeur.finale?.raison == "Claire demande la date de démarrage")
        #expect(b.voix.conseils.map(\.texte) == ["Laisse un blanc.", "Tu accélères."])
        #expect(b.monologue.duree == s.plusLongMonologue)
        #expect(b.monologue.debut != nil)
        // La note se refait à la main : 4 + 3 − 1 + 0 + 1.
        #expect(b.note.sur10 == 7)
        #expect(b.note.depart == 4)
        #expect(b.note.raisons.map(\.points) == [3, -1, 0, 1, 0], "\(b.note.raisons)")
        #expect(b.note.raisons.first == BilanChiffre.Raison(points: 3, texte: "Tes 3 objectifs sont obtenus."))
        #expect(b.note.raisons.allSatisfy { !$0.texte.isEmpty })
        #expect(b.note.reserves.isEmpty)
        // Les moments marquants sont datés et rangés dans l'ordre de l'appel.
        #expect(b.moments.map(\.t) == b.moments.map(\.t).sorted())
        #expect(Set(b.moments.map(\.genre)) == [.objection, .interet, .objectif, .monologue, .voix])
        // Écrit puis relu, c'est le même bilan ; et deux rejeux donnent le même fichier.
        let data = try #require(b.json())
        #expect(try JSONDecoder().decode(BilanChiffre.self, from: data) == b)
        #expect(BilanChiffre(Rejeu.jouer(fictif).seance).json() == data)
    }

    @Test func enEntretienLeBilanDitQueLHumeurEtaitCoupee() {
        let trace = Rejeu.jouer(entretien)
        let verdict = Verdict(trace, entretien)
        #expect(verdict.reussi, "\(verdict.texte)")
        let b = BilanChiffre(trace.seance)
        #expect(!b.humeur.active)
        #expect(b.humeur.coupure == CoupureHumeur.entretien.phrase)
        #expect(b.humeur.courbe.isEmpty && b.humeur.signaux.isEmpty && b.humeur.finale == nil)
        #expect(!b.moments.contains { $0.genre == .objection || $0.genre == .interet })
        #expect(b.note.reserves.contains(CoupureHumeur.entretien.phrase))
        // Aucune raison de la note ne parle de l'humeur, et la part de parole n'est pas jugée.
        #expect(!b.note.raisons.contains { $0.texte.contains("Échange") })
        #expect(b.note.raisons.contains { $0.points == 0 && $0.texte.contains("non jugé pour ce type d'appel") })
        // Ses tics à lui restent comptés.
        #expect(b.tics.total == 4)
        let texte = Bilan.rediger(trace.seance, date: unMatin)
        #expect(texte.contains("## Humeur de l'échange\nHumeur de l'échange coupée : en entretien, l'app ne calcule ni humeur, ni objection, ni signe d'intérêt."))
        #expect(!texte.contains("Objections ("))
    }

    @Test func laNoteEstSimpleEtSExplique() {
        var s = seance(fiche([budget], type: .prospect))
        s.dire(toi(0, 20, "Vous aviez prévu quel budget pour ce projet ?"))
        s.dire(eux(21, 61, "On a prévu autour de trois mille euros, et franchement ça m'intéresse."))
        s.dire(eux(62, 66, "On signe."))
        _ = s.recevoir(.commande(.fin), a: 70)
        let n = BilanChiffre(s).note
        #expect(n.raisons == [
            BilanChiffre.Raison(points: 3, texte: "Ton objectif est obtenu."),
            BilanChiffre.Raison(points: 1, texte: "Tu as laissé parler : 31 % du temps pour toi."),
            BilanChiffre.Raison(points: 1, texte: "Aucun long monologue : 20 s au plus."),
            BilanChiffre.Raison(points: 1, texte: "L'échange s'ouvre à la fin : Personne dit « on signe »."),
        ], "\(n.raisons)")
        #expect(n.sur10 == 10)
        #expect(n.formule == "On part de 4. Objectifs obtenus : jusqu'à +3. Parole laissée à l'autre : +1, −1 au-delà de 65 % pour toi. "
            + "Aucun long monologue : +1, −1 au-delà du double de la limite. L'échange s'ouvre à la fin : +1, se ferme : −1. "
            + "Plus de 4 tics par minute : −1. Transcription non annoncée : −1. Le tout entre 0 et 10, sans décimale.")

        // Rien d'obtenu, un tunnel, des tics, pas d'annonce : la note descend, et dit pourquoi.
        var m = Seance(fiche([budget], type: .prospect), conseillerPresent: false)
        m.dire(toi(0, 130, "Du coup, en fait, du coup, voilà. Euh, du coup, en gros, bref, du coup. " + phrase(200)))
        m.dire(eux(131, 135, "C'est trop cher pour nous."))
        _ = m.recevoir(.commande(.fin), a: 140)
        let bas = BilanChiffre(m).note
        #expect(bas.raisons.map(\.points) == [0, -1, -1, -1, -1, -1], "\(bas.raisons)")
        #expect(bas.sur10 == 0)
        #expect(bas.raisons.last?.texte == "Tu n'as pas annoncé la transcription.")
    }

    @Test func unAppelReussiVautDixQuelleQueSoitLaFiche() {
        // Sans objectif, ou l'humeur coupée, il y a moins de points à prendre : la note part de plus haut.
        func note(_ p: Preparation, humeur: Bool = true) -> BilanChiffre.Note {
            var r = Reglages()
            r.humeur = humeur
            var s = seance(p, reglages: r)
            s.dire(toi(0, 20, "Vous aviez prévu quel budget pour ce projet ?"))
            s.dire(eux(21, 61, "On a prévu autour de trois mille euros, et franchement ça m'intéresse."))
            s.dire(eux(62, 66, "On signe."))
            _ = s.recevoir(.commande(.fin), a: 70)
            return BilanChiffre(s).note
        }
        let sansObjectif = note(fiche(type: .prospect))
        #expect(sansObjectif.depart == 7 && sansObjectif.sur10 == 10)
        let sansHumeur = note(fiche([budget], type: .prospect), humeur: false)
        #expect(sansHumeur.depart == 5 && sansHumeur.sur10 == 10)
        #expect(!sansHumeur.formule.contains("Échange"))
        let entretien = note(fiche([budget], type: .entretien))
        #expect(entretien.depart == 6 && entretien.sur10 == 10)
        #expect(entretien.formule == "On part de 6. Objectifs obtenus : jusqu'à +3. Aucun long monologue : +1, −1 au-delà du double de la limite. "
            + "Plus de 4 tics par minute : −1. Transcription non annoncée : −1. Le tout entre 0 et 10, sans décimale.")
    }

    @Test func unAppelTropCourtOuAUneSeuleVoixNEstPasNote() {
        var court = seance(fiche([budget], type: .prospect))
        court.dire(eux(0, 1, "Allô ?"))
        court.dire(toi(2, 6, "Bonjour, vous m'entendez bien ?"))
        _ = court.recevoir(.commande(.fin), a: 10)
        #expect(BilanChiffre(court).note.sur10 == nil)
        #expect(BilanChiffre(court).note.reserves == ["Appel trop court, moins d'une minute de parole : pas de note."])
        var seul = seance(fiche([budget], type: .prospect))
        seul.dire(toi(0, 90, phrase(200)))
        _ = seul.recevoir(.commande(.fin), a: 95)
        #expect(BilanChiffre(seul).note.reserves == ["Une seule des deux voix a été transcrite : pas de note."])
    }

    @Test func deuxPistesCoupeesEnMemeTempsNeComptentQuUneFois() {
        #expect(BilanChiffre.reunion([(de: 10, a: 40), (de: 10, a: 40)]) == 30)
        #expect(BilanChiffre.reunion([(de: 50, a: 60), (de: 10, a: 40), (de: 30, a: 45)]) == 45)
        var s = seance(fiche([budget], type: .prospect))
        s.dire(toi(0, 40, phrase(100)))
        s.dire(eux(41, 80, "Alors chez nous les commandes arrivent par le site."))
        _ = s.recevoir(.piste(.eux, vivante: false), a: 100)
        _ = s.recevoir(.piste(.toi, vivante: false), a: 100)
        _ = s.recevoir(.piste(.eux, vivante: true), a: 130)
        _ = s.recevoir(.piste(.toi, vivante: true), a: 130)
        _ = s.recevoir(.commande(.fin), a: 200)
        #expect(BilanChiffre(s).note.reserves == ["L'app n'a pas tout entendu (30 s de coupure) : note à prendre avec prudence."])
    }

    @Test func sansRienDeTranscritIlNYAPasDeNote() {
        var s = seance()
        _ = s.recevoir(.commande(.fin), a: 10)
        let b = BilanChiffre(s)
        #expect(b.note.sur10 == nil)
        #expect(b.note.reserves.first == "Rien n'a été transcrit : pas de note.")
        #expect(b.tics.total == 0)
        #expect(b.moments.isEmpty)
        #expect(b.lignes.contains("Aucun dans ce qui a été transcrit."))
    }

    @Test func ilEstEcritDansLeDossierDeLAppelSansToucherAuReste() throws {
        let dossier = try dossierTemporaire()
        defer { try? FileManager.default.removeItem(at: dossier) }
        let magasin = Magasin(racine: dossier)
        let e = try magasin.ouvrir(fictif.preparation, date: unMatin)
        let s = Rejeu.jouer(fictif).seance
        e.terminer(s, redige: nil)
        #expect(e.chiffre.lastPathComponent == "bilan.json")
        let relu = try BilanChiffre(fichier: e.chiffre)
        #expect(relu == BilanChiffre(s))
        // `seance.json` garde sa forme : l'historique le lit comme avant.
        #expect(magasin.historique().first?.objectifsAtteints == 3)
        let texte = lire(e.bilan)
        for titre in ["## Note de l'appel", "## Humeur de l'échange", "## Tes tics de langage", "## Ta voix", "## Moments marquants", "## Écoute"] {
            #expect(texte.contains(titre), "\(titre)")
        }
        #expect(texte.contains("sur 10.**"))
        #expect(texte.contains("· Claire dit « trop cher »"))
        // Rien n'est ajouté aux fichiers que lit le skill.
        #expect(!lire(e.notes).contains("accélères"))
    }
}
