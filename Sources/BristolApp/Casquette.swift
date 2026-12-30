// CONTRAT DE DIRECTION (design de l'encoche)
//
// THÈSE      Quelqu'un se tient dans l'encoche pendant l'appel. Antonin regarde la caméra ; juste à côté, deux yeux
//            lui disent d'un coup d'œil que l'appel est suivi, qui est entendu, et quand il y a quelque chose à lire.
// MONDE      Un souffleur de théâtre : un personnage qui se penche hors du noir pour dire un mot à part, la main en
//            porte-voix, puis se retire. Le personnage de l'icône, pas un tableau de bord.
// HISTOIRE   Au repos, ses yeux veillent à gauche de la caméra et suivent celui qui parle ; à droite, les objectifs
//            qui restent, en pastilles, et le temps. Pour une note il descend sous l'encoche : une bulle ronde, son
//            visage à gauche, la note à côté. En pause il ferme les yeux. À la fin il salue.
// PREMIER    Ce qu'on voit d'abord : la note, à côté du visage. Ensuite les pastilles des objectifs à obtenir.
// REGARD     Le temps est le plus discret.
// FORME      Les formes se distinguent sans la couleur : « ? » jaune (note soufflée), petit carré et encre
//            jaune (rappel de l'app), carton plein (alerte), rond creux, rond plein et trois barres (relevés de l'app).
//            Un objectif à obtenir est une pastille avec son nom ; obtenu, il se réduit à un point coché.
// FINITION   Noir pur pour se fondre dans l'encoche. Repliée, le bandeau ne prend dans la barre des menus que la
//            place de ce qu'il montre. La bulle a les coins ronds, le plus rond du côté du visage.
//            Mouvements courts et rares : un regard qui tourne, une main qui se lève, la bulle qui descend.
//            « Réduire les animations » les remplace par un fondu. Rien ne bouge en continu.

import BristolCoeur
import SwiftUI

/// Les couleurs de l'encoche. Le noir, deux blancs, et une couleur par chose à reconnaître d'un coup d'œil :
/// jaune pour ce qu'Antonin doit dire ou faire, vert pour ce qui est acquis, bleu pour un chiffre, rouge pour l'urgence.
enum Encre {
    /// Vert de ce qui est acquis (un fait vérifié, un objectif coché) : 11:1 sur le noir.
    static let menthe = Color(red: 0.36, green: 0.86, blue: 0.58)
    /// Bleu d'un chiffre : 9:1 sur le noir.
    static let ciel = Color(red: 0.47, green: 0.76, blue: 1.0)
    /// Rouge d'une alerte, plus clair que la lampe pour porter un texte blanc gras (4,6:1).
    static let alerte = Color(red: 0.86, green: 0.16, blue: 0.13)
    static let noir = Color(red: 0, green: 0, blue: 0)
    /// Blanc chaud des cartons de prompteur : 17,6:1 sur le noir.
    static let texte = Color(red: 0.961, green: 0.949, blue: 0.918)
    /// Jaune du carton : 14:1 sur le noir, et le noir se lit dessus.
    static let carton = Color(red: 1.0, green: 0.8, blue: 0.2)
    /// Rouge de la lampe. Jamais utilisé pour du texte.
    static let antenne = Color(red: 0.93, green: 0.2, blue: 0.16)
    /// Texte secondaire : 9:1 sur le noir.
    static let second = Color(red: 0.71, green: 0.694, blue: 0.651)
    /// Texte éteint (objectif obtenu) : 5,6:1 sur le noir.
    static let eteint = Color(red: 0.541, green: 0.525, blue: 0.486)
}

/// Les mesures de l'encoche, en points.
enum Mesure {
    static let largeur: CGFloat = 376
    static let marge: CGFloat = 16
    static let rang: CGFloat = 26
    /// Colonne de lecture : une trentaine de caractères, pour que les yeux ne balaient pas sous la caméra.
    static let colonne: CGFloat = 264
    static let rayon: CGFloat = 20
    /// Le coin de la bulle du côté du visage : plus rond, comme une tête.
    static let rayonTete: CGFloat = 28
    /// Hauteur de la casquette repliée, au plus (rang, note sur deux lignes, marges).
    static let hauteurNote: CGFloat = 104
    /// Hauteur de la zone de note quand la casquette est dépliée. Elle est fixe, pour que rien ne bouge sous
    /// la souris quand une note arrive ou se retire : un carton sur deux lignes y tient.
    static let lecture: CGFloat = 72
    /// Hauteur du corps déplié (le fil, les objectifs, les deux rangées « Humeur » et « Toi », les touches), marges
    /// comprises. Elle ne change jamais.
    static let corps: CGFloat = 292
    /// Hauteur d'une rangée « Humeur » ou « Toi » : fixe, que la rangée ait quelque chose à dire ou non.
    static let rangee: CGFloat = 16
    /// Hauteur de la rangée des objectifs dans le corps déplié : le trait, le nom, deux lignes de preuve.
    static let jalons: CGFloat = 62
    /// Hauteur la plus grande que la casquette peut prendre, dépliée.
    static let hauteurMax: CGFloat = hauteurNote + corps
    /// Largeur de la colonne des objectifs dans le corps déplié.
    static let pupitre: CGFloat = 204
    /// Hauteur d'une touche.
    static let touche: CGFloat = 26
    /// Deux pressions au même endroit en moins d'une demi-seconde (le double-clic d'un Mac) n'en font qu'une.
    static let doubleClic = 0.5
    /// Largeur de la casquette dépliée sur un écran sans encoche.
    static let largeurDepliee: CGFloat = 560
    /// Place laissée autour pour l'ombre.
    static let ombre: CGFloat = 28
    /// Largeur de chaque aile, à gauche et à droite de la caméra, dans la barre des menus.
    static let aile: CGFloat = 200
    /// Écart entre le bord de l'encoche et ce qui s'écrit à côté.
    static let bordEncoche: CGFloat = 10
    /// Encoche la plus large et barre des menus la plus haute prévues : elles fixent la taille du panneau.
    static let encocheMax: CGFloat = 260
    static let hautMax: CGFloat = 48
    /// Ce dont le bandeau dépasse la note qui pend dessous, de chaque côté.
    static let debord: CGFloat = 12

    /// La place que le bandeau prend dans la barre des menus autour de cette encoche.
    /// Au repos, la marge du côté de l'écran est réduite au minimum : presque rien ne doit dépasser de l'encoche.
    static let margeRepos: CGFloat = 5
    /// Au repos, l'écart avec le bord de l'encoche aussi.
    static let bordRepos: CGFloat = 4

    static func emprise(_ encoche: Encoche, repos: Bool = false) -> Emprise {
        Emprise(
            encoche: Double(encoche.largeur), aileMax: Double(aile), marge: Double(repos ? margeRepos : marge),
            bord: Double(repos ? bordRepos : bordEncoche),
            bloc: Double(largeur), debord: Double(debord))
    }
}

/// L'encoche de l'écran où la casquette s'accroche. `nil` : un écran sans encoche, la casquette pend sous la barre.
struct Encoche: Equatable {
    var largeur: CGFloat
    /// Hauteur de l'encoche (celle de la barre des menus), en points.
    var haut: CGFloat
}

/// La casquette : ce qui entoure l'encoche pendant un appel.
/// Avec une encoche, la ligne de repos s'écrit à la hauteur de la caméra, de part et d'autre, et la note
/// vient juste dessous. Sans encoche, tout pend sous la barre des menus.
/// Quand la souris se pose dessus, elle se déplie : le fil de l'appel, les objectifs en clair, les touches.
///
/// Repliée et dépliée sont deux dessins superposés, reliés par une seule forme noire (`Eclosion`) qui part de la
/// place du dessin replié et grandit jusqu'à la carte dépliée. Bristol 71, filmé sur l'écran réel : quand c'était
/// un seul dessin, sa largeur, ses coins et son bandeau changeaient d'un coup (pavé noir à coins carrés, pastilles
/// coupées en deux, texte rogné, pavé décollé de l'encoche au repli).
struct Casquette: View {
    let affiche: Affiche
    var encoche: Encoche?
    var depliee: Depliee?
    var actions: ActionsCasquette?
    var anime = true
    /// Pour un film : où en est la bulle de la note, de 0 à 1.
    var eclosion: Double?
    /// Pour un film : où en est le dépliage, de 0 à 1. `nil` : l'app l'anime elle-même.
    var deploiement: Double?

    @Environment(\.accessibilityReduceMotion) private var sansMouvement
    /// Ce qui était montré déplié : il reste dessiné le temps que la forme rentre.
    @State private var gardee: Depliee?
    @State private var ouverture: Double = 0
    @State private var replie: CGSize = .zero

    var body: some View {
        if encoche == nil {
            // Sans encoche, tout pend sous la barre des menus : un seul dessin, comme avant.
            Pli(affiche: affiche, encoche: nil, depliee: depliee, actions: actions, anime: anime, eclosion: eclosion)
        } else {
            let d = deploiement ?? (anime ? ouverture : (depliee != nil ? 1 : 0))
            let aLire = affiche.note != nil || affiche.fin != nil || affiche.accueil != nil || affiche.fete != nil
            ZStack(alignment: .top) {
                if let montree = depliee ?? gardee {
                    Pli(
                        affiche: affiche, encoche: encoche, depliee: montree, actions: actions, anime: anime, eclosion: 1,
                        zones: depliee != nil, partage: Partage(d: d, dessus: false))
                        .modifier(Eclosion(
                            p: d, largeurFermee: aLire ? Mesure.largeur : (encoche?.largeur ?? 185) + 40,
                            // Rien à lire dessous : la carte rentre dans l'encoche seule, quelle que soit la place que
                            // le dessin replié occupait un instant plus tôt.
                            hauteurFermee: aLire ? max(replie.height, encoche?.haut ?? 0) : (encoche?.haut ?? 0), rayonFerme: 14,
                            rayons: RectangleCornerRadii(topLeading: 0, bottomLeading: 24, bottomTrailing: 24, topTrailing: 0),
                            ensemble: true))
                        .allowsHitTesting(depliee != nil)
                        .accessibilityHidden(depliee == nil)
                }
                // Le dessin replié reste dessus pendant que la carte grandit dessous. Son bandeau et son fond s'effacent ;
                // le personnage et la note en cours, eux, ne bougent pas et ne se dédoublent pas : c'est le même dessin
                // du début à la fin du mouvement, et la carte ne montre le sien qu'une fois posée, à la même place.
                Pli(
                    affiche: affiche, encoche: encoche, depliee: nil, actions: actions, anime: anime, eclosion: eclosion,
                    zones: depliee == nil, partage: Partage(d: d, dessus: true))
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { replie = $0 }
                    .allowsHitTesting(depliee == nil)
                    .accessibilityHidden(depliee != nil)
            }
            .onChange(of: depliee, initial: true) { _, nouvelle in if let nouvelle { gardee = nouvelle } }
            .onChange(of: depliee != nil, initial: true) { _, ouverte in
                guard anime else { ouverture = ouverte ? 1 : 0; return }
                // Un tour de boucle plus tard : la carte est d'abord posée fermée, puis elle s'ouvre.
                Task { @MainActor in
                    withAnimation(sansMouvement ? Mouvement.bref : Mouvement.ressort) { ouverture = ouverte ? 1 : 0 }
                }
            }
        }
    }
}

/// Où en est le dépliage (de 0 à 1) et lequel des deux dessins c'est : le replié, dessus, ou la carte, dessous.
private struct Partage: Equatable {
    var d: Double
    var dessus: Bool
    /// Ce qui s'efface du dessin replié dans la première moitié du dépliage : son bandeau, le fond de sa bulle.
    var fondu: Double { dessus ? 1 - Mouvement.lisse((d - 0.25) / 0.45) : 1 }
}

/// Le bandeau replié s'efface dans la première moitié du dépliage.
private struct Fondu: ViewModifier, Animatable {
    var d: Double
    var actif = true
    var animatableData: Double {
        get { d }
        set { d = newValue }
    }
    func body(content: Content) -> some View { content.opacity(actif ? 1 - Mouvement.lisse((d - 0.25) / 0.45) : 1) }
}

/// Le personnage et la note passent d'un dessin à l'autre d'un coup, quand la carte est posée et qu'ils y sont
/// exactement à la même place : jamais deux copies à l'écran en même temps.
private struct Releve: ViewModifier, Animatable {
    var d: Double
    /// Vrai pour le dessin replié : il les montre pendant tout le mouvement. Faux pour la carte : seulement posée.
    var dessus: Bool
    var actif: Bool
    static let seuil = 0.985
    var animatableData: Double {
        get { d }
        set { d = newValue }
    }
    func body(content: Content) -> some View { content.opacity(!actif || (d < Self.seuil) == dessus ? 1 : 0) }
}

/// Un des deux dessins de la casquette : repliée (`depliee` vaut `nil`) ou dépliée.
private struct Pli: View {
    let affiche: Affiche
    var encoche: Encoche?
    /// Ce qu'elle montre dépliée. `nil` : elle est repliée.
    var depliee: Depliee?
    var actions: ActionsCasquette?
    /// Faux pour une image fixe : aucun mouvement d'entrée.
    var anime: Bool
    /// Pour un film : où en est l'ouverture du bloc, de 0 à 1. `nil` : l'app l'anime elle-même.
    var eclosion: Double?

    @Environment(\.accessibilityReduceMotion) private var sansMouvement
    // Ce qui était affiché quand le bloc a commencé à se refermer : il reste dessiné le temps que la forme rentre.
    @State private var gardee: Affiche?
    @State private var deplieeGardee: Depliee?
    @State private var enFermeture = false
    @State private var rangDeFermeture = 0
    /// Faux pour le dessin qui n'est pas celui du moment : il ne dit pas à l'app où il est.
    var zones = true
    /// Quand les deux dessins sont superposés : où en est le dépliage, et lequel est celui-ci.
    var partage: Partage?

    init(
        affiche: Affiche, encoche: Encoche? = nil, depliee: Depliee? = nil, actions: ActionsCasquette? = nil, anime: Bool = true,
        eclosion: Double? = nil, zones: Bool = true, partage: Partage? = nil
    ) {
        self.zones = zones
        self.partage = partage
        self.eclosion = eclosion
        self.affiche = affiche
        self.encoche = encoche
        self.depliee = depliee
        self.actions = actions
        self.anime = anime
    }

    var body: some View {
        VStack(spacing: 0) {
            if let encoche {
                Bandeau(affiche: affiche, encoche: encoche, carre: depliee != nil, descendu: cible, colle: cible)
                    .modifier(Fondu(d: partage?.d ?? 0, actif: partage?.dessus == true))
                    .zone(zones ? "casquette.bandeau" : "cachee.bandeau")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(affiche.phrase))
            }
            VStack(spacing: 0) {
                if encoche == nil {
                    Rang(affiche: affiche)
                        .frame(height: Mesure.rang)
                        .background(Encre.noir)
                        .padding(.horizontal, Mesure.marge)
                        .frame(width: Mesure.largeur, alignment: .leading)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(affiche.phrase))
                }
                // La note reste sous la caméra, à la même place, que la casquette soit dépliée ou non.
                bulle
                    .modifier(Releve(d: partage?.d ?? 0, dessus: partage?.dessus ?? true, actif: partage != nil && ouverteVraiment))
                    .padding(.top, (ouverte || deplieeMontree != nil) && encoche != nil ? 6 : 0)
                    .padding(.leading, 14)
                    .padding(.trailing, Mesure.marge)
                    .frame(width: Mesure.largeur, alignment: .leading)
                    // Dépliée, la zone garde la même hauteur avec ou sans note : les touches ne bougent pas.
                    .frame(height: deplieeMontree == nil ? nil : Mesure.lecture, alignment: .top)
                    // Le bandeau lit déjà la note en cours ; seul le rappel de la dernière note se lit ici.
                    .accessibilityHidden(depliee?.rappel == nil)
                if let depliee = deplieeMontree {
                    CorpsDeplie(depliee: depliee, fini: montree.fin != nil, actions: actions)
                        .frame(width: largeurDepliee, height: Mesure.corps)
                        .transition(entreeDuCorps)
                }
            }
            .frame(width: deplieeMontree == nil ? Mesure.largeur : largeurDepliee)
            // Une seule forme sort de l'encoche et y rentre : voir `Eclosion`.
            .modifier(Eclosion(
                p: eclosion ?? (cible || encoche == nil ? 1 : 0),
                // Dépliée, le bandeau a déjà toute sa largeur : le corps descend comme un rideau, sans marche d'escalier.
                largeurFermee: deplieeMontree == nil ? (encoche?.largeur ?? 120) + 40 : largeurDepliee, rayons: forme.cornerRadii,
                fond: partage?.fondu ?? 1))
            .contentShape(Rectangle())
            // Hors appel, la bulle peut porter une question (« Suivre cet appel ? ») : un clic y répond oui.
            .onTapGesture { if depliee == nil { actions?.accepter() } }
            .zone(zones ? "casquette.bloc" : "cachee.bloc")
        }
        .animation(anime ? mouvement : nil, value: cible)
        .onChange(of: cible) { _, ouverteMaintenant in
            rangDeFermeture += 1
            guard !ouverteMaintenant, anime else { enFermeture = false; return }
            // Le contenu reste dessiné pendant que la forme rentre dans l'encoche, puis il est retiré.
            enFermeture = true
            let rang = rangDeFermeture
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(Mouvement.duree * 1_000_000_000))
                if rangDeFermeture == rang { enFermeture = false }
            }
        }
        .onChange(of: affiche, initial: true) { _, nouvelle in if ouverteVraiment { gardee = nouvelle } }
        .onChange(of: depliee, initial: true) { _, nouvelle in if let nouvelle { deplieeGardee = nouvelle } }
        .animation(anime ? mouvement : nil, value: affiche.note)
        .animation(anime ? mouvement : nil, value: affiche.fin)
        .animation(anime ? mouvement : nil, value: affiche.accueil)
        .animation(anime ? mouvement : nil, value: affiche.fete)
        .animation(anime ? mouvement : nil, value: depliee != nil)
    }

    /// Dépliée, la casquette prend toute la largeur du bandeau : elle forme un seul bloc sous la caméra.
    private var largeurDepliee: CGFloat {
        encoche.map { 2 * Mesure.aile + $0.largeur } ?? Mesure.largeurDepliee
    }

    /// La bulle : le personnage descendu de l'encoche, et à côté de lui ce qu'il dit.
    @ViewBuilder private var bulle: some View {
        if ouverte || deplieeMontree != nil {
            HStack(alignment: .top, spacing: 8) {
                Personnage(posture: montree.posture, anime: anime)
                lecture
            }
        }
    }

    /// La ligne de lecture : la note, ou la carte de fin.
    private var lecture: some View {
        let affiche = montree
        let depliee = deplieeMontree
        return ZStack(alignment: .topLeading) {
            if let fin = affiche.fin {
                CarteDeFin(fin: fin)
                    .transition(relais)
            } else if let note = affiche.note {
                // Dépliée, la note ne défile pas : elle s'éteint sur place et devient le rappel ci-dessous.
                LigneDeNote(note: note, anime: anime && !sansMouvement)
                    .id(note.texte)
                    .transition(depliee == nil ? passage : relais)
            } else if let fete = affiche.fete {
                // Un objectif vient d'être coché : il se fête quatre secondes, puis la bulle remonte.
                ObjectifFete(texte: fete, anime: anime && !sansMouvement)
                    .id("fete-" + fete)
                    .transition(relais)
            } else if let accueil = affiche.accueil {
                // Le début de l'appel : la casquette dit qu'elle le suit, puis se replie.
                CarteDeFin(fin: accueil)
                    .transition(relais)
            } else if let rappel = depliee?.rappel {
                RappelDeNote(entree: rappel)
                    .id("rappel-" + rappel.id)
                    .transition(relais)
            }
        }
        .clipped()
    }

    /// Il y a quelque chose à lire sous l'encoche, maintenant.
    private var ouverteVraiment: Bool { affiche.note != nil || affiche.fin != nil || affiche.accueil != nil || affiche.fete != nil }
    /// Le bloc doit être ouvert : une note, une carte, ou la casquette dépliée sous la souris.
    private var cible: Bool { ouverteVraiment || depliee != nil }
    /// Ce que le bloc dessine : l'affiche du moment, ou celle d'avant le temps qu'il se referme.
    private var montree: Affiche { cible ? affiche : (enFermeture ? gardee ?? affiche : affiche) }
    private var deplieeMontree: Depliee? { depliee ?? (enFermeture && !cible ? deplieeGardee : nil) }
    private var ouverte: Bool { montree.note != nil || montree.fin != nil || montree.accueil != nil || montree.fete != nil }

    /// Le corps déplié arrive après la forme et repart avant elle.
    private var entreeDuCorps: AnyTransition {
        if sansMouvement || !anime { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(y: -6)).animation(Mouvement.ressort.delay(0.08)),
            removal: .opacity.animation(.easeOut(duration: 0.1)))
    }

    /// Repliée, une bulle : ronde partout, davantage du côté du visage. Dépliée, elle prolonge le bandeau.
    private var forme: UnevenRoundedRectangle {
        let depliee = deplieeMontree
        let haut: CGFloat = depliee == nil && encoche != nil ? 14 : 0
        return UnevenRoundedRectangle(
            cornerRadii: RectangleCornerRadii(
                topLeading: haut, bottomLeading: depliee == nil ? Mesure.rayonTete : Mesure.rayon + 4,
                bottomTrailing: Mesure.rayon + (depliee == nil ? 0 : 4), topTrailing: haut),
            style: .continuous)
    }

    /// Sortie rapide puis ralentie : la note arrive vite et se pose.
    private var mouvement: Animation {
        sansMouvement ? Mouvement.bref : Mouvement.ressort
    }

    /// Une note en remplace une autre : elle part de la bouche du personnage et s'ouvre vers la droite.
    /// L'ancienne s'est éteinte avant que la nouvelle s'écrive : jamais deux textes l'un sur l'autre.
    private var passage: AnyTransition {
        if sansMouvement || !anime { return relais }
        return .asymmetric(
            insertion: .scale(scale: 0.92, anchor: .leading).combined(with: .opacity).animation(Mouvement.ressort.delay(Self.extinction)),
            removal: .opacity.animation(.easeOut(duration: Self.extinction)))
    }

    /// Ce qui se lit dans la bulle change : l'ancien texte s'éteint d'abord, le nouveau paraît ensuite, à sa place.
    private var relais: AnyTransition {
        if !anime { return .identity }
        return .asymmetric(
            insertion: .opacity.animation(.easeOut(duration: 0.18).delay(Self.extinction)),
            removal: .opacity.animation(.easeOut(duration: Self.extinction)))
    }

    private static let extinction = 0.11
}

/// Le bandeau à la hauteur de la caméra : la lampe et les premiers objectifs à gauche de l'encoche,
/// la suite des objectifs et le temps à droite. Tout se serre contre la caméra, pour que les yeux n'en bougent pas.
private struct Bandeau: View {
    let affiche: Affiche
    let encoche: Encoche
    /// Vrai quand la casquette est dépliée : le bandeau et le corps ne font qu'un, ses coins du bas restent droits.
    var carre = false
    /// Vrai quand le personnage est descendu sous l'encoche (une note, la fin, la casquette dépliée) : dans le
    /// bandeau il ne reste alors que la lampe.
    var descendu = false
    /// Vrai quand quelque chose pend dessous : les coins du bas restent droits, le bandeau et la bulle ne font
    /// qu'une forme au lieu de deux blocs arrondis empilés.
    var colle = false

    var body: some View {
        // Repliée, chaque aile ne prend que la place de ce qui s'y écrit : les menus et les icônes de la barre
        // restent visibles à côté. Dépliée, le bandeau retrouve toute sa largeur.
        Ailes(emprise: Mesure.emprise(encoche, repos: repos), depliee: carre, noteDessous: false) {
            if repos {
                // Au repos : un témoin de chaque côté, collé à l'encoche. Le reste se lit en posant la souris.
                // À gauche, le témoin d'écoute et le seul signal de l'échange : la jauge à trois niveaux (se ferme,
                // neutre, s'ouvre). Pas de texte : ce sur quoi elle repose se lit en posant la souris.
                HStack(spacing: 2.5) {
                    TemoinDeRepos(lampe: affiche.lampe)
                    if let etat = affiche.humeur { Jauge(etat: etat, petite: true) }
                }
                HStack(spacing: 5) {
                    // Une note attend : son signe prend la place de l'anneau des objectifs, le temps qu'elle passe.
                    if affiche.enAttente {
                        Attente()
                    } else {
                        // L'anneau des objectifs, et en son centre le point du conseiller : aucune largeur en plus.
                        AnneauObjectifs(objectifs: affiche.objectifs, conseil: affiche.conseil)
                    }
                }
            } else {
                // S'il faut choisir, le repère de l'humeur s'efface avant qu'un objectif ne soit coupé.
                ViewThatFits(in: .horizontal) {
                    gauche(serree: false)
                    gauche(serree: true)
                    gauche(serree: true, humeur: false)
                }
                ViewThatFits(in: .horizontal) {
                    droite(serree: false)
                    droite(serree: true)
                }
            }
        }
        .frame(height: encoche.haut)
        .background(Encre.noir)
        .clipShape(
            UnevenRoundedRectangle(
                cornerRadii: RectangleCornerRadii(
                    topLeading: 0, bottomLeading: carre || colle ? 0 : 11, bottomTrailing: carre || colle ? 0 : 11, topTrailing: 0),
                style: .continuous))
    }

    /// Vrai quand rien n'est à lire : ni note, ni carte, ni casquette dépliée, ni voix perdue. Le bandeau se
    /// réduit alors à deux témoins (demande d'Antonin du 28/12/2026 : « ça dépasse toujours »).
    private var repos: Bool {
        // Une note pend sous la barre des menus : le bandeau, lui, ne s'élargit pas, il recouvrirait les icônes de
        // la barre (le témoin orange du micro de macOS est juste à droite de l'encoche).
        // Une voix perdue aussi : le carton le dit sous l'encoche, le bandeau garde un témoin jaune.
        return !carre
    }

    /// La moitié des objectifs, arrondie au-dessus, va à gauche avec la lampe.
    private var partage: Int { (affiche.objectifs.count + 1) / 2 }

    private func gauche(serree: Bool, humeur: Bool = true) -> some View {
        HStack(spacing: serree ? 8 : 10) {
            Temoin(lampe: affiche.lampe, posture: affiche.posture, descendu: descendu)
            if let mot = affiche.mot { MotDEcoute(mot: mot) }
            if humeur, let etat = affiche.humeur { Jauge(etat: etat) }
            // Dépliée, les objectifs sont écrits une seule fois, en clair, dans la carte : pas ici.
        }
    }

    private func droite(serree: Bool) -> some View {
        HStack(spacing: serree ? 8 : 10) {
            // Dépliée, le temps va au bout de l'aile. Repliée, il reste contre ce qui précède : l'aile s'arrête là.
            if carre { Spacer(minLength: serree ? 2 : 6) }
            if affiche.enAttente { Attente() }
            if affiche.fin == nil {
                // Repliée, le temps s'écrit en court (« 8 min ») : chaque point pris ici cache la barre des menus.
                Temps(affiche: affiche, court: serree || !carre)
            }
        }
    }
}

/// Pose ce qui s'écrit à gauche et à droite de l'encoche, serré contre elle, et donne au bandeau la largeur
/// calculée par `Emprise` : juste ce qu'il faut repliée, toute la place dépliée.
private struct Ailes: Layout {
    var emprise: Emprise
    var depliee: Bool
    var noteDessous: Bool

    /// La taille de ce qui s'écrit d'un côté : sa largeur propre si elle tient, sinon la place qu'une aile laisse.
    private func taille(_ vue: LayoutSubview, hauteur: CGFloat?) -> CGSize {
        let place = CGFloat(emprise.contenuMax)
        let propre = vue.sizeThatFits(ProposedViewSize(width: nil, height: hauteur))
        return propre.width <= place ? propre : vue.sizeThatFits(ProposedViewSize(width: place, height: hauteur))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let gauche = taille(subviews[0], hauteur: proposal.height)
        let droite = taille(subviews[1], hauteur: proposal.height)
        let largeur = emprise.largeur(
            gauche: Double(gauche.width), droite: Double(droite.width), depliee: depliee, noteDessous: noteDessous)
        return CGSize(width: CGFloat(largeur), height: proposal.height ?? max(gauche.height, droite.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let gauche = taille(subviews[0], hauteur: bounds.height)
        let droite = taille(subviews[1], hauteur: bounds.height)
        let ecart = CGFloat(emprise.encoche / 2 + emprise.bord)
        subviews[0].place(
            at: CGPoint(x: bounds.midX - ecart, y: bounds.midY), anchor: .trailing,
            proposal: ProposedViewSize(width: gauche.width, height: bounds.height))
        // Dépliée, la droite s'étale : le temps va au bout de l'aile. Repliée, il reste contre les objectifs.
        subviews[1].place(
            at: CGPoint(x: bounds.midX + ecart, y: bounds.midY), anchor: .leading,
            proposal: ProposedViewSize(width: depliee ? CGFloat(emprise.contenuMax) : droite.width, height: bounds.height))
    }
}

/// Le témoin d'écoute au repos : un point rouge quand Bristol écoute, deux barres grises en pause.
private struct TemoinDeRepos: View {
    let lampe: Affiche.Lampe

    var body: some View {
        switch lampe {
        case .pause:
            HStack(spacing: 2.5) {
                Capsule().fill(Encre.second).frame(width: 2.5, height: 8)
                Capsule().fill(Encre.second).frame(width: 2.5, height: 8)
            }
            .frame(width: 8, height: 8)
        case .coupee:
            // Une voix n'arrive plus : le point passe au jaune du carton, avec son point d'exclamation.
            Text("!")
                .font(.system(size: 9, weight: .heavy))
                .foregroundStyle(Encre.noir)
                .frame(width: 11, height: 11)
                .background(Circle().fill(Encre.carton))
        case .terminee:
            // Rien n'est écouté (appel fini, annonce hors appel) : aucun témoin rouge.
            Color.clear.frame(width: 8, height: 8)
        case .ecoute:
            Circle().fill(Encre.antenne).frame(width: 7, height: 7)
        }
    }
}

/// Les objectifs au repos : un seul anneau qui se remplit à mesure qu'ils sont obtenus, vert plein quand tous le sont.
private struct AnneauObjectifs: View {
    let objectifs: [EtatSeance.Case]
    /// Le conseiller, en un point au centre : vert s'il répond, jaune s'il peine, gris s'il n'y en a pas.
    var conseil: Affiche.Conseil? = nil

    var body: some View {
        let obtenus = objectifs.filter(\.atteint).count
        let part = objectifs.isEmpty ? 0 : Double(obtenus) / Double(objectifs.count)
        ZStack {
            if !objectifs.isEmpty {
                Circle().stroke(Encre.texte.opacity(0.3), lineWidth: 2)
                Circle().trim(from: 0, to: part).stroke(Encre.menthe, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            if let conseil {
                Circle()
                    .fill(conseil == .present ? Encre.menthe : conseil == .peine ? Encre.carton : Encre.second.opacity(0.7))
                    .frame(width: 3.5, height: 3.5)
                    .animation(Mouvement.bref, value: conseil)
            }
        }
        .frame(width: 10, height: 10)
        .animation(.spring(response: 0.35, dampingFraction: 0.7), value: obtenus)
    }
}

/// Une suite d'objectifs sur une ligne.
private struct Objectifs: View {
    let objectifs: [EtatSeance.Case]
    let serree: Bool
    /// Repliée, chaque objectif n'est qu'une pastille : son nom se lit en posant la souris sur l'encoche.
    var pastilles = false

    var body: some View {
        HStack(spacing: pastilles ? 6 : serree ? 4 : 5) {
            ForEach(objectifs) { objectif in
                EtiquetteObjectif(objectif: objectif, pastille: pastilles)
                    // S'il faut couper un mot, ce qui est obtenu cède la place à ce qui reste à obtenir.
                    .layoutPriority(objectif.atteint ? 0 : 1)
            }
        }
    }
}

/// « à l'écoute » : le mot qui tient compagnie à la lampe quand l'appel n'a pas d'objectifs à montrer.
private struct MotDEcoute: View {
    let mot: String

    var body: some View {
        Text(verbatim: mot)
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(Encre.texte)
            .lineLimit(1)
            .fixedSize()
    }
}

/// Une note attend la fin de sa phrase : un petit anneau, rien de plus.
private struct Attente: View {
    var body: some View {
        Circle()
            .stroke(Encre.carton, lineWidth: 1.5)
            .frame(width: 6, height: 6)
    }
}

/// Le temps de l'appel, le plus discret de la ligne.
private struct Temps: View {
    let affiche: Affiche
    let court: Bool

    var body: some View {
        Text(court ? affiche.tempsCourt : affiche.temps)
            .font(.system(size: 11, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(affiche.depasse ? Encre.carton : Encre.second)
            .lineLimit(1)
            .fixedSize()
    }
}

/// Le rang de repos d'un écran sans encoche : la lampe, les objectifs, le temps, sur une ligne sous la barre.
private struct Rang: View {
    let affiche: Affiche

    var body: some View {
        // À l'aise d'abord. Si les objectifs ne tiennent pas, tout se resserre et le temps passe en court.
        ViewThatFits(in: .horizontal) {
            rangee(serree: false)
            rangee(serree: true)
            rangee(serree: true, humeur: false)
        }
    }

    /// Une piste coupée prend la place du temps quand la rangée est serrée : l'alerte compte plus que l'heure.
    private func montreLeTemps(serree: Bool) -> Bool {
        if affiche.fin != nil { return false }
        if serree, case .coupee = affiche.lampe { return false }
        return true
    }

    private func rangee(serree: Bool, humeur: Bool = true) -> some View {
        HStack(spacing: serree ? 8 : 10) {
            Temoin(
                lampe: affiche.lampe, posture: affiche.posture,
                descendu: affiche.note != nil || affiche.fin != nil || affiche.accueil != nil || affiche.fete != nil)
            if let mot = affiche.mot { MotDEcoute(mot: mot) }
            if humeur, let etat = affiche.humeur { Jauge(etat: etat) }
            Objectifs(objectifs: affiche.objectifs, serree: serree)
            Spacer(minLength: serree ? 2 : 6)
            // Une note attend : le personnage lève la main. L'anneau ne reste que s'il n'est pas dans le bandeau.
            if affiche.enAttente { Attente() }
            if montreLeTemps(serree: serree) {
                Temps(affiche: affiche, court: serree)
            }
        }
    }
}

/// L'humeur de l'échange, en tout petit : une jauge debout, vide (froid), à moitié (tiède) ou pleine (chaud).
/// Le niveau se lit sans la couleur, et la forme ne se confond ni avec la lampe ni avec l'anneau d'attente.
struct Jauge: View {
    let etat: PointHumeur.Etat
    /// Dans le bandeau au repos : un cran plus petite, pour ne rien ajouter à ce que l'encoche recouvre.
    var petite = false
    @Environment(\.accessibilityReduceMotion) private var sansMouvement

    var body: some View {
        // Trois barres qui montent, comme un niveau de réception : une allumée (ça se ferme), deux, trois (ça
        // s'ouvre). La capsule vide d'avant, à l'état « froid », se lisait comme un pictogramme manquant.
        HStack(alignment: .bottom, spacing: petite ? 1.2 : 1.6) {
            ForEach(0..<3, id: \.self) { rang in
                Capsule(style: .continuous)
                    .fill(Encre.second.opacity(rang < allumees ? 1 : 0.28))
                    .frame(width: petite ? 2 : 2.6, height: hauteur * (0.45 + 0.275 * CGFloat(rang)))
            }
        }
        .frame(height: hauteur, alignment: .bottom)
        // Le niveau glisse d'un cran à l'autre, il ne saute pas.
        .animation(sansMouvement ? nil : Mouvement.ressort, value: etat)
        .accessibilityHidden(true)
    }

    private var allumees: Int {
        switch etat {
        case .froid: return 1
        case .tiede: return 2
        case .chaud: return 3
        }
    }

    private var hauteur: CGFloat { petite ? 10 : 12 }

    private var niveau: CGFloat {
        switch etat {
        case .froid: return 0
        case .tiede: return 0.5
        case .chaud: return 1
        }
    }
}

/// Le repère d'un relevé de l'app : rond creux (objection), rond plein (signe d'intérêt), trois barres (voix).
struct RepereDeReleve: View {
    let forme: Affiche.Forme
    let encre: Color
    var taille: CGFloat = 9

    var body: some View {
        switch forme {
        case .objection:
            Circle().strokeBorder(encre, lineWidth: taille > 7 ? 1.8 : 1.4).frame(width: taille, height: taille)
        case .interet:
            Circle().fill(encre).frame(width: taille, height: taille)
        default:
            HStack(alignment: .center, spacing: taille / 6) {
                ForEach(Array([0.5, 1, 0.7].enumerated()), id: \.offset) { _, part in
                    Capsule().fill(encre).frame(width: taille / 4.5, height: (taille + 2) * part)
                }
            }
            .frame(width: taille, height: taille + 2)
        }
    }
}

/// Le visage du personnage dans le bandeau, ou l'étiquette qui l'accompagne quand quelque chose ne va pas.
/// Quand il est descendu sous l'encoche, il ne reste ici que la lampe rouge : l'app écoute toujours.
private struct Temoin: View {
    let lampe: Affiche.Lampe
    let posture: Affiche.Posture
    var descendu = false

    var body: some View {
        switch lampe {
        case .ecoute:
            if descendu {
                Circle().fill(Encre.antenne).frame(width: 7, height: 7)
            } else {
                Visage(posture: posture)
            }
        case .pause:
            HStack(spacing: 6) {
                if !descendu { Visage(posture: .dort) }
                Text("pause")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Encre.second)
            }
        case .coupee(let quoi):
            HStack(spacing: 6) {
                if !descendu { Visage(posture: .inquiet) }
                Text(quoi)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(Encre.noir)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Encre.carton)
                    .clipShape(Capsule(style: .continuous))
            }
        case .terminee:
            EmptyView()
        }
    }
}

/// Un objectif dans le bandeau. À obtenir : une pastille avec son nom. Obtenu : il se réduit à un point coché, et
/// laisse la place à ceux qui restent. La différence se voit sans la couleur.
private struct EtiquetteObjectif: View {
    let objectif: EtatSeance.Case
    var pastille = false

    @Environment(\.accessibilityReduceMotion) private var sansMouvement

    var body: some View {
        Group {
            if pastille, !objectif.atteint {
                Circle()
                    .strokeBorder(Encre.texte.opacity(0.55), lineWidth: 1.5)
                    .frame(width: 12, height: 12)
                    .transition(.opacity)
            } else if objectif.atteint {
                Circle()
                    .fill(Encre.menthe)
                    .frame(width: 14, height: 14)
                    .overlay {
                        TraitDeCoche()
                            .stroke(Encre.noir, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                            .frame(width: 6.5, height: 5.5)
                    }
                    .transition(.scale(scale: 0.2).combined(with: .opacity))
            } else {
                Text(objectif.texte)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Encre.texte)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 6)
                    .frame(height: 19)
                    .overlay { Capsule(style: .continuous).strokeBorder(Encre.texte.opacity(0.42), lineWidth: 1) }
                    .transition(.opacity)
            }
        }
        // La coche arrive avec un petit rebond : c'est le seul endroit où l'app se permet d'être contente.
        .animation(sansMouvement ? nil : .spring(response: 0.38, dampingFraction: 0.52), value: objectif.atteint)
    }
}

/// Le signe d'une note, à gauche de son texte : il dit ce qu'elle est avant qu'on la lise.
struct Marque: View {
    let forme: Affiche.Forme
    var taille: CGFloat = 20
    var eteinte = false

    var body: some View {
        switch forme {
        case .souffle:
            pastille(Encre.carton) { signe("?") }
        case .fait, .objectif:
            pastille(Encre.menthe) {
                TraitDeCoche()
                    .stroke(Encre.noir, style: StrokeStyle(lineWidth: taille * 0.13, lineCap: .round, lineJoin: .round))
                    .frame(width: taille * 0.46, height: taille * 0.38)
            }
        case .chiffre:
            RoundedRectangle(cornerRadius: taille * 0.3, style: .continuous)
                .fill(eteinte ? Encre.eteint : Encre.ciel)
                .frame(width: taille, height: taille)
                .overlay { signe("#") }
        case .rappel:
            RoundedRectangle(cornerRadius: taille * 0.14, style: .continuous)
                .fill(eteinte ? Encre.eteint : Encre.carton)
                .frame(width: taille * 0.5, height: taille * 0.5)
                .frame(width: taille * 0.6, height: taille)
        case .carton:
            pastille(Encre.alerte) { signe("!", encre: Encre.texte) }
        case .objection, .interet, .voix:
            RepereDeReleve(forme: forme, encre: Encre.second, taille: taille * 0.45)
                .frame(height: taille)
        }
    }

    private func pastille<Dedans: View>(_ couleur: Color, @ViewBuilder _ dedans: () -> Dedans) -> some View {
        Circle().fill(eteinte ? Encre.eteint : couleur).frame(width: taille, height: taille).overlay { dedans() }
    }

    private func signe(_ lettre: String, encre: Color = Encre.noir) -> some View {
        Text(verbatim: lettre)
            .font(.system(size: taille * 0.72, weight: .heavy, design: .rounded))
            .foregroundStyle(encre)
    }

    /// L'encre du texte qui suit ce signe.
    static func encre(_ forme: Affiche.Forme) -> Color {
        switch forme {
        case .souffle: return Encre.texte
        case .fait, .objectif: return Color(red: 0.74, green: 0.95, blue: 0.82)
        case .chiffre: return Color(red: 0.78, green: 0.89, blue: 1.0)
        case .rappel: return Encre.carton
        case .carton: return Encre.texte
        case .objection, .interet, .voix: return Encre.second
        }
    }
}

/// Un objectif vient d'être coché : la coche verte, son nom, et deux mots au-dessus.
private struct ObjectifFete: View {
    let texte: String
    let anime: Bool
    @State private var pose = false

    var body: some View {
        // Une ligne d'interface, pas une affiche : une coche à la taille du texte, et la phrase.
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            // La coche arrive avec un ressort court : un geste d'interface, pas une illustration.
            Marque(forme: .objectif, taille: 15)
                .scaleEffect(pose ? 1 : 0.3)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }
            Text("Objectif atteint")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Encre.menthe)
            Text(verbatim: texte)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Encre.texte)
                .lineLimit(1)
        }
        .opacity(pose ? 1 : 0)
        .padding(.top, 3)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            guard anime else { pose = true; return }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.62)) { pose = true }
        }
    }
}

/// La ligne de lecture : une note sur deux lignes au plus.
private struct LigneDeNote: View {
    let note: Affiche.Ligne
    let anime: Bool

    /// Le mouvement d'arrivée, joué une fois : 0 au départ, 1 posé.
    @State private var pose: CGFloat = 0
    @State private var secousse: CGFloat = 0

    var body: some View {
        Group {
            switch note.forme {
            case .carton:
                // L'urgence : un carton rouge plein, qui se secoue trois fois en arrivant.
                HStack(alignment: .center, spacing: 8) {
                    Text(verbatim: "!")
                        .font(.system(size: 19, weight: .black, design: .rounded))
                        .foregroundStyle(Encre.texte)
                    Text(note.texte)
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(Encre.texte)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Encre.alerte)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .modifier(Secousse(avance: secousse))
            case .objection, .interet, .voix:
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    RepereDeReleve(forme: note.forme, encre: Encre.second)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 0.5 }
                    texte(Encre.second)
                }
            case .souffle, .fait, .chiffre, .rappel, .objectif:
                HStack(alignment: .top, spacing: 8) {
                    Marque(forme: note.forme)
                        // Le signe arrive à sa façon : la coche rebondit, le chiffre bascule, le « ? » grandit.
                        .scaleEffect(note.forme == .chiffre ? 1 : 0.35 + 0.65 * pose)
                        .rotationEffect(.degrees(note.forme == .chiffre ? Double(1 - pose) * -90 : 0))
                        .opacity(Double(0.2 + 0.8 * pose))
                    texte(Marque.encre(note.forme))
                }
            }
        }
        .padding(.top, 5)
        .padding(.bottom, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            guard anime else { pose = 1; secousse = 1; return }
            switch note.forme {
            case .fait: withAnimation(.spring(response: 0.36, dampingFraction: 0.45)) { pose = 1 }
            case .chiffre: withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.4)) { pose = 1 }
            case .carton: withAnimation(.linear(duration: 0.42)) { secousse = 1 }
            default: withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.26)) { pose = 1 }
            }
        }
    }

    private func texte(_ encre: Color) -> some View {
        Text(note.texte)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(encre)
            .lineSpacing(1)
            .lineLimit(2)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: Mesure.colonne, alignment: .leading)
    }
}

/// Trois allers-retours de quelques points, puis plus rien : une alerte se remarque, elle ne clignote pas.
struct Secousse: GeometryEffect {
    var avance: CGFloat
    var ampleur: CGFloat = 5
    var animatableData: CGFloat {
        get { avance }
        set { avance = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        // Entre deux valeurs entières de `avance`, la secousse se joue une fois et s'éteint.
        let part = avance - avance.rounded(.down)
        let x = ampleur * sin(part * .pi * 6) * (1 - part)
        return ProjectionTransform(CGAffineTransform(translationX: x, y: 0))
    }
}

/// La dernière note partie, rappelée en demi-teinte dans la casquette dépliée quand aucune note n'est affichée.
/// Le texte reste à la place exacte où il était affiché : la note s'éteint, elle ne bouge pas. Elle ne se
/// confond pas avec une note en cours : une encre sourde, et son heure écrite dessous.
private struct RappelDeNote: View {
    let entree: Depliee.Entree

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                repere
                    .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                Text(verbatim: entree.texte)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Encre.eteint)
                    .lineSpacing(1)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: Mesure.colonne, alignment: .leading)
            }
            Text(verbatim: "Dernière note · " + entree.quand)
                .font(.system(size: 10.5, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Encre.eteint)
                .padding(.leading, 22)
        }
        .padding(.top, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// Le signe de la note, éteint.
    @ViewBuilder private var repere: some View {
        if case .note(let forme) = entree.auteur, !forme.releve {
            Marque(forme: forme, taille: 14, eteinte: true)
        } else {
            Rectangle().fill(Encre.eteint).frame(width: 8, height: 8)
        }
    }
}

/// La carte de fin d'appel.
private struct CarteDeFin: View {
    let fin: Affiche.Fin

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(fin.titre)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Encre.texte)
            Text(fin.detail)
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(Encre.second)
            if let carte = fin.carte {
                // Où est l'image de l'appel : une ligne de plus, dans le même gris.
                Text(carte)
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(Encre.eteint)
                    .lineLimit(1)
            }
        }
        .padding(.top, 4)
        .padding(.bottom, fin.carte == nil ? 13 : 9)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// La flèche de repère, celle qui marque la ligne à lire sur un prompteur.
struct Fleche: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}
