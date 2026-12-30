// POURQUOI LE MOT « TRAC » NE SORT JAMAIS À L'ÉCRAN
//
// « Trac » est un nom de code, resté dans ce fichier et dans ses types. Aucun texte lu par Antonin (casquette, menu,
// bilan, carte, manuel, messages des commandes, clés de `reglages.json`) ne parle de trac, de stress, ni d'aucun état
// intérieur, même le sien : déduire un état de la voix d'une personne serait de la reconnaissance d'émotions au sens
// du règlement européen sur l'IA (article 3, point 39). La fonction s'appelle « Conseils sur ta voix ». Elle ne dit
// que des faits mesurés : des mots par minute, des secondes, des hertz. L'essai `VocabulaireTests` le garantit.

import Foundation

/// Une mesure de la voix d'ANTONIN sur un court moment de l'appel. Jamais de celle de l'autre : la piste dont elle
/// vient est écrite dedans, et `Seance` refuse toute mesure qui ne vient pas du micro (« Toi »), ou qui recouvre un
/// moment où l'autre parlait.
///
/// Chaque champ est facultatif : le moteur calcule le débit à partir des phrases transcrites ; la part de silence
/// et la hauteur viennent du son du micro, quand l'écoute en direct les mesure (événement `.mesureVoix`).
public struct FenetreVoix: Codable, Sendable, Equatable {
    /// La piste dont vient la mesure.
    public var voix: Voix
    public var debut: Double
    public var fin: Double
    /// Mots par minute.
    public var debit: Double?
    /// Part du temps sans voix dans la fenêtre, de 0 à 1.
    public var partSilence: Double?
    /// Hauteur médiane de la voix, en hertz.
    public var hauteur: Double?

    public var duree: Double { max(0, fin - debut) }

    public init(voix: Voix = .toi, debut: Double, fin: Double, debit: Double? = nil, partSilence: Double? = nil, hauteur: Double? = nil) {
        self.voix = voix
        self.debut = debut; self.fin = fin; self.debit = debit; self.partSilence = partSilence; self.hauteur = hauteur
    }

    /// Un journal écrit avant ce champ ne contient que des mesures du micro.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            voix: try c.decodeIfPresent(Voix.self, forKey: .voix) ?? .toi, debut: try c.decode(Double.self, forKey: .debut),
            fin: try c.decode(Double.self, forKey: .fin), debit: try c.decodeIfPresent(Double.self, forKey: .debit),
            partSilence: try c.decodeIfPresent(Double.self, forKey: .partSilence), hauteur: try c.decodeIfPresent(Double.self, forKey: .hauteur))
    }

    /// Trop peu de mots ou trop peu de temps : le débit d'un « oui, d'accord » ne dit rien.
    public static let motsMin = 8
    public static let dureeMin = 2.0

    /// La fenêtre que donne une phrase d'Antonin : son débit, d'après le nombre de mots et la durée de l'énoncé.
    /// `nil` pour une phrase de l'autre.
    public init?(enonce p: Parole) {
        guard p.voix == .toi, p.fin > p.debut else { return nil }
        let mots = Texte.mots(p.texte).count
        let duree = p.fin - p.debut
        self.init(debut: p.debut, fin: p.fin, debit: mots >= Self.motsMin && duree >= Self.dureeMin ? Double(mots) / duree * 60 : nil)
    }

    /// La même chose à partir d'une mesure faite sur le son (`MesureVoix`), calée sur l'horloge de l'appel.
    public init(_ m: MesureVoix, debut: Double) {
        self.init(
            debut: debut, fin: debut + m.duree,
            debit: m.mots >= Self.motsMin && m.duree >= Self.dureeMin ? m.debit : nil,
            partSilence: m.duree > 0 ? min(1, m.tempsDePause / m.duree) : nil,
            hauteur: m.hauteur > 0 ? m.hauteur : nil)
    }
}

/// Un conseil court sur la voix d'Antonin, avec le fait mesuré qui le motive.
public struct ConseilTrac: Codable, Sendable, Equatable {
    public enum Genre: String, Codable, Sendable, CaseIterable {
        case accelere, sansBlanc, voixMonte

        /// Ce qui s'affiche : un fait, ou le geste qui va avec. Jamais un état.
        public var texte: String {
            switch self {
            case .accelere: return "Tu accélères."
            case .sansBlanc: return "Laisse un blanc."
            case .voixMonte: return "Ta voix monte."
            }
        }
        /// Un conseil d'un genre donné ne se montre qu'une fois par appel.
        public var cle: String { "voix.\(rawValue)" }
    }

    public var genre: Genre
    /// Ce qui s'affiche : « Tu accélères. »
    public var texte: String
    /// Le fait mesuré : « 250 mots par minute, contre 170 au début ».
    public var raison: String
    /// L'instant de la mesure, et celui où le conseil a été montré.
    public var mesure: Double
    public var depuis: Double
}

/// « Conseils sur ta voix » : suit la voix d'Antonin, la compare à ce qu'elle était au début de l'appel, et propose de
/// temps en temps un conseil de deux mots.
///
/// - La ligne de base est la sienne : la médiane de ses premières mesures, jusqu'à `tracBase` secondes de parole.
///   Tant qu'elle n'est pas prise, aucune comparaison n'est faite.
/// - Trois conseils, pas plus : « Tu accélères. » (débit au-dessus de la base), « Laisse un blanc. » (il parle
///   d'une traite depuis longtemps, ou ses silences ont fondu de moitié), « Ta voix monte. » (deux demi-tons
///   au-dessus de la base : seulement quand la hauteur est mesurée sur le son).
/// - Il propose, `FileDeNotes` décide : jamais pendant qu'Antonin parle, jamais par-dessus une note, chaque conseil une
///   fois par appel. Ici, une règle de plus : jamais deux conseils à moins de `tracDelai` l'un de l'autre.
public struct SuiviTrac: Sendable, Equatable {
    /// Ce que la voix d'Antonin donnait au début de l'appel.
    public struct Base: Codable, Sendable, Equatable {
        public var debit: Double?
        public var partSilence: Double?
        public var hauteur: Double?
    }

    public private(set) var base = Base()
    /// Toutes les mesures reçues, dans l'ordre : une par phrase d'Antonin.
    public private(set) var fenetres: [FenetreVoix] = []
    /// Les conseils montrés, dans l'ordre.
    public private(set) var conseils: [ConseilTrac] = []

    /// Le conseil que la dernière mesure justifie, pas encore proposé.
    private var candidat: ConseilTrac?
    /// Les conseils proposés et pas encore montrés : on y retrouve la raison au moment de l'affichage.
    private var proposes: [ConseilTrac.Genre: ConseilTrac] = [:]
    /// Depuis quand Antonin parle sans vraie pause, et la fin de sa dernière phrase.
    private var traiteDepuis: Double?
    private var derniereFin = -Double.infinity

    /// Deux phrases séparées par moins que ça sont dites d'une traite.
    public static let pauseDeTraite = 1.0

    public init() {}

    /// Le débit moyen d'Antonin sur tout l'appel, en mots par minute, pondéré par la durée des mesures.
    public var debitMoyen: Double? { Self.moyenne(fenetres[...]) }

    /// Son débit en ce moment : la moyenne de ses trois dernières phrases assez longues pour en avoir un.
    public var debitRecent: Double? { Self.moyenne(fenetres.filter { $0.debit != nil }.suffix(3)) }

    private static func moyenne(_ f: ArraySlice<FenetreVoix>) -> Double? {
        let mesurees = f.filter { $0.debit != nil && $0.duree > 0 }
        let duree = mesurees.reduce(0) { $0 + $1.duree }
        guard duree > 0 else { return nil }
        return mesurees.reduce(0) { $0 + ($1.debit ?? 0) * $1.duree } / duree
    }

    // MARK: Mesures

    /// Prend une mesure. Les premières font la ligne de base ; les suivantes sont comparées à elle.
    ///
    /// La même phrase peut être mesurée deux fois : d'abord sur sa transcription (débit), puis sur le son du micro
    /// (débit, silences, hauteur). La seconde mesure complète la première, elle ne compte pas une phrase de plus.
    public mutating func mesurer(_ f: FenetreVoix, reglages r: Reglages) {
        guard f.fin > f.debut, f.debut.isFinite, f.fin.isFinite else { return }
        let baseAvant = base
        var traite = 0.0
        if let i = fenetres.lastIndex(where: { abs($0.debut - f.debut) < 0.05 && abs($0.fin - f.fin) < 0.05 }) {
            fenetres[i].debit = f.debit ?? fenetres[i].debit
            fenetres[i].partSilence = f.partSilence ?? fenetres[i].partSilence
            fenetres[i].hauteur = f.hauteur ?? fenetres[i].hauteur
        } else {
            fenetres.append(f)
            // Parle-t-il d'une traite ? Une vraie pause, ou une phrase arrivée dans le désordre, remet le compte à zéro.
            if f.debut - derniereFin > Self.pauseDeTraite || f.debut < derniereFin - Self.pauseDeTraite || traiteDepuis == nil {
                traiteDepuis = f.debut
            }
            derniereFin = max(derniereFin, f.fin)
            traite = f.fin - (traiteDepuis ?? f.debut)
        }
        base = Base(
            debit: Self.mediane(fenetres, r.tracBase) { $0.debit },
            partSilence: Self.mediane(fenetres, r.tracBase) { $0.partSilence },
            hauteur: Self.mediane(fenetres, r.tracBase) { $0.hauteur })

        var propose: ConseilTrac?
        func proposer(_ genre: ConseilTrac.Genre, _ raison: String) {
            if propose == nil { propose = ConseilTrac(genre: genre, texte: genre.texte, raison: raison, mesure: f.fin, depuis: f.fin) }
        }
        // On ne compare qu'à une base déjà prise AVANT cette mesure : une mesure ne se juge pas contre elle-même.
        if let debit = f.debit, let reference = baseAvant.debit, base.debit == reference, debit >= reference * (1 + r.tracEcart) {
            proposer(.accelere, "\(Self.arrondi(debit)) mots par minute, contre \(Self.arrondi(reference)) au début")
        }
        if let silence = f.partSilence, let reference = baseAvant.partSilence, base.partSilence == reference,
            f.duree >= 10, reference >= 0.06, silence <= reference / 2
        {
            proposer(.sansBlanc, "\(Self.pourcent(silence)) % de silence, contre \(Self.pourcent(reference)) % au début")
        } else if traite >= r.tracTirade {
            proposer(.sansBlanc, "\(Texte.dureeParlee(traite)) d'une traite")
        }
        if let hauteur = f.hauteur, let reference = baseAvant.hauteur, base.hauteur == reference, reference > 0,
            12 * log2(hauteur / reference) >= 2
        {
            proposer(.voixMonte, "\(Self.arrondi(12 * log2(hauteur / reference), pas: 1)) demi-tons au-dessus de ton début d'appel")
        }
        // La mesure la plus récente a le dernier mot : un conseil qui attendait cède sa place.
        if let propose { candidat = propose }
    }

    /// La médiane d'une grandeur sur les premières mesures qui la donnent, une fois `duree` secondes réunies.
    /// `nil` tant qu'il n'y en a pas assez : la base n'est pas encore prise.
    static func mediane(_ fenetres: [FenetreVoix], _ duree: Double, _ valeur: (FenetreVoix) -> Double?) -> Double? {
        var valeurs: [Double] = []
        var reunies = 0.0
        for f in fenetres {
            guard let v = valeur(f) else { continue }
            valeurs.append(v)
            reunies += f.duree
            if reunies >= duree {
                valeurs.sort()
                return valeurs[valeurs.count / 2]
            }
        }
        return nil
    }

    /// « 170 » pour 168,4 : à la dizaine, parce qu'un débit tiré d'une transcription n'est pas plus précis que ça.
    static func arrondi(_ x: Double, pas: Double = 10) -> Int { Int((x / pas).rounded() * pas) }
    static func pourcent(_ x: Double) -> Int { Int((x * 100).rounded()) }

    // MARK: Affichage

    /// Le conseil à proposer à la file de notes à l'instant `t`, s'il y en a un. Il n'est rendu qu'une fois.
    public mutating func prendre(a t: Double, reglages r: Reglages) -> ConseilTrac? {
        guard let c = candidat else { return nil }
        candidat = nil
        if let dernier = conseils.last, t - dernier.depuis < r.tracDelai { return nil }
        proposes[c.genre] = c
        return c
    }

    /// Le conseil de ce sujet vient d'apparaître à l'écran. Le rend avec sa raison et son instant.
    @discardableResult
    public mutating func montrer(_ sujet: String, a t: Double) -> ConseilTrac? {
        guard let genre = ConseilTrac.Genre.allCases.first(where: { $0.cle == sujet }), var c = proposes.removeValue(forKey: genre) else { return nil }
        c.depuis = t
        conseils.append(c)
        return c
    }

    /// Pause, coupure ou fin d'appel : plus rien n'attend. La ligne de base est gardée.
    public mutating func vider() {
        candidat = nil
        proposes = [:]
        traiteDepuis = nil
    }
}
