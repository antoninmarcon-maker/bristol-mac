import Foundation

/// La place que le bandeau prend dans la barre des menus, de chaque côté de l'encoche.
///
/// Repliée, la casquette ne noircit que ce qu'il lui faut pour écrire : les menus et les icônes d'à côté restent
/// visibles. Elle ne prend toute sa largeur que dépliée, sous la souris. Tout est en points.
/// Ce qu'un dessin dépasse de l'encoche physique, en points : à gauche, à droite, et dessous.
public struct Depassement: Sendable, Equatable {
    public var gauche: Double
    public var droite: Double
    public var dessous: Double

    /// - Parameters:
    ///   - dessin: le rectangle dessiné, mesuré depuis le coin haut gauche de l'écran (x vers la droite, y vers le bas).
    ///   - milieu: l'abscisse du milieu de l'écran, où est l'encoche.
    public init(dessin: (x: Double, y: Double, largeur: Double, hauteur: Double)?, milieu: Double, encoche: Double, haut: Double) {
        guard let d = dessin, d.largeur > 0, d.hauteur > 0 else {
            gauche = 0; droite = 0; dessous = 0
            return
        }
        gauche = max(0, (milieu - encoche / 2) - d.x)
        droite = max(0, (d.x + d.largeur) - (milieu + encoche / 2))
        dessous = max(0, (d.y + d.hauteur) - haut)
    }

    /// Au repos, la place d'un témoin de chaque côté, et rien sous la barre des menus.
    public static let reposMax = 24.0

    public var tientAuRepos: Bool { gauche <= Self.reposMax && droite <= Self.reposMax && dessous <= 0.5 }
}

public struct Emprise: Sendable, Equatable {
    /// Largeur de l'encoche.
    public var encoche: Double
    /// Largeur d'une aile au plus (celle de la casquette dépliée).
    public var aileMax: Double
    /// Marge du côté de l'écran, et écart du côté de l'encoche.
    public var marge: Double
    public var bord: Double
    /// Largeur du bloc de la note, qui pend sous l'encoche.
    public var bloc: Double
    /// Ce dont le bandeau dépasse du bloc de la note, de chaque côté, quand une note est affichée.
    public var debord: Double

    public init(encoche: Double, aileMax: Double, marge: Double, bord: Double, bloc: Double, debord: Double) {
        self.encoche = encoche
        self.aileMax = aileMax
        self.marge = marge
        self.bord = bord
        self.bloc = bloc
        self.debord = debord
    }

    /// La place qu'une aile laisse à ce qui s'y écrit, au plus.
    public var contenuMax: Double { max(0, aileMax - marge - bord) }

    /// La largeur de chaque aile, la même des deux côtés.
    /// - Parameters:
    ///   - gauche: largeur de ce qui s'écrit à gauche de l'encoche (la lampe, les premiers objectifs).
    ///   - droite: largeur de ce qui s'écrit à droite (la suite des objectifs, le temps).
    ///   - depliee: la casquette est dépliée sous la souris : elle prend toute sa largeur.
    ///   - noteDessous: une note ou la carte de fin est affichée sous l'encoche : le bandeau la coiffe.
    public func aile(gauche: Double, droite: Double, depliee: Bool, noteDessous: Bool) -> Double {
        if depliee { return aileMax }
        var aile = max(0, gauche, droite).rounded(.up) + marge + bord
        if noteDessous { aile = max(aile, ((bloc - encoche) / 2 + debord).rounded(.up)) }
        return min(aileMax, aile)
    }

    /// La largeur du bandeau entier : l'encoche et ses deux ailes.
    public func largeur(gauche: Double, droite: Double, depliee: Bool, noteDessous: Bool) -> Double {
        encoche + 2 * aile(gauche: gauche, droite: droite, depliee: depliee, noteDessous: noteDessous)
    }
}
