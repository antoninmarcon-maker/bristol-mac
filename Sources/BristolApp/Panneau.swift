import AppKit
import BristolCoeur
import SwiftUI

/// Ce que l'encoche affiche en ce moment. `nil` : rien, le panneau est rangé.
@MainActor
final class ModeleEcran: ObservableObject {
    @Published var affiche: Affiche?
    /// L'encoche de l'écran où le panneau est posé, s'il en a une.
    @Published var encoche: Encoche?
    /// Ce que la casquette montre dépliée. `nil` : elle est repliée.
    @Published var depliee: Depliee?
    /// Hors appel, ce que l'encoche montre quand la souris s'y pose. `nil` : rien ne dépasse de l'encoche.
    @Published var repos: Repos?
    var actionsRepos: ActionsRepos?
    /// Ce que les touches de la casquette déclenchent.
    var actions: ActionsCasquette?
    /// Les rectangles que la casquette occupe en ce moment dans le panneau : ses deux morceaux (« casquette.… »),
    /// ses touches (« touche.… »), ses objectifs. L'app s'en sert pour savoir si le pointeur est dessus.
    var zones: [String: CGRect] = [:]
}

/// Les rectangles déclarés par les vues, repérés depuis le coin haut gauche du panneau.
struct Zones: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]

    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { _, nouveau in nouveau }
    }
}

extension View {
    /// Déclare le rectangle de cette vue sous un nom, pour que l'app sache où elle est.
    func zone(_ nom: String) -> some View {
        background(
            GeometryReader { geometrie in
                Color.clear.preference(key: Zones.self, value: [nom: geometrie.frame(in: .named(RacineEncoche.repere))])
            })
    }
}

/// La vue du panneau : la casquette collée en haut, le reste transparent.
struct RacineEncoche: View {
    /// Le nom du repère dans lequel les zones sont mesurées.
    static let repere = "panneau"

    @ObservedObject var modele: ModeleEcran

    var body: some View {
        VStack(spacing: 0) {
            if let affiche = modele.affiche {
                Casquette(affiche: affiche, encoche: modele.encoche, depliee: modele.depliee, actions: modele.actions)
            } else if let repos = modele.repos {
                VueRepos(repos: repos, encoche: modele.encoche, actions: modele.actionsRepos)
            }
            Spacer(minLength: 0)
        }
        .frame(width: Placement.taille.width, height: Placement.taille.height, alignment: .top)
        .coordinateSpace(name: Self.repere)
        .onPreferenceChange(Zones.self) { [modele] zones in
            Task { @MainActor in modele.zones = zones }
        }
    }
}

/// La vue qui porte la casquette. Le panneau ne devient jamais la fenêtre active : chaque clic y est un
/// « premier clic », qu'il faut accepter pour que les touches répondent du premier coup.
final class HoteEncoche: NSHostingView<RacineEncoche> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Le panneau de l'encoche : sans bord, au-dessus de tout, et qui laisse passer les clics.
/// Il ne prend les clics que pendant que le pointeur est sur la casquette dépliée (voir `Application`).
/// Il ne prend jamais le clavier : pendant un appel, rien ne doit quitter l'app de visio.
final class PanneauEncoche: NSPanel {
    init(vue: NSView) {
        super.init(
            contentRect: NSRect(origin: .zero, size: Placement.taille),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 2)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        ignoresMouseEvents = true
        isMovable = false
        hidesOnDeactivate = false
        // « Masquer les autres », lancé depuis l'app de visio, ne doit pas emporter la casquette en plein appel.
        canHide = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        contentView = vue
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Pendant un partage d'écran, les notes ne doivent pas partir chez l'autre : le panneau s'en exclut.
    /// `visible` sert à la démonstration, quand on veut justement le photographier.
    func partage(visible: Bool) {
        sharingType = visible || Self.controle ? .readOnly : .none
    }

    /// Pour contrôler l'app sur un film de l'écran réel : lancée avec `BRISTOL_VISIBLE_AUX_CAPTURES=1`, l'encoche se
    /// laisse photographier tout le temps. Sans cela, ni la carte du repos ni les notes d'un vrai appel n'apparaissent
    /// sur une capture ou un film de l'écran, alors qu'elles sont bien à l'écran : ce n'est pas un défaut d'affichage
    /// (constat du 28/12/2026, « rien ne s'ouvre » sur une capture prise au-dessus d'une vidéo en plein écran).
    static let controle = ProcessInfo.processInfo.environment["BRISTOL_VISIBLE_AUX_CAPTURES"] != nil
}

/// Où poser le panneau : tout en haut de l'écran, autour de l'encoche, ou sous la barre des menus d'un écran qui n'en a pas.
@MainActor
enum Placement {
    /// Assez large pour les deux ailes autour de la plus large encoche, assez haut pour la barre et la note.
    static let taille = CGSize(
        width: Mesure.encocheMax + 2 * Mesure.aile + 2 * Mesure.ombre,
        height: Mesure.hautMax + Mesure.hauteurMax + Mesure.ombre)

    struct Lieu {
        var ecran: NSScreen
        /// Hauteur de la barre des menus (et de l'encoche), en points.
        var haut: CGFloat
        var aUneEncoche: Bool
        var largeurEncoche: CGFloat

        /// L'encoche à entourer, si l'écran en a une de taille connue.
        var encoche: Encoche? {
            guard aUneEncoche, largeurEncoche > 0, largeurEncoche <= Mesure.encocheMax, haut <= Mesure.hautMax else { return nil }
            return Encoche(largeur: largeurEncoche, haut: haut)
        }

        /// Le cadre du panneau sur cet écran.
        @MainActor var cadre: CGRect { Placement.cadre(ecran: ecran.frame, haut: encoche == nil ? haut : 0) }
    }

    /// L'écran à encoche s'il y en a un, sinon l'écran principal.
    static func lieu() -> Lieu? {
        let ecrans = NSScreen.screens
        guard let ecran = ecrans.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main ?? ecrans.first else { return nil }
        var haut = ecran.safeAreaInsets.top
        var largeurEncoche: CGFloat = 0
        let aUneEncoche = haut > 0
        if aUneEncoche, let gauche = ecran.auxiliaryTopLeftArea, let droite = ecran.auxiliaryTopRightArea {
            largeurEncoche = max(0, ecran.frame.width - gauche.width - droite.width)
        }
        if haut <= 0 { haut = ecran.frame.maxY - ecran.visibleFrame.maxY }
        if haut <= 0 { haut = NSStatusBar.system.thickness }
        return Lieu(ecran: ecran, haut: haut, aUneEncoche: aUneEncoche, largeurEncoche: largeurEncoche)
    }

    /// Le cadre du panneau : centré (l'encoche est au milieu de l'écran), son bord haut à `haut` points du haut
    /// de l'écran : 0 pour entourer l'encoche, la hauteur de la barre des menus pour pendre dessous.
    static func cadre(ecran: CGRect, haut: CGFloat) -> CGRect {
        CGRect(
            x: (ecran.midX - taille.width / 2).rounded(), y: (ecran.maxY - haut - taille.height).rounded(),
            width: taille.width, height: taille.height)
    }

    static func description(_ lieu: Lieu) -> String {
        let e = lieu.ecran.frame
        let c = lieu.cadre
        let encoche = lieu.aUneEncoche ? String(format: "encoche de %.0f pt", lieu.largeurEncoche) : "pas d'encoche"
        return String(
            format: "écran %.0f × %.0f (%@, barre des menus de %.0f pt) ; panneau en x=%.0f y=%.0f, %.0f × %.0f pt",
            e.width, e.height, encoche, lieu.haut, c.minX, c.minY, c.width, c.height)
    }
}
