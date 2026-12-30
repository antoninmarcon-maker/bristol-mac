import Foundation
import Testing

@testable import BristolCoeur

/// La carte de fin d'appel : ce que l'image montre vient du bilan chiffré, et de lui seul.
@Suite struct CarteTests {
    let fictif: Scenario
    let entretien: Scenario
    let paris = TimeZone(identifier: "Europe/Paris")!

    init() throws {
        fictif = try Scenario(fichier: racine.appendingPathComponent("scenarios/appel-fictif.json"))
        entretien = try Scenario(fichier: racine.appendingPathComponent("scenarios/entretien-fictif.json"))
    }

    /// Le 25 décembre 2026 à 12 h 40, heure de Paris.
    var midi: Date {
        var calendrier = Calendar(identifier: .gregorian)
        calendrier.timeZone = paris
        return calendrier.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 12, minute: 40))!
    }

    @Test func elleDessineLesValeursDuBilanChiffre() throws {
        let b = BilanChiffre(Rejeu.jouer(fictif).seance)
        let c = Carte(b, date: midi, fuseau: paris)
        #expect(c.type == "Appel avec un prospect")
        #expect(c.date == "25 décembre 2026 à 12 h 40")
        #expect(c.duree == Carte.duree(b.duree))
        // La note et ses raisons : les mêmes points que le bilan, et 4 + 3 − 1 + 1 redonne la note.
        #expect(c.note == "7")
        #expect(c.sansNote == nil)
        #expect(c.raisons.map(\.signe) == ["+3", "−1", "+1"])
        #expect(c.raisons.first?.texte == "Tes 3 objectifs sont obtenus.")
        // Les objectifs, avec l'heure de l'appel où ils ont été obtenus.
        #expect(c.objectifsObtenus == "3 sur 3")
        #expect(c.objectifs.map(\.texte) == b.objectifs.map(\.texte))
        #expect(c.objectifs.map(\.quand) == b.objectifs.map { Texte.duree($0.a ?? 0) })
        #expect(c.objectifs.allSatisfy { $0.obtenu })
        // La parole : la barre a la longueur de la part comptée, et les deux pourcentages font cent.
        let part = try #require(b.parole.partToi)
        #expect(c.partToi == part)
        #expect(c.toi == "67 % · \(Carte.duree(b.parole.secondesToi))")
        #expect(c.autre == "33 % · \(Carte.duree(b.parole.secondesEux))")
        #expect(c.monologue == "\(Carte.duree(b.monologue.duree)) sans rendre la parole, à \(Texte.duree(b.monologue.debut ?? 0))")
        // Les tics : les trois premiers et le total.
        #expect(c.ticsTotal == "6 au total, soit 2,7 par minute de parole")
        #expect(c.tics.map(\.mot) == ["du coup", "euh", "en fait"])
        #expect(c.tics.map(\.nombre) == [3, 1, 1])
        #expect(c.tics.first?.part == 1)
        #expect(c.tics.last?.part == 1.0 / 3)
        #expect(c.debit == "170 mots par minute en moyenne, 170 au début de l'appel")
        #expect(c.pied == "Humeur lue dans les mots, jamais dans la voix de l'autre.")
    }

    @Test func laCourbeSuitLHumeurEtPorteLesMomentsMarquants() throws {
        let b = BilanChiffre(Rejeu.jouer(fictif).seance)
        guard case .courbe(let courbe) = Carte(b, date: midi, fuseau: paris).humeur else {
            Issue.record("la carte de l'appel fictif doit avoir sa courbe")
            return
        }
        // Un point par état lu, à sa place dans le temps et à sa hauteur. Si le dernier état est lu avant la fin
        // de l'appel, un point de plus le prolonge jusqu'au bout de l'axe.
        let prolonge = (b.humeur.courbe.last?.t ?? 0) < b.duree ? 1 : 0
        #expect(courbe.points.count == b.humeur.courbe.count + prolonge)
        for (point, lu) in zip(courbe.points, b.humeur.courbe) {
            #expect(abs(point.x - lu.t / b.duree) < 1e-9)
            #expect(point.y == Double(lu.degre) / 100)
        }
        #expect(courbe.points.last?.x == 1)
        #expect(courbe.points.map(\.x) == courbe.points.map(\.x).sorted())
        // Elle passe par le froid (sous le premier seuil) et finit dans le chaud (au-dessus du second).
        #expect(courbe.points.contains { $0.y < Carte.seuils.froid })
        #expect((courbe.points.last?.y ?? 0) >= Carte.seuils.chaud)
        // Les moments : l'objection et les signes d'intérêt du bilan, à leur heure, posés sur le trait.
        #expect(courbe.moments.map(\.quand) == b.humeur.signaux.map { Texte.duree($0.t) })
        #expect(courbe.moments.map(\.objection) == [true, false, false, false])
        #expect(courbe.moments.map(\.nature) == ["Objection", "Signe d'intérêt", "Signe d'intérêt", "Signe d'intérêt"])
        #expect(courbe.moments.first?.texte == "l'autre dit « trop cher »")
        for m in courbe.moments { #expect(m.y == Carte.hauteur(courbe.points, a: m.x)) }
        #expect(courbe.suite.isEmpty)
        // Sous l'axe : le début, la fin, et les heures qui ont la place de s'écrire.
        #expect(courbe.graduations.first == Carte.Graduation(x: 0, texte: "0:00"))
        #expect(courbe.graduations.last == Carte.Graduation(x: 1, texte: Texte.duree(b.duree)))
        for (a, suivant) in zip(courbe.graduations, courbe.graduations.dropFirst()) { #expect(suivant.x - a.x >= 0.075) }
    }

    @Test func leNomDeLAutreNYEstJamais() {
        let b = BilanChiffre(Rejeu.jouer(fictif).seance)
        // Le bilan, lui, le cite : c'est bien la carte qui l'enlève.
        #expect(b.note.raisons.contains { $0.texte.contains("Claire") })
        let c = Carte(b, date: midi, fuseau: paris)
        let tout = c.lignes.joined(separator: "\n")
        #expect(!tout.contains("Claire"))
        #expect(!tout.contains("Verre et Feu"))
        #expect(c.raisons.last?.texte == "L'échange s'ouvre à la fin : l'autre demande la date de démarrage.")
        // Le mot entier seulement, et la majuscule en tête de phrase.
        let claire = Anonymat(interlocuteur: "Claire, gérante")
        #expect(claire.retirer("Claire dit « trop cher »") == "L'autre dit « trop cher »")
        #expect(claire.retirer("Une réponse claire de Claire.") == "Une réponse claire de l'autre.")
        #expect(claire.retirer("Clairement, Clairette hésite.") == "Clairement, Clairette hésite.")
    }

    @Test func enEntretienElleDitQueLHumeurEtaitCoupee() {
        let b = BilanChiffre(Rejeu.jouer(entretien).seance)
        let c = Carte(b, date: midi, fuseau: paris)
        #expect(c.type == "Entretien")
        #expect(c.humeur == .coupee("Coupée : en entretien, l'app ne calcule ni humeur, ni objection, ni signe d'intérêt."))
        #expect(c.pied == "Humeur de l'échange coupée pour cet appel. Rien n'est jamais lu dans la voix de l'autre.")
        // Ni courbe, ni objection, ni signe d'intérêt, ni raison qui parle de l'échange.
        let tout = c.lignes.joined(separator: "\n")
        for mot in ["Objection", "Signe d'intérêt", "Échange", "s'ouvre", "se ferme", "Hugo"] { #expect(!tout.contains(mot), "\(mot)") }
        // Ce qui ne regarde que lui reste : sa note, ses tics, sa part de parole.
        // 6 au départ (ni partage de la parole, ni humeur à gagner), + 3, + 1, − 1 pour les tics.
        #expect(c.note == "9")
        #expect(c.raisons.map(\.signe) == ["+3", "+1", "−1"])
        #expect(c.tics.map(\.mot) == ["du coup", "euh", "en fait"])
        #expect(c.toi.hasPrefix("58 %"), "\(c.toi)")
    }

    @Test func uneHumeurCoupeeDansLesReglagesOuSansRienALireSeDitAussi() {
        var coupee = Seance(fiche([budget], type: .autre), conseillerPresent: false)
        coupee.dire(toi(0, 6, "Vous aviez prévu quel budget pour ce projet ?"))
        _ = coupee.recevoir(.commande(.fin), a: 10)
        let c = Carte(BilanChiffre(coupee), date: nil)
        #expect(c.type == "Appel")
        #expect(c.date == "")
        #expect(c.humeur == .coupee("Coupée : la fiche ne dit pas quel type d'appel c'est."))

        var muette = seance(fiche([budget], type: .prospect))
        muette.dire(toi(0, 6, "Vous aviez prévu quel budget pour ce projet ?"))
        _ = muette.recevoir(.commande(.fin), a: 10)
        #expect(Carte(BilanChiffre(muette), date: nil).humeur == .vide("Rien à lire : l'autre n'a rien dit, ou rien n'a été transcrit."))
    }

    /// Appel du 28/12/2026 : deux objectifs sans indice, pas de conseiller, « 0 sur 3 » annoncé à tort.
    @Test func unObjectifQueRienNePouvaitCocherEstNonSuivi() {
        let muet = Objectif(id: "controle", texte: "Site vérifié", rappel: "vérifier l'accueil")
        var s = seance(fiche([budget, muet]))
        s.dire(toi(0, 40, "Je vous montre le site, dites-moi ce que vous en pensez et ce qui manque encore."))
        s.dire(eux(41, 80, "On avait prévu autour de trois mille euros, et je viens de le tester, ça marche."))
        _ = s.recevoir(.commande(.fin), a: 90)
        let b = BilanChiffre(s)
        let c = Carte(b, date: nil)
        #expect(c.objectifs.map(\.quand) == ["0:41", "non suivi"])
        #expect(c.objectifsObtenus == "1 sur 1")
        #expect(b.note.raisons.contains { $0.texte == "Ton objectif est obtenu." && $0.points == 3 })
        #expect(b.note.raisons.contains { $0.texte == "Un objectif non suivi : sans indice ni conseiller." && $0.points == 0 })

        // Avec un conseiller, il pouvait être constaté : il reste « pas obtenu ».
        var suivie = seance(fiche([muet]), conseiller: true)
        suivie.dire(eux(0, 30, "Bonjour, on regarde ça ensemble."))
        _ = suivie.recevoir(.commande(.fin), a: 40)
        #expect(Carte(BilanChiffre(suivie), date: nil).objectifs.map(\.quand) == ["pas obtenu"])
    }

    @Test func sansRienDeTranscritElleNeNotePas() {
        var s = seance(fiche([budget]))
        _ = s.recevoir(.commande(.fin), a: 10)
        let c = Carte(BilanChiffre(s), date: midi, fuseau: paris)
        #expect(c.note == nil)
        #expect(c.sansNote == "Rien n'a été transcrit : pas de note.")
        #expect(c.raisons.isEmpty)
        #expect(c.partToi == nil)
        #expect(c.objectifs.map(\.quand) == ["pas obtenu"])
        #expect(c.objectifsObtenus == "0 sur 1")
        #expect(c.ticsTotal == "Aucun dans ce qui a été transcrit.")
        #expect(c.tics.isEmpty)
        #expect(c.debit == "Pas assez de phrases pour le mesurer.")
        #expect(c.monologue == "Aucun passage mesuré.")
    }

    @Test func elleGardeToutesLesRaisonsQuiComptent() {
        func r(_ points: Int, _ texte: String) -> BilanChiffre.Raison { BilanChiffre.Raison(points: points, texte: texte) }
        // Toutes celles qui ont fait bouger la note, dans l'ordre du bilan : les cacher la rendrait inexplicable.
        #expect(Carte.choisir([r(3, "a"), r(0, "b"), r(-1, "c"), r(1, "d"), r(-1, "e")]).map(\.texte) == ["a", "c", "d", "e"])
        // S'il n'y en a qu'une, on complète pour que la note ne reste pas sans explication.
        #expect(Carte.choisir([r(0, "a"), r(2, "b"), r(0, "c")]).map(\.texte) == ["a", "b"])
        #expect(Carte.choisir([r(0, "a")]).map(\.texte) == ["a"])
        #expect(Carte.choisir([]).isEmpty)
    }

    @Test func lesDureesEtLesDatesSEcriventEnFrancais() {
        #expect(Carte.duree(47.2) == "47 s")
        #expect(Carte.duree(120) == "2 min")
        #expect(Carte.duree(239.2) == "3 min 59 s")
        #expect(Carte.duree(66.4) == "1 min 06 s")
        var calendrier = Calendar(identifier: .gregorian)
        calendrier.timeZone = paris
        let premier = calendrier.date(from: DateComponents(year: 2027, month: 8, day: 1, hour: 9, minute: 5))!
        #expect(Carte.jour(premier, fuseau: paris) == "1er août 2027 à 9 h 05")
    }

    @Test func auDelaDeQuatreMomentsElleRenvoieAuBilan() {
        var s = seance(fiche([budget], type: .prospect))
        var t = 0.0
        for _ in 0..<6 {
            s.dire(toi(t, t + 3, "Qu'en pensez-vous ?"))
            s.dire(eux(t + 4, t + 8, "Franchement, c'est trop cher pour nous."))
            t += 30
        }
        _ = s.recevoir(.commande(.fin), a: t)
        let b = BilanChiffre(s)
        guard case .courbe(let courbe) = Carte(b, date: nil).humeur else {
            Issue.record("la courbe manque")
            return
        }
        #expect(b.humeur.signaux.count > Carte.momentsMax)
        #expect(courbe.moments.count == Carte.momentsMax)
        #expect(b.humeur.signaux.count == 6)
        #expect(courbe.suite == "et 2 autres moments, dans bilan.md")
    }

    /// Ce que fait la commande `bristol carte <dossier>` avant de dessiner : relire le dossier d'un appel déjà écrit.
    @Test func lesLignesDesTicsRejoignentLeTotal() {
        #expect(Carte.autres(total: 6, montres: [3, 1, 1]) == "et 1 autre")
        #expect(Carte.autres(total: 9, montres: [3, 1, 1]) == "et 4 autres")
        #expect(Carte.autres(total: 5, montres: [3, 1, 1]) == nil)
        #expect(Carte.autres(total: 0, montres: []) == nil)
    }

    @Test func aLOuvertureLaQuestionEstLaMemeEtChaqueOuvertureALaSienne() {
        let une = Proposition.auLancement(rang: 1), deux = Proposition.auLancement(rang: 2)
        #expect(une.titre == Proposition.question)
        #expect(une.cle != deux.cle)
    }

    @Test func elleSeRefaitAPartirDUnDossierExistant() throws {
        let dossier = try dossierTemporaire()
        defer { try? FileManager.default.removeItem(at: dossier) }
        let magasin = Magasin(racine: dossier)
        let e = try magasin.ouvrir(fictif.preparation, date: midi)
        let s = Rejeu.jouer(fictif).seance
        e.terminer(s, redige: nil)
        // La date vient de seance.json, les chiffres de bilan.json : la même carte qu'à la fin de l'appel.
        let relue = try Carte(dossier: e.dossier, fuseau: paris)
        #expect(relue == Carte(BilanChiffre(s), date: midi, fuseau: paris))
        #expect(relue.date == "25 décembre 2026 à 12 h 40")
        // Sans seance.json, le nom du dossier (AAAA-MM-JJ_HHMM) donne encore la date.
        try FileManager.default.removeItem(at: e.fiche)
        let copie = dossier.appendingPathComponent("2026-12-25_1240-copie", isDirectory: true)
        try FileManager.default.createDirectory(at: copie, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: e.chiffre, to: copie.appendingPathComponent("bilan.json"))
        #expect(try Carte(dossier: copie, fuseau: paris).date == "25 décembre 2026 à 12 h 40")
        // Un dossier sans bilan chiffré : l'erreur dit quoi faire, rien n'est inventé.
        let vide = dossier.appendingPathComponent("2026-01-01_0900", isDirectory: true)
        try FileManager.default.createDirectory(at: vide, withIntermediateDirectories: true)
        #expect(throws: Carte.Erreur.sansBilan(vide.path)) { _ = try Carte(dossier: vide) }
        #expect(Carte.Erreur.sansBilan("x").errorDescription?.contains("bilan.json") == true)
    }

    @Test func laCasquetteDitOuEstLaCarteUneFoisLAppelFini() {
        var s = seance(fiche([budget]))
        s.dire(eux(2, 6, "On a prévu autour de trois mille euros."))
        // Pendant l'appel, rien de plus à l'écran.
        #expect(Affiche(EtatSeance(s), carteEcrite: true).fin == nil)
        _ = s.recevoir(.commande(.fin), a: 10)
        let sans = Affiche(EtatSeance(s))
        #expect(sans.fin?.carte == nil)
        let avec = Affiche(EtatSeance(s), carteEcrite: true)
        #expect(avec.fin?.detail == sans.fin?.detail)
        // La carte de fin ne cite plus le fichier : le bilan s'ouvre de lui-même, un nom de fichier n'apprend rien.
        #expect(avec.fin?.carte == nil)
        #expect(avec.phrase == "Appel terminé. 1 objectif sur 1 · bilan écrit.")
        // Dépliée, une touche l'ouvre, à gauche du dossier ; pas avant la fin, ni si l'image n'a pas été écrite.
        #expect(Depliee(s, dossier: true, carte: true).touches == [.carte, .dossier, .garder])
        #expect(Depliee(s, dossier: true).touches == [.dossier, .garder])
        #expect(Depliee.Touche.carte.libelle == "Voir la carte")
        let enCours = seance(fiche([budget]))
        #expect(!Depliee(enCours, dossier: true, carte: true).touches.contains(.carte))
    }

    @Test func leBancVerifieCeQueLaCarteDit() {
        for scenario in [fictif, entretien] {
            let verdict = Verdict(Rejeu.jouer(scenario), scenario)
            #expect(verdict.reussi, "\(verdict.texte)")
            #expect(verdict.lignes.contains { $0.quoi.hasPrefix("la carte dit") })
            #expect(verdict.lignes.contains { $0.quoi == "la carte ne nomme pas l'autre" && $0.ok })
        }
    }
}
