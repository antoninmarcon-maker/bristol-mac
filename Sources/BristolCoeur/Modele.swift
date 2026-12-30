import Foundation

/// Qui parle : « Toi » (le micro) ou « Eux » (le son de l'application de visio).
public enum Voix: String, Codable, Sendable, CaseIterable, Hashable {
    case toi, eux

    /// Le nom écrit dans les fichiers de séance, celui que le skill `/bristol` attend.
    public var etiquette: String { self == .toi ? "Toi" : "Eux" }
}

/// Une phrase transcrite, avec ses instants en secondes depuis le début de la séance.
public struct Parole: Codable, Sendable, Equatable {
    public var voix: Voix
    public var debut: Double
    public var fin: Double
    public var texte: String

    public init(voix: Voix, debut: Double, fin: Double, texte: String) {
        self.voix = voix; self.debut = debut; self.fin = fin; self.texte = texte
    }
}

/// Le type d'appel change ce que l'app a le droit de faire : pas d'« humeur de l'échange » en entretien (voir SuiviHumeur).
public enum TypeAppel: String, Codable, Sendable, CaseIterable {
    case prospect, client, expert, entretien, autre

    /// Lit un type écrit à la main : « Entretien », « recrutement », « Client ». Absent ou inconnu : `autre`.
    public static func lire(_ brut: String?) -> TypeAppel {
        guard let brut else { return .autre }
        let s = Texte.simple(brut).trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = TypeAppel(rawValue: s) { return exact }
        if annonceUnEntretien(brut) { return .entretien }
        if s.contains("prospect") { return .prospect }
        if s.contains("client") { return .client }
        if s.contains("expert") { return .expert }
        return .autre
    }

    /// Vrai si ce texte parle d'un recrutement : « Entretien, mission… », « Hugo, recruteur », « Directrice RH ».
    /// Large exprès : une humeur coupée à tort se remarque et ne coûte rien, une humeur lue en entretien est interdite.
    static func annonceUnEntretien(_ texte: String) -> Bool {
        let mots = Lexique.mots(texte).map(\.simple)
        if mots.contains("rh") || mots.contains("drh") { return true }
        if mots.contains(where: { m in ["entretien", "recrut", "embauch", "candidat"].contains { m.hasPrefix($0) } }) { return true }
        let suite = " " + mots.joined(separator: " ") + " "
        return [" chasseur de tete", " chasseuse de tete", " talent acquisition ", " ressources humaines "].contains { suite.contains($0) }
    }
}

/// Ce qu'Antonin veut obtenir de l'appel. Trois au plus, visibles en permanence.
public struct Objectif: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    /// Deux ou trois mots, affichés dans l'encoche : « Budget ».
    public var texte: String
    /// Ce qu'il faut demander, repris dans le rappel de fin : « son budget ».
    public var rappel: String
    /// Mots qui prouvent l'objectif sans modèle. Vide : seul le conseiller ou Antonin le coche.
    public var indices: [String]
    /// Qui doit prononcer ces mots. `nil` : peu importe.
    public var voix: Voix?

    public init(id: String, texte: String, rappel: String, indices: [String] = [], voix: Voix? = nil) {
        self.id = id; self.texte = texte; self.rappel = rappel; self.indices = indices; self.voix = voix
    }

    private enum CodingKeys: String, CodingKey { case id, texte, rappel, indices, voix }

    /// Lecture tolérante : seul `texte` est obligatoire dans une fiche écrite à la main.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let texte = try c.decode(String.self, forKey: .texte)
        self.init(
            id: try c.decodeIfPresent(String.self, forKey: .id) ?? Texte.cle(texte),
            texte: texte,
            rappel: try c.decodeIfPresent(String.self, forKey: .rappel) ?? texte.lowercased(),
            indices: try c.decodeIfPresent([String].self, forKey: .indices) ?? [],
            voix: try c.decodeIfPresent(Voix.self, forKey: .voix))
    }
}

/// La fiche préparée avant l'appel : qui, pourquoi, combien de temps.
public struct Preparation: Codable, Sendable, Equatable {
    public var titre: String
    public var interlocuteur: String
    public var type: TypeAppel
    /// Durée prévue en secondes. Zéro : pas de rappel de temps.
    public var dureePrevue: Double
    public var objectifs: [Objectif]
    /// Ce qu'on sait déjà (fiche du CRM, échanges précédents). Donné au conseiller, jamais affiché.
    public var contexte: String
    /// L'heure prévue du rendez-vous, telle que l'agenda la donne : « 2026-12-28T11:00:00+01:00 ». Facultative.
    public var debutPrevu: String?
    /// Secondes entre le début prévu et le démarrage du suivi, calculées par l'app à l'ouverture de l'appel.
    /// Le 28/12 le suivi a démarré sept minutes après le début : l'annonce de la transcription, faite avant, n'a pas
    /// pu être entendue, et la carte retirait un point pour cela.
    public var retard: Double = 0

    /// Au-delà de ce retard, l'app ne peut pas savoir si la transcription a été annoncée.
    public static let retardSansAnnonce = 90.0
    public var annonceVerifiable: Bool { retard < Self.retardSansAnnonce }

    /// La même fiche, avec le retard du suivi sur l'heure prévue. Sans heure lisible, ou en avance : aucun retard.
    public func demarree(_ debut: Date) -> Preparation {
        var p = self
        guard let texte = debutPrevu, let prevu = ISO8601DateFormatter().date(from: texte) else { return p }
        // Une heure d'un autre jour n'est pas celle de cet appel : la fiche a servi plus tard que prévu.
        let ecart = debut.timeIntervalSince(prevu)
        p.retard = ecart > 0 && ecart < 4 * 3600 ? ecart : 0
        return p
    }

    public init(
        titre: String, interlocuteur: String = "", type: TypeAppel = .autre, dureePrevue: Double = 1800,
        objectifs: [Objectif] = [], contexte: String = ""
    ) {
        self.titre = titre; self.interlocuteur = interlocuteur
        // Le type écrit à la main n'est pas la seule barrière : un titre ou un interlocuteur qui parle de recrutement
        // fait un entretien, quoi que dise la fiche. Tout ce qui en dépend (humeur, conseiller, carte) suit.
        self.type = TypeAppel.annonceUnEntretien(titre) || TypeAppel.annonceUnEntretien(interlocuteur) ? .entretien : type
        self.dureePrevue = dureePrevue; self.objectifs = Array(objectifs.prefix(Self.objectifsMax)); self.contexte = contexte
    }

    public static let objectifsMax = 3

    /// Une fiche vide, pour démarrer sans rien avoir préparé.
    public static func libre(titre: String = "Appel") -> Preparation { Preparation(titre: titre) }

    private enum CodingKeys: String, CodingKey { case titre, interlocuteur, type, dureePrevue, objectifs, contexte, debutPrevu, retard }

    /// Lecture tolérante : une fiche écrite à la main peut omettre presque tout.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let titre = try c.decodeIfPresent(String.self, forKey: .titre) ?? "Appel"
        self.init(
            titre: titre,
            interlocuteur: try c.decodeIfPresent(String.self, forKey: .interlocuteur) ?? "",
            type: TypeAppel.lire(try? c.decodeIfPresent(String.self, forKey: .type)),
            dureePrevue: max(0, try c.decodeIfPresent(Double.self, forKey: .dureePrevue) ?? 1800),
            objectifs: try c.decodeIfPresent([Objectif].self, forKey: .objectifs) ?? [],
            contexte: try c.decodeIfPresent(String.self, forKey: .contexte) ?? "")
        debutPrevu = try? c.decodeIfPresent(String.self, forKey: .debutPrevu)
        retard = max(0, (try? c.decodeIfPresent(Double.self, forKey: .retard)) ?? 0)
    }
}

/// Ce que dit une note. Sert à la couleur du repère dans l'encoche et au tri dans le compte rendu.
public enum GenreNote: String, Codable, Sendable, CaseIterable {
    case question, objection, fait, chiffre, rappel, alerte
    /// Ce que l'app relève elle-même (source `mesure`) : une objection ou un signe d'intérêt dans les mots de
    /// l'autre, un fait mesuré sur la voix d'Antonin. Jamais écrits par le conseiller.
    case signalObjection, signalInteret, voix

    /// Les genres qu'un modèle de langage ou une note venue d'ailleurs ont le droit de porter.
    public static let duConseiller: Set<GenreNote> = [.question, .objection, .fait, .chiffre, .rappel]
}

/// D'où vient une note. Une règle locale passe tout de suite ; le conseiller attend le bon moment ; ce que l'app
/// relève elle-même (`mesure`) passe après tout le reste.
public enum SourceNote: String, Codable, Sendable {
    case regle, conseiller, externe, mesure
}

/// Une note proposée, pas encore montrée.
public struct Suggestion: Codable, Sendable, Equatable {
    public var texte: String
    public var genre: GenreNote
    /// Clé de dédoublonnage. Si c'est l'identifiant d'un objectif, la note tombe quand l'objectif est atteint.
    public var sujet: String
    public var source: SourceNote
    /// Réponse à une demande directe d'Antonin : elle passe même s'il parle.
    public var urgente: Bool

    public init(texte: String, genre: GenreNote = .question, sujet: String = "", source: SourceNote = .conseiller, urgente: Bool = false) {
        self.texte = texte; self.genre = genre; self.sujet = sujet; self.source = source; self.urgente = urgente
    }
}

/// Une note à l'écran.
public struct NoteAffichee: Codable, Sendable, Equatable {
    public var texte: String
    public var genre: GenreNote
    public var sujet: String
    public var source: SourceNote
    /// Instant où elle a été proposée, et instant où elle est apparue.
    public var proposee: Double
    public var depuis: Double

    /// Temps passé à attendre le bon moment.
    public var retenue: Double { depuis - proposee }
}

/// Le constat du conseiller sur un objectif : atteint, avec la phrase qui le prouve.
public struct Constat: Codable, Sendable, Equatable {
    public var id: String
    public var preuve: String
    public init(id: String, preuve: String) { self.id = id; self.preuve = preuve }
}

/// La réponse du conseiller à une demande : au plus une note, et les objectifs qu'il juge atteints.
public struct ReponseConseil: Codable, Sendable, Equatable {
    public var note: Suggestion?
    public var constats: [Constat]
    public init(note: Suggestion? = nil, constats: [Constat] = []) { self.note = note; self.constats = constats }
}

/// Ce qu'Antonin peut commander pendant l'appel (raccourcis, menu).
public enum Commande: Codable, Sendable, Equatable {
    case pause, reprise, fin
    /// Retire la note à l'écran.
    case masquer
    /// Coche ou décoche un objectif à la main.
    case basculer(objectif: String)
    /// « Aide-moi maintenant » : interroge le conseiller sans attendre.
    case aide
    /// Marque l'annonce de la transcription comme faite.
    case annonceFaite
    /// « C'est un entretien » : la fiche s'était trompée de type. Coupe l'humeur et efface ce qui en avait été lu.
    case entretien
}

/// Tout ce qui arrive à une séance. Le moteur ne connaît rien d'autre : rejouer ces événements redonne le même état.
public enum Evenement: Codable, Sendable, Equatable {
    case parole(Parole)
    /// Une voix commence ou s'arrête (détection sur le son, avant toute transcription).
    case activite(Voix, parle: Bool)
    /// La capture d'une piste reçoit ou ne reçoit plus de son.
    case piste(Voix, vivante: Bool)
    /// Une note venue d'ailleurs (règle externe, ligne ajoutée par un agent dans notes.md).
    case suggestion(Suggestion)
    /// Le conseiller extérieur coche un objectif, avec la phrase qui le prouve (`bristol objectif`).
    case constat(Constat)
    /// La réponse à la demande numéro `demande`.
    case conseil(ReponseConseil, demande: Int)
    /// La demande numéro `demande` a échoué (réseau, clé, délai).
    case conseilEchoue(demande: Int, raison: String)
    case commande(Commande)
    /// L'app a été relancée après un arrêt brutal : rien n'a été écouté entre l'instant `depuis` et maintenant.
    case coupure(depuis: Double)
    /// Une mesure de la voix d'Antonin (débit, silences, hauteur) faite sur le son de SON micro. Voir `SuiviTrac`.
    case mesureVoix(FenetreVoix)
    /// L'horloge avance, rien d'autre.
    case tic
}

/// Un événement et son instant, en secondes depuis le début de la séance.
public struct Horodate: Codable, Sendable, Equatable {
    public var t: Double
    public var e: Evenement
    public init(_ t: Double, _ e: Evenement) { self.t = t; self.e = e }
}

/// Ce que le moteur demande au monde extérieur.
public enum Effet: Sendable, Equatable {
    case demanderConseil(DemandeConseil)
    case montrer(NoteAffichee)
    case retirer(NoteAffichee, raison: String)
    /// Une ligne du journal lisible : ce qui a été décidé et pourquoi.
    case journal(String)
    case terminer
}

/// La photo de l'appel envoyée au conseiller.
public struct DemandeConseil: Sendable, Equatable {
    public var numero: Int
    public var t: Double
    public var preparation: Preparation
    public var paroles: [Parole]
    /// Identifiants des objectifs déjà atteints.
    public var atteints: [String]
    /// Textes des notes déjà montrées, pour ne pas se répéter.
    public var dejaDit: [String]
    public var urgente: Bool
    /// La question posée par Antonin, s'il en a posé une (« Claude, … »).
    public var question: String?
}
