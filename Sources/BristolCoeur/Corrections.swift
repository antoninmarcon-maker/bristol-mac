import Foundation

/// Corriger après coup les objectifs d'un appel clos.
///
/// Appel du 28/12/2026 : le bilan annonçait 0 objectif sur 3 alors que la transcription en prouvait deux. Le journal
/// de l'appel n'est jamais réécrit : les corrections sont gardées à côté (`corrections.json`), et le bilan est
/// refait à partir du journal et d'elles. Retirer une correction rend le bilan d'origine.
public struct Correction: Codable, Sendable, Equatable {
    public var id: String
    /// La phrase de l'appel qui prouve l'objectif. `nil` : coché sans phrase, après l'appel.
    public var preuve: String?
    /// L'instant de cette phrase, en secondes depuis le début de l'appel.
    public var a: Double?

    public init(id: String, preuve: String? = nil, a: Double? = nil) {
        self.id = id
        self.preuve = preuve
        self.a = a
    }
}

public enum Corrections {
    public static let fichier = "corrections.json"

    public enum Erreur: Error, Equatable {
        case objectifInconnu(String, connus: [String])
        case appelEnCours
    }

    public static func lire(_ dossier: URL) -> [Correction] {
        guard let data = try? Data(contentsOf: dossier.appendingPathComponent(fichier)) else { return [] }
        return (try? JSONDecoder().decode([Correction].self, from: data)) ?? []
    }

    /// Ajoute une correction (elle remplace celle du même objectif), ou la retire, puis refait le bilan.
    @discardableResult
    public static func corriger(_ dossier: URL, _ correction: Correction, retirer: Bool = false) throws -> Seance {
        let lue = try Journal.lire(dossier.appendingPathComponent("journal.jsonl"))
        guard lue.evenements.contains(where: { $0.e == .commande(.fin) }) else { throw Erreur.appelEnCours }
        let connus = lue.entete.preparation.objectifs.map(\.id)
        guard connus.contains(correction.id) else { throw Erreur.objectifInconnu(correction.id, connus: connus) }
        garderLOriginal(dossier)
        var toutes = lire(dossier).filter { $0.id != correction.id }
        if !retirer { toutes.append(correction) }
        let url = dossier.appendingPathComponent(fichier)
        if toutes.isEmpty {
            try? FileManager.default.removeItem(at: url)
        } else {
            let encodeur = JSONEncoder()
            encodeur.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            try encodeur.encode(toutes).write(to: url, options: .atomic)
        }
        return try refaire(dossier)
    }

    public static let original = "bilan-avant-correction"

    /// À la première correction, le bilan tel que l'appel l'avait écrit est mis de côté dans le dossier.
    static func garderLOriginal(_ dossier: URL) {
        let fm = FileManager.default
        let abri = dossier.appendingPathComponent(original)
        guard !fm.fileExists(atPath: abri.path), (try? fm.createDirectory(at: abri, withIntermediateDirectories: true)) != nil else { return }
        for nom in ["bilan.md", "bilan.json", "seance.json", Carte.fichier] {
            try? fm.copyItem(at: dossier.appendingPathComponent(nom), to: abri.appendingPathComponent(nom))
        }
    }

    /// La séance de ce dossier, rebâtie depuis son journal, corrections appliquées.
    public static func seance(_ dossier: URL) throws -> (seance: Seance, debut: Date) {
        let lue = try Journal.lire(dossier.appendingPathComponent("journal.jsonl"))
        var s = Seance.rebatir(
            lue.entete.preparation, reglages: lue.entete.reglages ?? Reglages(), conseillerPresent: lue.entete.conseillerPresent ?? false,
            evenements: lue.evenements)
        for c in lire(dossier) { s.corriger(c) }
        return (s, lue.entete.debut)
    }

    /// Réécrit `bilan.md`, `bilan.json` et le compte des objectifs de `seance.json`. Ni le journal, ni la
    /// transcription, ni le compte rendu rédigé ne sont touchés.
    @discardableResult
    public static func refaire(_ dossier: URL) throws -> Seance {
        let (s, debut) = try seance(dossier)
        try Data(Bilan.rediger(s, date: debut).utf8).write(to: dossier.appendingPathComponent("bilan.md"), options: .atomic)
        if let data = BilanChiffre(s).json() { try data.write(to: dossier.appendingPathComponent("bilan.json"), options: .atomic) }
        let fiche = dossier.appendingPathComponent("seance.json")
        if let data = try? Data(contentsOf: fiche), var passee = try? Journal.decodeur.decode(Magasin.Passee.self, from: data) {
            passee.objectifsAtteints = s.objectifs.atteints.count
            if let neuve = try? Journal.encodeur.encode(passee) { try neuve.write(to: fiche, options: .atomic) }
        }
        return s
    }
}
