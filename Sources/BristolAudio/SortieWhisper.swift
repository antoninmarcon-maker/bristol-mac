import Foundation
import BristolCoeur

/// Lit ce que `whisper-cli -oj` écrit : une liste de morceaux avec leurs instants.
///
/// Whisper sert ici de transcripteur de rechange et d'outil de banc. En direct, l'app utilise la
/// transcription d'Apple, qui rend le texte au fil de l'eau.
public enum SortieWhisper {
    struct Fichier: Decodable {
        struct Morceau: Decodable {
            struct Instants: Decodable {
                var from: Int
                var to: Int
            }
            var offsets: Instants
            var text: String
        }
        var transcription: [Morceau]
    }

    public static func lire(_ url: URL, voix: Voix) throws -> [Fragment] {
        guard let data = try? Data(contentsOf: url) else { throw FichierWAV.Erreur.illisible(url.lastPathComponent) }
        return try lire(data, voix: voix)
    }

    public static func lire(_ data: Data, voix: Voix) throws -> [Fragment] {
        guard let fichier = try? JSONDecoder().decode(Fichier.self, from: data) else {
            throw FichierWAV.Erreur.illisible("sortie de whisper inattendue")
        }
        return fichier.transcription.map {
            Fragment(
                voix: voix, debut: Double($0.offsets.from) / 1000, fin: Double($0.offsets.to) / 1000,
                texte: $0.text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }
}
