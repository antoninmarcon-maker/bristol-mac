import Foundation

/// La lecture des visages pendant un appel : ce qui a le droit d'être lu, ce qui est gardé, ce qui est dit.
///
/// Décision d'Antonin du 28/12/2026 : il veut lire les expressions pendant ses réunions, les siennes et celles des
/// autres, parce qu'il demande toujours l'accord des personnes avant de lancer l'enregistrement. Ce fichier porte
/// les règles, sans caméra ni image : elles se testent seules. Voir `VISAGES.md`.
public enum LectureVisages {
    /// Les visages que l'app a le droit de lire pendant cet appel.
    public enum Portee: String, Codable, Sendable, Equatable {
        /// Seulement le visage d'Antonin, par sa propre caméra.
        case soi
        /// Le sien et ceux des autres participants, dans la fenêtre de la visio.
        case tous
    }

    /// Pourquoi les visages des autres ne sont pas lus. `nil` quand ils le sont.
    public enum Coupure: String, Codable, Sendable, Equatable {
        /// Recrutement, RH, jury, réunion interne de travail, formation : jamais, quel que soit le réglage.
        case typeInterdit
        /// Antonin l'a éteinte pour de bon dans les réglages.
        case reglage
        /// Antonin l'a coupée pour cet appel (clic sur le témoin, ou raccourci).
        case coupeeIci
    }

    /// Les mots qui, écrits dans le type d'un appel, interdisent de lire le visage des autres.
    static let interdits = ["entretien", "recrutement", "embauche", "rh", "ressources humaines", "jury", "interne", "equipe", "formation", "cours", "evaluation"]

    /// Vrai si ce type d'appel interdit de lire le visage des autres.
    public static func interdit(type: TypeAppel, ecrit: String? = nil) -> Bool {
        if type == .entretien { return true }
        guard let ecrit else { return false }
        let mots = ecrit.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr"))
            .split(whereSeparator: { !$0.isLetter }).map(String.init)
        let phrase = " " + mots.joined(separator: " ") + " "
        return interdits.contains { phrase.contains(" " + $0 + " ") }
    }

    /// Ce qui est lu, et pourquoi le reste ne l'est pas. Allumée d'office pour un prospect, un client, un expert ou
    /// un appel sans type ; le type interdit passe avant tout.
    public static func decider(type: TypeAppel, ecrit: String? = nil, reglage: Bool = true, coupeeIci: Bool = false) -> (portee: Portee, coupure: Coupure?) {
        if interdit(type: type, ecrit: ecrit) { return (.soi, .typeInterdit) }
        if !reglage { return (.soi, .reglage) }
        if coupeeIci { return (.soi, .coupeeIci) }
        return (.tous, nil)
    }

    /// La phrase qu'Antonin dit au début : elle nomme les deux choses, la transcription et les visages. C'est lui qui
    /// la dit ; l'app ne vérifie rien.
    public static func annonce(_ portee: Portee) -> String {
        switch portee {
        case .tous: return "« Je prends des notes avec un outil qui transcrit l'appel et regarde les expressions des visages. Ça vous va ? »"
        case .soi: return "« Je prends des notes avec un outil qui transcrit l'appel. Ça vous va ? »"
        }
    }
}

/// Un fait observable sur un visage. La liste est fermée : rien ici ne nomme ce que la personne ressent ou pense.
public enum FaitVisage: String, Codable, Sendable, CaseIterable {
    case sourire, froncement, regardEcran, regardAilleurs, hochement, absent, illisible

    /// Ce qu'on écrit : un verbe qui décrit ce qui se voit.
    public var texte: String {
        switch self {
        case .sourire: return "sourit"
        case .froncement: return "fronce les sourcils"
        case .regardEcran: return "regarde l'écran"
        case .regardAilleurs: return "regarde ailleurs"
        case .hochement: return "hoche la tête"
        case .absent: return "n'est plus à l'image"
        case .illisible: return "visage illisible"
        }
    }
}

/// Ce que l'app garde d'un visage : un instant, un rang, un fait. Aucune image, aucun point du visage, aucun nom.
public struct ObservationVisage: Codable, Sendable, Equatable {
    /// Secondes depuis le début de l'appel.
    public var t: Double
    /// 0 : Antonin (sa caméra). 1, 2… : les autres, dans l'ordre où ils sont apparus. Ce n'est pas une identité.
    public var visage: Int
    public var fait: FaitVisage

    public init(t: Double, visage: Int, fait: FaitVisage) {
        self.t = t
        self.visage = visage
        self.fait = fait
    }

    /// La ligne lisible : « Toi : sourit à 12:04 », « Visage 2 : regarde ailleurs à 3:10 ».
    public var ligne: String { "\(visage == 0 ? "Toi" : "Visage \(visage)") : \(fait.texte) à \(Texte.duree(t))" }
}

/// Les observations d'un appel, et ce qui en est écrit dans son dossier (`visages.json`).
public struct JournalVisages: Codable, Sendable, Equatable {
    public static let fichier = "visages.json"
    /// En dessous de cette qualité (0 à 1, donnée par Vision), on écrit « visage illisible » et on ne trace rien.
    public static let seuilDeQualite = 0.35

    public var portee: LectureVisages.Portee
    public var coupure: LectureVisages.Coupure?
    public var observations: [ObservationVisage] = []

    public init(portee: LectureVisages.Portee, coupure: LectureVisages.Coupure?) {
        self.portee = portee
        self.coupure = coupure
    }

    /// Note une observation, si elle a le droit d'être notée : les autres visages seulement quand la portée le
    /// permet, et, sous le seuil de qualité, le seul fait « illisible ».
    public mutating func noter(_ observation: ObservationVisage, qualite: Double) {
        guard observation.visage == 0 || portee == .tous else { return }
        var o = observation
        if qualite < Self.seuilDeQualite { o.fait = .illisible }
        // Un visage illisible ne se répète pas à chaque image : une ligne suffit tant qu'il le reste.
        if o.fait == .illisible, observations.last(where: { $0.visage == o.visage })?.fait == .illisible { return }
        // Pareil pour un visage sorti de l'image.
        if o.fait == .absent, observations.last(where: { $0.visage == o.visage })?.fait == .absent { return }
        observations.append(o)
    }

    /// La portée change en cours d'appel (« C'est un entretien », témoin cliqué, réglage) : ce qui avait été lu des
    /// autres est effacé, pas seulement masqué.
    public mutating func restreindre(_ coupure: LectureVisages.Coupure) {
        portee = .soi
        self.coupure = coupure
        observations.removeAll { $0.visage != 0 }
    }

    /// Le seul signal qui peut rejoindre le texte envoyé au conseiller : des lignes de faits, jamais une image.
    public func signal(depuis t: Double) -> [String] {
        observations.filter { $0.t >= t && $0.fait != .illisible }.map(\.ligne)
    }
}
