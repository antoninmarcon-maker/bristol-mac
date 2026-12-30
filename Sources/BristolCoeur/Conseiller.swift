import Foundation

/// Celui qui lit l'appel et propose, parfois, une note. Le moteur décide quand l'interroger et quand montrer sa note.
public protocol Conseiller: Sendable {
    /// Le nom affiché dans le journal : « claude-sonnet-5-6 », « rejeu », …
    var nom: String { get }
    func conseiller(_ demande: DemandeConseil) async throws -> ReponseConseil
}

/// Celui qui rédige le compte rendu à la fin de l'appel.
public protocol Redacteur: Sendable {
    var nom: String { get }
    func rediger(consignes: String, demande: String) async throws -> String
}

public enum ErreurConseil: Error, LocalizedError, Equatable {
    case sansCle
    case http(Int, String)
    case reponseIllisible(String)
    case reseau(String)

    public var errorDescription: String? {
        switch self {
        case .sansCle: return "aucune clé API"
        case .http(401, _), .http(403, _): return "clé API refusée"
        case .http(429, _): return "limite de débit atteinte"
        case .http(let code, let message): return "erreur \(code) de l'API" + (message.isEmpty ? "" : " (\(message))")
        case .reponseIllisible(let pourquoi): return "réponse illisible (\(pourquoi))"
        case .reseau(let pourquoi): return "réseau : \(pourquoi)"
        }
    }
}

// MARK: Consignes

/// Ce qu'on dit au modèle pendant l'appel. Le texte est stable d'une demande à l'autre pour profiter du cache.
public enum Consignes {
    /// Les consignes d'un appel. En entretien, relever une objection de l'autre serait déjà le juger : ce genre de note
    /// n'est ni demandé, ni permis par le schéma, et `Seance` le refuse s'il arrive quand même.
    public static func direct(pour type: TypeAppel) -> String {
        guard type == .entretien else { return direct }
        return direct
            .replacingOccurrences(of: "question|objection|fait", with: "question|fait")
            .replacingOccurrences(of: "une objection et comment y répondre, un chiffre", with: "un chiffre")
            + "\n\nCet appel est un entretien. Ne relève aucune réticence ni aucun signe d'intérêt chez l'interlocuteur, "
            + "et n'en déduis rien. Tes notes portent sur ce qu'Antonin peut demander ou préciser."
    }

    static let direct = """
        Tu aides Antonin pendant un appel professionnel en direct. Ta note apparaît dans l'encoche de son Mac : \
        il la lit d'un coup d'œil pendant qu'il écoute, sans pouvoir te répondre.
        Tu reçois la transcription au fil de l'eau. « Toi » est Antonin, « Eux » est son interlocuteur. \
        Elle vient d'une reconnaissance vocale : un mot peut être déformé, ne t'y arrête pas.

        Tu réponds par un objet JSON, rien d'autre :
        {"note": "…", "genre": "question|objection|fait|chiffre|rappel", "sujet": "…", "objectifs": [{"id": "…", "preuve": "…"}]}

        La note
        - Le plus souvent, il ne faut pas de note : réponds "note": "". Une note inutile le distrait, une note absente ne coûte rien.
        - Écris-en une seulement si elle change ce qu'il va dire dans les dix secondes : la prochaine question à poser, \
        une objection et comment y répondre, un chiffre qui ne colle pas avec un autre chiffre de l'appel ou de la fiche, \
        un fait à vérifier avant de s'engager.
        - 60 caractères au plus. En français, au tutoiement, à l'impératif ou en question directe. Pas de guillemets.
        - Jamais une note déjà montrée, même reformulée. Jamais de correction d'un mot qu'il vient de dire. \
        Jamais de commentaire sur un moment déjà passé.
        - Si un objectif de la fiche n'est pas atteint et que le moment s'y prête, la note sert cet objectif et "sujet" est son identifiant.
        - Sinon "sujet" nomme le point en deux ou trois mots, pour ne pas y revenir.
        - Tu n'as pas accès au web. Un fait dont tu n'es pas sûr s'écrit « À vérifier : … ».
        - Tu ne dis rien de l'humeur, du ton ou de l'émotion de l'interlocuteur. Tu t'en tiens à ce qui est dit.

        Les objectifs
        - "objectifs" liste ceux qui sont atteints et ne l'étaient pas encore, avec dans "preuve" la phrase de la transcription \
        qui le montre, recopiée telle quelle.
        - Un objectif est atteint quand l'information est obtenue ou l'accord donné, pas quand la question est posée.

        Si Antonin te pose une question, la note y répond, en 60 caractères.
        """

    /// Le schéma de la réponse, pour les sorties structurées de l'API.
    public static func schema(pour type: TypeAppel) -> [String: Any] {
        let genres = ["question", "objection", "fait", "chiffre", "rappel"].filter { type != .entretien || $0 != "objection" }
        return [
            "type": "object",
            "properties": [
                "note": ["type": "string"],
                "genre": ["type": "string", "enum": genres] as [String: Any],
                "sujet": ["type": "string"],
                "objectifs": [
                    "type": "array",
                    "items": [
                        "type": "object",
                        "properties": ["id": ["type": "string"], "preuve": ["type": "string"]],
                        "required": ["id", "preuve"],
                        "additionalProperties": false,
                    ] as [String: Any],
                ] as [String: Any],
            ] as [String: Any],
            "required": ["note", "genre", "sujet", "objectifs"],
            "additionalProperties": false,
        ]
    }

    /// La fiche de l'appel, ajoutée aux consignes. Elle ne change pas pendant l'appel.
    public static func fiche(_ p: Preparation) -> String {
        var l = ["La fiche de cet appel", "Titre : \(p.titre)"]
        if !p.interlocuteur.isEmpty { l.append("Interlocuteur : \(p.interlocuteur)") }
        l.append("Type : \(p.type.rawValue)")
        if p.dureePrevue > 0 { l.append("Durée prévue : \(Texte.dureeParlee(p.dureePrevue))") }
        if p.objectifs.isEmpty {
            l.append("Objectifs : aucun n'est fixé.")
        } else {
            l.append("Objectifs (identifiant : ce qu'il veut obtenir) :")
            for o in p.objectifs { l.append("- \(o.id) : \(o.texte) (\(o.rappel))") }
        }
        if !p.contexte.isEmpty {
            l.append("Ce qu'Antonin sait déjà :")
            l.append(p.contexte)
        }
        return l.joined(separator: "\n")
    }

    /// La transcription coupée en deux : un début qui ne bouge plus (mis en cache), et la fin avec l'état du moment.
    /// Le début grandit par paquets de `paquet` phrases, pour rester identique d'une demande à la suivante.
    public static func message(_ d: DemandeConseil, paquet: Int = 20) -> (stable: String, recent: String) {
        let lignes = d.paroles.map { "[\(Texte.duree($0.debut))] \($0.voix.etiquette): \($0.texte)" }
        let coupe = max(0, (lignes.count - 1) / paquet * paquet)
        let stable = lignes.prefix(coupe).joined(separator: "\n")
        var fin = Array(lignes.suffix(lignes.count - coupe))
        fin.append("")
        var etat = "Temps écoulé : \(Texte.duree(d.t))."
        if d.preparation.dureePrevue > 0 { etat += " Reste : \(Texte.duree(max(0, d.preparation.dureePrevue - d.t)))." }
        fin.append(etat)
        fin.append("Objectifs déjà atteints : " + (d.atteints.isEmpty ? "aucun." : d.atteints.joined(separator: ", ") + "."))
        if d.dejaDit.isEmpty {
            fin.append("Notes déjà montrées : aucune.")
        } else {
            fin.append("Notes déjà montrées :")
            fin += d.dejaDit.suffix(12).map { "- \($0)" }
        }
        if let q = d.question, !q.isEmpty { fin.append("Antonin te demande : \(q)") }
        return (stable, fin.joined(separator: "\n"))
    }
}

// MARK: Lecture de la réponse

public enum LectureConseil {
    private struct Brute: Decodable {
        struct C: Decodable { var id: String?; var preuve: String? }
        var note: String?
        var genre: String?
        var sujet: String?
        var objectifs: [C]?
    }

    static let absences: Set<String> = ["", "aucune", "aucun", "rien", "null", "none", "-", "…", "..."]

    /// Lit la réponse du modèle. Tolère du texte autour de l'objet JSON et des champs manquants.
    public static func lire(_ texte: String) throws -> ReponseConseil {
        guard let debut = texte.firstIndex(of: "{"), let fin = texte.lastIndex(of: "}"), debut < fin else {
            throw ErreurConseil.reponseIllisible("pas d'objet JSON")
        }
        guard let brute = try? JSONDecoder().decode(Brute.self, from: Data(texte[debut...fin].utf8)) else {
            throw ErreurConseil.reponseIllisible("JSON invalide")
        }
        let constats = (brute.objectifs ?? []).compactMap { c -> Constat? in
            guard let id = c.id, let preuve = c.preuve, !id.isEmpty, !preuve.isEmpty else { return nil }
            return Constat(id: id, preuve: preuve)
        }
        let note = (brute.note ?? "").trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"«»")))
        guard !absences.contains(Texte.simple(note)) else { return ReponseConseil(note: nil, constats: constats) }
        let lu = GenreNote(rawValue: Texte.simple(brute.genre ?? "")) ?? .question
        let sujet = (brute.sujet ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let suggestion = Suggestion(texte: note, genre: lu == .alerte ? .rappel : GenreNote.duConseiller.contains(lu) ? lu : .question, sujet: sujet, source: .conseiller)
        return ReponseConseil(note: suggestion, constats: constats)
    }
}

// MARK: API Claude

/// Ce qui envoie une requête HTTP. Remplacé par un faux dans les tests.
public protocol Transport: Sendable {
    func envoyer(_ requete: URLRequest) async throws -> (Data, Int)
}

public struct TransportReseau: Transport {
    public init() {}

    public func envoyer(_ requete: URLRequest) async throws -> (Data, Int) {
        do {
            let (data, reponse) = try await URLSession.shared.data(for: requete)
            return (data, (reponse as? HTTPURLResponse)?.statusCode ?? 0)
        } catch {
            throw ErreurConseil.reseau(error.localizedDescription)
        }
    }
}

/// L'API Messages de Claude, appelée directement. Une demande pendant l'appel coûte une requête courte,
/// pas une session Claude Code entière relancée à chaque phrase.
public struct ClientClaude: Conseiller, Redacteur {
    public static let adresse = URL(string: "https://api.anthropic.com/v1/messages")!
    public static let version = "2026-10-21"

    public let modele: String
    /// « low », « medium », … Voir la page « Effort » de la documentation.
    public let effort: String
    public let delai: TimeInterval
    private let cle: @Sendable () -> String?
    private let transport: any Transport

    public var nom: String { modele }

    public init(
        modele: String, effort: String = "low", delai: TimeInterval = 10,
        cle: @escaping @Sendable () -> String? = { CleAPI.lire() }, transport: any Transport = TransportReseau()
    ) {
        self.modele = modele; self.effort = effort; self.delai = delai; self.cle = cle; self.transport = transport
    }

    public func conseiller(_ demande: DemandeConseil) async throws -> ReponseConseil {
        let texte = try await envoyer(Self.corpsDirect(demande, modele: modele, effort: effort))
        return try LectureConseil.lire(texte)
    }

    public func rediger(consignes: String, demande: String) async throws -> String {
        let messages: [[String: Any]] = [["role": "user", "content": demande]]
        let sortie: [String: Any] = ["effort": effort]
        let corps: [String: Any] = [
            "model": modele, "max_tokens": 16000, "system": consignes, "messages": messages, "output_config": sortie,
        ]
        return try await envoyer(corps)
    }

    /// Le corps de la requête pendant l'appel : consignes et fiche en cache, transcription en deux blocs.
    static func corpsDirect(_ d: DemandeConseil, modele: String, effort: String) -> [String: Any] {
        let cache: [String: Any] = ["type": "ephemeral"]
        let m = Consignes.message(d)
        var contenu: [[String: Any]] = []
        if !m.stable.isEmpty { contenu.append(["type": "text", "text": m.stable, "cache_control": cache]) }
        contenu.append(["type": "text", "text": m.recent])
        let systeme: [[String: Any]] = [
            ["type": "text", "text": Consignes.direct(pour: d.preparation.type) + "\n\n" + Consignes.fiche(d.preparation), "cache_control": cache]
        ]
        let messages: [[String: Any]] = [["role": "user", "content": contenu]]
        let format: [String: Any] = ["type": "json_schema", "schema": Consignes.schema(pour: d.preparation.type)]
        let sortie: [String: Any] = ["effort": effort, "format": format]
        // La réflexion du modèle compte dans max_tokens : on laisse de la marge au-delà de la note.
        return ["model": modele, "max_tokens": 1500, "system": systeme, "messages": messages, "output_config": sortie]
    }

    private func envoyer(_ corps: [String: Any]) async throws -> String {
        guard let cle = cle(), !cle.isEmpty else { throw ErreurConseil.sansCle }
        var requete = URLRequest(url: Self.adresse, timeoutInterval: delai)
        requete.httpMethod = "POST"
        requete.setValue("application/json", forHTTPHeaderField: "content-type")
        requete.setValue(Self.version, forHTTPHeaderField: "anthropic-version")
        requete.setValue(cle, forHTTPHeaderField: "x-api-key")
        requete.httpBody = try JSONSerialization.data(withJSONObject: corps)
        let (data, code) = try await transport.envoyer(requete)
        return try Self.texte(data, code: code)
    }

    /// Sort le texte de la réponse de l'API, ou l'erreur qu'elle décrit. Ne recopie jamais la clé.
    static func texte(_ data: Data, code: Int) throws -> String {
        let objet = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard (200..<300).contains(code) else {
            let message = ((objet?["error"] as? [String: Any])?["message"] as? String) ?? ""
            throw ErreurConseil.http(code, Texte.couper(message, a: 120))
        }
        // Une réponse arrêtée avant sa fin (limite de longueur, refus) n'est pas une réponse : un compte rendu coupé
        // au milieu d'une phrase ne doit pas être écrit comme s'il était complet.
        let arret = objet?["stop_reason"] as? String
        if let arret, arret != "end_turn", arret != "stop_sequence" {
            throw ErreurConseil.reponseIllisible("réponse incomplète, arrêt : \(arret)")
        }
        guard let blocs = objet?["content"] as? [[String: Any]] else { throw ErreurConseil.reponseIllisible("pas de contenu") }
        let textes: [String] = blocs.compactMap { bloc in
            guard (bloc["type"] as? String) == "text" else { return nil }
            return bloc["text"] as? String
        }
        guard let texte = textes.last, !texte.isEmpty else {
            throw ErreurConseil.reponseIllisible("aucun texte, arrêt : \(arret ?? "inconnu")")
        }
        return texte
    }
}

/// Où l'app trouve la clé API. Elle n'est jamais écrite dans un fichier du projet ni dans un journal.
public enum CleAPI {
    public static let service = "bristol-cle-api"

    /// D'abord la variable d'environnement, puis le trousseau du Mac.
    public static func lire() -> String? {
        if let v = ProcessInfo.processInfo.environment["ANTHROPIC_API_KEY"], !v.isEmpty { return v }
        return trousseau()
    }

    public static var presente: Bool { lire() != nil }

    /// Lit le trousseau avec l'outil du système. Pour y mettre la clé, voir le README.
    static func trousseau() -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        p.arguments = ["find-generic-password", "-s", service, "-w"]
        let sortie = Pipe()
        p.standardOutput = sortie
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let data = sortie.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { return nil }
        let cle = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return cle.isEmpty ? nil : cle
    }
}
