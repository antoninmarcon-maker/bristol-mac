import Testing
@testable import BristolCoeur

@Suite struct VeilleTests {
    @Test func tantQueLAutreParleRienNeSePasse() {
        #expect(Veille.avis(silence: 0, enPause: false, demande: false) == .rien)
        #expect(Veille.avis(silence: 299, enPause: false, demande: false) == .rien)
    }

    @Test func cinqMinutesSansPhraseLaQuestionEstPosee() {
        #expect(Veille.avis(silence: 300, enPause: false, demande: false) == .demander)
        // Une seule fois.
        #expect(Veille.avis(silence: 330, enPause: false, demande: true) == .rien)
    }

    @Test func deuxMinutesPlusTardLAppelEstTermine() {
        #expect(Veille.avis(silence: 419, enPause: false, demande: true) == .rien)
        #expect(Veille.avis(silence: 420, enPause: false, demande: true) == .arreter)
    }

    @Test func jamaisDArretSansAvoirDemande() {
        // L'app sort d'une longue veille du Mac : elle demande d'abord, elle n'arrête pas d'un coup.
        #expect(Veille.avis(silence: 2000, enPause: false, demande: false) == .demander)
    }

    @Test func enPauseOnNeComptePas() {
        #expect(Veille.avis(silence: 2000, enPause: true, demande: false) == .rien)
        #expect(Veille.avis(silence: 2000, enPause: true, demande: true) == .rien)
    }

    @Test func laQuestionTientDansUneNote() {
        #expect(Veille.question.count <= Reglages().longueurNote)
    }
}
