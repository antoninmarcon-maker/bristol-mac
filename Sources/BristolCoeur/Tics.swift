import Foundation

/// « Tics de langage » : les mots de remplissage d'Antonin, comptés dans SES phrases seulement.
///
/// Ce compteur reste simple, et il a des limites qu'il vaut mieux connaître :
/// - la transcription écrit rarement les « euh » : ils sont sous-comptés, parfois absents ;
/// - « en fait de » n'est pas compté, « voilà » ne l'est que seul en fin de proposition (« Et voilà. »), pas quand
///   il présente quelque chose (« Voilà comment je travaille ») : sans ponctuation dans la transcription, un
///   « voilà » final suivi d'une autre phrase passe donc inaperçu ;
/// - « genre » n'est pas compté quand c'est le nom (« ce genre de », « le genre ») ;
/// - « tu vois » et « vous voyez » ne sont pas comptés devant un nom (« vous voyez le tableur »), mais ils le sont
///   dans une vraie question (« Vous voyez ? ») ;
/// - « effectivement », « bref » ou « au final » sont comptés même quand ils sont dits à propos.
/// Le chiffre sert donc à voir une tendance d'un appel à l'autre, pas à compter au mot près.
public struct Tics: Codable, Sendable, Equatable {
    public struct Compte: Codable, Sendable, Equatable {
        public var mot: String
        public var nombre: Int
    }

    /// La liste par défaut. Elle se change dans `reglages.json`, clé `tics`.
    public static let liste = [
        "du coup", "euh", "en fait", "voilà", "genre", "en gros", "tu vois", "vous voyez", "bah", "ben", "effectivement",
        "hein", "bref", "au final",
    ]

    /// Les tics entendus, du plus fréquent au moins fréquent. Un mot jamais dit n'y est pas.
    public var detail: [Compte]
    public var total: Int
    /// Le temps de parole d'Antonin sur lequel on a compté, en minutes.
    public var minutesDeParole: Double

    public var plusFrequent: Compte? { detail.first }

    /// Tics par minute de parole d'Antonin. `nil` sous trente secondes de parole : le chiffre ne voudrait rien dire.
    public var parMinute: Double? {
        minutesDeParole >= 0.5 ? (Double(total) / minutesDeParole * 10).rounded() / 10 : nil
    }

    public init(_ paroles: [Parole], liste: [String] = Tics.liste) {
        var comptes: [String: Int] = [:]
        var secondes = 0.0
        for p in paroles where p.voix == .toi {
            secondes += max(0, p.fin - p.debut)
            for (mot, n) in Self.compter(p.texte, liste: liste) { comptes[mot, default: 0] += n }
        }
        // À égalité, l'ordre de la liste départage : le résultat ne dépend pas du hasard d'un dictionnaire.
        let rang = Dictionary(liste.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        detail = comptes.map { Compte(mot: $0.key, nombre: $0.value) }
            .sorted { ($1.nombre, rang[$0.mot] ?? 0) < ($0.nombre, rang[$1.mot] ?? 0) }
        total = comptes.values.reduce(0, +)
        minutesDeParole = secondes / 60
    }

    /// Ce qui suit « tu vois » quand c'est le verbe voir, pas le tic : « tu vois le problème ».
    static let devantUnNom: Set<String> = ["le", "la", "les", "l", "un", "une", "des", "cette", "ces", "mon", "ma", "mes", "votre", "vos", "notre", "nos"]
    /// Ce qui précède « genre » quand c'est le nom : « ce genre de chose ».
    static let devantGenre: Set<String> = ["ce", "le", "un", "du", "quel", "meme", "son", "mon", "ton", "tout", "bon", "mauvais", "de", "en", "autre"]

    /// Ce qui précède « en fait » quand c'est le verbe faire : « on en fait trois cents », « il en fait partie ».
    static let devantEnFait: Set<String> = ["on", "j", "je", "tu", "il", "elle", "ils", "elles", "nous", "vous", "n", "ne", "ca"]
    /// Ce qui précède « voilà » quand il montre quelqu'un ou quelque chose : « le voilà », « nous voilà ».
    static let devantVoila: Set<String> = ["le", "la", "les", "l", "me", "te", "nous", "vous"]
    /// Ce qui précède « en gros » quand il s'agit de commerce : « vous vendez en gros ? ».
    static let devantEnGros: Set<String> = [
        "vends", "vend", "vendez", "vendent", "vendre", "vente", "achete", "achetes", "achetez", "acheter", "achat", "commerce", "prix",
    ]
    /// Ce qui entoure « vous voyez » quand c'est le verbe : « comme vous voyez dans le devis », « si tu vois ce que… ».
    static let devantVoir: Set<String> = ["comme", "si", "quand", "que", "qu", "ce", "ou"]
    static let apresVoir: Set<String> = ["dans", "sur", "que", "ce", "comment", "ou", "si", "pourquoi", "quelqu"]

    /// « euh », « euuh », « heu », « euhhh » : le même son, écrit au gré de la transcription.
    static func hesitation(_ mot: String) -> Bool {
        guard let premier = mot.first, premier == "e" || premier == "h" else { return false }
        let lettres = mot.reduce(into: "") { if $0.last != $1 { $0.append($1) } }
        return lettres == "euh" || lettres == "heu" || lettres == "heuh"
    }

    /// Les tics d'une phrase. Les expressions les plus longues passent d'abord, et un mot ne compte qu'une fois.
    static func compter(_ texte: String, liste: [String]) -> [String: Int] {
        var mots = Lexique.mots(texte)
        for i in mots.indices where Self.hesitation(mots[i].simple) { mots[i].simple = "euh" }
        var pris = Set<Int>()
        var comptes: [String: Int] = [:]
        let motifs = liste.map { (mot: $0, motif: Lexique.motif($0)) }.filter { !$0.motif.isEmpty }
            .sorted { $0.motif.count > $1.motif.count }
        for (mot, motif) in motifs {
            for depart in Lexique.places(motif, dans: mots) {
                let fin = depart + motif.count - 1
                guard !(depart...fin).contains(where: pris.contains) else { continue }
                let avant = depart > 0 ? mots[depart - 1].simple : nil
                // Le mot d'avant dans la même proposition : « On, en fait, … » garde son tic.
                let colle = depart > 0 && !mots[depart - 1].ponctue ? mots[depart - 1].simple : nil
                // Ce qui suit dans la même proposition : rien si une ponctuation ferme l'expression.
                let apres = fin + 1 < mots.count && !mots[fin].ponctue ? mots[fin + 1].simple : nil
                switch Texte.simple(mot) {
                // « Le sujet du coup de fil. »
                case "du coup": if apres == "de" || apres == "d" { continue }
                case "en fait": if apres == "de" || colle.map(devantEnFait.contains) == true { continue }
                case "voila": if apres != nil || colle.map(devantVoila.contains) == true { continue }
                case "en gros": if apres == "ou" || colle.map(devantEnGros.contains) == true { continue }
                case "genre": if apres == "de" || avant.map(devantGenre.contains) == true { continue }
                case "tu vois", "vous voyez":
                    if let apres, devantUnNom.contains(apres) || apresVoir.contains(apres) { continue }
                    if colle.map(devantVoir.contains) == true { continue }
                default: break
                }
                pris.formUnion(depart...fin)
                comptes[mot, default: 0] += 1
            }
        }
        return comptes
    }
}
