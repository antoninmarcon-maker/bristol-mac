import Foundation
import Testing

@testable import BristolCoeur

@Suite struct CorrectionsTests {
    let muet = Objectif(id: "controle", texte: "Site vérifié", rappel: "vérifier l'accueil")

    /// Un appel clos, écrit comme l'app l'écrit : journal, bilan, fiche.
    func appelClos(_ racine: URL) throws -> URL {
        let magasin = Magasin(racine: racine)
        let e = try magasin.ouvrir(fiche([budget, muet]), date: unMatin)
        var s = Seance(fiche([budget, muet]), conseillerPresent: false)
        for h in [
            Horodate(1, .parole(toi(1, 40, "Je vous montre le site, dites-moi ce que vous en pensez et ce qui manque encore."))),
            Horodate(41, .parole(eux(41, 80, "La page d'accueil s'affiche bien chez moi, on verra le reste plus tard."))),
            Horodate(90, .commande(.fin)),
        ] {
            _ = s.recevoir(h)
            e.consigner(h)
        }
        e.terminer(s, redige: nil)
        return e.dossier
    }

    func lire(_ url: URL) -> String { (try? String(contentsOf: url, encoding: .utf8)) ?? "" }

    @Test func unObjectifProuveSeCocheApresLAppelSansToucherAuJournal() throws {
        let racine = try dossierTemporaire()
        defer { try? FileManager.default.removeItem(at: racine) }
        let dossier = try appelClos(racine)
        let journal = lire(dossier.appendingPathComponent("journal.jsonl"))
        #expect(lire(dossier.appendingPathComponent("bilan.md")).contains("- [ ] Site vérifié : non suivi"))

        let s = try Corrections.corriger(dossier, Correction(id: "controle", preuve: "La page d'accueil s'affiche bien chez moi", a: 41))
        #expect(s.objectifs.atteints == ["controle"])
        #expect(lire(dossier.appendingPathComponent("bilan.md")).contains("- [x] Site vérifié, à 0:41 : « La page d'accueil s'affiche bien chez moi » (retrouvé à la relecture)"))
        let carte = try Carte(dossier: dossier)
        #expect(carte.objectifs.map(\.quand) == ["pas obtenu", "0:41"])
        #expect(carte.objectifs.map(\.apresCoup) == [false, true])
        #expect(carte.objectifsObtenus == "1 sur 2")
        #expect(lire(dossier.appendingPathComponent("journal.jsonl")) == journal)
        // Le bilan d'origine est gardé à côté.
        #expect(lire(dossier.appendingPathComponent("bilan-avant-correction/bilan.md")).contains("- [ ] Site vérifié : non suivi"))
    }

    @Test func retirerUneCorrectionRendLeBilanDOrigine() throws {
        let racine = try dossierTemporaire()
        defer { try? FileManager.default.removeItem(at: racine) }
        let dossier = try appelClos(racine)
        let avant = lire(dossier.appendingPathComponent("bilan.md"))
        // Sans phrase : coché après l'appel, sans instant inventé.
        try Corrections.corriger(dossier, Correction(id: "controle"))
        #expect(lire(dossier.appendingPathComponent("bilan.md")).contains("- [x] Site vérifié : coché après l'appel"))
        #expect(try Carte(dossier: dossier).objectifs.map(\.quand) == ["pas obtenu", "après l'appel"])
        try Corrections.corriger(dossier, Correction(id: "controle"), retirer: true)
        #expect(lire(dossier.appendingPathComponent("bilan.md")) == avant)
        #expect(!FileManager.default.fileExists(atPath: dossier.appendingPathComponent(Corrections.fichier).path))
    }

    @Test func rienNeSeCorrigeSurUnObjectifInconnuOuUnAppelPasClos() throws {
        let racine = try dossierTemporaire()
        defer { try? FileManager.default.removeItem(at: racine) }
        let dossier = try appelClos(racine)
        #expect(throws: Corrections.Erreur.objectifInconnu("zzz", connus: ["budget", "controle"])) {
            try Corrections.corriger(dossier, Correction(id: "zzz"))
        }
        let ouvert = try Magasin(racine: racine).ouvrir(fiche([muet]), date: unMatin.addingTimeInterval(3600))
        #expect(throws: Corrections.Erreur.appelEnCours) { try Corrections.corriger(ouvert.dossier, Correction(id: "controle")) }
    }
}
