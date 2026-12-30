import CoreGraphics
import Foundation
import Testing

@testable import BristolCoeur

/// L'écran d'Antonin : 1710 × 1107, encoche de 185 points, barre de 33. Les ordonnées de macOS partent du bas.
@Suite struct PointeurTests {
    let ecran = CGRect(x: 0, y: 0, width: 1710, height: 1107)
    func ouvre(_ x: CGFloat, depuisLeHaut y: CGFloat) -> Bool {
        Pointeur.ouvreLeRepos(CGPoint(x: x, y: 1107 - y), ecran: ecran, largeurEncoche: 185, haut: 33)
    }

    @Test func laSourisEnButeeContreLeHautOuvreLEncoche() {
        // Le geste naturel : la souris jetée en haut bute sur le bord, y = 0 depuis le haut.
        #expect(ouvre(855, depuisLeHaut: 0))
        #expect(ouvre(855, depuisLeHaut: -3))
        for y in stride(from: CGFloat(1), through: 34, by: 1) { #expect(ouvre(855, depuisLeHaut: y)) }
        #expect(!ouvre(855, depuisLeHaut: 36))
    }

    @Test func lesDeuxBordsDeLEncocheOuvrentAussiEnButee() {
        // L'encoche va de 762,5 à 947,5 ; huit points de marge de chaque côté.
        for x in [CGFloat(755), 763, 947, 954] {
            #expect(ouvre(x, depuisLeHaut: 0))
            #expect(ouvre(x, depuisLeHaut: 15))
        }
        for x in [CGFloat(700), 753, 957, 1010] {
            #expect(!ouvre(x, depuisLeHaut: 0))
            #expect(!ouvre(x, depuisLeHaut: 15))
        }
    }

    @Test func unClicSurLEncocheEnButeeEstSurLEncoche() {
        func sur(_ x: CGFloat, _ y: CGFloat) -> Bool {
            Pointeur.surLEncoche(CGPoint(x: x, y: 1107 - y), ecran: ecran, largeurEncoche: 185, haut: 33)
        }
        #expect(sur(855, 0))
        #expect(sur(763, 0))
        #expect(sur(947, 0))
        #expect(sur(855, 32))
        #expect(!sur(855, 34))
        #expect(!sur(760, 0))
    }

    @Test func enButeeLePointDansLePanneauResteDansSesZones() {
        // Un panneau collé en haut de l'écran, une touche dessinée tout en haut : y = 0 depuis le haut doit la toucher.
        let cadre = CGRect(x: 555, y: 807, width: 600, height: 300)
        let touche = CGRect(x: 250, y: 0, width: 100, height: 24)
        let ici = Pointeur.dans(panneau: cadre, CGPoint(x: 855, y: 1107), ecran: ecran)
        #expect(touche.contains(ici))
        #expect(ici.y > 0)
        // Sur un second écran posé à droite, le bord droit en butée reste dedans lui aussi.
        let second = CGRect(x: 1710, y: 0, width: 1920, height: 1080)
        let p = Pointeur.ramener(CGPoint(x: 3630, y: 1080), dans: second)
        #expect(second.contains(p))
    }

    /// 29/12/2026, 13 h 20 : un jeu en plein écran avait passé l'écran en 2880 × 1800, sans encoche. La zone qui
    /// ouvre suit le milieu de l'écran du moment : les points valables en 1710 de large n'y sont plus.
    @Test func laZoneSuitLeMilieuDeLEcranQuandLaResolutionChange() {
        let grand = CGRect(x: 0, y: 0, width: 2880, height: 1800)
        #expect(Pointeur.ouvreLeRepos(CGPoint(x: 1440, y: 1800 - 2), ecran: grand, largeurEncoche: 0, haut: 30))
        // Mais sans encoche à l'écran, rien ne s'ouvre, même au milieu : pas de carte sur une partie en plein écran.
        #expect(!Pointeur.ouvreLeRepos(CGPoint(x: 1440, y: 1800 - 2), ecran: grand, largeurEncoche: 0, haut: 30, aUneEncoche: false))
        #expect(!Pointeur.ouvreLeRepos(CGPoint(x: 1440, y: 1800), ecran: grand, largeurEncoche: 0, haut: 30, aUneEncoche: false))
        #expect(!Pointeur.ouvreLeRepos(CGPoint(x: 855, y: 1800 - 2), ecran: grand, largeurEncoche: 0, haut: 30))
        let portable = CGRect(x: 0, y: 0, width: 1710, height: 1107)
        #expect(Pointeur.ouvreLeRepos(CGPoint(x: 855, y: 1107 - 2), ecran: portable, largeurEncoche: 185, haut: 33))
    }

    /// Après une veille, un verrouillage puis un déverrouillage : le minuteur du survol repart, et son battement se
    /// lit. Un regard vieux de plus d'une seconde, ou aucun regard, c'est un survol mort.
    @Test func leBattementDuSurvolSeLit() {
        #expect(Pointeur.regardVivant(dernier: 100, maintenant: 100.06))
        #expect(!Pointeur.regardVivant(dernier: 100, maintenant: 460))
        #expect(!Pointeur.regardVivant(dernier: nil, maintenant: 5))
    }
}
