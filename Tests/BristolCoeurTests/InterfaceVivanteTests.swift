import Foundation
import Testing

@testable import BristolCoeur

/// L'interface qui se lit d'un coup d'œil : une forme par type de note, et un personnage qui réagit.
@Suite struct InterfaceVivanteTests {
    private func seance() -> Seance {
        var fiche = Preparation.libre()
        fiche.objectifs = [Objectif(id: "budget", texte: "Budget", rappel: "le budget", indices: ["budget"])]
        var s = Seance(fiche, conseillerPresent: false)
        _ = s.recevoir(Evenement.commande(.annonceFaite), a: 0)
        _ = s.recevoir(Evenement.tic, a: 20)
        return s
    }

    private func souffler(_ ligne: String, dans s: inout Seance, a t: Double) {
        switch Soufflee.lire(ligne) {
        case .note(let note)?: _ = s.recevoir(.suggestion(note), a: t)
        case .objectif(let constat)?: _ = s.recevoir(.constat(constat), a: t)
        case nil: break
        }
        _ = s.recevoir(.tic, a: t + 1)
    }

    @Test func chaqueTypeDeNoteASaForme() {
        let attendues: [(String, Affiche.Forme)] = [
            ("Demande qui signe", .souffle), ("[fait] Le site répond", .fait), ("[chiffre] 2 400 € sur le devis", .chiffre),
            ("[alerte] Erreur 500", .carton),
        ]
        for (ligne, forme) in attendues {
            var s = seance()
            souffler(ligne, dans: &s, a: 20.2)
            #expect(Affiche(EtatSeance(s)).note?.forme == forme, "\(ligne)")
        }
    }

    @Test func uneAlerteLeFaitSursauter() {
        var s = seance()
        souffler("[alerte] Erreur 500", dans: &s, a: 20.2)
        #expect(Affiche(EtatSeance(s)).posture == .alerte)
    }

    @Test func unObjectifCocheSeFeteQuatreSecondes() {
        var s = seance()
        souffler("[objectif:budget] une phrase qui le prouve", dans: &s, a: 20.2)
        let affiche = Affiche(EtatSeance(s))
        #expect(affiche.posture == .fete)
        #expect(affiche.fete == "Budget")
        #expect(affiche.phrase.contains("Objectif atteint : Budget"))
        _ = s.recevoir(.tic, a: 20.2 + Affiche.dureeFete + 0.5)
        let apres = Affiche(EtatSeance(s))
        #expect(apres.fete == nil)
        #expect(apres.posture != .fete)
    }

    @Test func uneNoteALEcranPasseAvantLaFete() {
        var s = seance()
        souffler("[objectif:budget] une phrase qui le prouve", dans: &s, a: 20.2)
        souffler("[fait] Le site répond", dans: &s, a: 21.5)
        let affiche = Affiche(EtatSeance(s))
        #expect(affiche.note?.forme == .fait)
        #expect(affiche.fete == nil)
        #expect(affiche.posture == .penche(main: false))
    }

    @Test func ilLeveLaMainQuandUneNoteAttend() {
        var s = seance()
        _ = s.recevoir(.activite(.toi, parle: true), a: 21)
        _ = s.recevoir(.suggestion(Suggestion(texte: "Demande qui signe")), a: 21.5)
        _ = s.recevoir(.tic, a: 22)
        let affiche = Affiche(EtatSeance(s))
        #expect(affiche.enAttente)
        #expect(affiche.posture == .leveLaMain)
    }

    @Test func laCarteRetientUnMomentFort() {
        var s = seance()
        souffler("[objectif:budget] une phrase qui le prouve", dans: &s, a: 30)
        _ = s.recevoir(.commande(.fin), a: 60)
        let carte = Carte(BilanChiffre(s), date: nil)
        #expect(carte.momentFort?.titre == "Objectif obtenu")
        #expect(carte.momentFort?.texte == "Budget")
        #expect(carte.lignes.contains { $0.hasPrefix("Moment fort : 0:30") })
    }

    @Test func sansRienDeMarquantLaCarteNInventePas() {
        var s = seance()
        _ = s.recevoir(.commande(.fin), a: 60)
        #expect(Carte(BilanChiffre(s), date: nil).momentFort == nil)
    }
}
