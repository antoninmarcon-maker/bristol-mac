import CoreGraphics
import Foundation

/// Où est la souris par rapport à l'encoche et à l'écran.
///
/// Bristol 71 (28/12/2026) : souris jetée tout en haut de l'écran, l'encoche ne s'ouvrait jamais. En butée contre le
/// bord, macOS donne à la souris l'ordonnée du bord lui-même (`ecran.maxY`), et `CGRect.contains` exclut ce bord :
/// le geste le plus naturel tombait hors de toutes les zones. Les essais ne le voyaient pas, leur pointeur étant
/// simulé. Toute comparaison d'un point de souris à une zone passe donc par ici.
public enum Pointeur {
    /// Le point de la souris, ramené à l'intérieur de l'écran : en butée contre un bord, il compte comme le dernier
    /// point dedans. Coordonnées de l'écran (origine en bas à gauche), comme `NSEvent.mouseLocation`.
    public static func ramener(_ p: CGPoint, dans ecran: CGRect) -> CGPoint {
        guard ecran.width > 1, ecran.height > 1 else { return p }
        return CGPoint(x: min(max(p.x, ecran.minX), ecran.maxX - 0.5), y: min(max(p.y, ecran.minY), ecran.maxY - 0.5))
    }

    /// Le minuteur qui regarde la souris bat-il encore ? Vrai si son dernier regard date de moins d'une seconde
    /// (il regarde seize fois par seconde). Faux s'il n'a jamais regardé, ou plus depuis une veille du Mac.
    public static func regardVivant(dernier: Double?, maintenant: Double) -> Bool {
        guard let dernier else { return false }
        return maintenant - dernier < 1
    }

    /// La zone qui ouvre l'encoche au repos : l'encoche, huit points de chaque côté, deux dessous. Sans encoche,
    /// le milieu de la barre des menus. Elle monte au-dessus du bord de l'écran : rien ne s'y joue au point près.
    public static func zoneDuRepos(ecran: CGRect, largeurEncoche: CGFloat, haut: CGFloat) -> CGRect {
        let large = max(largeurEncoche, 180) + 16
        return CGRect(x: ecran.midX - large / 2, y: ecran.maxY - haut - 2, width: large, height: haut + 2 + debord)
    }

    /// L'encoche elle-même, pour un clic qui ouvre le menu.
    public static func encoche(ecran: CGRect, largeurEncoche: CGFloat, haut: CGFloat) -> CGRect {
        CGRect(x: ecran.midX - largeurEncoche / 2, y: ecran.maxY - haut, width: largeurEncoche, height: haut + debord)
    }

    /// De combien une zone collée en haut de l'écran déborde au-dessus du bord.
    static let debord: CGFloat = 8

    /// Vrai si la souris, en `p`, ouvre l'encoche au repos.
    ///
    /// Sans encoche à l'écran, rien ne s'ouvre (29/12/2026) : un jeu en plein écran change la résolution et l'encoche
    /// disparaît ; il n'y a plus rien à viser, et une carte qui surgit sur une partie est une fenêtre intempestive.
    public static func ouvreLeRepos(
        _ p: CGPoint, ecran: CGRect, largeurEncoche: CGFloat, haut: CGFloat, aUneEncoche: Bool = true
    ) -> Bool {
        aUneEncoche && zoneDuRepos(ecran: ecran, largeurEncoche: largeurEncoche, haut: haut).contains(ramener(p, dans: ecran))
    }

    /// Vrai si la souris, en `p`, est sur l'encoche.
    public static func surLEncoche(_ p: CGPoint, ecran: CGRect, largeurEncoche: CGFloat, haut: CGFloat) -> Bool {
        encoche(ecran: ecran, largeurEncoche: largeurEncoche, haut: haut).contains(ramener(p, dans: ecran))
    }

    /// Le point de la souris dans un panneau, mesuré depuis son coin haut gauche (comme les zones dessinées).
    public static func dans(panneau cadre: CGRect, _ p: CGPoint, ecran: CGRect) -> CGPoint {
        let q = ramener(p, dans: ecran)
        return CGPoint(x: q.x - cadre.minX, y: cadre.maxY - q.y)
    }
}
