import Foundation

/// Combien de temps Antonin parle sans rendre la parole.
///
/// La durée est la somme de ses phrases, pas le temps qui sépare la première de la dernière : une attente au bout du
/// fil n'est pas un monologue. Ce qui rend la parole, et remet le compte à zéro :
/// - une vraie réponse de l'autre (`Reglages.motsReponse` mots, ou deux secondes de voix pas encore transcrites) ;
/// - une réponse courte à une question (« Oui. » après « C'est vous qui décidez ? ») ; un « d'accord » glissé au milieu
///   d'une explication, lui, ne compte pas ;
/// - un silence de plus de huit secondes ;
/// - une pause, ou un moment où l'on n'entendait plus l'autre : on ne sait pas ce qu'il a répondu.
///
/// Le même calcul sert deux fois. En direct, sur la détection de voix et les phrases déjà transcrites : c'est lui qui
/// déclenche « Rends-lui la parole. » À la fin, sur la transcription rangée seule : c'est lui qu'écrivent le bilan et la
/// carte. Une phrase transcrite en retard ne peut donc pas fausser le chiffre qui reste.
struct Monologue: Sendable, Equatable {
    var debut: Double
    var duree: Double
    /// La fin de la dernière phrase comptée.
    var fin: Double

    /// Un passage de parole. `mots` est inconnu tant que la phrase n'est pas transcrite.
    struct Tour: Sendable, Equatable {
        var de: Double
        var a: Double
        var mots: Int?
    }

    /// Un silence plus long que ça met fin au monologue.
    static let silence = 8.0
    /// Une voix entendue aussi longtemps, pas encore transcrite, a dit plus qu'un « d'accord ».
    static let vraieReponse = 2.0
    /// Une réponse suit la question de près ; la transcription, elle, date à quelques dixièmes de seconde.
    static let tolerance = 0.7

    /// Réunit les passages qui se touchent (la détection et la transcription d'une même phrase). Les mots s'ajoutent.
    static func fondre(_ tours: [Tour]) -> [Tour] {
        var sortie: [Tour] = []
        for tour in tours.sorted(by: { $0.de < $1.de }) where tour.a >= tour.de {
            if var dernier = sortie.last, tour.de <= dernier.a + 0.05 {
                dernier.a = max(dernier.a, tour.a)
                if let mots = tour.mots { dernier.mots = (dernier.mots ?? 0) + mots }
                sortie[sortie.count - 1] = dernier
            } else {
                sortie.append(tour)
            }
        }
        return sortie
    }

    /// Les monologues, dans l'ordre. Le dernier est celui qui est peut-être encore en cours.
    /// - Parameters:
    ///   - questions: la fin de chaque question posée par Antonin.
    ///   - trous: pauses et coupures ; rien de ce qui s'y passe ne compte.
    static func suite(toi: [Tour], eux: [Tour], questions: [Double], phrases: [Double], trous: [(de: Double, a: Double)], motsReponse: Int) -> [Monologue] {
        let miens = fondre(toi)
        var coupes: [(de: Double, a: Double)] = trous
        for tour in fondre(eux) {
            // La phrase d'Antonin à laquelle ce tour répond : la dernière finie avant lui.
            let derniere = phrases.last { $0 <= tour.de + tolerance }
            let aUneQuestion = derniere.map { fin in questions.contains { abs($0 - fin) < 0.01 } } ?? false
            let vraie = tour.mots.map { $0 >= motsReponse } ?? (tour.a - tour.de >= vraieReponse)
            if vraie || (aUneQuestion && tour.mots != nil) { coupes.append((tour.de, tour.a)) }
        }
        coupes.sort { $0.de < $1.de }

        var sortie: [Monologue] = []
        for tour in miens {
            // Une réponse au milieu d'une phrase d'Antonin la partage en deux.
            var morceaux: [(de: Double, a: Double)] = []
            var de = tour.de
            for c in coupes where c.a > tour.de && c.de < tour.a {
                if c.de > de { morceaux.append((de, c.de)) }
                de = max(de, c.a)
            }
            if de < tour.a { morceaux.append((de, tour.a)) }
            for m in morceaux {
                if var courant = sortie.last, m.de - courant.fin <= silence,
                    !coupes.contains(where: { $0.a <= m.de + 1e-6 && $0.a > courant.fin - 1e-6 })
                {
                    courant.duree += m.a - m.de
                    courant.fin = m.a
                    sortie[sortie.count - 1] = courant
                } else {
                    sortie.append(Monologue(debut: m.de, duree: m.a - m.de, fin: m.a))
                }
            }
        }
        return sortie
    }
}
