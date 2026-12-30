import Foundation
import Testing

@testable import BristolCoeur

/// Les défauts relevés sur le premier vrai appel suivi (28/12, 38 minutes), un essai par défaut. Les phrases sont
/// inventées : rien de ce qui s'est dit dans l'appel n'est recopié ici.
@Suite struct PremierAppelTests {
    let depot = Objectif(id: "depot", texte: "Fichiers déposés", rappel: "le dépôt du paquet", indices: ["c'est déposé"])

    // MARK: Objectifs

    /// Trois objectifs atteints et dits, aucun coché : le conseiller les coche maintenant lui-même, avec la preuve.
    @Test func leConseillerExterieurCocheUnObjectif() {
        var s = seance(fiche([depot], type: .client))
        s.dire(eux(0, 3, "Voilà, ça y est, tout est en place de mon côté."))
        #expect(s.objectifs.atteints.isEmpty)
        let effets = s.recevoir(.constat(Constat(id: "depot", preuve: "tout est en place de mon côté")), a: 4)
        #expect(s.objectifs.atteints == ["depot"])
        #expect(s.objectifs.preuves["depot"]?.par == .conseiller)
        #expect(journal(effets) == ["objectif atteint : Fichiers déposés (constat du conseiller)"])
        // Le bilan ne réclame plus ce qui est obtenu.
        _ = s.recevoir(.commande(.fin), a: 90)
        #expect(!Bilan.rediger(s, date: Date(timeIntervalSince1970: 0)).contains("le dépôt du paquet"))
    }

    @Test func unObjectifInconnuOuSansPreuveNEstPasCoche() {
        var s = seance(fiche([depot], type: .client))
        _ = s.recevoir(.constat(Constat(id: "autre", preuve: "une phrase")), a: 1)
        _ = s.recevoir(.constat(Constat(id: "depot", preuve: "  ")), a: 2)
        #expect(s.objectifs.atteints.isEmpty)
    }

    /// Antonin a décoché : le conseiller ne recoche pas à sa place.
    @Test func leConseillerNeRecochePasCeQuAntoninADecoche() {
        var s = seance(fiche([depot], type: .client))
        _ = s.recevoir(.constat(Constat(id: "depot", preuve: "c'est fait")), a: 1)
        _ = s.recevoir(.commande(.basculer(objectif: "depot")), a: 30)
        _ = s.recevoir(.constat(Constat(id: "depot", preuve: "c'est fait")), a: 40)
        #expect(s.objectifs.atteints.isEmpty)
    }

    // MARK: Écho

    /// Sans casque, une phrase d'Antonin contenait plusieurs mots de suite de ce que l'autre disait au même instant.
    @Test func unMorceauDEchoEstRetireDeLaPhraseDAntonin() {
        let autre = eux(10, 16, "Alors moi je regarde la page d'accueil et le menu du haut maintenant.")
        let melee = toi(9, 17, "D'accord je regarde la page d'accueil et le menu du haut, et de mon côté je vérifie le formulaire.")
        let (reste, retires) = Decoupeur.sansEcho(melee, eux: [autre])
        #expect(retires >= 5)
        #expect(reste?.texte.contains("page d'accueil") == false)
        #expect(reste?.texte.contains("je vérifie le formulaire") == true)
    }

    @Test func unePhraseQuiNEstQueLEchoEstJetee() {
        let autre = eux(10, 14, "Je regarde la page d'accueil et le menu du haut.")
        let (reste, retires) = Decoupeur.sansEcho(toi(10.2, 14.1, "Oui je regarde la page d'accueil et le menu du haut"), eux: [autre])
        #expect(retires > 0)
        #expect(reste == nil)
    }

    /// Antonin qui reprend les mots de l'autre APRÈS lui les a vraiment dits : rien n'est retiré.
    @Test func uneReformulationApresCoupNEstPasUnEcho() {
        let autre = eux(10, 14, "On traite trois cents commandes par mois en moyenne.")
        let reprise = toi(18, 21, "Donc trois cents commandes par mois en moyenne, c'est ça ?")
        #expect(Decoupeur.sansEcho(reprise, eux: [autre]).retires == 0)
        // Ni une phrase qui partage quelques mots courants.
        #expect(Decoupeur.sansEcho(toi(10, 14, "Oui, c'est bon pour moi aussi."), eux: [autre]).retires == 0)
    }

    @Test func leDecoupeurRaboteCeQuIlLivre() {
        var d = Decoupeur()
        _ = d.recevoir(Fragment(voix: .eux, debut: 10, fin: 16, texte: "Alors moi je regarde la page d'accueil et le menu du haut maintenant."))
        _ = d.recevoir(Fragment(voix: .toi, debut: 9, fin: 17, texte: "D'accord je regarde la page d'accueil et le menu du haut, et de mon côté je vérifie le formulaire."))
        let livrees = d.terminer()
        #expect(d.echos == 1)
        #expect(livrees.first { $0.voix == .toi }?.texte.contains("menu du haut") == false)
    }

    // MARK: Langue et fin

    /// Après la fin, une chanson en anglais a été transcrite comme une phrase d'Antonin.
    @Test func uneChansonEnAnglaisNEstPasUnePhraseDeLAppel() {
        #expect(Langue.etrangere("It's such a beautiful day and I just want to stay here with you"))
        #expect(!Langue.etrangere("On fait un call lundi pour le planning du projet."))
        #expect(!Langue.etrangere("OK super."))
        #expect(!Langue.etrangere("Bonjour, je vous écoute, dites-moi tout."))
        var d = Decoupeur()
        _ = d.recevoir(Fragment(voix: .toi, debut: 0, fin: 4, texte: "It's such a beautiful day and I just want to stay here with you"))
        #expect(d.terminer().isEmpty)
        #expect(d.etrangeres == 1)
    }

    @Test func apresLesAuRevoirLAppProposeDeTerminer() {
        var s = seance(fiche(type: .client))
        s.dire(toi(0, 3, "Merci beaucoup, à bientôt."))
        s.dire(eux(3.5, 5, "Au revoir, bonne journée."))
        #expect(s.montree("semble fini") == nil)
        s.avancer(jusqua: 30)
        #expect(s.montree("semble fini")?.texte == "L'appel semble fini : ⌃⌥F pour terminer.")
    }

    @Test func siLAutreReprendLaParoleLaFinNEstPasProposee() {
        var s = seance(fiche(type: .client))
        s.dire(eux(0, 2, "Bonne journée à vous aussi, mais attendez."))
        s.dire(eux(12, 15, "J'ai encore une question sur le formulaire."))
        s.dire(toi(16, 18, "Je vous écoute."))
        s.dire(eux(40, 43, "Voilà, c'est tout pour moi."))
        s.avancer(jusqua: 70)
        #expect(s.montree("semble fini") == nil)
        #expect(!Seance.auRevoir("On se revoit quand vous voulez."))
    }

    // MARK: Annonce et retard

    /// Le suivi a démarré sept minutes après le début : l'annonce n'a pas pu être entendue, la carte ne retire rien.
    @Test func unSuiviDemarreEnRetardNePenalisePasLAnnonce() {
        var f = fiche(type: .client)
        f.debutPrevu = "2026-12-28T11:00:00+01:00"
        let debut = ISO8601DateFormatter().date(from: "2026-12-28T11:07:30+01:00")!
        let enRetard = f.demarree(debut)
        #expect(enRetard.retard == 450)
        #expect(!enRetard.annonceVerifiable)
        #expect(f.demarree(ISO8601DateFormatter().date(from: "2026-12-28T10:59:00+01:00")!).annonceVerifiable)
        // Une fiche de la veille resservie : son heure n'est pas celle de cet appel.
        #expect(f.demarree(ISO8601DateFormatter().date(from: "2026-12-29T11:07:30+01:00")!).retard == 0)

        var s = Seance(enRetard, conseillerPresent: false)
        s.dire(toi(0, 40, "Alors on reprend où on en était, je te montre la page d'accueil et ensuite le formulaire de contact."))
        s.dire(eux(41, 80, "Oui très bien, je regarde en même temps de mon côté et je te dis ce que je vois apparaître à l'écran."))
        s.avancer(jusqua: 120)
        #expect(s.montree("transcri") == nil)
        _ = s.recevoir(.commande(.fin), a: 121)
        let bilan = Bilan.rediger(s, date: debut)
        #expect(bilan.contains("Transcription annoncée : non vérifiable"))
        #expect(!BilanChiffre(s).note.raisons.contains { $0.points < 0 && $0.texte.contains("annonc") })

        // À l'heure, la règle ne change pas.
        var aLHeure = Seance(f, conseillerPresent: false)
        aLHeure.dire(toi(0, 40, "Alors on reprend où on en était, je te montre la page d'accueil et ensuite le formulaire de contact."))
        aLHeure.avancer(jusqua: 120)
        #expect(aLHeure.montree("transcri") != nil)
    }

    @Test func laFicheSeRelitAvecSonHeurePrevue() throws {
        let brute = #"{"titre":"Essai","type":"client","debutPrevu":"2026-12-28T11:00:00+01:00"}"#
        let f = try JSONDecoder().decode(Preparation.self, from: Data(brute.utf8))
        #expect(f.debutPrevu == "2026-12-28T11:00:00+01:00")
        let relue = try JSONDecoder().decode(Preparation.self, from: JSONEncoder().encode(f.demarree(ISO8601DateFormatter().date(from: "2026-12-28T11:05:00+01:00")!)))
        #expect(relue.retard == 300)
        #expect(try JSONDecoder().decode(Preparation.self, from: Data(#"{"titre":"Sans heure"}"#.utf8)).retard == 0)
    }
}
