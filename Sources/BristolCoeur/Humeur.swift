import Foundation

/// Lecture d'une phrase mot par mot, pour reconnaître des expressions sans modèle de langage.
///
/// Comparer des mots entiers évite les faux amis des sous-chaînes (« parfait » dans « imparfait »), et garder la
/// ponctuation permet de ne pas faire porter une négation sur la proposition suivante.
enum Lexique {
    struct Mot: Equatable {
        /// Le mot sans accent ni majuscule : « interesse ».
        var simple: String
        /// Sa place dans la phrase d'origine, pour pouvoir la citer telle qu'elle a été dite.
        var plage: Range<String.Index>
        /// Vrai si une ponctuation le suit (virgule, point, point d'interrogation…).
        var ponctue: Bool
    }

    /// Les mots d'une phrase. L'apostrophe et le trait d'union séparent : « m'intéresse » donne « m », « interesse ».
    static func mots(_ s: String) -> [Mot] {
        var sortie: [Mot] = []
        var debut: String.Index?
        func fermer(_ fin: String.Index) {
            guard let d = debut else { return }
            sortie.append(Mot(simple: Texte.simple(String(s[d..<fin])), plage: d..<fin, ponctue: false))
            debut = nil
        }
        var i = s.startIndex
        while i < s.endIndex {
            let c = s[i]
            if c.isLetter || c.isNumber {
                if debut == nil { debut = i }
            } else {
                fermer(i)
                let liaison = c.isWhitespace || c == "'" || c == "’" || c == "-" || c == "«" || c == "»" || c == "\""
                if !liaison, !sortie.isEmpty { sortie[sortie.count - 1].ponctue = true }
            }
            i = s.index(after: i)
        }
        fermer(s.endIndex)
        return sortie
    }

    /// Une expression du lexique, en mots simples. Un mot terminé par « * » accepte toutes ses fins :
    /// « interess* » reconnaît « intéresse », « intéressant », « intéressée ».
    static func motif(_ expression: String) -> [String] {
        expression.split { $0.isWhitespace || $0 == "'" || $0 == "’" || $0 == "-" }.map { Texte.simple(String($0)) }
    }

    /// Les rangs où l'expression commence dans la phrase.
    static func places(_ motif: [String], dans mots: [Mot]) -> [Int] {
        guard !motif.isEmpty, mots.count >= motif.count else { return [] }
        return (0...(mots.count - motif.count)).filter { depart in
            motif.enumerated().allSatisfy { k, attendu in
                let mot = mots[depart + k].simple
                // Une ponctuation au milieu de l'expression la casse : « trop, cher » n'est pas « trop cher ».
                if k < motif.count - 1, mots[depart + k].ponctue { return false }
                return attendu.hasSuffix("*") ? mot.hasPrefix(String(attendu.dropLast())) : mot == attendu
            }
        }
    }

    /// Le bout de phrase d'origine, du mot numéro `de` au mot numéro `a` compris.
    static func extrait(_ s: String, _ mots: [Mot], de: Int, a: Int) -> String {
        String(s[mots[de].plage.lowerBound..<mots[a].plage.upperBound])
    }
}

/// Un état de l'« humeur de l'échange », avec ce qui le justifie.
public struct PointHumeur: Codable, Sendable, Equatable {
    public enum Etat: String, Codable, Sendable, CaseIterable {
        case froid, tiede, chaud

        /// Le mot à afficher.
        /// Le mot montré partout (encoche, casquette, bilan) : un seul vocabulaire, celui de la jauge.
        public var mot: String { self == .tiede ? "neutre" : self == .chaud ? "s'ouvre" : "se ferme" }
    }

    /// L'instant de la phrase qui a donné ce point, en secondes depuis le début de l'appel.
    public var t: Double
    /// De 0 (l'échange se ferme) à 100 (il s'ouvre). 50 : rien de marquant. Sert à tracer la courbe.
    public var degre: Int
    public var etat: Etat
    /// Le fait qui pèse le plus, tiré de ce qui a été dit : « Claire dit « trop cher » ».
    public var raison: String
}

/// Une objection ou un signe d'intérêt entendu dans les mots de l'autre, avec son instant.
public struct SignalHumeur: Codable, Sendable, Equatable {
    public enum Genre: String, Codable, Sendable { case objection, interet }

    public var genre: Genre
    /// Début de la phrase, en secondes depuis le début de l'appel.
    public var t: Double
    /// De quoi il s'agit : « prix », « temps », « besoin », « report », « réserve » ; « accord », « ouverture », « suite »,
    /// « demande ». Des sujets de discussion, jamais un état de la personne.
    public var sujet: String
    /// En clair, avec les mots entendus : « Claire dit « trop cher » ».
    public var raison: String
    /// La phrase entière, pour la relire.
    public var phrase: String

    /// Ce que l'encoche affiche un instant : « Objection : Claire dit « trop cher » ».
    public var note: String { (genre == .objection ? "Objection : " : "Intérêt : ") + raison }
    /// Une objection sur le prix ne se montre qu'une fois par appel.
    public var cle: String { "\(genre.rawValue).\(sujet)" }
}

/// Pourquoi l'humeur de l'échange n'est pas lue pendant cet appel. L'app le dit toujours en clair.
public enum CoupureHumeur: String, Codable, Sendable, Equatable {
    case entretien, typeInconnu, reglage

    /// La ligne à montrer dans le menu et dans le bilan.
    public var phrase: String {
        switch self {
        case .entretien:
            return "Humeur de l'échange coupée : en entretien, l'app ne calcule ni humeur, ni objection, ni signe d'intérêt."
        case .typeInconnu: return "Humeur de l'échange coupée : la fiche ne dit pas quel type d'appel c'est."
        case .reglage: return "Humeur de l'échange coupée dans tes réglages."
        }
    }

    /// La même chose à la suite du mot « Humeur », dans la casquette dépliée.
    public var suite: String {
        switch self {
        case .entretien: return "coupée : en entretien, ni humeur, ni objection, ni signe d'intérêt"
        case .typeInconnu: return "coupée : la fiche ne dit pas quel type d'appel c'est"
        case .reglage: return "coupée dans tes réglages"
        }
    }
}

/// « Humeur de l'échange » : chaud, tiède ou froid, d'après les MOTS de l'autre, avec la raison toujours écrite.
///
/// Ce qu'elle regarde : les phrases transcrites de l'autre (objections, signes d'intérêt, questions), rien d'autre. Le
/// partage du temps de parole n'y entre pas : il a sa propre ligne, « Toi », et compte à part dans la note.
/// Ce qu'elle ne regarde jamais : sa voix (ton, timbre, débit). Déduire une émotion de la voix
/// d'une personne est de la reconnaissance d'émotions au sens du règlement européen sur l'IA (article 3, point 39),
/// interdite en recrutement et au travail (article 5) : l'app ne le fait pas, pour personne. Elle ne nomme d'ailleurs
/// aucune émotion : « froid » veut dire « il vient de dire trop cher », pas « il est agacé ». Quand l'autre emploie
/// lui-même un mot qui en nomme une (« j'ai peur que… »), l'app écrit « émet une réserve » et ne recopie pas le mot.
///
/// En entretien, tout est coupé, les objections et les signes d'intérêt compris, et `coupure` dit pourquoi.
/// Un type d'appel absent ou mal écrit sur la fiche ne l'autorise pas non plus : dans le doute, on ne lit rien.
///
/// Limites connues du lexique, à garder en tête en lisant la courbe :
/// - une hypothèse compte comme une affirmation (« si c'est trop cher, on arrête ») ;
/// - une négation n'est vue que si elle touche l'expression (« ce n'est pas trop cher »), ou si elle passe par un
///   verbe d'opinion (« je ne pense pas que… »), pas quand elle est loin (« je n'ai jamais dit que c'était cher ») ;
/// - « ça m'intéresse plus » se dit pour « davantage » et pour « plus du tout » : l'app n'en déduit rien ;
/// - l'ironie et le sous-entendu échappent à toute liste de mots ;
/// - une transcription sans ponctuation peut coller une négation à la proposition suivante.
/// `LectureHumeurTests` tient la table des phrases réelles et de ce qui en est lu.
public struct SuiviHumeur: Sendable, Equatable {
    /// `nil` : l'humeur est lue. Sinon, la raison pour laquelle elle ne l'est pas.
    public private(set) var coupure: CoupureHumeur?
    /// Le prénom de l'autre s'il est sur la fiche, sinon « L'autre ». Sert à écrire les raisons.
    public let qui: String
    /// Un point par phrase de l'autre, dans l'ordre : de quoi tracer la courbe à la fin.
    public private(set) var historique: [PointHumeur] = []
    /// Les objections et les signes d'intérêt, dans l'ordre où ils ont été entendus.
    public private(set) var signaux: [SignalHumeur] = []

    public var active: Bool { coupure == nil }
    /// L'humeur en ce moment. `nil` si elle est coupée ou si l'autre n'a encore rien dit.
    public var actuelle: PointHumeur? { historique.last }

    public init(_ preparation: Preparation, reglages: Reglages = Reglages()) {
        coupure = Self.coupure(pour: preparation.type, reglages: reglages)
        let prenom = Depliee.prenom(preparation.interlocuteur)
        qui = prenom == Voix.eux.etiquette ? "L'autre" : prenom
    }

    /// L'entretien passe avant tout : même allumée dans les réglages, l'humeur y reste coupée.
    public static func coupure(pour type: TypeAppel, reglages: Reglages = Reglages()) -> CoupureHumeur? {
        switch type {
        case .entretien: return .entretien
        case .autre: return .typeInconnu
        case .prospect, .client, .expert: return reglages.humeur ? nil : .reglage
        }
    }

    /// « C'est un entretien » : plus rien n'est lu, et ce qui l'avait été disparaît.
    mutating func couper(_ raison: CoupureHumeur) {
        coupure = raison
        historique = []
        signaux = []
    }

    // MARK: Lexique

    struct Expression {
        var motif: [String]
        /// L'expression telle qu'on la cite.
        var dite: String
        var sujet: String
        /// Niée, elle dit le contraire : « ça ne m'intéresse pas » devient une objection.
        var retournable = false
        /// Faux : l'expression nomme un état de la personne, on ne la cite pas (« émet une réserve »).
        var citable = true
    }

    static func liste(_ sujet: String, _ expressions: [String], retournable: Bool = false, citable: Bool = true) -> [Expression] {
        expressions.map {
            Expression(
                motif: Lexique.motif($0), dite: $0.replacingOccurrences(of: "*", with: ""), sujet: sujet,
                retournable: retournable, citable: citable)
        }
    }

    /// Ce qui ferme l'échange. L'ordre compte : la première expression trouvée donne la raison.
    /// Une expression terminée par « * » est citée avec les mots réellement dits (« trop chers », « trop élevée »).
    static let freins: [Expression] =
        liste("prix", [
            "trop cher*", "trop élevé*", "trop coûteu*", "super cher*", "très cher*", "vraiment cher*", "un peu cher*", "assez cher*",
            "plutôt cher*", "super élevé*", "très élevé*", "un peu élevé*", "moins cher ailleurs", "pas donné", "pas le budget",
            "pas de budget", "pas les moyens", "hors budget", "ça fait cher", "c'est cher", "dépasse notre budget", "dépasse le budget",
            "au-dessus de notre budget",
        ])
        + liste("temps", [
            "pas le temps", "pas maintenant", "pas tout de suite", "pas prioritaire", "pas la priorité", "pas une priorité",
            "plus tard", "on verra", "trop tôt",
        ])
        + liste("besoin", [
            "pas besoin", "déjà un prestataire", "déjà quelqu'un", "déjà un outil", "déjà une solution", "pas pour nous", "pas utile",
            "non merci",
        ])
        + liste("report", [
            "je vais réfléchir", "on va réfléchir", "je dois réfléchir", "besoin de réfléchir", "rappelez-moi", "rappelez-nous",
            "je dois en parler", "on doit en parler", "je vous recontacte", "on vous recontacte", "je vous rappelle", "on vous rappelle",
        ])
        + liste("réserve", [
            "trop compliqué*", "super compliqué*", "très compliqué*", "c'est compliqué*", "trop risqué*", "pas possible",
            "pas être possible", "c'est impossible", "ne marchera pas", "ça marchera pas", "ne passe pas", "ça passe pas", "pas d'accord",
        ])
        + liste("réserve", [
            "pas convaincu*", "pas sûr", "pas sûre", "pas sûrs", "pas certain*", "j'ai peur", "je crains", "ça m'inquiète", "j'hésite",
            "un doute", "des doutes",
        ], citable: false)

    /// Ce qui ouvre l'échange.
    static let elans: [Expression] =
        liste("accord", [
            "ça me va", "ça nous va", "ça me convient", "ça nous convient", "ça me plaît", "ça nous plaît", "bonne idée",
            "je suis d'accord", "on est d'accord", "on signe",
        ], retournable: true)
        + liste("ouverture", ["intéress*"], retournable: true)
        // « Super », « parfait », « génial », « avec plaisir », « on y va » n'y sont plus : ce sont des politesses et des
        // mots de liaison. Le 28/12, trois « super » de politesse ont fait monter la courbe d'un appel de mise en ligne.
        + liste("accord", ["volontiers", "banco", "c'est exactement"])
        + liste("ouverture", ["j'aimerais", "on aimerait", "ça nous aiderait", "ça m'aiderait", "on en a besoin", "j'en ai besoin"])
        + liste("suite", [
            "on commence quand", "commencer quand", "on démarre quand", "démarrer quand", "prochaine étape", "envoyez-moi",
            "envoyez-nous", "envoie-moi",
        ])

    // MARK: Négations

    /// Les mots qui nient ce qui les suit. « plus » n'en est que précédé de « ne » : voir `nie`.
    static let negateurs: Set<String> = ["pas", "plus", "jamais", "aucun", "aucune", "rien", "sans", "ni", "guere"]
    /// Ce qui peut se glisser entre une négation et l'expression sans changer le sens : « pas du tout trop cher »,
    /// « pas l'air intéressant ».
    static let entreDeux: Set<String> = [
        "du", "tout", "vraiment", "forcement", "si", "tellement", "non", "ca", "cela", "une", "un", "tres", "l", "air", "d", "trop",
        "franchement", "plus",
    ]
    /// Ce qui peut se glisser entre un verbe et le « pas » qui le nie : « ça m'intéresse vraiment pas ».
    static let avantPas: Set<String> = ["vraiment", "absolument", "du", "tout", "trop", "tellement", "franchement", "forcement", "clairement", "toujours"]
    /// Les verbes d'opinion dont le « pas » porte sur ce qui suit « que » : « je ne pense pas que ça m'intéresse ».
    static let opinions: Set<String> = [
        "pense", "penses", "pensez", "pensons", "crois", "croit", "croyez", "croyons", "trouve", "trouves", "trouvez", "trouvons",
        "dis", "dit", "suis", "est", "sommes", "semble", "impression",
    ]

    /// Les petits mots qu'on garde devant un verbe cité : « ça m'intéresse », « c'est bien plus intéressant ».
    static let devantLeVerbe: Set<String> = ["ca", "m", "me", "nous", "vous", "c", "est", "tres", "plus", "bien", "vraiment", "super", "en", "de"]

    /// Vrai si le mot de rang `i` nie : « plus » a besoin d'un « ne » avant lui (« je ne suis plus »), sans quoi il
    /// compare (« bien plus intéressant », « de plus en plus ») ; « pas mal » ne nie rien.
    static func nie(_ mots: [Lexique.Mot], _ i: Int) -> Bool {
        let mot = mots[i].simple
        guard negateurs.contains(mot) else { return false }
        if mot == "pas", !mots[i].ponctue, i + 1 < mots.count, mots[i + 1].simple == "mal" { return false }
        guard mot == "plus" else { return true }
        var k = i - 1
        while k >= 0, i - k <= 4, !mots[k].ponctue {
            if mots[k].simple == "ne" || mots[k].simple == "n" { return true }
            k -= 1
        }
        return false
    }

    /// Le rang de la négation qui précède l'expression commençant au mot `depart`, s'il y en a une :
    /// « ce n'est pas trop cher », « je ne trouve pas ça trop cher », « je ne pense pas que ce soit trop cher ».
    /// Une ponctuation entre les deux arrête la négation.
    static func nieeAvant(_ mots: [Lexique.Mot], _ depart: Int) -> Int? {
        var i = depart - 1
        while i >= 0, depart - i <= 5, !mots[i].ponctue {
            if nie(mots, i) { return i }
            guard entreDeux.contains(mots[i].simple) else { break }
            i -= 1
        }
        return nieeParOpinion(mots, depart)
    }

    /// « Je ne pense pas que ça m'intéresse », « je suis pas sûr que ça nous convienne » : le verbe et son « pas » sont
    /// avant le « que », l'expression après.
    static func nieeParOpinion(_ mots: [Lexique.Mot], _ depart: Int) -> Int? {
        var i = depart - 1
        while i >= 1, depart - i <= 8, !mots[i].ponctue {
            if mots[i].simple == "que" || mots[i].simple == "qu" {
                // Juste avant : « pas », ou « pas » et un adjectif (« pas sûr », « pas convaincue »).
                for k in [i - 1, i - 2] where k >= 1 && mots[k].simple == "pas" && !mots[k].ponctue {
                    if opinions.contains(mots[k - 1].simple) { return k - 1 }
                }
            }
            i -= 1
        }
        return nil
    }

    /// Une question à la forme négative appelle un « si » : « vous ne trouvez pas ça trop cher ? » dit que c'est cher.
    static func questionNegative(_ mots: [Lexique.Mot], _ texte: String) -> Bool {
        guard texte.contains("?") else { return false }
        return zip(mots, mots.dropFirst()).contains { a, b in
            ["trouvez", "trouves", "pensez", "penses", "croyez", "crois"].contains(a.simple) && b.simple == "pas"
        }
    }

    enum Negation: Equatable {
        case aucune
        /// Niée, avec les rangs du premier et du dernier mot à citer.
        case niee(de: Int, a: Int)
        /// On ne peut pas trancher : « ça m'intéresse plus », « ça ne m'intéresse que si… ».
        case ambigue
    }

    /// Un signe d'intérêt est-il nié ? Par ce qui le précède (« pas intéressé », « ça n'a pas l'air intéressant »), par
    /// un « ne » (« ça ne m'intéresse pas ») ou, à l'oral, par le seul « pas » qui suit (« ça m'intéresse vraiment pas »).
    static func retournee(_ mots: [Lexique.Mot], _ depart: Int, _ fin: Int) -> Negation {
        if let avant = nieeAvant(mots, depart) { return .niee(de: avant, a: fin) }
        // « ne » peut être séparé du verbe par un pronom : « ça ne m'intéresse pas », « ça ne nous va pas ».
        let pronoms: Set<String> = ["m", "me", "nous", "vous", "l", "le", "la", "y", "en"]
        var i = depart - 1
        var ne: Int?
        while i >= 0, depart - i <= 3, !mots[i].ponctue {
            if mots[i].simple == "ne" || mots[i].simple == "n" { ne = i; break }
            guard pronoms.contains(mots[i].simple) else { break }
            i -= 1
        }
        // Le « ne » peut aussi être à l'intérieur de l'expression : « ça ne me va pas » contre « ça me va ».
        if ne == nil, mots[depart...fin].contains(where: { $0.simple == "ne" || $0.simple == "n" }) { ne = depart }

        // La négation qui suit, un adverbe au plus près : « pas », « vraiment pas », « du tout pas ».
        var suite = fin + 1
        while !mots[suite - 1].ponctue, suite < mots.count, avantPas.contains(mots[suite].simple), suite - fin <= 3 { suite += 1 }
        var apres: String?
        if suite < mots.count, !mots[suite - 1].ponctue { apres = mots[suite].simple }
        if apres == "pas", !mots[suite].ponctue, suite + 1 < mots.count, mots[suite + 1].simple == "mal" { apres = nil }

        if let ne {
            if apres == "que" || apres == "qu" { return .ambigue }
            let niante = apres.map { ["pas", "plus", "jamais", "guere", "rien"].contains($0) } ?? false
            return .niee(de: ne, a: niante ? suite : fin)
        }
        // À l'oral le « ne » tombe.
        if let apres, ["pas", "jamais", "guere"].contains(apres) { return .niee(de: depart, a: suite) }
        if apres == "plus" { return .ambigue }
        return .aucune
    }

    /// Les expressions « ça me va », « ça nous convient » tolèrent un « ne » glissé dedans (« ça ne me va pas ») :
    /// on les cherche aussi dans la phrase débarrassée de ses « ne ».
    static func sansNe(_ mots: [Lexique.Mot]) -> [Lexique.Mot] { mots.filter { $0.simple != "ne" && $0.simple != "n" } }

    // MARK: Faux amis

    static let moments: Set<String> = [
        "demain", "semaine", "mois", "annee", "matin", "midi", "soir", "tard", "apres", "rentree", "vacances", "fetes", "trimestre",
        "minutes", "heure", "heures", "jours", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche", "janvier",
        "fevrier", "mars", "avril", "mai", "juin", "juillet", "aout", "septembre", "octobre", "novembre", "decembre", "quand", "si",
    ]

    /// La suite de la proposition après le mot `fin` : rien si une ponctuation le ferme.
    static func suite(_ mots: [Lexique.Mot], apres fin: Int) -> [String] {
        guard !mots[fin].ponctue else { return [] }
        var sortie: [String] = []
        for mot in mots[(fin + 1)...] {
            sortie.append(mot.simple)
            if mot.ponctue { break }
        }
        return sortie
    }

    static func infinitif(_ mot: String) -> Bool {
        guard mot.count > 3, !["autre", "votre", "notre", "leur", "hier", "premier", "dernier"].contains(mot) else { return false }
        return ["er", "ir", "dre", "tre", "ire"].contains { mot.hasSuffix($0) }
    }

    /// Vrai si l'expression trouvée du mot `depart` au mot `fin` n'est pas une objection dans cette phrase-là.
    static func fausseObjection(_ e: Expression, _ mots: [Lexique.Mot], _ depart: Int, _ fin: Int, _ texte: String) -> Bool {
        let avant = depart > 0 && !mots[depart - 1].ponctue ? mots[depart - 1].simple : nil
        let apres = suite(mots, apres: fin)
        // Niée par ce qui suit : « j'hésite pas », « ça m'inquiète pas ».
        if apres.first == "pas", apres.dropFirst().first != "mal" { return true }
        switch e.dite {
        case "plus tard":
            // « Au plus tard en février » donne une échéance, pas un report.
            return avant == "au"
        case "pas maintenant", "pas tout de suite", "trop tôt":
            // Une réponse (« Non, pas tout de suite. ») repousse ; au milieu d'une phrase, c'est un calendrier qu'on
            // décrit (« la bascule, c'est pas tout de suite » : appel du 28/12, compté à tort).
            return !enReponse(mots, depart)
        case "pas d'accord":
            // « Je ne suis pas d'accord », « pas d'accord » seul. « Tu passes pas d'accord » (un trajet, 28/12) n'en est pas.
            if enReponse(mots, depart) { return false }
            return !mots[max(0, depart - 3)..<depart].contains { ["suis", "est", "sommes", "etes", "es", "sont", "serai", "serais"].contains($0.simple) }
        case "pas sûr", "pas sûre", "pas sûrs":
            // « Pas sur notre liste » : la préposition, que la comparaison sans accents confond avec l'adjectif.
            return !texte[mots[fin].plage].lowercased().contains("û")
        case "on verra":
            // « On verra ça ensemble jeudi » prend rendez-vous ; « on verra », « on verra ça plus tard » repousse.
            let reste = apres.first == "ca" || apres.first == "bien" ? Array(apres.dropFirst()) : apres
            return !(reste.isEmpty || ["plus", "apres", "si"].contains(reste[0]))
        case "rappelez-moi", "rappelez-nous", "je vous rappelle", "on vous rappelle":
            // « Rappelez-moi votre nom », « je vous rappelle que c'est urgent » : une demande, un rappel de fait.
            if apres.isEmpty { return false }
            if ["votre", "vos", "que", "qu", "comment", "combien", "quel", "quelle", "qui", "pourquoi"].contains(apres[0]) { return true }
            return !apres.prefix(4).contains(where: moments.contains)
        case "pas besoin":
            // « Pas besoin de réfléchir, on signe » n'écarte rien ; « on n'a pas besoin de changer d'outil », si.
            guard let de = apres.first, de == "de" || de == "d" else { return false }
            let verbe = apres.dropFirst().first { !["me", "m", "te", "le", "la", "les", "l", "vous", "nous", "se", "s", "en", "y"].contains($0) }
            guard let verbe, infinitif(verbe) else { return false }
            if ["reflechir", "hesiter", "attendre", "discuter"].contains(verbe) { return true }
            let sujet = mots[max(0, depart - 4)..<depart].map(\.simple)
            return !sujet.contains { ["ai", "a", "avons", "aura", "aurai", "aurons", "aurais", "aurait"].contains($0) }
        default:
            return false
        }
    }

    /// Vrai si l'expression ouvre sa proposition : rien avant elle, ou seulement de petits mots de réponse
    /// (« non, pas maintenant », « ah mais pas tout de suite »).
    static func enReponse(_ mots: [Lexique.Mot], _ depart: Int) -> Bool {
        let amorces: Set<String> = ["non", "mais", "la", "ah", "oh", "bah", "ben", "euh", "alors", "et", "oui", "enfin", "donc", "bon", "ecoutez", "ecoute"]
        var i = depart - 1
        while i >= 0, !mots[i].ponctue {
            guard amorces.contains(mots[i].simple) else { return false }
            i -= 1
        }
        return true
    }

    /// « Super » et « parfait » ne disent oui que seuls : « c'est super long », « le timing parfait » ne disent rien.
    static func fauxElan(_ e: Expression, _ mots: [Lexique.Mot], _ fin: Int) -> Bool {
        guard ["super", "parfait", "génial"].contains(e.dite), let apres = suite(mots, apres: fin).first else { return false }
        return !["merci", "comme", "alors", "pour", "oui", "on", "je", "ca", "c", "et", "idee"].contains(apres)
    }

    // MARK: Questions

    /// Une question précise de l'autre sur la suite vaut un signe d'intérêt, et la raison dit laquelle. `nil` sinon.
    static func demande(_ texte: String, _ mots: [Lexique.Mot]) -> String? {
        guard Texte.estQuestion(texte) else { return nil }
        let simples = mots.map(\.simple)
        func suivi(_ i: Int, _ mot: String) -> Bool { i + 1 < simples.count && !mots[i].ponctue && simples[i + 1] == mot }
        func a(_ expression: String) -> Bool { !Lexique.places(Lexique.motif(expression), dans: mots).isEmpty }

        // La date : un vrai « quand » (« quand même » n'en est pas un) et un verbe à venir. « Vous avez commencé
        // quand ? » parle du passé : seul l'accent le dit, on le lit dans la phrase d'origine.
        let quand = simples.indices.contains { simples[$0] == "quand" && !suivi($0, "meme") }
            || a("quelle date") || a("quel délai") || a("quels délais") || a("combien de temps")
        let avenir = mots.contains { m in
            let dit = texte[m.plage].lowercased()
            if ["pret", "prete", "prets", "pretes"].contains(m.simple) { return dit.contains("ê") }
            guard ["demarr", "commenc", "livr", "install", "debut"].contains(where: { m.simple.hasPrefix($0) }) else { return false }
            return !["é", "ée", "és", "ées"].contains { dit.hasSuffix($0) }
        }
        if quand, avenir || a("en place") { return "demande la date de démarrage" }

        let prix = mots.contains { m in
            let dit = texte[m.plage].lowercased()
            return ["prix", "tarif", "tarifs", "cout", "couts"].contains(m.simple)
                || (["coute", "couter", "couterait", "coutera", "coutent"].contains(m.simple) && !dit.hasSuffix("é"))
        }
        if prix || a("un devis") || a("ça fait combien") || a("c'est combien") || (a("combien") && mots.contains { $0.simple.hasPrefix("factur") }) { return "demande le prix" }
        if a("comment ça se passe") || a("comment ça marche") || a("la suite") { return "demande comment ça se passe" }
        return nil
    }

    /// Une question qui ne porte sur rien : « Allô ? », « Vous m'entendez ? », « C'est à quel sujet ? ».
    static func questionCreuse(_ texte: String) -> Bool {
        let simples = Lexique.mots(texte).map(\.simple)
        return simples.count < 3 || simples.contains { $0.hasPrefix("entend") || $0 == "sujet" || $0 == "appareil" }
    }

    // MARK: Lecture d'une phrase

    /// Ce qu'une phrase de l'autre contient : au plus une objection et un signe d'intérêt.
    ///
    /// `sansAccord` : la phrase répond à l'annonce de la transcription. « Oui, ça me va » y accepte d'être transcrit,
    /// pas la proposition : les accords n'y comptent pas.
    func lire(_ p: Parole, sansAccord: Bool = false) -> [SignalHumeur] {
        let mots = Lexique.mots(p.texte)
        guard !mots.isEmpty else { return [] }
        var objection: (signal: SignalHumeur, rang: Int)?
        var interet: (signal: SignalHumeur, rang: Int)?
        func signal(_ genre: SignalHumeur.Genre, _ sujet: String, _ raison: String) -> SignalHumeur {
            SignalHumeur(genre: genre, t: p.debut, sujet: sujet, raison: raison, phrase: p.texte)
        }
        func cite(_ de: Int, _ a: Int) -> String { "\(qui) dit « \(Lexique.extrait(p.texte, mots, de: de, a: a).lowercased()) »" }

        let appelleUnSi = Self.questionNegative(mots, p.texte)
        for e in Self.freins where objection == nil {
            for depart in Lexique.places(e.motif, dans: mots) {
                let fin = depart + e.motif.count - 1
                if !appelleUnSi, Self.nieeAvant(mots, depart) != nil { continue }
                if Self.fausseObjection(e, mots, depart, fin, p.texte) { continue }
                let ouverte = e.motif.last?.hasSuffix("*") ?? false
                let raison = !e.citable ? "\(qui) émet une réserve" : ouverte ? cite(depart, fin) : "\(qui) dit « \(e.dite) »"
                objection = (signal(.objection, e.sujet, raison), depart)
                break
            }
        }

        // Un signe d'intérêt nié est une objection : on lit la phrase sans ses « ne » pour retrouver l'expression,
        // puis on regarde dans la phrase complète si elle était niée.
        let allege = Self.sansNe(mots)
        for e in Self.elans where interet == nil && !(sansAccord && e.sujet == "accord") {
            for depart in Lexique.places(e.motif, dans: allege) {
                // Les mêmes mots, retrouvés dans la phrase complète par leur place dans le texte.
                guard let d = mots.firstIndex(where: { $0.plage == allege[depart].plage }),
                    let f = mots.firstIndex(where: { $0.plage == allege[depart + e.motif.count - 1].plage })
                else { continue }
                switch Self.retournee(mots, d, f) {
                case .niee(let de, let a):
                    if e.retournable, objection == nil { objection = (signal(.objection, "besoin", cite(de, a)), de) }
                    continue
                case .ambigue:
                    continue
                case .aucune:
                    break
                }
                if Self.fauxElan(e, mots, f) { continue }
                // « intéress* » se cite avec les mots réellement dits : « ça m'intéresse », « nous intéresse ».
                var raison = "\(qui) dit « \(e.dite) »"
                if e.motif.contains(where: { $0.hasSuffix("*") }) {
                    var debut = d
                    while debut > 0, d - debut < 4, !mots[debut - 1].ponctue, Self.devantLeVerbe.contains(mots[debut - 1].simple) { debut -= 1 }
                    raison = cite(debut, f)
                }
                interet = (signal(.interet, e.sujet, raison), d)
                break
            }
        }

        // Une objection de prix posée en question (« c'est trop cher, votre tarif, non ? ») ne demande pas le prix.
        if objection?.signal.sujet != "prix", let quoi = Self.demande(p.texte, mots) {
            interet = (signal(.interet, "demande", "\(qui) \(quoi)"), mots.count)
        }

        // « C'est intéressant, mais ça ne va pas être possible » : ce qui vient avant le « mais » est une politesse.
        if let o = objection, let i = interet, i.rang < o.rang,
            mots[i.rang..<o.rang].contains(where: { ["mais", "contre", "sauf", "cependant", "toutefois", "malheureusement"].contains($0.simple) })
        {
            interet = nil
        }
        return [objection?.signal, interet?.signal].compactMap { $0 }
    }

    // MARK: Suivi

    /// Durée sur laquelle l'humeur se calcule, et âge à partir duquel un signal pèse moitié moins.
    static let fenetre = 180.0
    static let recent = 60.0
    /// Combien de signes d'intérêt il faut dans la fenêtre pour dire « chaud ». Un seul ne suffit pas.
    static let elansPourChaud = 2

    /// Prend une phrase de l'autre. Renvoie les signaux qu'elle contient ; rien si l'humeur est coupée.
    ///
    /// `paroles` est toute la transcription à cet instant (pour les questions, et pour savoir à quoi il répond).
    public mutating func entendre(_ p: Parole, paroles: [Parole]) -> [SignalHumeur] {
        guard active, p.voix == .eux else { return [] }
        let avant = paroles.last { $0.voix == .toi && $0.debut <= p.debut }
        let nouveaux = lire(p, sansAccord: avant.map { Seance.annonce($0.texte) } ?? false)
        signaux += nouveaux
        historique.append(point(a: p.fin, paroles: paroles))
        return nouveaux
    }

    /// Fin de l'appel : un dernier point, pour que la courbe aille jusqu'au bout.
    public mutating func clore(a t: Double, paroles: [Parole]) {
        guard active, let dernier = historique.last, t > dernier.t else { return }
        historique.append(point(a: t, paroles: paroles))
    }

    /// La formule, volontairement simple. On part de 50. Dans les trois dernières minutes :
    /// chaque signe d'intérêt ajoute 12 (36 au plus), chaque objection retire 18 (54 au plus), moitié moins s'ils
    /// datent de plus d'une minute ; chaque autre question de l'autre ajoute 5 (15 au plus), sauf si elle ne porte sur
    /// rien (« Allô ? ») ou si elle compte déjà comme signe. Sous 40 : froid. De 40 à 61 : tiède. À partir de 62, et
    /// avec au moins deux signes d'intérêt : chaud. Sans eux, le degré s'arrête à 61.
    func point(a t: Double, paroles: [Parole]) -> PointHumeur {
        let debut = t - Self.fenetre
        let recents = signaux.filter { $0.t > debut && $0.t <= t }
        func poids(_ s: SignalHumeur) -> Double {
            let plein = s.genre == .interet ? 12.0 : -18.0
            return t - s.t > Self.recent ? plein / 2 : plein
        }
        let elans = recents.filter { $0.genre == .interet }
        let elan = min(36, elans.reduce(0) { $0 + poids($1) })
        let frein = max(-54, recents.filter { $0.genre == .objection }.reduce(0) { $0 + poids($1) })
        let dejaComptees = Set(recents.map(\.t))
        let questions = paroles.filter {
            $0.voix == .eux && $0.fin > debut && $0.fin <= t && Texte.estQuestion($0.texte) && !Self.questionCreuse($0.texte)
                && !dejaComptees.contains($0.debut)
        }.count

        let plafond = elans.count >= Self.elansPourChaud ? 95.0 : 61.0
        let degre = Int(min(plafond, max(5, 50 + elan + frein + Double(min(questions, 3)) * 5)).rounded())
        let etat: PointHumeur.Etat = degre < 40 ? .froid : degre < 62 ? .tiede : .chaud

        // La raison : le dernier signal qui va dans le sens de l'état ; à défaut, les questions.
        let raison: String
        let dernierFrein = recents.last { $0.genre == .objection }
        if degre < 50, let s = dernierFrein {
            raison = s.raison
        } else if degre > 50, let s = elans.last {
            raison = s.raison
        } else if degre > 50, questions > 0 {
            raison = questions > 1 ? "\(qui) pose \(questions) questions" : "\(qui) pose une question"
        } else if let s = recents.last {
            raison = s.raison
        } else {
            raison = "rien de marquant"
        }
        return PointHumeur(t: t, degre: degre, etat: etat, raison: raison)
    }
}
