import BristolCoeur
import SwiftUI

/// Ce que l'encoche montre hors appel quand la souris s'y pose : où en est Bristol et ce qu'on peut lancer.
/// Demande d'Antonin du 28/12/2026 : au repos rien ne déborde de l'encoche ; au survol elle s'allonge et s'agrandit.
struct Repos: Equatable {
    /// « Prêt à suivre un appel. » ou « Il manque : le micro. »
    var etat: String
    var pret: Bool
    /// La fiche prête, s'il y en a une : « Fiche prête : Point avec Claire ».
    var fiche: String?
    /// Vrai s'il y a un dernier appel dont on peut rouvrir le bilan.
    var bilan: Bool
    /// De 0 (collée à l'encoche) à 1 (ouverte) : le film et les essais la figent où ils veulent.
    var ouverture: Double = 1
}

/// Ce que les touches du repos déclenchent.
struct ActionsRepos {
    var suivre: () -> Void
    var bilan: () -> Void
    var menu: () -> Void
}

struct VueRepos: View {
    let repos: Repos
    var encoche: Encoche?
    var actions: ActionsRepos?
    /// Vrai pour une image ou un film : pas de mouvement d'entrée, `repos.ouverture` fait foi.
    var fige = false

    @Environment(\.accessibilityReduceMotion) private var sansMouvement
    @State private var pose = false

    /// Le rayon des oreilles qui raccordent la carte ouverte au bord de l'écran.
    static let oreille: CGFloat = 12
    private var largeur: CGFloat { max(340, (encoche?.largeur ?? 200) + 150) }

    var body: some View {
        let ouvert = fige ? repos.ouverture : (pose ? repos.ouverture : 0)
        VStack(spacing: 0) {
            // La hauteur de l'encoche elle-même : rien ne s'y écrit, la caméra est là.
            Color.clear.frame(height: encoche?.haut ?? 0)
            VStack(alignment: .leading, spacing: 14) {
                // Une seule chose en grand : où en est Bristol. La fiche vient dessous, en légende.
                HStack(alignment: .center, spacing: 11) {
                    Personnage(posture: .arrive, anime: false, enAppel: false)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(repos.etat)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(repos.pret ? Encre.texte : Encre.carton)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(repos.fiche ?? "Bristol")
                            .font(.system(size: 12))
                            .foregroundStyle(Encre.second)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                // Un geste principal, plein ; les deux autres en retrait.
                HStack(spacing: 6) {
                    touche("Suivre un appel", pleine: true, nom: "suivre") { actions?.suivre() }
                    Spacer(minLength: 0)
                    if repos.bilan { touche("Dernier bilan", nom: "bilan") { actions?.bilan() } }
                    touche("Menu", nom: "menu") { actions?.menu() }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 14)
        }
        .frame(width: largeur)
        // Elle sort de l'encoche : la forme part de la taille de l'encoche et s'étire, le contenu suit.
        .modifier(Eclosion(
            p: ouvert, largeurFermee: encoche?.largeur ?? 180, hauteurFermee: encoche?.haut ?? 0,
            rayons: RectangleCornerRadii(topLeading: 0, bottomLeading: 24, bottomTrailing: 24, topTrailing: 0),
            oreille: Self.oreille, noirPur: encoche?.haut ?? 0))
        .animation(fige ? nil : (sansMouvement ? Mouvement.bref : Mouvement.ressort), value: ouvert)
        .zone("repos.bloc")
        .onAppear { pose = true }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Bristol. \(repos.etat)"))
    }

    private func touche(_ titre: String, pleine: Bool = false, nom: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(titre)
                .font(.system(size: 12, weight: pleine ? .semibold : .medium))
                .foregroundStyle(pleine ? Encre.noir : Encre.second)
                .padding(.horizontal, pleine ? 14 : 9)
                .frame(height: 28)
                .background(Capsule(style: .continuous).fill(pleine ? Encre.texte : Color.clear))
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(ToucheRepos(pleine: pleine))
        .zone("repos.touche." + nom)
    }
}

/// Les touches de la carte de repos réagissent au survol et à l'appui, sans sauter.
private struct ToucheRepos: ButtonStyle {
    let pleine: Bool
    @State private var survol = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Capsule(style: .continuous).fill(Encre.texte.opacity(pleine ? 0 : (configuration.isPressed ? 0.2 : survol ? 0.12 : 0))))
            .brightness(pleine && survol ? -0.06 : 0)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: survol)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
            .onHover { survol = $0 }
    }
}
