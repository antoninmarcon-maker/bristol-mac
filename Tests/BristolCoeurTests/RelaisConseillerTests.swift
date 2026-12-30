import Foundation
import Testing

@testable import BristolCoeur

/// Le relais vers le conseiller du serveur : du texte seulement, et rien de l'autre en entretien.
@Suite struct RelaisConseillerTests {
    @Test func lEnteteTientSurUneLigneEtPorteLaFiche() {
        var fiche = Preparation(titre: "Point avec Claire", type: .client, contexte: "Deux lignes\nde contexte")
        fiche.debutPrevu = "2026-12-28T14:00:00+01:00"
        let ligne = RelaisConseiller.entete(fiche)
        #expect(!ligne.contains("\n"))
        #expect(ligne.contains("\"titre\":\"Point avec Claire\""))
        #expect(ligne.contains("\"entretien\":false"))
    }

    @Test func enEntretienSeulesLesPhrasesDAntoninPartent() {
        let toi = "[14:02:10] Toi: Je vous écoute."
        let eux = "[14:02:14] Eux: Parlez-moi de vous."
        #expect(RelaisConseiller.aEnvoyer(toi, entretien: true))
        #expect(!RelaisConseiller.aEnvoyer(eux, entretien: true))
        #expect(RelaisConseiller.aEnvoyer(eux, entretien: false))
        #expect(!RelaisConseiller.aEnvoyer("   ", entretien: false))
        // Une phrase de l'autre qui cite l'étiquette d'Antonin reste une phrase de l'autre.
        #expect(!RelaisConseiller.aEnvoyer("[14:02:14] Eux: il a écrit [14:00:00] Toi: bonjour", entretien: true))
        #expect(!RelaisConseiller.aEnvoyer("sans heure] Toi: bonjour", entretien: true))
        #expect(RelaisConseiller.entete(Preparation(titre: "Entretien d'embauche")).contains("\"entretien\":true"))
    }

    @Test func apresUneCoupureLEnteteRappelleLesNotesDejaDonnees() {
        let ligne = RelaisConseiller.entete(Preparation(titre: "Point"), notes: ["[fait] Le site répond"])
        #expect(ligne.contains("\"notes\":[\"[fait] Le site répond\"]"))
        #expect(RelaisConseiller.entete(Preparation(titre: "Point")).contains("\"notes\":[]"))
    }

    @Test func leMotDAccueilNEstPasUneNote() {
        #expect(RelaisConseiller.note(RelaisConseiller.pret) == nil)
        #expect(RelaisConseiller.note("  ") == nil)
        #expect(RelaisConseiller.note(" [fait] Le site répond \n") == "[fait] Le site répond")
        #expect(RelaisConseiller.note(String(repeating: "a", count: 500))?.count == 240)
    }

    @Test func seulUnNomDeMachineEstAccepte() {
        #expect(RelaisConseiller.hote("mon-serveur") == "mon-serveur")
        #expect(RelaisConseiller.hote(" moi@mon-serveur.exemple.net ") == "moi@mon-serveur.exemple.net")
        #expect(RelaisConseiller.hote("-oProxyCommand=x") == nil)
        #expect(RelaisConseiller.hote("hote; rm") == nil)
        #expect(RelaisConseiller.hote("") == nil)
        #expect(RelaisConseiller.hote(nil) == nil)
    }

    @Test func lesLignesArriventEntieres() {
        var lignes = RelaisConseiller.Lignes()
        #expect(lignes.ajouter(Data("BRISTOL-PR".utf8)).isEmpty)
        #expect(lignes.ajouter(Data("ET\n[fait] Un".utf8)) == ["BRISTOL-PRET"])
        #expect(lignes.ajouter(Data(" fait\n[alerte] Deux\n".utf8)) == ["[fait] Un fait", "[alerte] Deux"])
    }

    @Test func leJournalDuRelaisDitDOuVientChaqueNote() throws {
        let dossier = FileManager.default.temporaryDirectory.appendingPathComponent("bristol-relais-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dossier) }
        let e = try Magasin(racine: dossier).ouvrir(Preparation(titre: "Point"), date: Date(timeIntervalSince1970: 1_800_000_000))
        e.journaliserRelais("etat", "relié", maintenant: Date(timeIntervalSince1970: 1_800_000_000))
        e.journaliserRelais("note", "[fait] Le site répond")
        let lignes = try String(contentsOf: e.relais, encoding: .utf8).split(separator: "\n").map(String.init)
        #expect(lignes.count == 2)
        #expect(lignes[0] == "{\"origine\":\"serveur\",\"quand\":\"2027-01-15T08:00:00Z\",\"quoi\":\"etat\",\"texte\":\"relié\"}")
        #expect(lignes[1].contains("\"quoi\":\"note\"") && lignes[1].contains("[fait] Le site répond"))
    }
}
