import Foundation
import Testing

@testable import BristolCoeur

/// Le suivi proposé à l'heure du rendez-vous : proposé, jamais démarré tout seul.
@Suite struct PropositionTests {
    let paris = TimeZone(identifier: "Europe/Paris")!

    func fiche(_ debut: String?) -> Preparation {
        var f = Preparation(titre: "Point avec Claire")
        f.debutPrevu = debut
        return f
    }

    func instant(_ texte: String) -> Date { ISO8601DateFormatter().date(from: texte)! }

    @Test func elleArriveDeuxMinutesAvantEtResteUnQuartDHeure() {
        let f = fiche("2026-12-28T14:00:00+01:00")
        #expect(Proposition.pour(f, maintenant: instant("2026-12-28T13:57:00+01:00"), fuseau: paris) == nil)
        let p = Proposition.pour(f, maintenant: instant("2026-12-28T13:58:30+01:00"), fuseau: paris)
        #expect(p?.titre == "Suivre cet appel ?")
        #expect(p?.detail == "Point avec Claire, 14 h 00 · clic ou ⌃⌥S")
        #expect(Proposition.pour(f, maintenant: instant("2026-12-28T14:14:00+01:00"), fuseau: paris) != nil)
        #expect(Proposition.pour(f, maintenant: instant("2026-12-28T14:16:00+01:00"), fuseau: paris) == nil)
    }

    @Test func unRendezVousEcarteNEstPasReproposé() {
        let f = fiche("2026-12-28T14:00:00+01:00")
        let t = instant("2026-12-28T14:00:00+01:00")
        #expect(Proposition.pour(f, maintenant: t, ecartees: ["2026-12-28T14:00:00+01:00"], fuseau: paris) == nil)
    }

    @Test func sansHeureLisibleRienNEstPropose() {
        let t = instant("2026-12-28T14:00:00+01:00")
        #expect(Proposition.pour(fiche(nil), maintenant: t, fuseau: paris) == nil)
        #expect(Proposition.pour(fiche("demain matin"), maintenant: t, fuseau: paris) == nil)
    }

    @Test func uneFicheSansTitreDitRendezVous() {
        var f = Preparation.libre()
        f.debutPrevu = "2026-12-28T09:05:00+01:00"
        let p = Proposition.pour(f, maintenant: instant("2026-12-28T09:05:00+01:00"), fuseau: paris)
        #expect(p?.detail == "Rendez-vous, 9 h 05 · clic ou ⌃⌥S")
    }
}
