import Foundation
import Testing

@testable import BristolCoeur

@Suite struct TexteTests {
    @Test func couperNeCassePasUnMot() {
        #expect(Texte.couper("Demande son budget", a: 60) == "Demande son budget")
        #expect(Texte.couper("Demande   son\nbudget", a: 60) == "Demande son budget")
        #expect(Texte.couper("Demande son budget maximum", a: 20) == "Demande son budget…")
        #expect(Texte.couper("Anticonstitutionnellement", a: 10) == "Anticonst…")
        #expect(Texte.couper("", a: 10) == "")
    }

    @Test func comparerSansAccentsNiMajuscules() {
        #expect(Texte.contient("On a PRÉVU autour de trois mille", ["prevu autour"]) == "prevu autour")
        #expect(Texte.contient("L’outil de l’an dernier", ["l'an dernier"]) == "l'an dernier")
        #expect(Texte.contient("Rien à voir", ["budget", ""]) == nil)
        #expect(Texte.ressemblance("Demande son budget maximum", "Demande le budget maximum") == 1)
        #expect(Texte.ressemblance("Demande son budget", "Reviens sur les délais") == 0)
        #expect(Texte.ressemblance("", "budget") == 0)
    }

    @Test func reconnaitreUneQuestion() {
        #expect(Texte.estQuestion("Vous avez combien de commandes ?"))
        #expect(Texte.estQuestion("Est-ce que ça vous va"))
        #expect(Texte.estQuestion("Combien ça coûte"))
        #expect(!Texte.estQuestion("Je vous envoie ça demain."))
    }

    @Test func clesEtDurees() {
        #expect(Texte.cle("Budget de l'année") == "budget-de-l-annee")
        #expect(Texte.cle("???") == "sans-nom")
        #expect(Texte.duree(187) == "3:07")
        #expect(Texte.duree(3725) == "1:02:05")
        #expect(Texte.duree(-4) == "0:00")
        #expect(Texte.dureeParlee(45) == "45 s")
        #expect(Texte.dureeParlee(125) == "2 min")
        #expect(Texte.mots("Oui, d'accord — bien sûr !").count == 4)
    }
}

@Suite struct ObjectifsTests {
    @Test func lesIndicesRespectentLaVoix() {
        var suivi = SuiviObjectifs([budget])
        #expect(suivi.entendre(toi(0, 2, "Vous avez prévu autour de combien ?")).isEmpty)
        #expect(suivi.entendre(eux(3, 6, "On a prévu autour de trois mille euros.")).map(\.id) == ["budget"])
        #expect(suivi.preuves["budget"]?.texte == "On a prévu autour de trois mille euros.")
        #expect(suivi.entendre(eux(7, 9, "Oui, prévu autour de trois mille.")).isEmpty)
    }

    @Test func leRappelTientDansLaLimite() {
        let trois = [
            Objectif(id: "a", texte: "Budget", rappel: "son budget"),
            Objectif(id: "b", texte: "Qui décide", rappel: "qui décide"),
            Objectif(id: "c", texte: "Date", rappel: "la date de démarrage"),
        ]
        let suivi = SuiviObjectifs(trois)
        #expect(suivi.rappel(limite: 45) == "son budget, qui décide, la date de démarrage")
        #expect(suivi.rappel(limite: 25) == "son budget, qui décide")
        #expect(suivi.rappel(limite: 5) == "son…")
    }

    @Test func uneFicheEcriteALaMainSeLit() throws {
        let json = #"{"titre": "Appel de Camille", "objectifs": [{"texte": "Budget"}, {"texte": "Date", "indices": ["mars"]}, {"texte": "A"}, {"texte": "B"}]}"#
        let p = try JSONDecoder().decode(Preparation.self, from: Data(json.utf8))
        #expect(p.titre == "Appel de Camille")
        #expect(p.type == .autre)
        #expect(p.dureePrevue == 1800)
        #expect(p.objectifs.count == 3)
        #expect(p.objectifs[0].id == "budget")
        #expect(p.objectifs[0].rappel == "budget")
        #expect(p.objectifs[1].indices == ["mars"])
    }
}

@Suite struct DecoupeurTests {
    @Test func lesInventionsDeLaTranscriptionSontJetees() {
        #expect(Decoupeur.nettoyer("Sous-titres réalisés par la communauté d'Amara.org") == nil)
        #expect(Decoupeur.nettoyer("[Musique]") == nil)
        #expect(Decoupeur.nettoyer(" ... ") == nil)
        #expect(Decoupeur.nettoyer("  Bonjour   [rires]  à tous ") == "Bonjour à tous")
        #expect(Decoupeur.nettoyer("Merci d'avoir regardé cette vidéo !") == nil)
        #expect(Decoupeur.nettoyer("Sous-titrage ST' 501") == nil)
    }

    @Test func uneVraiePhraseQuiRessembleAUneInventionEstGardee() {
        let phrase = "Merci d'avoir regardé notre dossier, on a prévu autour de trois mille euros."
        #expect(Decoupeur.nettoyer(phrase) == phrase)
        #expect(Decoupeur.nettoyer("On paie déjà un sous-titrage pour nos vidéos, c'est un vrai budget.") != nil)
    }

    @Test func deuxMorceauxRapprochesFontUnePhrase() {
        var d = Decoupeur()
        #expect(d.recevoir(Fragment(voix: .eux, debut: 0, fin: 2, texte: "On vend nos pièces en ligne")).isEmpty)
        #expect(d.recevoir(Fragment(voix: .eux, debut: 2.3, fin: 4, texte: "depuis deux ans.")).isEmpty)
        let finies = d.recevoir(Fragment(voix: .eux, debut: 6, fin: 8, texte: "Et tout passe par un tableur."))
        #expect(finies == [eux(0, 4, "On vend nos pièces en ligne depuis deux ans.")])
        #expect(d.vider(a: 8.5).isEmpty)
        #expect(d.vider(a: 9) == [eux(6, 8, "Et tout passe par un tableur.")])
    }

    @Test func unePhraseFinieNEstPasRecollee() {
        var d = Decoupeur()
        _ = d.recevoir(Fragment(voix: .toi, debut: 0, fin: 2, texte: "Vous avez combien de commandes ?"))
        let finies = d.recevoir(Fragment(voix: .toi, debut: 2.2, fin: 3, texte: "À peu près."))
        #expect(finies.map(\.texte) == ["Vous avez combien de commandes ?"])
    }

    @Test func lEchoDuHautParleurEstRetire() {
        var d = Decoupeur()
        _ = d.recevoir(Fragment(voix: .eux, debut: 10, fin: 14, texte: "On a prévu autour de trois mille euros, pas plus."))
        let echo = d.recevoir(Fragment(voix: .toi, debut: 10.3, fin: 14.2, texte: "on a prévu autour de trois mille euros pas plus"))
        #expect(echo.isEmpty)
        #expect(d.echos == 1)
        // Une vraie réponse d'Antonin au même moment passe.
        _ = d.recevoir(Fragment(voix: .toi, debut: 14.5, fin: 16, texte: "D'accord, c'est clair pour moi."))
        #expect(d.terminer().map(\.voix) == [.eux, .toi])
    }

    @Test func uneReformulationNEstPasUnEcho() {
        var d = Decoupeur()
        _ = d.recevoir(Fragment(voix: .eux, debut: 10, fin: 14, texte: "On fait à peu près trois cents commandes par mois."))
        // Antonin reprend ses mots juste après, pour vérifier : ce n'est pas le haut-parleur, c'est lui.
        _ = d.recevoir(Fragment(voix: .toi, debut: 14.6, fin: 16.5, texte: "Donc trois cents commandes par mois ?"))
        #expect(d.echos == 0)
        #expect(d.terminer().map(\.voix) == [.eux, .toi])
    }

    @Test func lEchoTranscritAvantLOriginalEstRattrape() {
        var d = Decoupeur()
        _ = d.recevoir(Fragment(voix: .toi, debut: 10.3, fin: 14.2, texte: "on a prévu autour de trois mille euros pas plus"))
        _ = d.recevoir(Fragment(voix: .eux, debut: 10, fin: 14, texte: "On a prévu autour de trois mille euros, pas plus."))
        #expect(d.echos == 1)
        #expect(d.terminer().map(\.voix) == [.eux])
    }

    @Test func unePhraseDiteSurLaVoixDeLAutreAttendSonTexte() {
        // Sans casque : l'écho est fini et transcrit, le texte de l'autre n'arrive que trois secondes plus tard.
        var d = Decoupeur()
        d.noterLAutre(parle: true, a: 10.3)
        d.noterLAutre(parle: false, a: 14.5)
        _ = d.recevoir(Fragment(voix: .toi, debut: 10.3, fin: 14, texte: "On a prévu autour de trois mille euros, pas plus."))
        #expect(d.vider(a: 15.5).isEmpty)
        _ = d.recevoir(Fragment(voix: .eux, debut: 10, fin: 14, texte: "On a prévu autour de trois mille euros, pas plus."))
        #expect(d.echos == 1)
        #expect(d.terminer().map(\.voix) == [.eux])

        // Antonin qui parle vraiment en même temps : rendu, un peu plus tard.
        var v = Decoupeur()
        v.noterLAutre(parle: true, a: 10.3)
        v.noterLAutre(parle: false, a: 14.5)
        _ = v.recevoir(Fragment(voix: .toi, debut: 10.5, fin: 13, texte: "Je peux vous envoyer un exemple demain."))
        #expect(v.vider(a: 14.5).isEmpty)
        #expect(v.vider(a: 16.5).map(\.texte) == ["Je peux vous envoyer un exemple demain."])

        // Seul à parler : aucune attente.
        var seul = Decoupeur()
        _ = seul.recevoir(Fragment(voix: .toi, debut: 20, fin: 22, texte: "Je vous écoute."))
        #expect(seul.vider(a: 23).count == 1)
    }

    @Test func unMorceauDEchoTropCourtEstRetireAussi() {
        var d = Decoupeur()
        _ = d.recevoir(Fragment(voix: .eux, debut: 10, fin: 14, texte: "On fait à peu près trois cents commandes par mois."))
        _ = d.recevoir(Fragment(voix: .toi, debut: 13, fin: 13.8, texte: "par mois"))
        #expect(d.echos == 1)
        // Après elle, ou un seul mot : c'est Antonin.
        _ = d.recevoir(Fragment(voix: .toi, debut: 14.2, fin: 15, texte: "Par mois ?"))
        _ = d.recevoir(Fragment(voix: .toi, debut: 16, fin: 16.3, texte: "Oui."))
        #expect(d.echos == 1)
    }
}

@Suite struct DetecteurVoixTests {
    /// Un son de test : du bruit très faible partout, et un ton fort entre `de` et `a`.
    /// Avec `souffle`, le ton s'interrompt deux dixièmes de seconde toutes les deux secondes, comme une voix qui respire.
    func son(duree: Double, de: Double, a: Double, hz: Double = 16000, souffle: Bool = false) -> [Float] {
        (0..<Int(duree * hz)).map { k in
            let t = Double(k) / hz
            let bruit = Float(sin(Double(k) * 12.9898) * 0.0005)
            let respire = souffle && (t - de).truncatingRemainder(dividingBy: 2) < 0.2
            return (de..<a).contains(t) && !respire ? Float(0.3 * sin(2 * .pi * 180 * t)) + bruit : bruit
        }
    }

    @Test func unEnonceEstDelimite() {
        var d = DetecteurVoix()
        let e = d.avancer(son(duree: 4, de: 1, a: 2), hz: 16000)
        #expect(e.count == 2)
        guard e.count == 2, case .debut(let debut) = e[0], case .fin(let d2, let fin) = e[1] else { return }
        #expect(abs(debut - 1) < 0.05)
        #expect(d2 == debut)
        #expect(abs(fin - 2) < 0.05)
        #expect(!d.parle)
    }

    @Test func leBruitDeFondNOuvreRien() {
        var d = DetecteurVoix()
        #expect(d.avancer(son(duree: 5, de: 9, a: 9), hz: 16000).isEmpty)
    }

    @Test func unEnonceTropLongEstCoupe() {
        var d = DetecteurVoix()
        // Une voix qui parle 38 s en reprenant son souffle : coupée d'office toutes les 15 s, puis fermée par le silence.
        let e = d.avancer(son(duree: 40, de: 1, a: 39, hz: 8000, souffle: true), hz: 8000)
        let fins = e.filter { if case .fin = $0 { return true } else { return false } }
        #expect(fins.count >= 2)
        #expect(!d.parle)
        #expect(d.terminer() == nil)
    }

    @Test func lesPetitsTamponsDonnentLeMemeResultat() {
        let s = son(duree: 4, de: 1, a: 2, hz: 48000)
        var entier = DetecteurVoix()
        let attendu = entier.avancer(s, hz: 48000)
        // Le son du Mac arrive par paquets de 512 échantillons, plus petits qu'une trame de 20 ms (960).
        var morcele = DetecteurVoix()
        var recu: [DetecteurVoix.Evenement] = []
        var i = 0
        while i < s.count {
            recu += morcele.avancer(Array(s[i..<min(i + 512, s.count)]), hz: 48000)
            i += 512
        }
        #expect(attendu.count == 2)
        #expect(recu == attendu)
    }

    @Test func unBruitConstantNEstPasPrisPourUneVoix() {
        var d = DetecteurVoix()
        // Un ventilateur : le même niveau (−40 dB) pendant trente secondes, sans aucun creux.
        let hz = 8000.0
        let bruit: [Float] = (0..<Int(30 * hz)).map { k in Float(0.014 * sin(2 * .pi * 120 * Double(k) / hz)) }
        let e = d.avancer(bruit, hz: hz)
        var debuts: [Double] = []
        for evenement in e {
            if case .debut(let t) = evenement { debuts.append(t) }
        }
        // Il peut s'y tromper les premières secondes, pas au-delà.
        #expect(debuts.allSatisfy { $0 < 6 })
        #expect(!d.parle)
        #expect(d.fond > -45)
    }

    @Test func terminerFermeLEnonceEnCours() {
        var d = DetecteurVoix()
        let e = d.avancer(son(duree: 2, de: 1, a: 2), hz: 16000)
        #expect(e.count == 1)
        #expect(d.parle)
        #expect(d.terminer() != nil)
        #expect(d.terminer() == nil)
    }
}

@Suite struct MesureVoixTests {
    @Test func unSonConnuEstMesureJuste() {
        let hz = 16000.0
        let son = (0..<48000).map { k -> Float in
            let t = Double(k) / hz
            return (1.0..<2.0).contains(t) ? 0 : Float(0.5 * sin(2 * .pi * 120 * t))
        }
        let m = MesureVoix(echantillons: son, hz: hz, mots: 6)
        #expect(abs(m.hauteur - 120) < 3)
        #expect(m.pauses == 1)
        #expect(abs(m.tempsDePause - 1) < 0.1)
        #expect(abs(m.duree - 3) < 0.1)
        #expect(abs(m.debit - 120) < 6)
    }

    @Test func leSilenceNeDonneRien() {
        let m = MesureVoix(echantillons: [Float](repeating: 0, count: 16000), hz: 16000, mots: 0)
        #expect(m.duree == 0)
        #expect(m.hauteur == 0)
        #expect(m.debit == 0)
    }
}

@Suite struct CalageTests {
    @Test func sansInterruptionLeDecalageResteCeluiDuDepart() {
        var calage = Calage()
        // L'écoute démarre 2 s après le début de l'appel ; un tampon de 0,1 s toutes les 0,1 s.
        for i in 1...50 { calage.noter(duree: 0.1, fin: 2 + Double(i) * 0.1) }
        #expect(abs(calage.fourni - 5) < 1e-9)
        #expect(abs(calage.instant(0) - 2) < 1e-9)
        #expect(abs(calage.instant(3.2) - 5.2) < 1e-9)
    }

    @Test func laGigueNeChangeRien() {
        var calage = Calage()
        for i in 1...40 {
            let gigue = i % 2 == 0 ? 0.04 : -0.03
            calage.noter(duree: 0.1, fin: 1 + Double(i) * 0.1 + gigue)
        }
        // Le premier tampon fixe le décalage (0,97 s ici) ; la gigue ne le fait plus bouger.
        #expect(abs(calage.instant(2) - 2.97) < 1e-9)
    }

    @Test func uneCoupureDecaleCeQuiSuitSeulement() {
        var calage = Calage()
        for i in 1...30 { calage.noter(duree: 0.1, fin: Double(i) * 0.1) }
        // Trois secondes sans son (casque branché), puis le son reprend.
        for i in 1...30 { calage.noter(duree: 0.1, fin: 6 + Double(i) * 0.1) }
        #expect(abs(calage.instant(1.5) - 1.5) < 1e-6)
        #expect(abs(calage.instant(3.5) - 6.5) < 1e-6)
    }

    @Test func unTamponVideNeComptePas() {
        var calage = Calage()
        calage.noter(duree: 0, fin: 4)
        #expect(calage.fourni == 0)
        #expect(calage.instant(1) == 1)
    }
}
