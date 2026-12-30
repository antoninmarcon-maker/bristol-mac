import Foundation
import Testing
@testable import BristolCoeur

@Suite struct CapturesTests {
    @Test func unePhraseQuiDesigneLEcranNeDeclenchePlusRien() {
        #expect(Captures.declencheur("Comme vous voyez sur ce tableau, le prix baisse.", voix: .toi) == nil)
        #expect(Captures.declencheur("Attendez, je vous partage mon écran.", voix: .eux) == nil)
        #expect(Captures.declencheur("On en reparle la semaine prochaine.", voix: .eux) == nil)
    }

    @Test func laDemandeNeCompteQueDansLaBoucheDAntonin() {
        #expect(Captures.declencheur("Claude, capture.", voix: .toi) == .demande)
        #expect(Captures.declencheur("Claude, capture.", voix: .eux) == nil)
    }

    @Test func lesCapturesAutomatiquesRespectentUnEcart() {
        #expect(Captures.aPrendre(.changement, a: 10, derniere: nil))
        #expect(!Captures.aPrendre(.changement, a: 25, derniere: 10))
        #expect(Captures.aPrendre(.phrase, a: 31, derniere: 10))
        #expect(Captures.aPrendre(.demande, a: 11, derniere: 10))
    }

    @Test func jamaisEnEntretien() {
        #expect(Captures.permises(type: .client))
        #expect(!Captures.permises(type: .entretien))
        #expect(!Captures.permises(type: .prospect, reglage: false))
    }

    @Test func seuleLaFenetreDeLaVisioSePhotographie() {
        let zoom = Captures.Fenetre(id: 1, app: "us.zoom.xos", titre: "Zoom Meeting", surface: 800 * 600)
        let mail = Captures.Fenetre(id: 2, app: "com.apple.mail", titre: "Boîte de réception", surface: 1600 * 1000)
        let gmail = Captures.Fenetre(id: 3, app: "com.google.Chrome", titre: "Boîte de réception (3) - Gmail", surface: 1600 * 1000)
        let meet = Captures.Fenetre(id: 4, app: "com.google.Chrome", titre: "Meet - abc-defg-hij", surface: 1200 * 800)
        let notes = Captures.Fenetre(id: 5, app: "com.apple.Notes", titre: "Notes", surface: 1600 * 1000)
        let patient = Captures.Fenetre(id: 6, app: "com.google.Chrome", titre: "Dossier patient - Meet", surface: 1600 * 1000)
        #expect(Captures.fenetreDeVisio([mail, gmail, notes, zoom])?.id == 1)
        #expect(Captures.fenetreDeVisio([mail, gmail, notes, meet])?.id == 4)
        #expect(Captures.fenetreDeVisio([mail, gmail, notes, patient]) == nil)
        #expect(!Captures.photographiable(Captures.Fenetre(id: 7, app: "net.whatsapp.WhatsApp", titre: "Zoom", surface: 1e6)))
    }

    @Test func unChangementNetSeMesure() {
        let a = [UInt8](repeating: 20, count: 1000)
        var b = a
        for i in 0..<300 { b[i] = 220 }
        #expect(Captures.difference(a, a) == 0)
        #expect(abs(Captures.difference(a, b) - 0.3) < 0.001)
        #expect(Captures.difference(a, b) > Captures.seuilDeChangement)
        #expect(Captures.difference(a, [1, 2]) == 1)
    }

    @Test func leTriRetireLesDoublonsMaisPasUneCaptureDemandee() {
        let a = [UInt8](repeating: 20, count: 100), b = [UInt8](repeating: 200, count: 100)
        let captures = [
            Captures.Capture(t: 10, raison: .changement, fichier: "ecran-0010.png"),
            Captures.Capture(t: 40, raison: .phrase, fichier: "ecran-0040.png"),
            Captures.Capture(t: 70, raison: .demande, fichier: "ecran-0110.png"),
            Captures.Capture(t: 100, raison: .changement, fichier: "ecran-0140.png"),
        ]
        let tri = Captures.trier(captures, vignettes: ["ecran-0010.png": a, "ecran-0040.png": a, "ecran-0110.png": a, "ecran-0140.png": b])
        #expect(tri.gardees.map(\.fichier) == ["ecran-0010.png", "ecran-0110.png", "ecran-0140.png"])
        #expect(tri.retirees == ["ecran-0040.png"])
    }

    @Test func leNomDitLInstant() {
        #expect(Captures.nom(a: 134) == "ecran-0214.png")
        #expect(Captures.nom(a: 3725) == "ecran-10205.png")
    }
}
