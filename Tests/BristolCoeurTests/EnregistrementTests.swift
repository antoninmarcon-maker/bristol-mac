import Foundation
import Testing
@testable import BristolCoeur

@Suite struct EnregistrementTests {
    @Test func jamaisEnEntretienNiReglageEteint() {
        #expect(Enregistrement.permis(type: .prospect))
        #expect(Enregistrement.permis(type: .autre))
        #expect(!Enregistrement.permis(type: .entretien))
        #expect(!Enregistrement.permis(type: .client, reglage: false))
    }

    @Test func lAnnonceDitCeQuiEstVrai() {
        #expect(Enregistrement.annonce(enregistre: true).contains("enregistré et transcrit"))
        #expect(!Enregistrement.annonce(enregistre: false).contains("enregistré"))
        #expect(Enregistrement.annonce(enregistre: true).count <= 60)
    }

    @Test func laPurgeNeTouchePasCeQuiEstRecent() {
        let maintenant = Date(timeIntervalSince1970: 1_800_000_000)
        let appels = [
            "vieux": maintenant.addingTimeInterval(-31 * 86_400), "limite": maintenant.addingTimeInterval(-29 * 86_400),
            "neuf": maintenant.addingTimeInterval(-3600),
        ]
        #expect(Enregistrement.aPurger(appels, maintenant: maintenant, jours: 30) == ["vieux"])
        #expect(Enregistrement.aPurger(appels, maintenant: maintenant, jours: 0).isEmpty)
    }

    @Test func seulsLesFichiersAudioSontReconnus() {
        #expect(Enregistrement.estUnFichierAudio("audio-toi.wav"))
        #expect(Enregistrement.estUnFichierAudio("audio-eux.m4a"))
        #expect(!Enregistrement.estUnFichierAudio("transcript.md"))
        #expect(!Enregistrement.estUnFichierAudio("audio-toi.txt"))
    }

    @Test func laPisteDureLeTempsDeLAppelMalgreUnePause() {
        var calage = CalagePiste(hz: 100)
        // Une seconde de son qui finit à 1 s : rien à combler.
        #expect(calage.poser([Float](repeating: 0.5, count: 100), fin: 1).silence == 0)
        // Pause de 9 s, puis une seconde qui finit à 11 s : neuf secondes de silence d'abord.
        #expect(calage.poser([Float](repeating: 0.5, count: 100), fin: 11).silence == 900)
        #expect(calage.ecrits == 1100)
        // Le battement normal des paquets n'ajoute pas de silence.
        #expect(calage.poser([Float](repeating: 0.5, count: 100), fin: 12.1).silence == 0)
    }

    @Test func leSonEstRameneAuDebitDeLaPiste() {
        let ramene = CalagePiste.ramener([Float](repeating: 0.25, count: 4800), de: 48_000, a: 16_000)
        #expect(ramene.count == 1600)
        #expect(abs(ramene[800] - 0.25) < 0.0001)
        #expect(CalagePiste.ramener([], de: 48_000, a: 16_000).isEmpty)
    }

    @Test func onReprendTroisSecondesAvant() {
        #expect(Enregistrement.reprise(a: 125) == 122)
        #expect(Enregistrement.reprise(a: 1) == 0)
    }
}
