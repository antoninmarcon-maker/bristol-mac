import Foundation
import Testing
@testable import BristolCoeur

@Suite struct VisagesTests {
    // 1. Allumée d'office hors des types interdits ; un réglage et un geste la coupent ; le dossier le dit.
    @Test func alluméeDOfficePourUnProspectUnClientUnExpertOuUnAppelSansType() {
        for type in [TypeAppel.prospect, .client, .expert, .autre] {
            let choix = LectureVisages.decider(type: type)
            #expect(choix.portee == .tous)
            #expect(choix.coupure == nil)
        }
    }

    @Test func leReglageEtLeGesteLaCoupent() {
        #expect(LectureVisages.decider(type: .client, reglage: false).coupure == .reglage)
        #expect(LectureVisages.decider(type: .client, reglage: false).portee == .soi)
        #expect(LectureVisages.decider(type: .client, coupeeIci: true).coupure == .coupeeIci)
    }

    @Test func leDossierDitSiElleEtaitAllumee() throws {
        let choix = LectureVisages.decider(type: .prospect)
        let journal = JournalVisages(portee: choix.portee, coupure: choix.coupure)
        let relu = try JSONDecoder().decode(JournalVisages.self, from: JSONEncoder().encode(journal))
        #expect(relu.portee == .tous)
        let coupe = JournalVisages(portee: .soi, coupure: .reglage)
        #expect(String(decoding: try JSONEncoder().encode(coupe), as: UTF8.self).contains("\"reglage\""))
    }

    @Test func lAnnonceNommeLaTranscriptionEtLesVisages() {
        let phrase = LectureVisages.annonce(.tous)
        #expect(phrase.contains("transcrit"))
        #expect(phrase.contains("visages"))
        #expect(!LectureVisages.annonce(.soi).contains("visages"))
    }

    // 2. Jamais en entretien ni en réunion interne ou formation, quel que soit le réglage ; l'entretien efface.
    @Test func jamaisEnEntretienQuelQueSoitLeReglage() {
        let choix = LectureVisages.decider(type: .entretien, reglage: true, coupeeIci: false)
        #expect(choix.portee == .soi)
        #expect(choix.coupure == .typeInterdit)
    }

    @Test func jamaisPourUneReunionInterneUneFormationOuUnJury() {
        for ecrit in ["Réunion interne", "Formation Les Sherpas", "Point d'équipe", "Jury de soutenance", "Entretien RH", "Recrutement"] {
            #expect(LectureVisages.decider(type: .autre, ecrit: ecrit).coupure == .typeInterdit, "\(ecrit)")
        }
        #expect(LectureVisages.decider(type: .autre, ecrit: "Appel avec un pharmacien").portee == .tous)
        // « rh » ne se lit que comme un mot entier.
        #expect(LectureVisages.decider(type: .prospect, ecrit: "Rhône logistique").portee == .tous)
    }

    @Test func cEstUnEntretienEffaceCeQuiAEteLuDesAutres() {
        var journal = JournalVisages(portee: .tous, coupure: nil)
        journal.noter(ObservationVisage(t: 10, visage: 0, fait: .sourire), qualite: 0.9)
        journal.noter(ObservationVisage(t: 12, visage: 1, fait: .sourire), qualite: 0.9)
        journal.noter(ObservationVisage(t: 14, visage: 2, fait: .regardAilleurs), qualite: 0.9)
        journal.restreindre(.typeInterdit)
        #expect(journal.observations == [ObservationVisage(t: 10, visage: 0, fait: .sourire)])
        // Et rien ne s'ajoute ensuite pour les autres.
        journal.noter(ObservationVisage(t: 20, visage: 1, fait: .hochement), qualite: 0.9)
        #expect(journal.observations.count == 1)
    }

    // 3. Rien d'autre que des lignes de faits ne peut partir, et rien n'est gardé d'une image.
    @Test func ceQuiEstGardeNEstQuUnInstantUnRangEtUnFait() throws {
        var journal = JournalVisages(portee: .tous, coupure: nil)
        journal.noter(ObservationVisage(t: 724, visage: 1, fait: .sourire), qualite: 0.8)
        let ecrit = try JSONSerialization.jsonObject(with: JSONEncoder().encode(journal)) as? [String: Any]
        let observation = (ecrit?["observations"] as? [[String: Any]])?.first
        #expect(Set(observation?.keys.map { $0 } ?? []) == ["t", "visage", "fait"])
    }

    @Test func leSignalPourLeConseillerEstDuTexteDeFaits() {
        var journal = JournalVisages(portee: .tous, coupure: nil)
        journal.noter(ObservationVisage(t: 724, visage: 1, fait: .sourire), qualite: 0.8)
        journal.noter(ObservationVisage(t: 730, visage: 2, fait: .sourire), qualite: 0.1)
        #expect(journal.signal(depuis: 0) == ["Visage 1 : sourit à 12:04"])
    }

    @Test func lEnTeteEnvoyeeAuServeurNeParleNiDeVisageNiDImage() {
        let entete = RelaisConseiller.entete(Preparation(titre: "Point"), notes: []).lowercased()
        #expect(!entete.contains("visage"))
        #expect(!entete.contains("image"))
    }

    @Test func aucunFaitNeNommeUnEtatInterieur() {
        let defendus = ["stress", "agac", "ment", "nerv", "triste", "content", "heureu", "colère", "ennui", "anxi", "méfi", "sincèr"]
        for fait in FaitVisage.allCases {
            for mot in defendus { #expect(!fait.texte.contains(mot), "\(fait.texte) / \(mot)") }
        }
    }

    @Test func sousLeSeuilOnEcritIllisibleUneSeuleFois() {
        var journal = JournalVisages(portee: .tous, coupure: nil)
        for t in [1.0, 2, 3] { journal.noter(ObservationVisage(t: t, visage: 1, fait: .froncement), qualite: 0.2) }
        #expect(journal.observations.map(\.fait) == [.illisible])
    }
}
