import Foundation

/// L'enregistrement audio d'un appel : ce qui a le droit d'être gardé, combien de temps, sous quel nom.
///
/// Décision d'Antonin du 28/12/2026 (« tu dois enregistrer l'écran quand c'est important notamment et l'appel
/// aussi ») : le son de l'appel est gardé sur le Mac, dans le dossier de l'appel, pour réécouter un passage depuis
/// le bilan. Rien ne part au serveur. Coupé en entretien, comme l'humeur.
public enum Enregistrement {
    /// Les deux pistes, une par voix. Pendant l'appel elles s'écrivent en WAV ; à la fin elles sont compressées.
    public static let pistes: [Voix: String] = [.toi: "audio-toi", .eux: "audio-eux"]
    public static let extensions = ["wav", "m4a"]
    /// Hz de ce qui est gardé : assez pour réentendre une voix, quatre fois moins lourd que le son reçu.
    public static let hz = 16_000.0
    /// Jours de conservation quand `reglages.json` ne dit rien (`"conservationAudio": 30`).
    public static let joursParDefaut = 30

    /// Vrai si le son de cet appel peut être gardé : jamais en entretien, jamais si le réglage l'éteint.
    public static func permis(type: TypeAppel, reglage: Bool = true) -> Bool {
        reglage && type != .entretien
    }

    /// La phrase qu'Antonin dit au début. Elle dit ce qui est vrai : enregistré, ou seulement transcrit.
    public static func annonce(enregistre: Bool) -> String {
        enregistre ? "Dis que l'appel est enregistré et transcrit." : "Dis que tu transcris l'appel."
    }

    /// Les mots qui, dits par Antonin, valent annonce.
    public static func estUnFichierAudio(_ nom: String) -> Bool {
        let base = (nom as NSString).deletingPathExtension
        return pistes.values.contains(base) && extensions.contains((nom as NSString).pathExtension.lowercased())
    }

    /// Parmi les dossiers d'appels (nom → date de début), ceux dont le son a dépassé la durée de conservation.
    /// `jours` à 0 ou moins : on garde tout.
    public static func aPurger(_ appels: [String: Date], maintenant: Date, jours: Int) -> [String] {
        guard jours > 0 else { return [] }
        let limite = maintenant.addingTimeInterval(-Double(jours) * 86_400)
        return appels.filter { $0.value < limite }.map(\.key).sorted()
    }

    /// Où reprendre l'écoute pour entendre ce qui s'est dit à `t` : trois secondes avant, jamais avant le début.
    public static func reprise(a t: Double) -> Double { max(0, t - 3) }
}

/// Cale une piste sur l'horloge de l'appel : le son arrive par paquets, avec des trous (pause, coupure) ; le fichier,
/// lui, doit durer exactement le temps de l'appel pour qu'un instant du bilan retombe sur le bon passage.
public struct CalagePiste: Sendable, Equatable {
    public let hz: Double
    /// Échantillons déjà écrits.
    public private(set) var ecrits = 0

    public init(hz: Double = Enregistrement.hz) { self.hz = hz }

    /// Ramène un paquet au débit de la piste (moyenne par paquet d'échantillons : suffisant pour de la voix).
    public static func ramener(_ echantillons: [Float], de source: Double, a cible: Double) -> [Float] {
        guard source > 0, cible > 0, !echantillons.isEmpty else { return [] }
        if abs(source - cible) < 1 { return echantillons }
        let n = max(1, Int((Double(echantillons.count) * cible / source).rounded()))
        var sortie = [Float](repeating: 0, count: n)
        let pas = Double(echantillons.count) / Double(n)
        for i in 0..<n {
            let a = Int(Double(i) * pas), b = max(a + 1, min(echantillons.count, Int(Double(i + 1) * pas)))
            var somme: Float = 0
            for j in a..<min(b, echantillons.count) { somme += echantillons[j] }
            sortie[i] = somme / Float(max(1, min(b, echantillons.count) - a))
        }
        return sortie
    }

    /// Ce qu'il faut écrire pour un paquet qui finit à `fin` (secondes d'appel) : du silence pour combler le trou
    /// depuis le dernier paquet, puis le paquet. Un paquet en retard n'efface rien : il s'écrit à la suite.
    public mutating func poser(_ paquet: [Float], fin: Double) -> (silence: Int, son: [Float]) {
        let debutVoulu = Int((fin * hz).rounded()) - paquet.count
        // Un quart de seconde de jeu : en dessous, c'est le battement normal des paquets, pas un trou.
        let trou = debutVoulu - ecrits
        let silence = trou > Int(hz / 4) ? trou : 0
        ecrits += silence + paquet.count
        return (silence, paquet)
    }
}
