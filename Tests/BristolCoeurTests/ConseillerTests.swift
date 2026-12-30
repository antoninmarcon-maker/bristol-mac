import Foundation
import Testing

@testable import BristolCoeur

/// Un faux réseau : il garde les requêtes reçues et rend toujours la même réponse.
final class FauxTransport: Transport, @unchecked Sendable {
    private let verrou = NSLock()
    private var recues: [URLRequest] = []
    let corps: String
    let code: Int

    init(_ corps: String, code: Int = 200) {
        self.corps = corps
        self.code = code
    }

    var requetes: [URLRequest] {
        verrou.lock(); defer { verrou.unlock() }
        return recues
    }

    func envoyer(_ requete: URLRequest) async throws -> (Data, Int) {
        retenir(requete)
        return (Data(corps.utf8), code)
    }

    private func retenir(_ requete: URLRequest) {
        verrou.lock(); defer { verrou.unlock() }
        recues.append(requete)
    }
}

func demande(_ paroles: [Parole], question: String? = nil) -> DemandeConseil {
    DemandeConseil(
        numero: 1, t: 95, preparation: fiche([budget], duree: 600), paroles: paroles, atteints: [],
        dejaDit: ["Demande son budget"], urgente: question != nil, question: question)
}

let reponseAPI = #"""
    {"id": "msg_1", "type": "message", "role": "assistant", "stop_reason": "end_turn",
     "content": [
       {"type": "thinking", "thinking": "…"},
       {"type": "text", "text": "{\"note\": \"Demande à quoi elle compare\", \"genre\": \"objection\", \"sujet\": \"prix\", \"objectifs\": [{\"id\": \"budget\", \"preuve\": \"On a prévu autour de trois mille euros.\"}]}"}
     ]}
    """#

@Suite struct LectureDeLaReponseTests {
    @Test func uneReponsePropre() throws {
        let r = try LectureConseil.lire(#"{"note": "Demande son budget", "genre": "question", "sujet": "budget", "objectifs": []}"#)
        #expect(r.note?.texte == "Demande son budget")
        #expect(r.note?.genre == .question)
        #expect(r.note?.sujet == "budget")
        #expect(r.note?.source == .conseiller)
        #expect(r.constats.isEmpty)
    }

    @Test func duTexteAutourEtDesChampsManquants() throws {
        let r = try LectureConseil.lire("Voici ma réponse :\n```json\n{\"note\": \"« Chiffre : 300 ou 80 ? »\", \"genre\": \"Chiffre\"}\n```")
        #expect(r.note?.texte == "Chiffre : 300 ou 80 ?")
        #expect(r.note?.genre == .chiffre)
        #expect(r.note?.sujet == "")
    }

    @Test func pasDeNote() throws {
        for vide in [#"{"note": "", "objectifs": []}"#, #"{"note": null}"#, #"{"note": "Aucune"}"#, #"{"genre": "question"}"#] {
            #expect(try LectureConseil.lire(vide).note == nil)
        }
    }

    @Test func lesConstatsIncompletsSontIgnores() throws {
        let r = try LectureConseil.lire(#"{"note": "", "objectifs": [{"id": "budget", "preuve": "3 000 €"}, {"id": "date"}, {"preuve": "x"}, {"id": "", "preuve": "y"}]}"#)
        #expect(r.constats == [Constat(id: "budget", preuve: "3 000 €")])
    }

    @Test func unGenreInconnuDevientUneQuestion() throws {
        #expect(try LectureConseil.lire(#"{"note": "Demande son budget", "genre": "conseil"}"#).note?.genre == .question)
        #expect(try LectureConseil.lire(#"{"note": "Demande son budget", "genre": "alerte"}"#).note?.genre == .rappel)
    }

    @Test func uneReponseIllisibleEstUneErreur() {
        #expect(throws: ErreurConseil.self) { try LectureConseil.lire("Je ne sais pas.") }
        #expect(throws: ErreurConseil.self) { try LectureConseil.lire("{note: budget}") }
    }
}

@Suite struct ClientClaudeTests {
    let paroles: [Parole] = (0..<45).map { (i: Int) -> Parole in
        let debut = Double(i) * 4
        if i % 2 == 0 { return toi(debut, debut + 3, "Phrase \(i) de moi.") }
        return eux(debut, debut + 3, "Phrase \(i) d'en face.")
    }

    @Test func laTranscriptionEstCoupeeEnUnDebutStableEtUneFin() {
        let m = Consignes.message(demande(paroles))
        #expect(m.stable.split(separator: "\n").count == 40)
        #expect(m.recent.contains("Phrase 44 de moi."))
        #expect(m.recent.contains("Temps écoulé : 1:35. Reste : 8:25."))
        #expect(m.recent.contains("- Demande son budget"))
        // Le début ne change pas quand une phrase s'ajoute : c'est ce qui permet le cache.
        let suivant = Consignes.message(demande(paroles + [eux(200, 203, "Une de plus.")]))
        #expect(suivant.stable == m.stable)
        #expect(Consignes.message(demande([])).stable.isEmpty)
    }

    @Test func leCorpsDeLaRequeteSuitLaDocumentation() throws {
        let corps = ClientClaude.corpsDirect(demande(paroles, question: "combien de commandes ?"), modele: "claude-sonnet-5-6", effort: "low")
        #expect(corps["model"] as? String == "claude-sonnet-5-6")
        let sortie = try #require(corps["output_config"] as? [String: Any])
        #expect(sortie["effort"] as? String == "low")
        let format = try #require(sortie["format"] as? [String: Any])
        #expect(format["type"] as? String == "json_schema")
        let systeme: [[String: Any]] = try #require(corps["system"] as? [[String: Any]])
        let premierBloc: [String: Any] = try #require(systeme.first)
        let texteSysteme: String = (premierBloc["text"] as? String) ?? ""
        #expect(texteSysteme.contains("Objectifs (identifiant"))
        #expect(premierBloc["cache_control"] != nil)
        let messages: [[String: Any]] = try #require(corps["messages"] as? [[String: Any]])
        let premierMessage: [String: Any] = try #require(messages.first)
        let contenu: [[String: Any]] = try #require(premierMessage["content"] as? [[String: Any]])
        #expect(contenu.count == 2)
        #expect(contenu[0]["cache_control"] != nil)
        let question: String = (contenu[1]["text"] as? String) ?? ""
        #expect(question.contains("Antonin te demande : combien de commandes ?"))
        #expect(JSONSerialization.isValidJSONObject(corps))
    }

    @Test func uneDemandeAboutitAUneNote() async throws {
        let transport = FauxTransport(reponseAPI)
        let client = ClientClaude(modele: "claude-sonnet-5-6", cle: { "cle-de-test" }, transport: transport)
        let r = try await client.conseiller(demande(paroles))
        #expect(r.note?.texte == "Demande à quoi elle compare")
        #expect(r.note?.genre == .objection)
        #expect(r.constats.first?.id == "budget")

        let requete = try #require(transport.requetes.first)
        #expect(requete.url == ClientClaude.adresse)
        #expect(requete.httpMethod == "POST")
        #expect(requete.value(forHTTPHeaderField: "x-api-key") == "cle-de-test")
        #expect(requete.value(forHTTPHeaderField: "anthropic-version") == ClientClaude.version)
        // La clé voyage dans l'en-tête, jamais dans le corps.
        let corps = String(decoding: requete.httpBody ?? Data(), as: UTF8.self)
        #expect(!corps.contains("cle-de-test"))
    }

    @Test func sansCleRienNePart() async {
        let transport = FauxTransport(reponseAPI)
        let client = ClientClaude(modele: "claude-sonnet-5-6", cle: { nil }, transport: transport)
        await #expect(throws: ErreurConseil.sansCle) { try await client.conseiller(demande(paroles)) }
        #expect(transport.requetes.isEmpty)
    }

    @Test func lesErreursDeLAPISontDitesEnClair() async {
        let refus = FauxTransport(#"{"type": "error", "error": {"type": "authentication_error", "message": "invalid x-api-key"}}"#, code: 401)
        let client = ClientClaude(modele: "claude-sonnet-5-6", cle: { "cle-de-test" }, transport: refus)
        await #expect(throws: ErreurConseil.http(401, "invalid x-api-key")) { try await client.conseiller(demande(paroles)) }
        #expect(ErreurConseil.http(401, "invalid x-api-key").errorDescription == "clé API refusée")
        #expect(ErreurConseil.http(429, "").errorDescription == "limite de débit atteinte")
        #expect(ErreurConseil.http(529, "Overloaded").errorDescription == "erreur 529 de l'API (Overloaded)")
    }

    @Test func uneReponseSansTexteEstUneErreur() {
        let vide = Data(#"{"content": [{"type": "thinking", "thinking": "…"}], "stop_reason": "end_turn"}"#.utf8)
        #expect(throws: ErreurConseil.reponseIllisible("aucun texte, arrêt : end_turn")) { try ClientClaude.texte(vide, code: 200) }
        let coupee = Data(#"{"content": [{"type": "thinking", "thinking": "…"}], "stop_reason": "max_tokens"}"#.utf8)
        #expect(throws: ErreurConseil.reponseIllisible("réponse incomplète, arrêt : max_tokens")) { try ClientClaude.texte(coupee, code: 200) }
        #expect(throws: ErreurConseil.self) { try ClientClaude.texte(Data("pas du JSON".utf8), code: 200) }
    }

    @Test func uneReponseCoupeeNEstPasPriseEnEntier() {
        // Un compte rendu arrêté par la limite de longueur au milieu d'une phrase ne s'écrit pas comme complet.
        let coupee = Data(#"{"content": [{"type": "text", "text": "Résumé : pour le mail de suivi"}], "stop_reason": "max_tokens"}"#.utf8)
        #expect(throws: ErreurConseil.reponseIllisible("réponse incomplète, arrêt : max_tokens")) { try ClientClaude.texte(coupee, code: 200) }
        let refusee = Data(#"{"content": [{"type": "text", "text": "Je ne peux pas"}], "stop_reason": "refusal"}"#.utf8)
        #expect(throws: ErreurConseil.self) { try ClientClaude.texte(refusee, code: 200) }
        let entiere = Data(#"{"content": [{"type": "text", "text": "Tout est là."}], "stop_reason": "end_turn"}"#.utf8)
        #expect((try? ClientClaude.texte(entiere, code: 200)) == "Tout est là.")
    }

    @Test func leCompteRenduPasseParLaMemeAPI() async throws {
        let transport = FauxTransport(###"{"content": [{"type": "text", "text": "## Résumé\nUn appel."}]}"###)
        let client = ClientClaude(modele: "claude-opus-5-6", effort: "medium", cle: { "cle-de-test" }, transport: transport)
        let texte = try await client.rediger(consignes: Redaction.consignes, demande: "Transcription : …")
        #expect(texte == "## Résumé\nUn appel.")
        let corps = try #require(try JSONSerialization.jsonObject(with: transport.requetes[0].httpBody ?? Data()) as? [String: Any])
        #expect(corps["model"] as? String == "claude-opus-5-6")
        #expect(corps["system"] as? String == Redaction.consignes)
    }
}
