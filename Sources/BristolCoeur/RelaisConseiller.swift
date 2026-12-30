import Foundation

/// Ce que le Mac et le conseiller du serveur se disent, ligne par ligne, sur une seule connexion ouverte par le Mac.
///
/// Du Mac vers le serveur : une ligne d'en-tête (la fiche de l'appel), puis chaque phrase transcrite, telle
/// qu'elle est écrite dans `agent-feed.md`. Du serveur vers le Mac : `pret` une fois, puis une note par ligne,
/// dans le format que `Soufflee` sait lire. Le son ne passe jamais par ici : seulement du texte.
public enum RelaisConseiller {
    /// La ligne que le serveur écrit quand il a reçu l'en-tête et que le conseiller démarre.
    public static let pret = "BRISTOL-PRET"
    /// Ce que le serveur écrit sur sa sortie d'erreur, une fois, quand un passage du modèle échoue.
    public static let panne = "un passage du modèle a échoué"
    /// La commande lancée sur le serveur.
    public static let commande = ".local/bin/bristol-conseiller"
    /// La note écrite une fois quand le serveur ne répond pas.
    public static let absent = "[rappel] Conseiller du serveur absent : /bristol sur le Mac."

    private struct Entete: Encodable {
        var bristol = 1
        var entretien: Bool
        var fiche: Preparation
        var notes: [String]
    }

    /// La première ligne envoyée : la fiche, sur une seule ligne.
    /// - Parameter notes: ce que le serveur a déjà soufflé pendant cet appel. Après une coupure, il repart de là
    ///   au lieu de redire la même chose.
    public static func entete(_ fiche: Preparation, notes: [String] = []) -> String {
        let codeur = JSONEncoder()
        codeur.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let entete = Entete(entretien: fiche.type == .entretien, fiche: fiche, notes: Array(notes.suffix(40)))
        let data = (try? codeur.encode(entete)) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\n", with: " ")
    }

    /// En entretien, rien n'est lu de l'autre : seules les phrases d'Antonin quittent le Mac.
    public static func aEnvoyer(_ ligne: String, entretien: Bool) -> Bool {
        let nette = ligne.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nette.isEmpty else { return false }
        guard entretien else { return true }
        // L'étiquette est lue au début de la ligne : une phrase de l'autre qui citerait « ] Toi: » ne passe pas.
        guard nette.hasPrefix("["), let fin = nette.firstIndex(of: "]") else { return false }
        let heure = nette[nette.index(after: nette.startIndex)..<fin]
        guard !heure.isEmpty, heure.allSatisfy({ $0.isNumber || $0 == ":" }) else { return false }
        return nette[nette.index(after: fin)...].hasPrefix(" \(Voix.toi.etiquette): ")
    }

    /// Une ligne reçue du serveur, prête à être écrite dans `notes.md`. `nil` : rien à écrire.
    public static func note(_ ligne: String) -> String? {
        let nette = ligne.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nette.isEmpty, nette != pret else { return nil }
        return String(nette.prefix(240))
    }

    /// Le nom du serveur tel qu'Antonin l'écrit dans `reglages.json` (`"conseillerServeur": "mon-serveur"`).
    /// Il part en argument de `ssh` : rien d'autre qu'un nom de machine n'est accepté.
    public static func hote(_ brut: String?) -> String? {
        guard let nom = brut?.trimmingCharacters(in: .whitespacesAndNewlines), !nom.isEmpty, nom.count <= 120 else { return nil }
        let permis = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-_@")
        guard nom.unicodeScalars.allSatisfy(permis.contains), !nom.hasPrefix("-") else { return nil }
        return nom
    }

    /// Découpe en lignes ce qui arrive par morceaux : une ligne n'est rendue qu'une fois terminée.
    public struct Lignes: Sendable {
        private var reste = Data()
        public init() {}

        public mutating func ajouter(_ morceau: Data) -> [String] {
            reste.append(morceau)
            var lignes: [String] = []
            while let fin = reste.firstIndex(of: 0x0A) {
                lignes.append(String(decoding: reste[reste.startIndex..<fin], as: UTF8.self))
                reste = Data(reste[reste.index(after: fin)...])
            }
            return lignes
        }
    }
}
