import Testing

@testable import BristolCoeur

@Suite struct SyntheseTests {
    func mots(_ etat: PointHumeur.Etat, _ raison: String = "dit « trop cher »") -> PointHumeur {
        PointHumeur(t: 0, degre: 0, etat: etat, raison: raison)
    }

    func vu(_ t: Double, _ fait: FaitVisage, visage: Int = 1) -> ObservationVisage { ObservationVisage(t: t, visage: visage, fait: fait) }

    @Test func sansMotsNiVisageIlNYAPasDeNiveau() {
        var s = SyntheseHumeur()
        #expect(s.avancer(a: 10, mots: nil, visages: []).isEmpty)
        #expect(s.lecture == nil)
        // Un visage illisible ou absent ne donne pas de niveau non plus : rien n'est inventé.
        _ = s.avancer(a: 20, mots: nil, visages: [vu(18, .illisible), vu(19, .absent)])
        #expect(s.lecture == nil)
    }

    @Test func troisNiveauxEtCeSurQuoiIlsReposent() {
        var s = SyntheseHumeur()
        _ = s.avancer(a: 10, mots: mots(.tiede, "rien de marquant"), visages: [])
        #expect(s.lecture == .init(niveau: .neutre, reposeSur: ["rien de marquant"]))
        var t = SyntheseHumeur()
        _ = t.avancer(a: 30, mots: nil, visages: [vu(25, .sourire), vu(28, .hochement)])
        #expect(t.lecture == .init(niveau: .ouvre, reposeSur: ["hoche la tête"]))
        #expect(SyntheseHumeur.Niveau.allCases.map(\.mot) == ["se ferme", "neutre", "s'ouvre"])
    }

    @Test func leNiveauNeClignotePas() {
        var s = SyntheseHumeur()
        _ = s.avancer(a: 10, mots: mots(.tiede), visages: [])
        // Un froncement isolé ne suffit pas, et un changement doit tenir quatre secondes.
        _ = s.avancer(a: 12, mots: mots(.froid), visages: [])
        #expect(s.lecture?.niveau == .neutre)
        _ = s.avancer(a: 14, mots: mots(.tiede), visages: [])
        _ = s.avancer(a: 15, mots: mots(.froid), visages: [])
        #expect(s.lecture?.niveau == .neutre)
        let alertes = s.avancer(a: 19.5, mots: mots(.froid), visages: [])
        #expect(s.lecture?.niveau == .ferme)
        #expect(alertes == [.bascule("L'échange se ferme : demande ce qui bloque.")])
    }

    @Test func pasPlusDUneAlerteToutesLesDeuxMinutes() {
        var s = SyntheseHumeur()
        _ = s.avancer(a: 0, mots: mots(.tiede), visages: [])
        _ = s.avancer(a: 1, mots: mots(.froid), visages: [])
        #expect(s.avancer(a: 6, mots: mots(.froid), visages: []).count == 1)
        _ = s.avancer(a: 10, mots: mots(.chaud), visages: [])
        // Il se rouvre trente secondes après : le niveau change, mais pas de seconde alerte si tôt.
        #expect(s.avancer(a: 15, mots: mots(.chaud), visages: []).isEmpty)
        #expect(s.lecture?.niveau == .ouvre)
        // Passer de neutre à « s'ouvre » n'est pas un basculement à signaler.
        var u = SyntheseHumeur()
        _ = u.avancer(a: 0, mots: mots(.tiede), visages: [])
        _ = u.avancer(a: 1, mots: mots(.chaud), visages: [])
        #expect(u.avancer(a: 6, mots: mots(.chaud), visages: []).isEmpty)
    }

    @Test func leVisageNuanceLesMotsSansLesRenverserSeul() {
        var s = SyntheseHumeur()
        // Des mots neutres et un visage qui se ferme : le niveau reste neutre, le détail dit ce qui se voit.
        _ = s.avancer(a: 30, mots: mots(.tiede, "rien de marquant"), visages: [vu(28, .froncement)])
        #expect(s.lecture == .init(niveau: .neutre, reposeSur: ["rien de marquant", "fronce les sourcils"]))
        // Deux faits qui vont dans le même sens, tenus : le niveau suit.
        let faits = [vu(28, .froncement), vu(31, .froncement), vu(33, .regardAilleurs)]
        _ = s.avancer(a: 34, mots: mots(.tiede, "rien de marquant"), visages: faits)
        _ = s.avancer(a: 39, mots: mots(.tiede, "rien de marquant"), visages: faits)
        #expect(s.lecture?.niveau == .ferme)
        // Ce qui date de plus de vingt secondes ne compte plus.
        _ = s.avancer(a: 70, mots: mots(.tiede, "rien de marquant"), visages: faits)
        _ = s.avancer(a: 75, mots: mots(.tiede, "rien de marquant"), visages: faits)
        #expect(s.lecture == .init(niveau: .neutre, reposeSur: ["rien de marquant"]))
    }

    @Test func pourAntoninUnSeulRappelRare() {
        var s = SyntheseHumeur()
        let miens = [vu(10, .regardAilleurs, visage: 0), vu(40, .regardAilleurs, visage: 0)]
        #expect(s.avancer(a: 50, mots: nil, visages: miens).isEmpty)
        #expect(s.avancer(a: 71, mots: nil, visages: miens) == [.camera("Regarde la caméra.")])
        #expect(s.avancer(a: 120, mots: nil, visages: miens).isEmpty)
        // Son visage ne donne jamais de niveau à l'échange.
        #expect(s.lecture == nil)
        // Revenu à l'écran : plus de rappel.
        var r = SyntheseHumeur()
        #expect(r.avancer(a: 200, mots: nil, visages: miens + [vu(150, .regardEcran, visage: 0)]).isEmpty)
    }

    @Test func aucunMotDEtatInterieur() {
        let interdits = ["stress", "agac", "ment", "nerveu", "énerv", "triste", "content", "peur", "colère"]
        let textes = SyntheseHumeur.Niveau.allCases.map(\.mot) + ["L'échange se ferme : demande ce qui bloque.", "L'échange se rouvre : avance sur la suite.", "Regarde la caméra."]
        for texte in textes { for mot in interdits { #expect(!texte.lowercased().contains(mot)) } }
    }
}
