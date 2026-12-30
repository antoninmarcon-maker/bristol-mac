import Foundation

/// Retire les noms de l'autre d'un texte montré à d'autres (la carte de fin d'appel).
///
/// Les noms viennent de la fiche : « Hugo Martin, gérant de Vitalab » donne « Hugo Martin », « Hugo », « Martin » et
/// « Vitalab ». Une personne devient « l'autre », une entreprise « l'entreprise », avec le français qui va autour :
/// « le budget d'Hugo » devient « le budget de l'autre ».
///
/// Un nom n'est reconnu qu'avec sa majuscule (ou tout en majuscules) : « une réponse claire » ne change pas quand
/// l'autre s'appelle Claire. Un nom qui n'est pas sur la fiche ne peut pas être retiré : l'app ne le connaît pas.
public struct Anonymat: Sendable {
    public struct Nom: Sendable, Equatable {
        public var texte: String
        public var entreprise: Bool
    }

    /// Les noms à retirer, du plus long au plus court.
    public let noms: [Nom]

    /// Ce qui ouvre une entreprise ou un métier après le nom de la personne.
    private static let charnieres: Set<String> = ["de", "du", "des", "d", "chez", "pour", "a", "au", "dirige", "gere"]
    /// Des mots à majuscule qui ne nomment personne.
    private static let communs: Set<String> = [
        "rh", "drh", "pdg", "ceo", "cto", "dg", "daf", "dsi", "sarl", "sas", "sa", "eurl", "france", "paris", "recruteur", "recruteuse",
        "fondateur", "fondatrice", "associe", "associee", "chef", "cheffe", "president", "presidente", "expert", "experte", "acheteur",
        "acheteuse", "m", "et", "talent", "acquisition", "manager",
    ]

    public init(interlocuteur: String) {
        var trouves: [Nom] = []
        func retenir(_ mots: [String], entreprise: Bool) {
            guard !mots.isEmpty else { return }
            if mots.count > 1 { trouves.append(Nom(texte: mots.joined(separator: " "), entreprise: entreprise)) }
            // Un mot isolé d'une entreprise (« Atelier », « Boulangerie ») est souvent un nom commun : on garde l'ensemble.
            if !entreprise || mots.count == 1 { trouves += mots.map { Nom(texte: $0, entreprise: entreprise) } }
        }
        var apresCharniere = false
        for (rang, segment) in interlocuteur.split(whereSeparator: { ",;(/–—|:\n".contains($0) }).enumerated() {
            apresCharniere = rang > 0
            var suite: [String] = []
            // L'apostrophe sépare : « d'Acme » donne « d » puis « Acme ».
            for brut in segment.split(whereSeparator: { " '’.)\"«»\u{00A0}".contains($0) }) {
                let mot = String(brut)
                let simple = Texte.simple(mot)
                let nomme = mot.count >= 2 && (mot.first?.isUppercase ?? false)
                    && !Depliee.pasUnPrenom.contains(simple) && !Self.communs.contains(simple)
                if nomme { suite.append(mot); continue }
                retenir(suite, entreprise: apresCharniere)
                suite = []
                if Self.charnieres.contains(simple) { apresCharniere = true }
            }
            retenir(suite, entreprise: apresCharniere)
        }
        var vus: Set<String> = []
        noms = trouves.filter { vus.insert($0.texte).inserted }.sorted { ($0.texte.count, $1.texte) > ($1.texte.count, $0.texte) }
    }

    public func retirer(_ s: String) -> String {
        noms.reduce(s) { texte, nom in
            [nom.texte, nom.texte.uppercased()].reduce(texte) { Self.remplacer(nom, ecrit: $1, dans: $0) }
        }
    }

    private static func remplacer(_ nom: Nom, ecrit: String, dans s: String) -> String {
        let titre = "(?:(?:M\\.|Mr|Mme|Mlle|Monsieur|Madame|Mademoiselle|Dr|Docteur|Me|Maître) )?"
        let motif = "(?<![\\p{L}\\p{N}])(?:([dDqQ]u?)['’])?" + titre + NSRegularExpression.escapedPattern(for: ecrit) + "(?![\\p{L}\\p{N}])"
        guard let regle = try? NSRegularExpression(pattern: motif) else { return s }
        let remplacant = nom.entreprise ? "l'entreprise" : "l'autre"
        var sortie = s
        for m in regle.matches(in: s, range: NSRange(s.startIndex..., in: s)).reversed() {
            guard let plage = Range(m.range, in: sortie) else { continue }
            var mot = remplacant
            if let elision = Range(m.range(at: 1), in: sortie) {
                mot = (sortie[elision].lowercased() == "d" ? "de " : "que ") + remplacant
            }
            let avant = sortie[..<plage.lowerBound].last { !" «\u{00A0}".contains($0) }
            if avant == nil || ".!?".contains(avant!) { mot = mot.prefix(1).uppercased() + mot.dropFirst() }
            sortie.replaceSubrange(plage, with: mot)
        }
        return sortie
    }
}
