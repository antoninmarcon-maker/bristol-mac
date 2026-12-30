import Foundation

/// Choisit QUAND une note apparaît. C'est le cœur du produit.
///
/// Sur les 22 appels étudiés, 38 % des notes arrivaient pendant qu'Antonin parlait, donc illisibles,
/// et une note sur huit arrivait plus de 15 secondes après la phrase qui la motivait.
/// Les règles, dans l'ordre où elles s'appliquent :
/// 1. une alerte (règle locale) ou une réponse à une demande directe passe tout de suite ;
/// 2. une note du conseiller attend qu'Antonin ait fini sa phrase ;
/// 3. si elle attend trop, elle est jetée : mieux vaut pas de note qu'une note en retard ;
/// 4. une note plus récente du conseiller remplace celle qui attendait ;
/// 5. jamais deux notes qui disent la même chose, jamais une note sur un objectif déjà atteint ;
/// 6. ce que l'app relève elle-même (objection, signe d'intérêt, conseil de voix : source `mesure`) passe en dernier :
///    seulement quand Antonin se tait, que l'écran est libre et qu'aucune note n'attend ; une fois par sujet et par
///    appel ; jeté au bout de `attenteReleve` secondes. Une vraie note prend sa place presque tout de suite.
public struct FileDeNotes: Sendable {
    /// Pourquoi une note n'a pas été montrée.
    public enum Refus: String, Sendable, Equatable {
        case vide = "vide"
        case dejaDite = "déjà dite"
        case dejaObtenu = "objectif déjà atteint"
        case tropTard = "trop tard"
        case remplacee = "remplacée par une plus récente"
    }

    struct Attente: Sendable, Equatable {
        var suggestion: Suggestion
        var proposee: Double
    }

    public private(set) var affichee: NoteAffichee?
    /// Toutes les notes passées à l'écran, dans l'ordre. Les relevés n'y sont pas : ils ont leur propre liste, pour ne
    /// se mêler ni à `notes.md`, ni à ce que le conseiller croit avoir déjà dit, ni au compte des notes.
    public private(set) var historique: [NoteAffichee] = []
    /// Les objections, signes d'intérêt et conseils de voix passés à l'écran, dans l'ordre.
    public private(set) var releves: [NoteAffichee] = []
    private(set) var enAttente: [Attente] = []
    private var derniereDuConseiller = -Double.infinity

    public init() {}

    /// Le nombre de notes qui attendent. Un relevé qui attend ne s'annonce pas : l'anneau jaune est pour les notes.
    public var nombreEnAttente: Int { enAttente.filter { $0.suggestion.source != .mesure }.count }

    /// Vrai si ce sujet a déjà été relevé, à l'écran ou en attente : il ne sera pas proposé deux fois.
    public func dejaReleve(_ sujet: String) -> Bool {
        releves.contains { $0.sujet == sujet } || enAttente.contains { $0.suggestion.source == .mesure && $0.suggestion.sujet == sujet }
    }

    /// Propose une note. Renvoie les lignes de journal à écrire (refus ou remplacement).
    public mutating func proposer(_ brute: Suggestion, a t: Double, atteints: Set<String>, reglages r: Reglages) -> [Effet] {
        var s = brute
        s.texte = Texte.couper(s.texte.trimmingCharacters(in: .whitespacesAndNewlines), a: r.longueurNote)
        guard !s.texte.isEmpty else { return [refus(s, .vide)] }
        if s.source == .mesure {
            // Deux objections différentes se ressemblent mot pour mot (« Claire dit… ») : c'est le sujet qui départage.
            if dejaReleve(s.sujet) { return [refus(s, .dejaDite)] }
            enAttente.append(Attente(suggestion: s, proposee: t))
            return []
        }
        // La réponse à une question directe passe toujours : Antonin l'attend, même si l'objectif est déjà coché
        // ou si la même réponse a déjà été montrée. Elle n'est donc liée à aucun objectif.
        if s.urgente { s.sujet = "" }
        if !s.sujet.isEmpty, atteints.contains(s.sujet) { return [refus(s, .dejaObtenu)] }
        if s.source != .regle, !s.urgente {
            let connues = historique.map(\.texte) + enAttente.filter { $0.suggestion.source != .mesure }.map(\.suggestion.texte)
            if connues.contains(where: { Texte.ressemblance($0, s.texte) >= r.ressemblanceMax }) { return [refus(s, .dejaDite)] }
        }
        var effets: [Effet] = []
        if s.source != .regle, !s.urgente {
            // Le conseiller relit tout l'appel à chaque demande : sa dernière note vaut mieux que la précédente.
            for a in enAttente where a.suggestion.duConseil {
                effets.append(refus(a.suggestion, .remplacee))
            }
            enAttente.removeAll { $0.suggestion.duConseil }
        }
        enAttente.append(Attente(suggestion: s, proposee: t))
        return effets
    }

    /// Applique les règles à l'instant `t`. À appeler à chaque événement, tic compris.
    public mutating func avancer(a t: Double, toiParle: Bool, atteints: Set<String>, reglages r: Reglages) -> [Effet] {
        var effets: [Effet] = []

        if let n = affichee {
            if !n.sujet.isEmpty, atteints.contains(n.sujet) {
                effets.append(retirer("objectif atteint"))
            } else if t - n.depuis >= (n.source == .mesure ? r.tracAffichage : r.affichageMax) {
                effets.append(retirer("lue"))
            }
        }

        var gardees: [Attente] = []
        for a in enAttente {
            let s = a.suggestion
            if !s.sujet.isEmpty, atteints.contains(s.sujet) {
                effets.append(refus(s, .dejaObtenu))
            } else if s.source != .regle, !s.urgente, t - a.proposee > (s.source == .mesure ? r.attenteReleve : r.attenteMax) {
                effets.append(refus(s, .tropTard))
            } else {
                gardees.append(a)
            }
        }
        enAttente = gardees

        guard let i = prochaine(a: t, toiParle: toiParle, reglages: r) else { return effets }
        let a = enAttente.remove(at: i)
        if affichee != nil { effets.append(retirer("remplacée")) }
        let note = NoteAffichee(
            texte: a.suggestion.texte, genre: a.suggestion.genre, sujet: a.suggestion.sujet,
            source: a.suggestion.source, proposee: a.proposee, depuis: t)
        affichee = note
        if note.source == .mesure {
            releves.append(note)
        } else {
            historique.append(note)
            if note.source != .regle { derniereDuConseiller = t }
        }
        effets.append(.montrer(note))
        return effets
    }

    /// Antonin retire la note lui-même.
    public mutating func masquer() -> [Effet] {
        affichee == nil ? [] : [retirer("masquée")]
    }

    /// Vide ce qui attend (pause, fin d'appel). La note à l'écran est retirée aussi.
    public mutating func vider(raison: String) -> [Effet] {
        enAttente.removeAll()
        return affichee == nil ? [] : [retirer(raison)]
    }

    /// « C'est un entretien » : les objections et les signes d'intérêt relevés, à l'écran, en attente ou passés,
    /// disparaissent, ceux de l'app comme ceux du conseiller.
    public mutating func oublierLesObjections() -> [Effet] {
        enAttente.removeAll { $0.suggestion.releveUneObjection }
        releves.removeAll { $0.genre != .voix }
        historique.removeAll { Suggestion(texte: $0.texte, genre: $0.genre).releveUneObjection }
        guard let n = affichee, Suggestion(texte: n.texte, genre: n.genre).releveUneObjection else { return [] }
        affichee = nil
        // La raison « lue » : le retrait ne laisse pas de ligne au journal.
        return [.retirer(n, raison: "lue")]
    }

    // MARK: Règles

    /// L'indice de la note à montrer maintenant, s'il y en a une.
    private func prochaine(a t: Double, toiParle: Bool, reglages r: Reglages) -> Int? {
        let ageAffichee = affichee.map { t - $0.depuis }
        let alerteFraiche = affichee.map { $0.source == .regle && t - $0.depuis < r.affichageMinAlerte } ?? false

        // 1. Alertes et réponses directes : tout de suite, en laissant à l'alerte précédente le temps d'être lue.
        if let i = enAttente.firstIndex(where: { $0.suggestion.source == .regle || $0.suggestion.urgente }) {
            return alerteFraiche ? nil : i
        }
        // 2. Notes du conseiller : seulement quand Antonin se tait, et pas trop souvent.
        guard !toiParle, !alerteFraiche else { return nil }
        if let i = enAttente.lastIndex(where: { $0.suggestion.source != .mesure }) {
            // Un relevé à l'écran cède vite la place : le temps d'être aperçu, pas celui d'une note.
            let minimum = affichee?.source == .mesure ? r.affichageMinReleve : r.affichageMin
            if let age = ageAffichee, age < minimum { return nil }
            return t - derniereDuConseiller >= r.ecartNotes ? i : nil
        }
        // 3. Les relevés de l'app : seulement sur un écran libre. L'objection d'abord, la voix en dernier.
        guard affichee == nil else { return nil }
        let rang: [GenreNote: Int] = [.signalObjection: 0, .signalInteret: 1]
        return enAttente.indices.min { (rang[enAttente[$0].suggestion.genre] ?? 2) < (rang[enAttente[$1].suggestion.genre] ?? 2) }
    }

    private mutating func retirer(_ raison: String) -> Effet {
        let n = affichee!
        affichee = nil
        return .retirer(n, raison: raison)
    }

    private func refus(_ s: Suggestion, _ raison: Refus) -> Effet {
        .journal("\(s.source == .mesure ? "signal écarté" : "note écartée") (\(raison.rawValue)) : \(s.texte)")
    }
}

extension Suggestion {
    /// Une objection ou un signe d'intérêt de l'autre, relevé par l'app ou écrit par un conseiller.
    var releveUneObjection: Bool {
        genre == .objection || genre == .signalObjection || genre == .signalInteret || Texte.simple(texte).hasPrefix("objection")
    }

    /// Une note soufflée ordinaire : ni une règle de l'app, ni une réponse directe, ni un relevé.
    var duConseil: Bool { source != .regle && source != .mesure && !urgente }
}
