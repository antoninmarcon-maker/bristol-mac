import Foundation

/// Ce que l'encoche montre, mot pour mot, à un instant donné.
///
/// Tout le texte de l'écran se décide ici, sans dessin : c'est ce qui permet de le tester et de le relire
/// d'un coup. La vue ne fait que le poser.
public struct Affiche: Sendable, Equatable {
    /// Le témoin d'écoute, à gauche.
    public enum Lampe: Sendable, Equatable {
        /// L'app entend les deux voix.
        case ecoute
        case pause
        /// Une piste ne donne plus rien : le texte dit laquelle.
        case coupee(String)
        case terminee
    }

    /// La forme d'une note : une couleur, un signe et un mouvement par type, pour qu'elle se comprenne d'un coup d'œil.
    /// Le signe suffit sans la couleur.
    public enum Forme: Sendable, Equatable {
        /// Une question à poser, soufflée par le conseiller : « ? » jaune.
        case souffle
        /// Un fait vérifié : coche verte.
        case fait
        /// Un chiffre : « # » bleu.
        case chiffre
        /// Un objectif coché : la coche verte (dans le fil de la casquette dépliée).
        case objectif
        /// Un rappel de l'app (temps, annonce, parole à rendre) : petit carré et encre jaune.
        case rappel
        /// Une alerte (piste perdue) : carton plein.
        case carton
        /// Ce que l'app relève elle-même, en plus discret. Une objection : rond creux ; un signe d'intérêt : rond
        /// plein (les mêmes formes que sur la carte de fin) ; un conseil de voix : trois barres.
        case objection, interet, voix

        /// La forme d'une note, d'après ce qu'elle dit.
        public init(_ genre: GenreNote) {
            switch genre {
            case .alerte: self = .carton
            case .rappel: self = .rappel
            case .signalObjection: self = .objection
            case .signalInteret: self = .interet
            case .voix: self = .voix
            case .fait: self = .fait
            case .chiffre: self = .chiffre
            case .question, .objection: self = .souffle
            }
        }

        /// Vrai pour un relevé de l'app (objection, signe d'intérêt, voix) : l'encre est plus sourde qu'une note.
        public var releve: Bool { self == .objection || self == .interet || self == .voix }
    }

    /// Le conseiller, en un point : il répond (vert), il peine (jaune : connexion, muet, injoignable), il n'y en a
    /// pas (gris). Appel du 28/12/2026 : personne ne conseillait, et rien ne le disait sans ouvrir le menu.
    public enum Conseil: Sendable, Equatable { case present, peine, aucun }

    /// Où le personnage regarde quand il écoute.
    public enum Regard: Sendable, Equatable {
        /// Personne ne parle : il regarde devant lui.
        case devant
        /// Antonin parle : il baisse les yeux vers lui.
        case toi
        /// L'autre parle : il tourne les yeux vers la caméra.
        case eux
    }

    /// Ce que fait le personnage de l'encoche. Une posture par situation, jamais une humeur : il dit ce que l'app
    /// fait (elle écoute, elle souffle, elle n'entend plus), pas ce que quelqu'un ressent.
    public enum Posture: Sendable, Equatable {
        /// L'appel commence, ou l'app a quelque chose à annoncer hors appel : il descend et regarde Antonin.
        case arrive
        /// Il écoute, les yeux vers celui qui parle.
        case ecoute(Regard)
        /// Il se penche pour montrer une note. `main` : une note soufflée (la main n'est plus dessinée à cette taille, le « ? » jaune le dit).
        case penche(main: Bool)
        /// Une note attend qu'Antonin ait fini sa phrase : il lève la main.
        case leveLaMain
        /// Un objectif vient d'être coché : il le fête, quatre secondes.
        case fete
        /// Un carton : il faut agir tout de suite.
        case alerte
        /// Une voix n'arrive plus.
        case inquiet
        /// En pause : il dort.
        case dort
        /// L'appel est terminé : il salue.
        case salue
    }

    public struct Ligne: Sendable, Equatable {
        public var texte: String
        public var forme: Forme
    }

    public struct Fin: Sendable, Equatable {
        public var titre: String
        public var detail: String
        /// Où est la carte de l'appel (l'image `carte.png`), quand elle a été écrite. `nil` sinon.
        public var carte: String?

        public init(titre: String, detail: String, carte: String? = nil) {
            self.titre = titre
            self.detail = detail
            self.carte = carte
        }
    }

    public var lampe: Lampe
    public var objectifs: [EtatSeance.Case]
    /// « reste 8 min », « 12 min », « temps écoulé », « +3 min ». Jamais de secondes : rien ne doit bouger pour rien.
    public var temps: String
    /// Le même temps en plus court, pour quand la rangée manque de place : « 8 min » pour « reste 8 min ».
    public var tempsCourt: String
    public var depasse: Bool
    public var note: Ligne?
    /// L'humeur de l'échange, pour le petit repère de la ligne de repos. `nil` : rien n'est dessiné. C'est le cas
    /// quand elle est coupée (entretien, réglage), avant la première phrase de l'autre, en pause, quand sa voix
    /// n'arrive plus et une fois l'appel terminé : un repère qui n'est plus tenu à jour serait faux.
    public var humeur: PointHumeur.Etat?
    /// Une note attend qu'Antonin finisse sa phrase.
    public var enAttente: Bool
    /// La carte de fin, quand l'appel est terminé.
    public var fin: Fin?
    /// Les premières secondes d'un appel : la casquette dit qu'elle le suit, pour qu'on le voie sans chercher.
    /// Même forme que la carte de fin. `nil` ensuite, et dès qu'une note prend la place.
    public var accueil: Fin?
    /// Le mot écrit à côté de la lampe quand l'appel n'a pas d'objectifs : sans lui, la casquette ne montrerait
    /// qu'un point rouge noir sur noir, et rien ne dirait que l'appel est suivi (28/12/2026).
    public var mot: String?
    /// Où en est le conseiller, pour le point de couleur de l'encoche repliée. `nil` hors appel et après la fin.
    public var conseil: Conseil?
    /// Ce que fait le personnage de l'encoche à cet instant.
    public var posture: Posture
    /// L'objectif qui vient d'être coché, à fêter sous l'encoche tant qu'aucune note n'y est : « Budget ».
    public var fete: String?

    /// Combien de temps un objectif coché se fête, en secondes.
    public static let dureeFete = 4.0

    /// Combien de temps la casquette dit « Je suis l'appel » au début, en secondes.
    public static let dureeAccueil = 8.0

    /// - Parameters:
    ///   - bilanEcrit: le dossier de l'appel a reçu son bilan sans erreur.
    ///   - carteEcrite: l'image de fin d'appel est dans le dossier. La carte de fin n'en dit plus rien (29/12/2026).
    ///   - demarrage: les prises de son ne sont pas encore ouvertes : la casquette le dit au lieu d'annoncer un appel suivi.
    public init(_ e: EtatSeance, bilanEcrit: Bool = true, carteEcrite: Bool = false, demarrage: Bool = false) {
        if e.terminee {
            lampe = .terminee
        } else if e.enPause {
            lampe = .pause
        } else if e.toiCoupe && e.euxCoupe {
            lampe = .coupee("Son coupé")
        } else if e.euxCoupe {
            lampe = .coupee("Eux coupé")
        } else if e.toiCoupe {
            lampe = .coupee("Micro coupé")
        } else {
            lampe = .ecoute
        }

        objectifs = e.objectifs
        let horloge = Self.temps(ecoule: e.t, reste: e.reste)
        temps = horloge.texte
        tempsCourt = Self.tempsCourt(ecoule: e.t, reste: e.reste)
        depasse = horloge.depasse

        if let n = e.note, !e.terminee {
            note = Ligne(texte: n.texte, forme: Forme(n.genre))
        } else {
            note = nil
        }
        if e.terminee {
            conseil = nil
        } else {
            switch e.conseiller {
            case .pret: conseil = .present
            case .muet: conseil = .peine
            case .absent: conseil = .aucun
            }
        }
        humeur = e.humeurCoupee == nil && !e.enPause && !e.euxCoupe && !e.terminee ? e.humeur?.etat : nil
        enAttente = e.enAttente > 0 && e.note == nil && !e.terminee && !e.enPause

        if e.terminee {
            let atteints = e.objectifs.filter(\.atteint).count
            var morceaux: [String] = []
            if !e.objectifs.isEmpty {
                morceaux.append("\(atteints) objectif\(atteints > 1 ? "s" : "") sur \(e.objectifs.count)")
            }
            morceaux.append(bilanEcrit ? "bilan écrit" : "bilan non écrit")
            fin = Fin(titre: "Appel terminé", detail: morceaux.joined(separator: " · "), carte: nil)
        } else {
            fin = nil
        }

        if e.terminee {
            accueil = nil
        } else if demarrage {
            accueil = Fin(titre: "Je démarre l'écoute", detail: "micro, son du Mac, transcription")
        } else if e.t < Self.dureeAccueil, note == nil, !e.enPause {
            accueil = Fin(titre: "Je suis l'appel", detail: Self.detailAccueil(e))
        } else {
            accueil = nil
        }
        mot = e.objectifs.isEmpty && lampe == .ecoute && !demarrage ? "à l'écoute" : nil

        // Le dernier objectif coché, s'il vient de l'être. En pause et après la fin, plus rien ne se fête.
        let coche = e.terminee || e.enPause ? nil
            : e.objectifs.filter { $0.atteint && $0.depuis.map { e.t - $0 < Self.dureeFete && e.t >= $0 } ?? false }
                .max { ($0.depuis ?? 0) < ($1.depuis ?? 0) }
        fete = note == nil ? coche?.texte : nil
        if fete != nil { accueil = nil }

        if e.terminee {
            posture = .salue
        } else if e.enPause {
            posture = .dort
        } else if note?.forme == .carton {
            posture = .alerte
        } else if let note {
            // Une note à l'écran passe avant la fête : il montre ce qu'il y a à lire.
            posture = .penche(main: note.forme == .souffle)
        } else if coche != nil {
            posture = .fete
        } else if case .coupee = lampe {
            posture = .inquiet
        } else if accueil != nil {
            posture = .arrive
        } else if enAttente {
            posture = .leveLaMain
        } else {
            // Si les deux parlent en même temps, c'est l'autre qu'il écoute : c'est lui qu'il ne faut pas manquer.
            posture = .ecoute(e.euxParle ? .eux : e.toiParle ? .toi : .devant)
        }
    }

    /// Ce que l'accueil dit de l'appel qui commence : ses objectifs et sa durée, ou qu'il n'a pas de fiche.
    static func detailAccueil(_ e: EtatSeance) -> String {
        guard !e.objectifs.isEmpty else { return "Sans fiche : pas d'objectifs à suivre" }
        var morceaux = ["\(e.objectifs.count) objectif\(e.objectifs.count > 1 ? "s" : "")"]
        if let reste = e.reste, reste > 0 { morceaux.append("\(Int((reste / 60).rounded(.up))) min prévues") }
        return morceaux.joined(separator: " · ")
    }

    /// Une annonce de l'app en dehors de tout appel : ce qui manque à l'ouverture, une question de macOS qui attend,
    /// une écoute impossible. Elle prend la forme de la carte de fin : un titre, une ligne de détail.
    public init(annonce titre: String, detail: String) {
        lampe = .terminee
        objectifs = []
        temps = ""
        tempsCourt = ""
        depasse = false
        note = nil
        conseil = nil
        humeur = nil
        enAttente = false
        fin = Fin(titre: titre, detail: detail)
        accueil = nil
        mot = nil
        posture = .arrive
        fete = nil
    }

    /// Le temps en minutes entières. Avec une durée prévue, on montre ce qui reste ; sans, ce qui est passé.
    public static func temps(ecoule: Double, reste: Double?) -> (texte: String, depasse: Bool) {
        guard let reste else { return ("\(Int(max(0, ecoule) / 60)) min", false) }
        if reste > 0 { return ("reste \(Int((reste / 60).rounded(.up))) min", false) }
        let enTrop = Int(-reste / 60)
        return (enTrop == 0 ? "temps écoulé" : "+\(enTrop) min", true)
    }

    /// Le compte à rebours en court : « 8 min » avant la fin prévue, « +3 min » après. Pas de signe moins : filmé sur
    /// l'écran réel, « −4 min » à la quatorzième seconde d'un appel se lisait comme un dépassement (28/12/2026).
    public static func tempsCourt(ecoule: Double, reste: Double?) -> String {
        guard let reste, reste > 0 else { return temps(ecoule: ecoule, reste: reste).texte }
        return "\(Int((reste / 60).rounded(.up))) min"
    }

    /// La phrase que lit VoiceOver, et que le banc peut imprimer.
    public var phrase: String {
        if let fin { return "\(fin.titre). \(fin.detail)." + (fin.carte.map { " \($0)." } ?? "") }
        if let accueil { return "\(accueil.titre). \(accueil.detail)." }
        if let fete { return "Objectif atteint : \(fete)." }
        var morceaux: [String] = []
        switch lampe {
        case .ecoute: morceaux.append("Écoute en cours")
        case .pause: morceaux.append("En pause")
        case .coupee(let quoi): morceaux.append(quoi)
        case .terminee: break
        }
        let restants = objectifs.filter { !$0.atteint }.map(\.texte)
        morceaux.append(restants.isEmpty ? "tous les objectifs sont atteints" : "il reste : " + restants.joined(separator: ", "))
        morceaux.append(temps)
        if let humeur { morceaux.append(humeur == .tiede ? "échange neutre" : "l'échange \(humeur.mot)") }
        if let note { morceaux.append("Note : \(note.texte)") }
        return morceaux.joined(separator: ". ") + "."
    }
}
