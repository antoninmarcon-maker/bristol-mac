import Foundation

/// L'humeur de l'échange en direct : une seule lecture, sur trois niveaux, qui réunit les mots de l'autre et ce
/// que son visage montre.
///
/// Demande d'Antonin du 28/12/2026 (« analyse en direct des émotions… pas trop surcharger non plus ») : un seul
/// signal discret dans l'encoche, le détail au survol, une alerte seulement sur un basculement net. Le niveau ne
/// change que s'il tient quelques secondes, pour ne pas clignoter. Sans mots et sans visage lisible, il n'y a pas
/// de niveau : rien n'est inventé. Le vocabulaire reste celui de ce qui s'observe (voir `VISAGES.md`).
public struct SyntheseHumeur: Sendable, Equatable {
    public enum Niveau: String, Codable, Sendable, CaseIterable {
        case ferme, neutre, ouvre

        public var mot: String {
            switch self {
            case .ferme: return "se ferme"
            case .neutre: return "neutre"
            case .ouvre: return "s'ouvre"
            }
        }

        public init(_ etat: PointHumeur.Etat) {
            switch etat {
            case .froid: self = .ferme
            case .tiede: self = .neutre
            case .chaud: self = .ouvre
            }
        }
    }

    public struct Lecture: Sendable, Equatable {
        public var niveau: Niveau
        /// Ce sur quoi le niveau repose à l'instant, deux lignes au plus : « dit « trop cher » », « sourit ».
        public var reposeSur: [String]
    }

    public enum Alerte: Sendable, Equatable {
        /// L'échange vient de se fermer, ou de se rouvrir après s'être fermé.
        case bascule(String)
        /// Pour Antonin : il ne regarde plus la caméra depuis un moment.
        case camera(String)

        public var texte: String {
            switch self {
            case .bascule(let t), .camera(let t): return t
            }
        }
    }

    /// Ce qu'un visage montre compte pendant ce temps-là.
    public static let fenetre = 20.0
    /// Un nouveau niveau doit tenir ce temps avant d'être affiché.
    public static let tenue = 4.0
    /// Pas plus d'une alerte d'humeur dans ce délai.
    public static let entreAlertes = 120.0
    /// Le rappel « regarde la caméra » : après ce temps à regarder ailleurs, et pas plus souvent que `entreRappels`.
    public static let ailleurs = 60.0
    public static let entreRappels = 300.0

    public private(set) var lecture: Lecture?
    private var candidat: Niveau?
    private var candidatDepuis = 0.0
    private var derniereAlerte: Double?
    private var dernierRappel: Double?

    public init() {}

    /// Ce que chaque fait pèse. Regarder l'écran, ne plus être à l'image ou être illisible ne dit rien de l'échange.
    static func poids(_ fait: FaitVisage) -> Double {
        switch fait {
        case .sourire, .hochement: return 1
        case .froncement: return -1
        case .regardAilleurs: return -0.5
        case .regardEcran, .absent, .illisible: return 0
        }
    }

    /// Fait le point à l'instant `t`. `mots` : l'humeur lue dans les mots de l'autre, s'il y en a une. `visages` :
    /// tout ce qui a été observé jusqu'ici (`JournalVisages.observations`). Renvoie les alertes à montrer, rares.
    public mutating func avancer(a t: Double, mots: PointHumeur?, visages: [ObservationVisage]) -> [Alerte] {
        var alertes: [Alerte] = []
        let recents = visages.filter { $0.visage != 0 && $0.t > t - Self.fenetre && $0.t <= t && Self.poids($0.fait) != 0 }
        guard mots != nil || !recents.isEmpty else {
            lecture = nil
            candidat = nil
            return rappelCamera(t, visages)
        }
        let duVisage = max(-1, min(1, recents.reduce(0) { $0 + Self.poids($1.fait) } / 2))
        let desMots: Double = mots.map { $0.etat == .chaud ? 1 : $0.etat == .froid ? -1 : 0 } ?? 0
        let total = desMots + 0.75 * duVisage
        let vise: Niveau = total >= 0.6 ? .ouvre : total <= -0.6 ? .ferme : .neutre

        var reposeSur: [String] = []
        if let mots, !mots.raison.isEmpty { reposeSur.append(mots.raison) }
        if let dernier = recents.last { reposeSur.append(dernier.fait.texte) }
        reposeSur = Array(reposeSur.prefix(2))

        guard let actuelle = lecture else {
            lecture = Lecture(niveau: vise, reposeSur: reposeSur)
            return rappelCamera(t, visages)
        }
        if vise == actuelle.niveau {
            candidat = nil
            lecture?.reposeSur = reposeSur
        } else if candidat != vise {
            candidat = vise
            candidatDepuis = t
        } else if t - candidatDepuis >= Self.tenue {
            candidat = nil
            lecture = Lecture(niveau: vise, reposeSur: reposeSur)
            let net = vise == .ferme || (vise == .ouvre && actuelle.niveau == .ferme)
            if net, derniereAlerte.map({ t - $0 >= Self.entreAlertes }) ?? true {
                derniereAlerte = t
                alertes.append(.bascule(vise == .ferme ? "L'échange se ferme : demande ce qui bloque." : "L'échange se rouvre : avance sur la suite."))
            }
        }
        return alertes + rappelCamera(t, visages)
    }

    /// Antonin (visage 0) regarde ailleurs depuis plus d'une minute, sans être revenu à l'écran : un rappel, rare.
    private mutating func rappelCamera(_ t: Double, _ visages: [ObservationVisage]) -> [Alerte] {
        let miens = visages.filter { $0.visage == 0 && $0.t <= t && ($0.fait == .regardAilleurs || $0.fait == .regardEcran) }
        guard let dernier = miens.last, dernier.fait == .regardAilleurs else { return [] }
        let depuis = miens.reversed().prefix { $0.fait == .regardAilleurs }.last?.t ?? dernier.t
        guard t - depuis >= Self.ailleurs, dernierRappel.map({ t - $0 >= Self.entreRappels }) ?? true else { return [] }
        dernierRappel = t
        return [.camera("Regarde la caméra.")]
    }
}
