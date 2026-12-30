import Foundation

/// Le son du micro d'Antonin, gardé en mémoire le temps de mesurer sa phrase : débit, silences, hauteur.
///
/// Trois garanties, tenues ici et vérifiées par les essais :
/// - **Rien de la piste de l'autre n'y entre.** Chaque tampon arrive avec le nom de sa piste ; un tampon de la piste
///   « Eux » est jeté avant d'être lu. Une phrase de l'autre ne donne jamais de mesure.
/// - **Un moment où l'autre parle aussi n'est pas mesuré.** Sans casque, le micro entend le haut-parleur : la phrase
///   garde alors le débit tiré de sa transcription, sans silences ni hauteur. De l'autre, on ne reçoit ici que deux
///   instants (il commence, il s'arrête), jamais son.
/// - **Rien n'est écrit.** Quarante-cinq secondes en mémoire au plus, effacées à la pause et à la fin.
public struct SonDuMicro: Sendable {
    /// Un passage de son sans trou, daté sur l'horloge de l'appel.
    private struct Morceau: Sendable {
        var debut: Double
        var hz: Double
        var son: [Float]
        var fin: Double { debut + Double(son.count) / hz }
    }

    /// Le son d'une phrase d'Antonin, prêt à être mesuré hors du fil audio.
    public struct Extrait: Sendable {
        let parole: Parole
        let son: [Float]
        let hz: Double

        /// La mesure de la phrase. `nil` si on n'y trouve pas de voix.
        public func mesurer() -> FenetreVoix? {
            let m = MesureVoix(echantillons: son, hz: hz, mots: Texte.mots(parole.texte).count)
            guard m.duree >= FenetreVoix.dureeMin else { return nil }
            var f = FenetreVoix(m, debut: parole.debut)
            // Les instants sont ceux de la phrase : c'est à eux que le suivi reconnaît qu'il l'a déjà comptée.
            f.fin = parole.fin
            return f
        }
    }

    /// Le son gardé, en secondes : la plus longue phrase recollée (20 s) et le retard de la transcription.
    static let garde = 45.0
    /// Un écart plus petit que ça entre deux tampons est la gigue normale, pas un trou.
    static let gigue = 0.25
    /// La hauteur d'une voix se mesure très bien à cette cadence : on ne garde pas plus.
    static let hzVise = 16000.0
    /// Retards de la détection de voix (`DetecteurVoix`) : elle signale un début et une fin après coup.
    static let retardDebut = 0.3
    static let retardFin = 0.5
    /// Recouvrement toléré avec la voix de l'autre, en secondes.
    static let recouvrement = 0.2

    private var morceaux: [Morceau] = []
    private var reste: [Float] = []
    private var toursDeLAutre: [(de: Double, a: Double?)] = []

    public init() {}

    /// Secondes de son en mémoire.
    public var secondes: Double { morceaux.reduce(0) { $0 + $1.fin - $1.debut } }

    /// Reçoit un tampon de la piste `voix`, terminé à l'instant `fin` de l'appel. Seul le micro d'Antonin est gardé.
    public mutating func recevoir(_ echantillons: [Float], hz: Double, de voix: Voix, fin: Double) {
        guard voix == .toi, hz > 0, !echantillons.isEmpty, fin.isFinite else { return }
        let debut = fin - Double(echantillons.count) / hz
        let facteur = max(1, Int(hz / Self.hzVise))
        let cadence = hz / Double(facteur)
        let suite = morceaux.last.map { $0.hz == cadence && abs(debut - $0.fin) <= Self.gigue } ?? false
        if !suite {
            reste = []
            morceaux.append(Morceau(debut: debut, hz: cadence, son: []))
        }
        // Moyenne de `facteur` échantillons voisins ; ceux qui ne remplissent pas un groupe attendent le tampon suivant.
        let source = reste.isEmpty ? echantillons : reste + echantillons
        let groupes = source.count / facteur
        var reduit = [Float](repeating: 0, count: groupes)
        for g in 0..<groupes {
            var somme: Float = 0
            for k in 0..<facteur { somme += source[g * facteur + k] }
            reduit[g] = somme / Float(facteur)
        }
        reste = Array(source[(groupes * facteur)...])
        let rang = morceaux.count - 1
        morceaux[rang].son += reduit
        elaguer(fin)
    }

    /// L'autre commence ou s'arrête de parler, à l'instant `t` : deux instants, aucun son.
    public mutating func noterLAutre(parle: Bool, a t: Double) {
        if parle {
            if toursDeLAutre.last.map({ $0.a == nil }) != true { toursDeLAutre.append((t - Self.retardDebut, nil)) }
        } else if let i = toursDeLAutre.indices.last, toursDeLAutre[i].a == nil {
            toursDeLAutre[i].a = max(toursDeLAutre[i].de, t - Self.retardFin)
        }
    }

    /// Le son de cette phrase. `nil` si elle n'est pas d'Antonin, si elle est trop courte, si l'autre parlait en même
    /// temps, ou si le micro a eu un trou pendant qu'elle était dite.
    public func extrait(pour p: Parole) -> Extrait? {
        guard p.voix == .toi, p.fin - p.debut >= FenetreVoix.dureeMin else { return nil }
        let commun = toursDeLAutre.reduce(0.0) { $0 + max(0, min(p.fin, $1.a ?? .infinity) - max(p.debut, $1.de)) }
        guard commun <= Self.recouvrement else { return nil }
        guard let m = morceaux.last(where: { $0.debut <= p.debut + Self.gigue && $0.fin >= p.fin - Self.gigue }) else { return nil }
        let de = max(0, Int((p.debut - m.debut) * m.hz)), a = min(m.son.count, Int((p.fin - m.debut) * m.hz))
        guard a > de else { return nil }
        return Extrait(parole: p, son: Array(m.son[de..<a]), hz: m.hz)
    }

    /// Pause, ou fin de l'appel : le son gardé disparaît. L'autre peut être en train de parler : on le garde en tête.
    public mutating func oublier() {
        morceaux = []
        reste = []
    }

    private mutating func elaguer(_ fin: Double) {
        let limite = fin - Self.garde
        morceaux.removeAll { $0.fin < limite }
        // Par paquets de cinq secondes : retirer le début d'un tableau à chaque tampon coûterait pour rien.
        if let m = morceaux.first, limite - m.debut > 5 {
            let trop = Int((limite - m.debut) * m.hz)
            morceaux[0].son.removeFirst(trop)
            morceaux[0].debut += Double(trop) / m.hz
        }
        toursDeLAutre.removeAll { ($0.a ?? .infinity) < limite - 30 }
    }
}
