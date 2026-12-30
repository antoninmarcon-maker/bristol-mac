import SwiftUI

/// L'icône de Bristol, dessinée par l'app : un avatar. Un personnage noir se penche depuis l'encoche, en haut de
/// l'écran, les yeux tournés de côté et la main en porte-voix : il dit quelque chose à part. Sa bouche est le rouge
/// de la lampe, le fond le jaune du carton. Rien n'est importé.
/// Sous 64 pixels, les détails se brouillent : il ne reste que l'encoche, la tête et les deux yeux, plus gros.
struct Icone: View {
    /// Le côté de l'image, en pixels.
    let cote: CGFloat

    private var petite: Bool { cote < 64 }

    var body: some View {
        // Tout est pensé sur une grille de 1024, avec la marge que macOS attend autour de la plaque (100 de chaque côté).
        // Les positions qui suivent se comptent dans la plaque, un carré de 824.
        let u = cote / 1024
        ZStack {
            Encre.carton
            if petite { avatarSimple(u) } else { avatar(u) }
        }
        .frame(width: 824 * u, height: 824 * u)
        .clipShape(RoundedRectangle(cornerRadius: 185 * u, style: .continuous))
        .frame(width: cote, height: cote)
    }

    @ViewBuilder private func avatar(_ u: CGFloat) -> some View {
        // L'encoche, d'où il descend.
        encoche(u, rayon: 70).frame(width: 470 * u, height: 150 * u).position(x: 412 * u, y: 75 * u)
        Circle().fill(Encre.noir).frame(width: 560 * u, height: 560 * u).position(x: 400 * u, y: 430 * u)
        oeil(u, largeur: 112, hauteur: 154, pupille: 66).position(x: 318 * u, y: 372 * u)
        oeil(u, largeur: 112, hauteur: 154, pupille: 66).position(x: 496 * u, y: 372 * u)
        // La bouche, petite et de côté : il parle bas.
        Circle().fill(Encre.antenne).frame(width: 68 * u, height: 68 * u).position(x: 470 * u, y: 560 * u)
        // La main en porte-voix, devant la joue, du côté où il regarde. Son liseré jaune la détache de la tête.
        Capsule().fill(Encre.noir).frame(width: 104 * u, height: 250 * u)
            .overlay { Capsule().strokeBorder(Encre.carton, lineWidth: 16 * u) }
            .rotationEffect(.degrees(16)).position(x: 612 * u, y: 560 * u)
    }

    @ViewBuilder private func avatarSimple(_ u: CGFloat) -> some View {
        encoche(u, rayon: 60).frame(width: 520 * u, height: 170 * u).position(x: 412 * u, y: 85 * u)
        Circle().fill(Encre.noir).frame(width: 600 * u, height: 600 * u).position(x: 412 * u, y: 430 * u)
        oeil(u, largeur: 150, hauteur: 200, pupille: 96).position(x: 300 * u, y: 410 * u)
        oeil(u, largeur: 150, hauteur: 200, pupille: 96).position(x: 524 * u, y: 410 * u)
    }

    private func encoche(_ u: CGFloat, rayon: CGFloat) -> some View {
        UnevenRoundedRectangle(bottomLeadingRadius: rayon * u, bottomTrailingRadius: rayon * u, style: .continuous).fill(Encre.noir)
    }

    /// Un œil : le blanc chaud des notes, la pupille poussée vers le côté.
    private func oeil(_ u: CGFloat, largeur: CGFloat, hauteur: CGFloat, pupille: CGFloat) -> some View {
        Capsule().fill(Encre.texte)
            .overlay(alignment: .trailing) {
                Circle().fill(Encre.noir).frame(width: pupille * u, height: pupille * u).padding(.trailing, largeur * 0.1 * u)
            }
            .frame(width: largeur * u, height: hauteur * u)
    }

    /// Les fichiers qu'attend `iconutil`, avec leur côté en pixels.
    static let fichiers: [(nom: String, cote: CGFloat)] = [16, 32, 128, 256, 512].flatMap { c in
        [("icon_\(c)x\(c).png", CGFloat(c)), ("icon_\(c)x\(c)@2x.png", CGFloat(c * 2))]
    }

    /// Écrit les dix images de l'icône dans un dossier `.iconset`.
    @MainActor static func ecrire(dans dossier: URL) -> Bool {
        for f in fichiers where !Images.dessiner(Icone(cote: f.cote), vers: dossier.appendingPathComponent(f.nom), echelle: 1) { return false }
        return true
    }
}

/// L'icône à toutes ses tailles, sur fond clair et sur fond sombre, pour la juger d'un regard.
struct PlancheIcone: View {
    var body: some View {
        VStack(spacing: 0) {
            rangee.background(Color(white: 0.96))
            rangee.background(Color(white: 0.16))
        }
    }

    private var rangee: some View {
        HStack(spacing: 28) {
            ForEach([256, 128, 64, 32, 16], id: \.self) { c in Icone(cote: CGFloat(c)) }
        }
        .padding(28)
    }
}
