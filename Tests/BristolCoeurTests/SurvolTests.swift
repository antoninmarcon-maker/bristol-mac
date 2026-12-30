import Testing

@testable import BristolCoeur

/// La casquette qui se déplie sous la souris : quand elle s'ouvre, quand elle se referme.
@Suite struct SurvolTests {
    @Test func unPointeurQuiPasseNeLOuvrePas() {
        var s = Survol()
        let change1 = s.pointeur(sur: true, a: 10)
        #expect(!change1)
        let change2 = s.pointeur(sur: true, a: 10.08)
        #expect(!change2)
        #expect(!s.ouverte)
        // Il repart avant le délai : rien ne s'est ouvert, et le compte repart de zéro au prochain passage.
        _ = s.pointeur(sur: false, a: 10.1)
        let change3 = s.pointeur(sur: true, a: 10.2)
        #expect(!change3)
        let change4 = s.pointeur(sur: true, a: 10.3)
        #expect(!change4)
        #expect(!s.ouverte)
    }

    @Test func unPointeurQuiSePoseLOuvre() {
        var s = Survol()
        _ = s.pointeur(sur: true, a: 10)
        let change5 = s.pointeur(sur: true, a: 10.16)
        #expect(change5)
        #expect(s.ouverte)
        // Une fois ouverte, rester dessus ne change plus rien.
        let change6 = s.pointeur(sur: true, a: 12)
        #expect(!change6)
        #expect(s.ouverte)
    }

    @Test func elleSeRefermeUnPeuApresSonDepart() {
        var s = Survol()
        _ = s.pointeur(sur: true, a: 10)
        _ = s.pointeur(sur: true, a: 10.2)
        let change7 = s.pointeur(sur: false, a: 11)
        #expect(!change7)
        #expect(s.ouverte)
        let change8 = s.pointeur(sur: false, a: 11.3)
        #expect(!change8)
        let change9 = s.pointeur(sur: false, a: 11.41)
        #expect(change9)
        #expect(!s.ouverte)
    }

    @Test func unEcartDeLaMainNeLaFermePas() {
        var s = Survol()
        _ = s.pointeur(sur: true, a: 10)
        _ = s.pointeur(sur: true, a: 10.2)
        _ = s.pointeur(sur: false, a: 11)
        _ = s.pointeur(sur: true, a: 11.2)
        // Le départ est oublié : le délai de fermeture repart du prochain départ.
        _ = s.pointeur(sur: false, a: 11.5)
        let change10 = s.pointeur(sur: false, a: 11.8)
        #expect(!change10)
        #expect(s.ouverte)
        let change11 = s.pointeur(sur: false, a: 11.95)
        #expect(change11)
        #expect(!s.ouverte)
    }

    @Test func gardeeOuverteElleResteSansLaSouris() {
        var s = Survol()
        _ = s.pointeur(sur: true, a: 10)
        _ = s.pointeur(sur: true, a: 10.2)
        s.garder()
        #expect(s.epinglee)
        _ = s.pointeur(sur: false, a: 11)
        let change12 = s.pointeur(sur: false, a: 60)
        #expect(!change12)
        #expect(s.ouverte)
    }

    @Test func refermeeALaMainElleAttendQueLePointeurReparte() {
        var s = Survol()
        _ = s.pointeur(sur: true, a: 10)
        _ = s.pointeur(sur: true, a: 10.2)
        s.garder()
        s.refermer()
        #expect(!s.ouverte)
        #expect(!s.epinglee)
        // Le pointeur est encore sur la touche qu'il vient de presser : elle ne se rouvre pas sous lui.
        let change13 = s.pointeur(sur: true, a: 10.5)
        #expect(!change13)
        let change14 = s.pointeur(sur: true, a: 12)
        #expect(!change14)
        #expect(!s.ouverte)
        // Il s'en va, puis revient : elle se rouvre comme d'habitude.
        _ = s.pointeur(sur: false, a: 12.1)
        _ = s.pointeur(sur: true, a: 13)
        let change15 = s.pointeur(sur: true, a: 13.2)
        #expect(change15)
        #expect(s.ouverte)
    }

    @Test func rangeeElleRepartDeZero() {
        var s = Survol(delaiOuverture: 0.3, delaiFermeture: 1)
        _ = s.pointeur(sur: true, a: 10)
        _ = s.pointeur(sur: true, a: 10.4)
        s.garder()
        s.ranger()
        #expect(!s.ouverte)
        #expect(!s.epinglee)
        #expect(s.delaiOuverture == 0.3)
        #expect(s.delaiFermeture == 1)
    }

    @Test func unDoubleClicNeCompteQuUneFois() {
        var garde = GardeDePression(ecart: 0.5)
        let premiere = garde.accepte("terminer", a: 100)
        let seconde = garde.accepte("terminer", a: 100.2)
        #expect(premiere)
        #expect(!seconde)
        // Passé l'écart, la pression suivante compte : c'est la confirmation, pas un rebond.
        let confirmation = garde.accepte("terminer", a: 100.6)
        #expect(confirmation)
    }

    @Test func unePressionEcarteeNeRepoussePasLaSuivante() {
        var garde = GardeDePression(ecart: 0.5)
        let a = garde.accepte("ecoute", a: 10)
        let b = garde.accepte("ecoute", a: 10.4)
        let c = garde.accepte("ecoute", a: 10.55)
        #expect(a)
        #expect(!b)
        #expect(c)
    }

    @Test func deuxTouchesDifferentesPresseesCoupSurCoupComptentToutesLesDeux() {
        var garde = GardeDePression(ecart: 0.5)
        let un = garde.accepte("objectif.0", a: 3)
        let deux = garde.accepte("objectif.1", a: 3.1)
        #expect(un)
        #expect(deux)
        // Revenir aussitôt sur la première : ce n'est plus la dernière pressée, la pression compte.
        let retour = garde.accepte("objectif.0", a: 3.2)
        #expect(retour)
    }
}
