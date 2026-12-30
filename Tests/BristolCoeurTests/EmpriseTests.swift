import Testing

@testable import BristolCoeur

/// La place que la casquette prend dans la barre des menus : au repos, juste ce qu'il faut.
@Suite struct EmpriseTests {
    /// L'écran intégré : encoche de 185 points, et les mesures de la casquette.
    private let emprise = Emprise(encoche: 185, aileMax: 190, marge: 16, bord: 10, bloc: 344, debord: 12)

    @Test func auReposUnAppelSansObjectifNeCachePresqueRienDeLaBarreDesMenus() {
        // La lampe à gauche (8 points), « 12 min » à droite (une quarantaine).
        let aile = emprise.aile(gauche: 8, droite: 40, depliee: false, noteDessous: false)
        #expect(aile == 66)
        // Avant la correction, chaque aile faisait 190 points quoi qu'il y ait dedans.
        #expect(aile < emprise.aileMax / 2)
        #expect(emprise.largeur(gauche: 8, droite: 40, depliee: false, noteDessous: false) == 185 + 2 * 66)
    }

    @Test func auReposLAileSuitCeQuiSYEcritSansJamaisDepasserSaPlace() {
        let courte = emprise.aile(gauche: 60, droite: 90, depliee: false, noteDessous: false)
        let longue = emprise.aile(gauche: 150, droite: 90, depliee: false, noteDessous: false)
        #expect(courte == 116)
        #expect(longue == 176)
        // Un texte trop long ne pousse pas l'aile au-delà de sa place : c'est lui qui est coupé.
        #expect(emprise.aile(gauche: 400, droite: 90, depliee: false, noteDessous: false) == emprise.aileMax)
        #expect(emprise.contenuMax == 164)
        // Une largeur à virgule ne laisse pas un demi-point de texte dehors.
        #expect(emprise.aile(gauche: 60.2, droite: 0, depliee: false, noteDessous: false) == 87)
    }

    @Test func deplieeElleRetrouveTouteSaLargeur() {
        #expect(emprise.aile(gauche: 8, droite: 40, depliee: true, noteDessous: false) == 190)
        #expect(emprise.aile(gauche: 8, droite: 40, depliee: true, noteDessous: true) == 190)
    }

    @Test func unBandeauCoiffeToujoursLaNoteQuiPendDessous() {
        let aile = emprise.aile(gauche: 8, droite: 40, depliee: false, noteDessous: true)
        // Le bloc de la note fait 344 points : le bandeau le dépasse de 12 points de chaque côté.
        #expect(emprise.encoche + 2 * aile >= emprise.bloc + 2 * emprise.debord)
        #expect(aile == 92)
        // Quand ce qui s'écrit demande déjà plus, la note ne change rien.
        #expect(emprise.aile(gauche: 150, droite: 90, depliee: false, noteDessous: true) == 176)
    }
}

@Suite struct DepassementTests {
    // Écran de 1512 points, encoche de 185 points, barre des menus de 32 points.
    @Test func rienDeDessineNeDepassePas() {
        let d = Depassement(dessin: nil, milieu: 756, encoche: 185, haut: 32)
        #expect(d.gauche == 0 && d.droite == 0 && d.dessous == 0)
        #expect(d.tientAuRepos)
    }

    @Test func auReposUnTemoinDeChaqueCoteTient() {
        let d = Depassement(dessin: (x: 756 - 92.5 - 20, y: 0, largeur: 185 + 40, hauteur: 32), milieu: 756, encoche: 185, haut: 32)
        #expect(d.gauche == 20 && d.droite == 20 && d.dessous == 0)
        #expect(d.tientAuRepos)
    }

    @Test func leBandeauDAvantEchoue() {
        // Ce que Bristol 63 dessinait au repos pendant un appel : 94 points de chaque côté.
        let large = Depassement(dessin: (x: 756 - 92.5 - 94, y: 0, largeur: 185 + 188, hauteur: 32), milieu: 756, encoche: 185, haut: 32)
        #expect(!large.tientAuRepos)
        // Et quoi que ce soit qui pend sous la barre des menus.
        let pend = Depassement(dessin: (x: 756 - 92.5, y: 0, largeur: 185, hauteur: 60), milieu: 756, encoche: 185, haut: 32)
        #expect(pend.dessous == 28)
        #expect(!pend.tientAuRepos)
    }
}
