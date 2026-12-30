import BristolCoeur
import SwiftUI

/// Le personnage de Bristol, celui de l'icône : deux yeux clairs, une bouche rouge, une main en porte-voix. Il vit dans
/// le noir de l'encoche, on ne voit donc de lui que ce qui est clair. Il ne joue pas une humeur : il montre ce que
/// l'app fait (elle écoute, elle souffle une note, elle n'entend plus, elle est en pause, l'appel est fini).
///
/// Ses mouvements sont courts et ne se répètent pas : un regard qui tourne, une main qui se lève, deux petits sauts
/// quand un objectif est coché, un sursaut sur une alerte. Rien ne bouge en continu, et « Réduire les animations »
/// les remplace par un changement sec.
struct Visage: View {
    let posture: Affiche.Posture
    /// Hauteur d'un œil, en points. Tout le reste en découle.
    var taille: CGFloat = 11
    /// Faux hors appel : la bouche n'est pas rouge.
    var enAppel = true

    @Environment(\.accessibilityReduceMotion) private var sansMouvement
    /// Chaque geste avance son compteur d'un cran : entre deux crans, le mouvement se joue une fois.
    @State private var sauts: CGFloat = 0
    @State private var sursauts: CGFloat = 0

    var body: some View {
        HStack(spacing: taille * 0.34) {
            oeil
            oeil
        }
        .frame(height: taille)
        .overlay(alignment: .bottomTrailing) {
            if let bouche {
                // Rouge seulement pendant un appel : hors appel, un point rouge fait croire qu'on enregistre.
                Circle()
                    .fill(enAppel ? Encre.antenne : Encre.second)
                    .frame(width: taille * bouche, height: taille * bouche)
                    .offset(x: taille * 0.62, y: taille * 0.5)
            }
        }
        // La place de la bouche, pour que rien ne déborde de ce que le visage annonce prendre.
        .padding(.trailing, taille * 0.62)
        .padding(.bottom, taille * 0.5)
        .modifier(Saut(avance: sauts, hauteur: taille * 0.32))
        .modifier(Secousse(avance: sursauts, ampleur: taille * 0.2))
        .animation(sansMouvement ? nil : .easeOut(duration: 0.22), value: posture)
        .onAppear { reagir() }
        .onChange(of: posture) { reagir() }
        .accessibilityHidden(true)
    }

    private func reagir() {
        guard !sansMouvement else { return }
        switch posture {
        case .fete: withAnimation(.linear(duration: 0.7)) { sauts += 1 }
        case .alerte: withAnimation(.linear(duration: 0.45)) { sursauts += 1 }
        default: break
        }
    }

    /// Le diamètre de la bouche, en part d'œil. `nil` : fermée. Elle s'ouvre plus grand pour un carton.
    private var bouche: CGFloat? {
        switch posture {
        case .dort, .salue: return nil
        case .alerte, .fete: return 0.6
        default: return 0.42
        }
    }

    @ViewBuilder private var oeil: some View {
        let largeur = taille * 0.8
        switch posture {
        case .dort:
            // Les yeux fermés : un trait.
            Capsule().fill(Encre.second).frame(width: largeur, height: max(1.5, taille * 0.17))
                .frame(width: largeur, height: taille)
        case .salue, .fete:
            // Les yeux plissés de celui qui dit au revoir, ou qui est content.
            Arc().stroke(Encre.texte, style: StrokeStyle(lineWidth: max(1.5, taille * 0.2), lineCap: .round))
                .frame(width: largeur, height: taille * 0.42)
                .frame(width: largeur, height: taille)
        case .inquiet, .alerte:
            // Les yeux ronds, la pupille petite.
            Circle().fill(Encre.texte).frame(width: taille * 0.86, height: taille * 0.86)
                .overlay { Circle().fill(Encre.noir).frame(width: taille * 0.3, height: taille * 0.3) }
                .frame(width: largeur + taille * 0.16, height: taille)
        default:
            let pupille = taille * 0.42
            let ou = regard
            Capsule().fill(Encre.texte)
                .overlay {
                    Circle().fill(Encre.noir).frame(width: pupille, height: pupille)
                        .offset(x: ou.x * (largeur - pupille) / 2 * 0.62, y: ou.y * (taille - pupille) / 2 * 0.7)
                }
                .frame(width: largeur, height: taille)
        }
    }

    /// Où va la pupille, de −1 à 1 : à droite vers la caméra (l'autre), en bas vers Antonin ou vers la note.
    private var regard: CGPoint {
        switch posture {
        case .ecoute(.eux): return CGPoint(x: 1, y: -0.15)
        case .ecoute(.toi), .arrive, .leveLaMain: return CGPoint(x: 0, y: 0.9)
        case .penche: return CGPoint(x: 1, y: 0.55)
        default: return CGPoint(x: 0, y: 0)
        }
    }
}

/// Le personnage descendu sous l'encoche, à côté de ce qu'il dit : son visage en plus grand, et sa main.
/// Il n'a pas de main : en porte-voix près d'une note comme en salut à la fin, à cette taille, elle se lisait comme
/// un trombone jaune collé à son visage (remarques des 28 et 29/12/2026). Ses yeux disent la fin de l'appel.
struct Personnage: View {
    let posture: Affiche.Posture
    /// Faux pour une image fixe : aucun mouvement.
    var anime = true
    /// Faux hors appel : la bouche n'est pas rouge.
    var enAppel = true

    @Environment(\.accessibilityReduceMotion) private var sansMouvement
    @State private var bascule = false

    static let largeur: CGFloat = 44

    var body: some View {
        ZStack(alignment: .topLeading) {
            Visage(posture: posture, taille: 15, enAppel: enAppel)
                .offset(x: 1, y: 3)
        }
        .frame(width: Self.largeur, height: 34, alignment: .topLeading)
        .onAppear { jouer() }
        .onChange(of: posture) { jouer() }
        .accessibilityHidden(true)
    }

    /// Le temps d'un geste, pour ce qui s'anime avec la posture. Puis plus rien ne bouge.
    private func jouer() {
        guard anime, !sansMouvement else { bascule = true; return }
        bascule = false
        switch posture {
        case .salue:
            withAnimation(.easeInOut(duration: 0.28).repeatCount(5, autoreverses: true)) { bascule = true }
        case .penche(main: true):
            withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.32)) { bascule = true }
        default:
            bascule = true
        }
    }
}

/// Deux petits sauts, puis il se repose. Entre deux valeurs entières de `avance`, le saut se joue une fois.
struct Saut: GeometryEffect {
    var avance: CGFloat
    var hauteur: CGFloat
    var animatableData: CGFloat {
        get { avance }
        set { avance = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let x = avance - avance.rounded(.down)
        let y = -hauteur * abs(sin(x * .pi * 2)) * (1 - x * 0.45)
        return ProjectionTransform(CGAffineTransform(translationX: 0, y: y))
    }
}

/// Un œil plissé : un arc ouvert vers le bas.
private struct Arc: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.maxY), control: CGPoint(x: r.midX, y: r.minY - r.height))
        return p
    }
}
