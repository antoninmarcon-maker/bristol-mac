import Testing

@testable import BristolCoeur

/// Ce que la casquette dépliée donne à lire : le fil, les objectifs avec leur preuve, les touches.
@Suite struct DeplieeTests {
    @Test func auDebutLeFilDitQuIlNAEncoreRienEntendu() {
        let d = Depliee(seance(fiche([budget])))
        #expect(d.fil.isEmpty)
        #expect(d.vide == "Rien d'entendu pour l'instant.")
        #expect(d.objectifs.count == 1)
        #expect(d.objectifs.first?.atteint == false)
        #expect(d.objectifs.first?.preuve == "")
    }

    @Test func leFilMeleLesPhrasesEtLesNotesDansLOrdre() {
        var s = seance(fiche([budget]))
        s.dire(toi(2, 4, "Bonjour Claire, merci de prendre ce temps."))
        s.dire(eux(5, 8, "Bonjour, avec plaisir."))
        _ = s.recevoir(.suggestion(Suggestion(texte: "Demande son budget", genre: .question, sujet: "budget", source: .externe)), a: 9)
        s.avancer(jusqua: 30)
        s.dire(eux(31, 34, "On cherche surtout à gagner du temps."))
        _ = s.recevoir(.suggestion(Suggestion(texte: "Qui signe le devis ?", genre: .question, sujet: "decideur", source: .externe)), a: 36)
        s.avancer(jusqua: 37)
        #expect(s.notes.affichee?.texte == "Qui signe le devis ?")
        let d = Depliee(s)
        #expect(d.vide == nil)
        // La première note est partie : elle est au fil, à sa place. La seconde se lit encore en haut.
        #expect(d.fil.map(\.texte) == [
            "Bonjour Claire, merci de prendre ce temps.", "Bonjour, avec plaisir.", "Demande son budget",
            "On cherche surtout à gagner du temps.",
        ])
        #expect(d.fil.map(\.auteur) == [.toi, .eux, .note(.souffle), .eux])
        #expect(d.fil.first?.nom == "Toi")
        #expect(d.fil.first?.quand == "0:02")
        #expect(d.fil[2].nom == "")
        #expect(d.rappel == nil)
    }

    @Test func laDerniereNotePartieEstRappeleeEnHautEtPasDansLeFil() throws {
        var s = seance(fiche([budget]))
        s.dire(eux(2, 4, "Bonjour."))
        _ = s.recevoir(.suggestion(Suggestion(texte: "Demande son budget", genre: .question, sujet: "budget", source: .externe)), a: 5)
        s.avancer(jusqua: 6)
        // Tant qu'elle est affichée, rien à rappeler.
        #expect(Depliee(s).rappel == nil)
        s.avancer(jusqua: 40)
        #expect(s.notes.affichee == nil)
        let d = Depliee(s)
        let rappel = try #require(d.rappel)
        #expect(rappel.texte == "Demande son budget")
        #expect(rappel.quand == "0:05")
        #expect(rappel.auteur == .note(.souffle))
        #expect(d.fil.map(\.texte) == ["Bonjour."])
        // Une fois l'appel terminé, la carte de fin prend la place : la note retourne au fil.
        _ = s.recevoir(.commande(.fin), a: 41)
        let fin = Depliee(s)
        #expect(fin.rappel == nil)
        #expect(fin.fil.map(\.texte) == ["Bonjour.", "Demande son budget"])
    }

    @Test func laNoteEncoreAfficheeNEstPasRepeteeDansLeFil() {
        var s = seance(fiche([budget]))
        s.dire(eux(2, 4, "Bonjour."))
        _ = s.recevoir(.suggestion(Suggestion(texte: "Demande son budget", genre: .question, sujet: "budget", source: .externe)), a: 5)
        s.avancer(jusqua: 6)
        #expect(s.notes.affichee?.texte == "Demande son budget")
        #expect(Depliee(s).fil.map(\.texte) == ["Bonjour."])
    }

    @Test func leFilNeGardeQueLesDernieresLignes() {
        var s = seance(fiche())
        for i in 0..<30 {
            s.dire(eux(Double(i) * 4 + 1, Double(i) * 4 + 3, "Phrase numéro \(i)."))
        }
        let d = Depliee(s)
        #expect(d.fil.count == Depliee.lignesDuFil)
        #expect(d.fil.last?.texte == "Phrase numéro 29.")
        #expect(d.fil.first?.texte == "Phrase numéro \(30 - Depliee.lignesDuFil).")
    }

    @Test func uneLonguePhraseEstCoupeeEtCompteSesLignes() throws {
        var s = seance(fiche())
        let longue = Array(repeating: "on a beaucoup de commandes à préparer chaque semaine", count: 8).joined(separator: " et ")
        s.dire(eux(1, 20, longue))
        s.dire(eux(21, 22, "Voilà."))
        let d = Depliee(s)
        let premiere = try #require(d.fil.first)
        #expect(premiere.texte.count <= Depliee.caracteresParLigne * Depliee.lignesParEntree)
        #expect(premiere.texte.hasSuffix("…"))
        #expect(Depliee.lignes(premiere) == Depliee.lignesParEntree)
        #expect(Depliee.lignes(d.fil[1]) == 1)
    }

    @Test func unObjectifObtenuMontreLaPhraseQuiLeProuve() throws {
        var s = seance(fiche([budget]))
        s.dire(eux(40, 44, "On a prévu autour de quinze mille euros pour cette année."))
        let d = Depliee(s)
        let detail = try #require(d.objectifs.first)
        #expect(detail.atteint)
        #expect(detail.preuve == "«\u{00A0}On a prévu autour de quinze mille euros pour cette année.\u{00A0}»")
        #expect(detail.quand == "0:40")
    }

    @Test func laPreuveGardeLeBoutDePhraseOuLIndiceAEteEntendu() throws {
        var s = seance(fiche([budget]))
        s.dire(eux(40, 47, "À l'outil de l'an dernier, deux mille euros pour rien. Là, on a prévu autour de trois mille euros, pas plus."))
        let detail = try #require(Depliee(s).objectifs.first)
        #expect(detail.preuve == "«\u{00A0}… Là, on a prévu autour de trois mille euros, pas plus.\u{00A0}»")
    }

    @Test func unExtraitGardeLeMotEtCeQuiLeSuit() {
        let phrase = "Alors pour tout vous dire on y a réfléchi longtemps et on a un budget de dix mille euros cette année, peut-être un peu plus si le projet avance bien d'ici l'été."
        // Le mot est au milieu d'une longue phrase : l'extrait commence au mot et s'arrête proprement.
        let extrait = Texte.extrait(phrase, autour: "budget de", limite: 40)
        #expect(extrait.hasPrefix("… budget de dix mille euros"))
        #expect(extrait.hasSuffix("…"))
        #expect(extrait.count <= 40)
        // Sans mot, ou avec un mot absent, c'est le début qui est gardé.
        #expect(Texte.extrait(phrase, autour: nil, limite: 30) == Texte.couper(phrase, a: 30))
        #expect(Texte.extrait(phrase, autour: "février", limite: 30) == Texte.couper(phrase, a: 30))
        // Une phrase qui tient n'est pas touchée, et un mot en tête ne demande pas de points de suspension.
        #expect(Texte.extrait("Début février.", autour: "février", limite: 58) == "Début février.")
        #expect(Texte.extrait(phrase, autour: "alors pour", limite: 30) == Texte.couper(phrase, a: 30))
        // Les accents et les majuscules de l'indice ne comptent pas.
        #expect(Texte.extrait("On verra ça plus tard, mais idéalement ce serait début Février, avant le salon de Lyon.", autour: "fevrier", limite: 44).contains("Février"))
    }

    @Test func unObjectifCocheALaMainLeDit() throws {
        var s = seance(fiche([budget]))
        _ = s.recevoir(.commande(.basculer(objectif: "budget")), a: 12)
        let detail = try #require(Depliee(s).objectifs.first)
        #expect(detail.atteint)
        #expect(detail.preuve == "coché à la main")
        #expect(detail.quand == "0:12")
    }

    @Test func lesTouchesSuiventLEtatDeLAppel() {
        // L'annonce n'est pas encore faite : sa touche vient en dernier.
        var s = Seance(fiche([budget]), conseillerPresent: true)
        #expect(Depliee(s).touches == [.pause, .note, .garder, .terminer, .annonce])
        _ = s.recevoir(.commande(.annonceFaite), a: 3)
        #expect(Depliee(s).touches == [.pause, .note, .garder, .terminer])
        _ = s.recevoir(.commande(.pause), a: 5)
        #expect(Depliee(s).touches == [.reprendre, .note, .garder, .terminer])
        #expect(Depliee(s, epinglee: true).touches == [.reprendre, .note, .refermer, .terminer])
    }

    @Test func enPauseLaToucheDeNoteGardeSaPlaceMaisSEteint() {
        var s = Seance(fiche([budget]), conseillerPresent: true)
        #expect(Depliee(s).eteintes.isEmpty)
        _ = s.recevoir(.commande(.pause), a: 5)
        #expect(Depliee(s).touches.contains(.note))
        #expect(Depliee(s).eteintes == [.note])
        _ = s.recevoir(.commande(.reprise), a: 9)
        #expect(Depliee(s).eteintes.isEmpty)
    }

    @Test func pendantQueLAppelSeTermineIlNeResteQueLEpingle() {
        let s = Seance(fiche([budget]), conseillerPresent: true)
        #expect(Depliee(s).attente == nil)
        let enFin = Depliee(s, finEnCours: true)
        #expect(enFin.touches == [.garder])
        #expect(enFin.attente == "Je termine : j'attends les derniers mots.")
        #expect(Depliee(s, epinglee: true, finEnCours: true).touches == [.refermer])
    }

    @Test func deuxTouchesQuiSeRemplacentPartagentLaMemePlaque() {
        #expect(Depliee.Touche.pause.place == Depliee.Touche.reprendre.place)
        #expect(Depliee.Touche.garder.place == Depliee.Touche.refermer.place)
        #expect(Depliee.Touche.pause.gabarit == Depliee.Touche.reprendre.gabarit)
        #expect(Depliee.Touche.garder.gabarit == Depliee.Touche.refermer.gabarit)
        for touche in Depliee.Touche.allCases {
            // La plaque est taillée pour tous les mots qu'elle peut porter.
            #expect(touche.gabarit.contains(touche.libelle))
            if let mot = touche.confirmation { #expect(touche.gabarit.contains(mot)) }
            if let mot = touche.accuse { #expect(touche.gabarit.contains(mot)) }
            #expect(Set(touche.gabarit).count == touche.gabarit.count)
        }
        // Dans une rangée, chaque plaque a sa place à elle.
        var s = Seance(fiche([budget]), conseillerPresent: true)
        var rangees = [Depliee(s), Depliee(s, epinglee: true), Depliee(s, finEnCours: true)]
        _ = s.recevoir(.commande(.pause), a: 5)
        rangees.append(Depliee(s))
        _ = s.recevoir(.commande(.fin), a: 9)
        rangees.append(Depliee(s, dossier: true))
        for rangee in rangees {
            #expect(Set(rangee.touches.map(\.place)).count == rangee.touches.count)
        }
    }

    @Test func deuxLignesNeesAuMemeInstantOntChacuneLeurIdentifiant() {
        var s = seance(fiche([budget]))
        _ = s.recevoir(.parole(eux(10, 12, "Première moitié de la phrase.")), a: 12)
        _ = s.recevoir(.parole(eux(10, 13, "Seconde moitié, datée du même instant.")), a: 13)
        let fil = Depliee(s).fil
        #expect(fil.count == 2)
        #expect(Set(fil.map(\.id)).count == 2)
    }

    @Test func unExtraitTrouveLIndiceMalgreLApostropheCourbe() {
        // La fiche écrit l'apostrophe droite, la transcription la courbe : c'est le même indice.
        let phrase = "Alors pour être honnête on aimerait que ce soit en place d’ici l’été, si le budget suit bien sûr."
        let extrait = Texte.extrait(phrase, autour: "d'ici l'été", limite: 58)
        #expect(extrait.hasPrefix("… "))
        #expect(extrait.contains("d’ici l’été"))
        #expect(extrait.count <= 58)
    }

    @Test func sansConseillerPasDeToucheDeNote() {
        let s = seance(fiche([budget]), conseiller: false)
        #expect(Depliee(s).touches == [.pause, .garder, .terminer])
    }

    @Test func appelTermineIlResteLeDossierEtLEpingle() {
        var s = seance(fiche([budget]))
        _ = s.recevoir(.commande(.fin), a: 20)
        #expect(Depliee(s, dossier: true).touches == [.dossier, .garder])
        #expect(Depliee(s, epinglee: true, dossier: false).touches == [.refermer])
    }

    @Test func lePrenomVientDeLaFiche() {
        #expect(Depliee.prenom("Claire, gérante (personnage inventé)") == "Claire")
        #expect(Depliee.prenom("  Jean-Marc Dupont") == "Jean-Marc")
        #expect(Depliee.prenom("") == "Eux")
        #expect(Depliee.prenom("la pharmacie du centre") == "Eux")
        #expect(Depliee.prenom("3 personnes") == "Eux")
        var s = Seance(Preparation(titre: "Essai", interlocuteur: "Claire, gérante"), conseillerPresent: false)
        _ = s.recevoir(.parole(eux(1, 2, "Bonjour.")), a: 2)
        #expect(Depliee(s).fil.first?.nom == "Claire")
    }

    @Test func chaqueToucheAUnMotEtUneAide() {
        for touche in Depliee.Touche.allCases {
            #expect(!touche.libelle.isEmpty)
            #expect(touche.libelle.count <= 18)
            #expect(touche.aide.hasSuffix("."))
        }
        // Seule la fin de l'appel demande une seconde pression.
        #expect(Depliee.Touche.allCases.filter { $0.confirmation != nil } == [.terminer])
    }

    @Test func laRangeeHumeurDitLEtatEtSaRaison() {
        var s = Seance(Preparation(titre: "Essai", interlocuteur: "Claire, gérante", type: .prospect), conseillerPresent: false)
        #expect(Depliee(s).humeur == nil)
        #expect(Depliee(s).humeurTexte == "pas encore lue, l'autre n'a rien dit")
        #expect(Depliee(s).toiTexte == "tu n'as encore rien dit")
        s.dire(eux(1, 4, "Franchement, c'est trop cher pour nous."))
        #expect(Depliee(s).humeur == .froid)
        #expect(Depliee(s).humeurTexte == "se ferme · Claire dit « trop cher »")
        // Sans type d'appel sur la fiche, elle est coupée aussi, et le dit.
        let libre = Seance(Preparation.libre(), conseillerPresent: false)
        #expect(Depliee(libre).humeurTexte == "coupée : la fiche ne dit pas quel type d'appel c'est")
    }

    @Test func laRangeeToiCompteLaParoleLeDebitEtLesTics() {
        var s = seance()
        s.dire(toi(0, 6, "Du coup, on commence par les commandes, et du coup, en fait, par les étiquettes aussi."))
        s.dire(eux(7, 9, "Très bien, je vous suis."))
        #expect(Depliee(s).toiTexte == "75 % de la parole · 160 mots par minute · 3 tics, surtout « du coup »")
        var court = seance()
        court.dire(toi(0, 1, "Bonjour, voilà."))
        #expect(Depliee(court).toiTexte == "100 % de la parole · 1 tic : « voilà »")
        court.dire(eux(2, 5, "Bonjour Antonin, je vous écoute."))
        #expect(Depliee(court).toiTexte == "25 % de la parole · 1 tic : « voilà »")
    }

    @Test func lesDeuxRangeesTiennentTouteLaDureeDeLAppelRejoue() throws {
        let scenario = try Scenario(fichier: racine.appendingPathComponent("scenarios/appel-fictif.json"))
        var plusLongue = 0
        _ = Rejeu.jouer(
            scenario, chronologie: scenario.chronologie, verite: scenario.paroles, duree: scenario.duree, pas: 0.5,
            observateur: { _, seance in
                let d = Depliee(seance)
                plusLongue = max(plusLongue, d.humeurTexte.count, d.toiTexte.count)
            })
        #expect(plusLongue > 30 && plusLongue <= Depliee.caracteresParRangee, "\(plusLongue)")
        for coupure in [CoupureHumeur.entretien, .typeInconnu, .reglage] { #expect(coupure.suite.count <= Depliee.caracteresParRangee) }
    }
}
