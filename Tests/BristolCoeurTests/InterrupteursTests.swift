import Foundation
import Testing

@testable import BristolCoeur

@Suite struct InterrupteursTests {
    private func preferences() throws -> UserDefaults {
        let nom = "bristol-essai-\(UUID().uuidString)"
        let p = try #require(UserDefaults(suiteName: nom))
        p.removePersistentDomain(forName: nom)
        return p
    }

    @Test func sansChoixLesReglagesDuFichierDecident() throws {
        let i = Interrupteurs(try preferences())
        var r = Reglages()
        r.trac = false
        #expect(i.allume(.humeur, reglages: r))
        #expect(!i.allume(.conseilsVoix, reglages: r))
        #expect(i.appliquer(a: r) == r)
    }

    @Test func unInterrupteurBasculePasseDevantLeFichierEtNeTouchePasLAutre() throws {
        let p = try preferences()
        var r = Reglages()
        r.trac = false
        let allume = Interrupteurs(p).basculer(.conseilsVoix, reglages: r)
        #expect(allume)
        // Relu après un redémarrage de l'app.
        let relu = Interrupteurs(p).appliquer(a: r)
        #expect(relu.trac)
        #expect(relu.humeur)
        let eteint = Interrupteurs(p).basculer(.humeur, reglages: r)
        #expect(!eteint)
        #expect(!Interrupteurs(p).appliquer(a: r).humeur)
    }

    @Test func leDossierDesAppelsSuitLOrigineDeLApp() {
        let maison = URL(fileURLWithPath: "/Users/essai", isDirectory: true)
        let depot = URL(fileURLWithPath: "/Users/essai/Documents/bristol", isDirectory: true)
        #expect(Magasin.dossierDesAppels(choisi: nil, depot: nil, maison: maison).path == "/Users/essai/Documents/Bristol")
        #expect(Magasin.dossierDesAppels(choisi: nil, depot: depot, maison: maison).path == "/Users/essai/Documents/bristol/seances")
        #expect(Magasin.dossierDesAppels(choisi: "/tmp/ailleurs", depot: depot, maison: maison).path == "/tmp/ailleurs")
        #expect(Magasin.dossierDesAppels(choisi: "", depot: nil, maison: maison).path == "/Users/essai/Documents/Bristol")
    }
}
