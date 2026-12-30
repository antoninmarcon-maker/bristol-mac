import Foundation

/// Petits outils sur le texte français : comparer sans accents, compter les mots, couper proprement.
public enum Texte {
    private static let francais = Locale(identifier: "fr_FR")

    /// Minuscules, sans accents, apostrophes et espaces unifiés. Pour comparer, jamais pour afficher.
    public static func simple(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: francais)
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\u{202F}", with: " ")
    }

    /// Les mots d'une phrase (la ponctuation isolée ne compte pas).
    public static func mots(_ s: String) -> [String] {
        s.split { $0.isWhitespace }
            .filter { $0.contains { $0.isLetter || $0.isNumber } }
            .map(String.init)
    }

    /// Les mots qui portent du sens, simplifiés : sert à reconnaître deux phrases qui disent la même chose.
    public static func motsCles(_ s: String) -> Set<String> {
        let vides: Set<String> = [
            "le", "la", "les", "un", "une", "des", "de", "du", "et", "ou", "a", "au", "aux", "en", "est", "ce", "ca",
            "que", "qui", "il", "elle", "on", "je", "tu", "te", "lui", "se", "son", "sa", "ses", "ton", "ta", "tes",
            "pour", "pas", "ne", "sur", "dans", "avec", "plus", "par", "vous", "nous", "y", "d", "l", "c", "s", "n", "j", "qu",
        ]
        let separateurs = CharacterSet.alphanumerics.inverted
        return Set(simple(s).components(separatedBy: separateurs).filter { $0.count > 1 && !vides.contains($0) })
    }

    /// Part de mots communs entre deux phrases, de 0 (rien) à 1 (mêmes mots). Mesurée sur la plus courte.
    public static func ressemblance(_ a: String, _ b: String) -> Double {
        let x = motsCles(a), y = motsCles(b)
        guard !x.isEmpty, !y.isEmpty else { return 0 }
        return Double(x.intersection(y).count) / Double(min(x.count, y.count))
    }

    /// Le premier indice présent dans la phrase, comparé sans accents ni majuscules.
    public static func contient(_ s: String, _ indices: [String]) -> String? {
        let t = simple(s)
        return indices.first { !$0.isEmpty && t.contains(simple($0)) }
    }

    /// Une clé courte et stable tirée d'un texte : « Budget de l'année » donne « budget-de-l-annee ».
    public static func cle(_ s: String) -> String {
        let brut = simple(s).map { $0.isLetter || $0.isNumber ? $0 : "-" }
        let propre = String(brut).split(separator: "-").joined(separator: "-")
        return propre.isEmpty ? "sans-nom" : String(propre.prefix(40))
    }

    /// Coupe à `limite` caractères sans casser un mot, avec des points de suspension si on a coupé.
    public static func couper(_ s: String, a limite: Int) -> String {
        let propre = s.split { $0.isWhitespace }.joined(separator: " ")
        guard propre.count > limite, limite > 1 else { return propre }
        let tete = propre.prefix(limite - 1)
        let coupe = tete.lastIndex(of: " ").map { tete[..<$0] } ?? tete
        let net = coupe.reversed().drop { ",;:.-–— ".contains($0) }.reversed()
        return String(net) + "…"
    }

    /// Un extrait de `limite` caractères au plus qui garde `mot` et ce qui le suit : c'est là qu'est le chiffre ou
    /// la date qu'on vient relire. Coupé aux mots, avec des points de suspension du côté coupé. Sans `mot`, ou
    /// s'il n'est pas dans la phrase, c'est le début qui est gardé.
    public static func extrait(_ s: String, autour mot: String?, limite: Int) -> String {
        let propre = s.split { $0.isWhitespace }.joined(separator: " ")
        guard propre.count > limite, limite > 8 else { return couper(propre, a: limite) }
        // On cherche dans une copie où apostrophes et espaces sont unifiés, caractère pour caractère : la fiche
        // peut écrire « d'ici l'été » et la transcription « d’ici l’été », les positions restent les mêmes.
        let cherchable = uni(propre)
        guard let mot, !mot.isEmpty,
            let plage = cherchable.range(of: uni(mot), options: [.caseInsensitive, .diacriticInsensitive], locale: francais)
        else { return couper(propre, a: limite) }

        let lettres = Array(propre)
        let debutDuMot = cherchable.distance(from: cherchable.startIndex, to: plage.lowerBound)
        guard debutDuMot > 0 else { return couper(propre, a: limite) }
        // « … » et son espace prennent deux caractères en tête.
        let place = limite - 2
        var debut = debutDuMot
        if lettres.count - debutDuMot <= place {
            // Tout ce qui suit le mot tient : on remonte aussi loin que la place le permet, jusqu'à un début de mot.
            debut = lettres.count - place
            while debut < debutDuMot, debut > 0, lettres[debut - 1] != " " { debut += 1 }
        }
        return "… " + couper(String(lettres[debut...]), a: place)
    }

    /// La même chaîne, caractère pour caractère, avec l'apostrophe droite et l'espace simple.
    private static func uni(_ s: String) -> String {
        String(s.map { $0 == "’" ? "'" : ($0 == "\u{00A0}" || $0 == "\u{202F}") ? " " : $0 })
    }

    /// « 3:07 » pour 187 secondes.
    public static func duree(_ secondes: Double) -> String {
        let s = Int(max(0, secondes).rounded(.down))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }

    /// « 2 min » ou « 45 s », pour une phrase.
    public static func dureeParlee(_ secondes: Double) -> String {
        let s = Int(max(0, secondes).rounded())
        return s >= 60 ? "\(Int((Double(s) / 60).rounded())) min" : "\(s) s"
    }

    /// « 45 s », « 4 min », « 1 min 17 s » : pour un fait compté, que l'arrondi à la minute rendrait faux.
    public static func dureePrecise(_ secondes: Double) -> String {
        let s = Int(max(0, secondes).rounded())
        if s < 60 { return "\(s) s" }
        return s % 60 == 0 ? "\(s / 60) min" : String(format: "%d min %02d s", s / 60, s % 60)
    }

    /// Vrai si la phrase est une question : point d'interrogation ou tournure interrogative en tête.
    public static func estQuestion(_ s: String) -> Bool {
        if s.contains("?") { return true }
        let t = simple(s).trimmingCharacters(in: .whitespaces)
        // « Comment vous dire, le devis ne passe pas » cherche ses mots, ne demande rien.
        if ["comment dire", "comment vous dire", "comment te dire"].contains(where: { t.hasPrefix($0) }) { return false }
        return ["est-ce que", "qu'est-ce", "combien", "comment", "pourquoi", "quand est-ce", "quel ", "quelle ", "quels ", "quelles "]
            .contains { t.hasPrefix($0) }
    }
}
