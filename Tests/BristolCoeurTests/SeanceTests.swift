import Foundation
import Testing

@testable import BristolCoeur

@Suite struct ReglesLocalesTests {
    @Test func lAnnonceDeLaTranscriptionEstReconnue() {
        var s = Seance(fiche(), conseillerPresent: false)
        s.dire(toi(1, 5, "Avant de commencer, je fais transcrire l'appel par une IA pour mes notes, ça vous va ?"))
        #expect(s.annoncee)
        s.avancer(jusqua: 120)
        #expect(s.montree("transcri") == nil)
    }

    @Test func uneFausseAnnonceNeFermePasLeRappel() {
        #expect(Seance.annonce("Je fais transcrire l'appel pour mes notes, ça vous va ?"))
        #expect(Seance.annonce("Notre échange est enregistré, si ça vous convient."))
        #expect(!Seance.annonce("J'ai bien enregistré votre demande."))
        #expect(!Seance.annonce("Je n'enregistre pas l'appel, rassurez-vous."))
        #expect(!Seance.annonce("On ne transcrit rien aujourd'hui."))
        var s = Seance(fiche(), conseillerPresent: false)
        s.dire(toi(1, 4, "J'ai bien enregistré votre demande de la semaine dernière."))
        #expect(!s.annoncee)
    }

    @Test func leMonologueNeTraversePasUnePause() {
        var s = seance()
        _ = s.recevoir(.activite(.toi, parle: true), a: 100)
        _ = s.recevoir(.activite(.toi, parle: false), a: 110)
        _ = s.recevoir(.commande(.pause), a: 111)
        _ = s.recevoir(.commande(.reprise), a: 400)
        _ = s.recevoir(.activite(.toi, parle: true), a: 401)
        _ = s.recevoir(.tic, a: 405)
        #expect(s.monologue < 10)
        #expect(s.montree("Rends-lui la parole") == nil)
    }

    @Test func unePhraseEnRetardNeRelancePasLeMonologue() {
        var s = seance()
        // Antonin parle trente secondes, elle répond. Sa réponse à elle est transcrite avant la phrase d'Antonin.
        _ = s.recevoir(.activite(.toi, parle: true), a: 0)
        _ = s.recevoir(.activite(.toi, parle: false), a: 30)
        _ = s.recevoir(.activite(.eux, parle: true), a: 31)
        _ = s.recevoir(.activite(.eux, parle: false), a: 34)
        _ = s.recevoir(.parole(eux(31, 34, "Oui, tout à fait, c'est bien ce qu'on avait compris de notre côté.")), a: 35)
        _ = s.recevoir(.parole(toi(0, 30, "Voilà donc comment je vois les choses pour la suite du projet.")), a: 36)
        _ = s.recevoir(.activite(.toi, parle: true), a: 36.5)
        s.avancer(jusqua: 70)
        #expect(s.monologue < 40)
        #expect(s.montree("Rends-lui la parole") == nil)
    }

    @Test func apresUnArretBrutalPersonneNEstTenuPourEnTrainDeParler() {
        var s = seance()
        _ = s.recevoir(.activite(.toi, parle: true), a: 100)
        // L'app s'arrête net ici, et n'est relancée que dix minutes plus tard.
        _ = s.recevoir(.coupure(depuis: 100), a: 700)
        #expect(!s.toiParle)
        #expect(s.monologue == 0)
        #expect(s.incidents.count == 2)
        #expect(s.incidents.allSatisfy { $0.de == 100 && $0.a == 700 })
        _ = s.recevoir(.tic, a: 705)
        #expect(s.montree("Rends-lui la parole") == nil)
        #expect(s.journal.contains { $0.texte.hasPrefix("app relancée") })
    }

    @Test func lAnnonceOublieeEstRappeleeUneSeuleFois() {
        var s = Seance(fiche(), conseillerPresent: false)
        s.dire(toi(1, 4, "Bonjour, merci d'avoir pris le temps."))
        s.dire(eux(5, 8, "Bonjour, avec grand plaisir vraiment."))
        s.avancer(jusqua: 45)
        #expect(s.montree("transcri") == nil)
        s.avancer(jusqua: 300)
        #expect(s.textes.filter { $0 == "Dis que l'appel est enregistré et transcrit." }.count == 1)
        let rappel = s.montree("transcri")
        #expect(rappel.map { $0.depuis > 46 && $0.depuis < 47 } == true)
    }

    @Test func unMonologueDeclencheUneAlerte() {
        var s = seance()
        s.dire(toi(0, 30, "Je vous explique comment je travaille, étape par étape."))
        s.dire(eux(30.5, 31, "Oui d'accord."))
        s.dire(toi(31.5, 75, "Et ensuite on regarde ensemble ce qui a vraiment servi."))
        let alerte = s.montree("Rends-lui la parole")
        #expect(alerte != nil)
        // 30 s, puis 30 s de plus à partir de 31,5 : le « d'accord » d'une demi-seconde n'est pas de sa parole à lui.
        #expect(alerte.map { $0.depuis > 61.4 && $0.depuis < 62.5 } == true, "\(alerte?.depuis ?? 0)")
        _ = s.recevoir(.commande(.fin), a: 80)
        #expect(s.plusLongMonologue == 73.5)
        #expect(s.textes.filter { $0 == "Rends-lui la parole." }.count == 1)
    }

    @Test func uneVraieReponseCoupeLeMonologue() {
        var s = seance()
        s.dire(toi(0, 30, "Je vous explique comment je travaille, étape par étape."))
        s.dire(eux(30.5, 34, "Oui, je vois très bien ce que vous voulez dire."))
        s.dire(toi(34.5, 75, "Et ensuite on regarde ensemble ce qui a vraiment servi."))
        #expect(s.montree("Rends-lui la parole") == nil)
        _ = s.recevoir(.commande(.fin), a: 80)
        #expect(s.plusLongMonologue == 40.5)
    }

    @Test func unePisteCoupeeAlerteToutDeSuite() {
        var s = seance()
        s.dire(eux(0, 5, "Bonjour, je vous écoute."))
        _ = s.recevoir(.activite(.toi, parle: true), a: 39)
        let effets = s.recevoir(.piste(.eux, vivante: false), a: 40)
        #expect(montrees(effets).first?.texte == "Je n'entends plus l'autre côté.")
        #expect(s.estCoupee(.eux))
        #expect(EtatSeance(s).euxCoupe)

        // Le même signal répété ne redonne pas l'alerte.
        #expect(s.recevoir(.piste(.eux, vivante: false), a: 41).isEmpty)

        let retour = s.recevoir(.piste(.eux, vivante: true), a: 70)
        #expect(montrees(retour).first?.texte == "J'entends de nouveau l'autre côté.")
        #expect(s.incidents == [Seance.Incident(voix: .eux, de: 40, a: 70)])
    }

    @Test func leMicroCoupeEstSignaleAussi() {
        var s = seance()
        let effets = s.recevoir(.piste(.toi, vivante: false), a: 12)
        #expect(montrees(effets).first?.texte == "Je n'entends plus ton micro.")
    }

    @Test func unSilenceDEnFaceApresUneQuestionAlerte() {
        var s = seance()
        s.dire(eux(0, 3, "Bonjour, je vous écoute."))
        s.dire(toi(4, 8, "Vous avez combien de commandes par mois ?"))
        s.dire(toi(20, 22, "Vous m'entendez ?"))
        s.avancer(jusqua: 60)
        #expect(s.montree("Rien entendu d'en face") != nil)
    }

    @Test func leTempsRestantEtLesObjectifsManquantsSontRappeles() {
        var s = seance(fiche([budget], duree: 600))
        s.avancer(jusqua: 479)
        #expect(s.textes.isEmpty)
        s.avancer(jusqua: 481)
        #expect(s.textes == ["Reste 2 min : son budget."])
        s.avancer(jusqua: 541)
        #expect(s.textes.last == "Reste 1 min : son budget.")
        s.avancer(jusqua: 601)
        #expect(s.textes.last == "Temps prévu dépassé.")
        #expect(s.textes.count == 3)
    }

    @Test func pasDeSecondRappelSiToutEstObtenu() {
        var s = seance(fiche([budget], duree: 600))
        s.dire(eux(10, 14, "On a prévu autour de trois mille euros."))
        #expect(s.objectifs.atteints == ["budget"])
        s.avancer(jusqua: 599)
        #expect(s.textes == ["Reste 2 min."])
    }

    @Test func sansDureePrevueAucunRappelDeTemps() {
        var s = seance(fiche(duree: 0))
        s.avancer(jusqua: 4000)
        #expect(s.textes.isEmpty)
        #expect(s.reste == nil)
    }
}

@Suite struct CadenceDuConseillerTests {
    @Test func ilEstInterrogeQuandLAutreAFiniDeParler() {
        var s = seance(conseiller: true)
        let pendant = s.dire(eux(0, 5, "On a un vrai problème avec nos commandes."))
        #expect(demandes(pendant).isEmpty)
        let apres = s.avancer(jusqua: 5.7)
        let d = demandes(apres)
        #expect(d.count == 1)
        #expect(d.first?.numero == 1)
        #expect(d.first?.paroles.count == 1)
        #expect(d.first?.urgente == false)
    }

    @Test func pasDeDemandePourUnSimpleOui() {
        var s = seance(conseiller: true)
        s.dire(eux(0, 1, "Oui, voilà."))
        #expect(demandes(s.avancer(jusqua: 10)).isEmpty)
    }

    @Test func pasDeDemandeTantQuIlContinueDeParler() {
        var s = seance(conseiller: true)
        s.dire(eux(0, 5, "On a un vrai problème avec nos commandes."))
        _ = s.recevoir(.activite(.eux, parle: true), a: 5.3)
        #expect(demandes(s.avancer(jusqua: 8)).isEmpty)
        // Il s'arrête : on laisse à la transcription le temps de rendre sa nouvelle phrase avant de demander.
        var effets = s.recevoir(.activite(.eux, parle: false), a: 8)
        effets += s.avancer(jusqua: 9.4)
        #expect(demandes(effets).isEmpty)
        #expect(demandes(s.avancer(jusqua: 9.7)).count == 1)
    }

    @Test func lesDemandesSontEspacees() {
        var s = seance(conseiller: true)
        s.dire(eux(0, 5, "On a un vrai problème avec nos commandes."))
        s.avancer(jusqua: 5.7)
        _ = s.recevoir(.conseil(ReponseConseil(), demande: 1), a: 6)
        s.dire(eux(6.2, 7, "Et aussi avec les retours de colis."))
        #expect(demandes(s.avancer(jusqua: 9.5)).isEmpty)
        #expect(demandes(s.avancer(jusqua: 9.8)).count == 1)
    }

    @Test func uneSeuleDemandeEnVolPuisAbandonSiTropLent() {
        var s = seance(conseiller: true)
        s.dire(eux(0, 5, "On a un vrai problème avec nos commandes."))
        s.avancer(jusqua: 6)
        #expect(s.demandes == 1)
        s.dire(eux(9, 10, "Et aussi avec les retours de colis."))
        s.avancer(jusqua: 17)
        #expect(s.demandes == 1)
        s.avancer(jusqua: 18)
        #expect(s.journal.contains { $0.texte.contains("trop lent") })
        s.avancer(jusqua: 24)
        #expect(s.demandes == 2)

        // La réponse à la demande abandonnée finit par arriver : sa note est jetée, son constat reste utile.
        let tardive = ReponseConseil(note: Suggestion(texte: "Demande combien de colis reviennent"), constats: [])
        let effets = s.recevoir(.conseil(tardive, demande: 1), a: 25)
        #expect(journal(effets).contains { $0.contains("trop tard") })
        #expect(s.textes.isEmpty)
    }

    @Test func troisEchecsDeSuiteEtIlSeTaitPuisRevient() {
        var s = seance(conseiller: true)
        var t = 0.0
        for numero in 1...3 {
            t += 70
            s.dire(eux(t, t + 2, "Encore une phrase assez longue pour compter."))
            s.avancer(jusqua: t + 3)
            #expect(s.demandes == numero)
            _ = s.recevoir(.conseilEchoue(demande: numero, raison: "clé API refusée"), a: t + 3.5)
        }
        #expect(s.etatConseiller == .muet("clé API refusée"))
        s.avancer(jusqua: t + 5)
        #expect(s.montree("Conseiller muet") != nil)

        t += 70
        s.dire(eux(t, t + 2, "Encore une phrase assez longue pour compter."))
        s.avancer(jusqua: t + 3)
        #expect(s.demandes == 4)
        _ = s.recevoir(.conseil(ReponseConseil(), demande: 4), a: t + 4)
        #expect(s.etatConseiller == .pret)
    }

    @Test func uneQuestionDirecteEstUrgente() {
        var s = seance(conseiller: true)
        let effets = s.dire(toi(0, 3, "Claude, combien de commandes par mois ?"))
        let d = demandes(effets)
        #expect(d.count == 1)
        #expect(d.first?.urgente == true)
        #expect(d.first?.question == "combien de commandes par mois ?")

        // La réponse passe même s'il a repris la parole.
        _ = s.recevoir(.activite(.toi, parle: true), a: 3.5)
        let reponse = ReponseConseil(note: Suggestion(texte: "80 par mois, 300 en décembre", genre: .chiffre))
        let apres = s.recevoir(.conseil(reponse, demande: 1), a: 4.5)
        #expect(montrees(apres).first?.texte == "80 par mois, 300 en décembre")
    }

    @Test func laCommandeAideInterrogeSansAttendre() {
        var s = seance(conseiller: true)
        let effets = s.recevoir(.commande(.aide), a: 12)
        #expect(demandes(effets).first?.urgente == true)
    }

    @Test func leConstatDuConseillerCocheLObjectif() {
        let decideur = Objectif(id: "decideur", texte: "Qui décide", rappel: "qui décide")
        var s = seance(fiche([decideur]), conseiller: true)
        s.dire(eux(0, 5, "C'est moi qui décide, avec mon associé."))
        s.avancer(jusqua: 6)
        let reponse = ReponseConseil(constats: [Constat(id: "decideur", preuve: "C'est moi qui décide, avec mon associé."), Constat(id: "inconnu", preuve: "x"), Constat(id: "decideur", preuve: "")])
        _ = s.recevoir(.conseil(reponse, demande: 1), a: 7)
        #expect(s.objectifs.atteints == ["decideur"])
        #expect(s.objectifs.preuves["decideur"]?.par == .conseiller)
    }

    @Test func sansConseillerAucuneDemande() {
        var s = seance(conseiller: false)
        s.dire(eux(0, 5, "On a un vrai problème avec nos commandes."))
        #expect(demandes(s.avancer(jusqua: 30)).isEmpty)
        #expect(s.etatConseiller == .absent)
    }
}

@Suite struct RobustesseTests {
    @Test func lesEntreesAbsurdesNeCassentRien() {
        var s = seance(conseiller: true)
        _ = s.recevoir(.parole(toi(5, 2, "   à l'envers   ")), a: 5)
        _ = s.recevoir(.parole(eux(.nan, 3, "sans début")), a: 6)
        _ = s.recevoir(.parole(eux(1, 2, "   ")), a: 7)
        _ = s.recevoir(.tic, a: .nan)
        _ = s.recevoir(.tic, a: -40)
        _ = s.recevoir(.conseil(ReponseConseil(note: Suggestion(texte: "Jamais demandée")), demande: 99), a: 8)
        _ = s.recevoir(.commande(.basculer(objectif: "inconnu")), a: 9)
        _ = s.recevoir(.commande(.masquer), a: 9)
        #expect(s.paroles == [toi(2, 5, "à l'envers")])
        #expect(s.t == 9)
        #expect(s.textes.isEmpty)
    }

    @Test func leTempsNeReculeJamais() {
        var s = seance()
        _ = s.recevoir(.tic, a: 10)
        _ = s.recevoir(.tic, a: 5)
        #expect(s.t == 10)
    }

    @Test func lesPhrasesSontRangeesParDebutMemeLivreesDansLeDesordre() {
        var s = seance()
        _ = s.recevoir(.parole(eux(10, 12, "deuxième")), a: 13)
        _ = s.recevoir(.parole(toi(1, 3, "première")), a: 14)
        _ = s.recevoir(.parole(toi(20, 21, "troisième")), a: 22)
        #expect(s.paroles.map(\.texte) == ["première", "deuxième", "troisième"])
    }

    @Test func rienNEstEntenduPendantUnePause() {
        var s = seance(conseiller: true)
        _ = s.recevoir(.commande(.pause), a: 10)
        _ = s.recevoir(.parole(eux(11, 14, "Ceci ne doit pas être gardé du tout.")), a: 14)
        #expect(demandes(s.avancer(jusqua: 20)).isEmpty)
        #expect(s.paroles.isEmpty)
        _ = s.recevoir(.commande(.reprise), a: 21)
        _ = s.recevoir(.parole(eux(22, 25, "Ceci est gardé, on a repris.")), a: 25)
        #expect(s.paroles.count == 1)
        #expect(s.journal.map(\.texte).contains("pause"))
    }

    @Test func unePhraseSeJugeSurLInstantOuElleEstDite() {
        var s = seance()
        _ = s.recevoir(.commande(.pause), a: 10)
        // Dite avant la pause, transcrite pendant : elle entre.
        _ = s.recevoir(.parole(eux(6, 9.5, "On a prévu autour de trois mille euros.")), a: 11)
        #expect(s.paroles.count == 1)
        _ = s.recevoir(.commande(.reprise), a: 20)
        // Dite pendant la pause, transcrite après la reprise : elle n'entre pas.
        _ = s.recevoir(.parole(eux(12, 15, "Ceci est privé et ne doit pas rester.")), a: 21)
        #expect(s.paroles.count == 1)
        #expect(s.ditEnPause(eux(12, 15, "privé")))
        #expect(!s.ditEnPause(eux(21, 23, "public")))
    }

    @Test func unObjectifDecocheALaMainNeSeRecochePasToutSeul() {
        var s = seance(fiche([budget]), conseiller: true)
        s.dire(eux(0, 3, "On a prévu autour de trois mille euros."))
        #expect(s.objectifs.atteints == ["budget"])
        _ = s.recevoir(.commande(.basculer(objectif: "budget")), a: 5)
        #expect(s.objectifs.atteints.isEmpty)
        // Le même indice, puis le conseiller : ni l'un ni l'autre ne recoche à sa place.
        s.dire(eux(6, 9, "Comme je disais, on a prévu autour de trois mille."))
        _ = s.recevoir(.commande(.aide), a: 10)
        _ = s.recevoir(.conseil(ReponseConseil(note: nil, constats: [Constat(id: "budget", preuve: "trois mille")]), demande: s.demandes), a: 11)
        #expect(s.objectifs.atteints.isEmpty)
        // Seul Antonin le recoche.
        _ = s.recevoir(.commande(.basculer(objectif: "budget")), a: 12)
        #expect(s.objectifs.atteints == ["budget"])
    }

    @Test func unObjectifDecochePuisRecocheAussitotRetrouveSaPreuve() {
        var s = seance(fiche([budget]))
        s.dire(eux(0, 3, "On a prévu autour de trois mille euros."))
        let preuve = s.objectifs.preuves["budget"]
        #expect(preuve?.par == .indices)
        // Un clic de travers, rattrapé dans la foulée : la phrase revient telle quelle.
        _ = s.recevoir(.commande(.basculer(objectif: "budget")), a: 5)
        #expect(s.objectifs.atteints.isEmpty)
        #expect(s.objectifs.retraits["budget"]?.preuve == preuve)
        let effets = s.recevoir(.commande(.basculer(objectif: "budget")), a: 7)
        #expect(s.objectifs.preuves["budget"] == preuve)
        #expect(s.objectifs.retraits.isEmpty)
        #expect(journal(effets).contains { $0.contains("sa preuve est gardée") })
    }

    @Test func recocheLongtempsApresCEstAntoninQuiLAffirme() {
        var s = seance(fiche([budget]))
        s.dire(eux(0, 3, "On a prévu autour de trois mille euros."))
        _ = s.recevoir(.commande(.basculer(objectif: "budget")), a: 5)
        let effets = s.recevoir(.commande(.basculer(objectif: "budget")), a: 5 + SuiviObjectifs.repentir + 1)
        #expect(s.objectifs.preuves["budget"]?.par == .main)
        #expect(journal(effets).contains { $0.contains("coché à la main") })
        // La phrase écartée ne redevient pas une preuve, mais elle n'est pas perdue : le bilan la cite.
        #expect(s.objectifs.retraits["budget"]?.preuve.texte == "On a prévu autour de trois mille euros.")
        let bilan = Bilan.rediger(s, date: Date(timeIntervalSince1970: 1_800_000_000))
        #expect(bilan.contains("coché à la main. Une phrase avait été retenue à 0:00, puis décochée à la main : « On a prévu autour de trois mille euros. »"))
    }

    @Test func leBilanCiteLaPhraseDUnObjectifLaisseDecoche() {
        var s = seance(fiche([budget]))
        s.dire(eux(0, 3, "On a prévu autour de trois mille euros."))
        _ = s.recevoir(.commande(.basculer(objectif: "budget")), a: 5)
        let bilan = Bilan.rediger(s, date: Date(timeIntervalSince1970: 1_800_000_000))
        #expect(bilan.contains("- [ ] Budget : pas obtenu."))
        #expect(bilan.contains("puis décochée à la main : « On a prévu autour de trois mille euros. »"))
    }

    @Test func enPauseUneDemandeDeNoteEstIgnoree() {
        var s = seance(conseiller: true)
        s.dire(eux(0, 3, "Bonjour, je vous écoute."))
        _ = s.recevoir(.commande(.pause), a: 5)
        let effets = s.recevoir(.commande(.aide), a: 6)
        #expect(demandes(effets).isEmpty)
        #expect(journal(effets).contains { $0.contains("pendant la pause") })
        // À la reprise, rien ne part tout seul au nom de cette demande.
        var suite = s.recevoir(.commande(.reprise), a: 8)
        suite += s.avancer(jusqua: 10)
        #expect(!demandes(suite).contains { $0.urgente })
    }

    @Test func uneQuestionDirecteNAttendPasDerriereUneDemandeOrdinaire() {
        var s = seance(conseiller: true)
        var debut = s.dire(eux(0, 4, "Alors nous, on cherche surtout à gagner du temps sur les commandes."))
        debut += s.avancer(jusqua: 8)
        let premiere = demandes(debut)
        #expect(premiere.count == 1)
        #expect(premiere.first?.urgente == false)
        // La demande ordinaire est encore en vol quand Antonin appelle le conseiller.
        let effets = s.recevoir(.commande(.aide), a: 8.5)
        #expect(demandes(effets).first?.urgente == true)
        // La réponse à la demande abandonnée arrive ensuite : sa note n'est pas montrée.
        let tardive = s.recevoir(.conseil(ReponseConseil(note: Suggestion(texte: "Demande combien de commandes")), demande: 1), a: 9)
        #expect(montrees(tardive).isEmpty)
    }

    @Test func apresLaFinPlusRienNeBouge() {
        var s = seance()
        s.dire(eux(0, 3, "Bonjour, je vous écoute."))
        let fin = s.recevoir(.commande(.fin), a: 10)
        #expect(fin.contains(.terminer))
        #expect(s.terminee)
        #expect(s.recevoir(.parole(eux(11, 12, "Trop tard pour celle-ci.")), a: 12).isEmpty)
        #expect(s.paroles.count == 1)
        #expect(s.t == 10)
    }

    @Test func cocherALaMain() {
        var s = seance(fiche([budget]))
        _ = s.recevoir(.commande(.basculer(objectif: "budget")), a: 5)
        #expect(s.objectifs.atteints == ["budget"])
        #expect(s.objectifs.preuves["budget"]?.par == .main)
        _ = s.recevoir(.commande(.basculer(objectif: "budget")), a: 6)
        #expect(s.objectifs.atteints.isEmpty)
    }

    @Test func rejouerLeJournalRedonneLeMemeEtat() throws {
        let scenario = try Scenario(fichier: racine.appendingPathComponent("scenarios/appel-fictif.json"))
        var evenements = scenario.chronologie
        evenements.append(Horodate(150.3, .conseil(ReponseConseil(note: Suggestion(texte: "Demande qui décide")), demande: 1)))
        evenements.sort { $0.t < $1.t }
        var directe = Seance(scenario.preparation, conseillerPresent: true)
        for h in evenements { _ = directe.recevoir(h) }
        let rebatie = Seance.rebatir(scenario.preparation, conseillerPresent: true, evenements: evenements)
        #expect(EtatSeance(directe) == EtatSeance(rebatie))
        #expect(directe.journal == rebatie.journal)
        #expect(directe.paroles == rebatie.paroles)
        #expect(!directe.journal.isEmpty)
    }
}

@Suite struct AfficheTests {
    @Test func leTempsSeLitEnMinutesEntieres() {
        #expect(Affiche.temps(ecoule: 100, reste: 440).texte == "reste 8 min")
        #expect(!Affiche.temps(ecoule: 100, reste: 440).depasse)
        #expect(Affiche.temps(ecoule: 725, reste: nil).texte == "12 min")
        #expect(Affiche.temps(ecoule: 600, reste: 0).texte == "temps écoulé")
        #expect(Affiche.temps(ecoule: 800, reste: -200).texte == "+3 min")
        #expect(Affiche.temps(ecoule: 800, reste: -200).depasse)
    }

    @Test func leTempsCourtEstUnCompteARebours() {
        #expect(Affiche.tempsCourt(ecoule: 100, reste: 440) == "8 min")
        #expect(Affiche.tempsCourt(ecoule: 800, reste: -200) == "+3 min")
        #expect(Affiche.tempsCourt(ecoule: 725, reste: nil) == "12 min")
    }
}
