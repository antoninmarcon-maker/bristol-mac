import Foundation

/// EXPÉRIMENTAL. Mesures physiques sur un enregistrement : débit, pauses, hauteur de la voix.
///
/// À utiliser sur TA voix (pour t'entraîner) ou sur une voix de synthèse (pour tester), jamais sur
/// l'enregistrement d'une autre personne. Ces mesures ne disent rien d'une émotion : une voix de synthèse
/// qui « hésite » donne les mêmes chiffres qu'une personne qui cherche ses mots. C'est tout l'intérêt de l'essai.
/// Pendant un appel, l'app ne calcule rien de tel sur la piste « Eux » : la fonction n'y est pas branchée.
public struct MesureVoix: Sendable, Equatable {
    /// Durée du premier au dernier son, en secondes.
    public var duree: Double
    /// Nombre de pauses d'au moins 0,3 seconde, et leur durée totale.
    public var pauses: Int
    public var tempsDePause: Double
    /// Hauteur médiane en hertz (0 si aucune trame voisée), et sa variation en demi-tons.
    public var hauteur: Double
    public var variation: Double
    public var mots: Int

    /// Mots par minute, pauses comprises.
    public var debit: Double { duree > 0 ? Double(mots) / duree * 60 : 0 }

    public var phrase: String {
        String(format: "%.0f mots/min · %d pause(s), %.1f s · hauteur %.0f Hz, variation %.1f demi-tons", debit, pauses, tempsDePause, hauteur, variation)
            .replacingOccurrences(of: ".", with: ",")
    }

    public init(echantillons x: [Float], hz: Double, mots: Int) {
        self.mots = mots
        let pas = max(1, Int(hz * 0.02))
        let bloc = max(pas, Int(hz * 0.04))
        var niveaux: [Double] = []
        var hauteurs: [Double?] = []
        var i = 0
        while i + bloc <= x.count {
            let trame = x[i..<i + bloc]
            niveaux.append(DetecteurVoix.niveau(trame))
            hauteurs.append(Self.hauteur(Array(trame), hz: hz))
            i += pas
        }
        let seuil = (niveaux.max() ?? -120) - 32
        let sonore = niveaux.map { $0 > seuil && $0 > -70 }
        guard let premier = sonore.firstIndex(of: true), let dernier = sonore.lastIndex(of: true), premier < dernier else {
            duree = 0; pauses = 0; tempsDePause = 0; hauteur = 0; variation = 0
            return
        }
        var trous: [Double] = []
        var suite = 0
        for k in premier...dernier {
            if sonore[k] {
                if suite > 0 { trous.append(Double(suite) * 0.02) }
                suite = 0
            } else {
                suite += 1
            }
        }
        let longues = trous.filter { $0 >= 0.3 }
        pauses = longues.count
        tempsDePause = longues.reduce(0, +)
        duree = Double(dernier - premier + 1) * 0.02

        let voisees = zip(sonore, hauteurs).compactMap { $0 ? $1 : nil }.sorted()
        guard !voisees.isEmpty else {
            hauteur = 0; variation = 0
            return
        }
        let mediane = voisees[voisees.count / 2]
        hauteur = mediane
        // Un écart de plus d'une demi-octave avec la médiane est presque toujours une erreur de mesure.
        let ecarts = voisees.map { 12 * log2($0 / mediane) }.filter { abs($0) < 6 }
        let moyenne = ecarts.reduce(0, +) / Double(max(ecarts.count, 1))
        variation = (ecarts.reduce(0) { $0 + ($1 - moyenne) * ($1 - moyenne) } / Double(max(ecarts.count, 1))).squareRoot()
    }

    /// Hauteur d'une trame par autocorrélation, entre 70 et 350 Hz. `nil` si la trame n'est pas voisée.
    static func hauteur(_ x: [Float], hz: Double) -> Double? {
        let energie = x.reduce(Float(0)) { $0 + $1 * $1 }
        let court = Int(hz / 350), long = min(Int(hz / 70), x.count / 2)
        guard energie > 1e-4, court >= 1, court < long else { return nil }
        var meilleure: (correlation: Float, decalage: Int) = (0, 0)
        for d in court...long {
            var produit: Float = 0, autre: Float = 0
            for k in 0..<(x.count - d) {
                produit += x[k] * x[k + d]
                autre += x[k + d] * x[k + d]
            }
            let c = produit / max((energie * autre).squareRoot(), 1e-9)
            if c > meilleure.correlation { meilleure = (c, d) }
        }
        return meilleure.correlation > 0.5 && meilleure.decalage > 0 ? hz / Double(meilleure.decalage) : nil
    }
}
