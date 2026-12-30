import Foundation

/// Une ligne ajoutée à `notes.md` par le conseiller (la session `/bristol`, ou le serveur) : une note, ou un objectif
/// qu'il coche avec la phrase qui le prouve.
///
/// Appel du 28/12 : les trois objectifs étaient atteints et dits, aucun n'a été coché (les indices de la fiche étaient
/// trop littéraux), et « ERREUR 500 sur tout le site » est passée comme une question parmi d'autres, après la fin de la
/// phrase d'Antonin. Le conseiller dit donc maintenant ce qu'il écrit :
///
///     Demande la date de démarrage            une question (le défaut)
///     [fait] Le site répond en 0,4 s          un fait vérifié
///     [chiffre] 3 000 € annoncés en mars      un chiffre
///     [rappel] Tu n'as pas parlé du contrat   un rappel
///     [alerte] Erreur 500 sur tout le site    passe tout de suite, même s'il parle
///     [objectif:depot] « c'est bon, ça marche »   coche l'objectif `depot`
public enum Soufflee: Sendable, Equatable {
    case note(Suggestion)
    case objectif(Constat)

    /// Les types qu'une note soufflée peut porter. Une objection n'en fait pas partie : l'app ne la laisse pas passer en entretien.
    public static let types: [GenreNote] = [.question, .fait, .chiffre, .rappel, .alerte]

    public static func lire(_ ligne: String) -> Soufflee? {
        let brut = ligne.trimmingCharacters(in: .whitespaces)
        guard !brut.isEmpty else { return nil }
        guard brut.hasPrefix("["), let fin = brut.firstIndex(of: "]") else {
            return .note(Suggestion(texte: brut, genre: .question, source: .externe))
        }
        let marque = Texte.simple(String(brut[brut.index(after: brut.startIndex)..<fin])).trimmingCharacters(in: .whitespaces)
        let reste = brut[brut.index(after: fin)...].trimmingCharacters(in: .whitespaces)
        if marque.hasPrefix("objectif:") {
            let id = String(marque.dropFirst("objectif:".count)).trimmingCharacters(in: .whitespaces)
            guard !id.isEmpty, !reste.isEmpty else { return nil }
            return .objectif(Constat(id: id, preuve: reste))
        }
        guard let genre = GenreNote(rawValue: marque), types.contains(genre), !reste.isEmpty else {
            // Des crochets qui ne sont pas une marque connue : la ligne entière est une note.
            return .note(Suggestion(texte: brut, genre: .question, source: .externe))
        }
        // Une alerte n'attend pas la fin de la phrase d'Antonin.
        return .note(Suggestion(texte: reste, genre: genre, source: .externe, urgente: genre == .alerte))
    }

    /// La ligne à écrire dans `notes.md`.
    public static func ligne(_ texte: String, genre: GenreNote) -> String {
        genre == .question ? texte : "[\(genre.rawValue)] \(texte)"
    }

    public static func ligne(objectif id: String, preuve: String) -> String { "[objectif:\(id)] \(preuve)" }
}
