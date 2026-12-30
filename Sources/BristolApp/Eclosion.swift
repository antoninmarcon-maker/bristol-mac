import SwiftUI

/// Le vocabulaire de mouvement de Bristol : tout ce qui sort de l'encoche bouge de la même façon.
///
/// Demande d'Antonin du 28/12/2026 (« de plus jolies transitions quand la carte s'ouvre et quand je passe la
/// souris »). Une seule forme noire grandit depuis l'encoche, largeur, hauteur et rayons ensemble, portée par un
/// ressort amorti ; le contenu arrive un peu après elle (fondu, léger glissement, flou qui se dissipe) et repart
/// avant qu'elle se referme. Le ressort part toujours de l'état courant : une souris qui ressort ou revient en
/// plein mouvement ne provoque aucun à-coup.
enum Mouvement {
    static let reponse = 0.42
    static let amorti = 0.84
    /// Le ressort commun : il se pose sans rebondir.
    static let ressort = Animation.spring(response: reponse, dampingFraction: amorti)
    /// Avec « Réduire les animations » : un fondu bref, aucun déplacement.
    static let bref = Animation.easeOut(duration: 0.12)
    /// Le temps que le ressort met à se poser, pour ce qui doit attendre la fin du mouvement.
    static let duree = 0.55

    static func lisse(_ x: Double) -> Double {
        let t = min(1, max(0, x))
        return t * t * (3 - 2 * t)
    }

    /// Où en est le ressort commun `t` secondes après son départ, de 0 à 1 : sert à filmer image par image le
    /// même mouvement que celui que SwiftUI joue à l'écran.
    static func position(a t: Double) -> Double {
        guard t > 0 else { return 0 }
        let omega = 2 * Double.pi / reponse
        let amortie = omega * (1 - amorti * amorti).squareRoot()
        let enveloppe = exp(-amorti * omega * t)
        return 1 - enveloppe * (cos(amortie * t) + amorti * omega / amortie * sin(amortie * t))
    }
}

/// La silhouette d'une encoche : un corps aux coins bas arrondis et, en haut, deux « oreilles » concaves qui la
/// raccordent au bord de l'écran, comme l'encoche physique. Le corps est en retrait de `haut` de chaque côté.
/// Même tracé que les références du genre (boring.notch, DynamicNotchKit), relevé le 28/12/2026.
struct FormeDEncoche: Shape {
    var haut: CGFloat
    var bas: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(haut, bas) }
        set { haut = newValue.first; bas = newValue.second }
    }

    func path(in r: CGRect) -> Path {
        let t = max(0, min(haut, r.width / 4, r.height / 2)), b = max(0, min(bas, r.width / 2 - t, r.height - t))
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX + t, y: r.minY + t), control: CGPoint(x: r.minX + t, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + t, y: r.maxY - b))
        p.addQuadCurve(to: CGPoint(x: r.minX + t + b, y: r.maxY), control: CGPoint(x: r.minX + t, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - t - b, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - t, y: r.maxY - b), control: CGPoint(x: r.maxX - t, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - t, y: r.minY + t))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.maxX - t, y: r.minY))
        p.closeSubpath()
        return p
    }
}

/// Ce qui sort de l'encoche : la forme noire s'étire de l'encoche jusqu'à la taille du contenu, le contenu suit.
/// `p` va de 0 (replié dans l'encoche) à 1 (ouvert) ; c'est lui que le ressort anime.
struct Eclosion: ViewModifier, Animatable {
    var p: Double
    /// La forme repliée : la largeur de l'encoche (ou du bandeau), et sa hauteur si le contenu la recouvre.
    var largeurFermee: CGFloat
    var hauteurFermee: CGFloat = 0
    var rayonFerme: CGFloat = 9
    /// Les rayons de la forme ouverte.
    var rayons: RectangleCornerRadii
    /// Pour ce qui touche le haut de l'écran : le rayon des oreilles qui raccordent la forme au bord, une fois
    /// ouverte. Le contenu est alors en retrait d'autant de chaque côté. Zéro : pas d'oreilles.
    var oreille: CGFloat = 0
    /// La hauteur, en haut, qui reste d'un noir pur : celle de l'encoche physique, pour s'y fondre.
    var noirPur: CGFloat = 0
    /// Vrai : le contenu grandit avec la forme, à son échelle, au lieu d'attendre qu'elle soit ouverte. Pour une
    /// grande carte : rien n'est coupé par les flancs, et il n'y a jamais de pavé noir vide.
    var ensemble = false
    /// De 1 à 0 : le noir de la forme s'efface et laisse voir ce qui est dessous, le contenu reste. Pour la bulle
    /// repliée pendant que la carte dépliée grandit sous elle : la note ne bouge pas, seul son fond change de main.
    var fond: Double = 1

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(p, fond) }
        set { p = newValue.first; fond = newValue.second }
    }

    func body(content: Content) -> some View {
        let forme = CGFloat(min(1.03, max(0, p)))
        // Le contenu n'occupe que la fin du mouvement, quand la forme l'englobe déjà presque : après elle à l'aller,
        // avant elle au retour. Jamais un texte coupé par le bord de la forme.
        let contenu = ensemble ? Mouvement.lisse((p - 0.05) / 0.5) : Mouvement.lisse((p - 0.9) / 0.1)
        let fermee = largeurFermee, avance = min(1, forme), avecLaForme = ensemble
        content
            .opacity(contenu)
            .blur(radius: (1 - contenu) * (ensemble ? 6 : 10))
            .scaleEffect(ensemble ? 1 : 0.94 + 0.06 * contenu, anchor: .top)
            .offset(y: ensemble ? 0 : -(1 - contenu) * 4)
            // Avec la forme : le contenu a toujours la largeur de la forme, donc ses flancs ne coupent rien.
            .visualEffect { vue, place in
                let large = place.size.width
                let echelle = avecLaForme && large > 0 ? (fermee + (large - fermee) * avance) / large : 1
                return vue.scaleEffect(min(1, max(0.2, echelle)), anchor: .top)
            }
            .padding(.horizontal, oreille)
            .background {
                GeometryReader { g in
                    // De la profondeur sans quitter le noir : pur à la hauteur de l'encoche, à peine relevé vers le
                    // bas, et un liseré très fin qui n'existe que sur les flancs et le bas.
                    let depart = g.size.height > 0 ? min(0.6, noirPur / g.size.height) : 0
                    silhouette(g.size, forme)
                        .fill(LinearGradient(
                            stops: [.init(color: Encre.noir, location: 0), .init(color: Encre.noir, location: depart),
                                    .init(color: Color(red: 0.075, green: 0.075, blue: 0.085), location: 1)],
                            startPoint: .top, endPoint: .bottom))
                        .overlay {
                            silhouette(g.size, forme)
                                .stroke(LinearGradient(
                                    stops: [.init(color: .clear, location: 0), .init(color: .clear, location: depart),
                                            .init(color: Color.white.opacity(0.13), location: 1)],
                                    startPoint: .top, endPoint: .bottom), lineWidth: 1)
                                .opacity(Double(min(1, forme)))
                        }
                        .frame(width: g.size.width, height: g.size.height, alignment: .top)
                        .opacity(max(0, min(1, fond)))
                }
            }
            .mask(alignment: .top) {
                GeometryReader { g in
                    silhouette(g.size, forme)
                        .fill(Color.black)
                        // Le liseré est à cheval sur le bord : un demi-point de marge pour ne pas le rogner.
                        .padding(-0.5)
                        .frame(width: g.size.width, height: g.size.height, alignment: .top)
                }
            }
            .shadow(color: Color.black.opacity(0.45 * Double(min(1, forme)) * max(0, min(1, fond))), radius: 14, x: 0, y: 6)
    }

    /// La forme à l'instant `forme` du mouvement, dans une place de taille `place`, accrochée en haut.
    private func silhouette(_ place: CGSize, _ forme: CGFloat) -> some Shape {
        let o = oreille * min(1, forme * 1.6)
        let l = max(0, largeurFermee + 2 * o + (place.width - largeurFermee - 2 * o) * forme)
        let h = max(0, hauteurFermee + (place.height - hauteurFermee) * forme)
        let trace: AnyShape = oreille > 0
            ? AnyShape(FormeDEncoche(haut: o, bas: rayonFerme + (rayons.bottomLeading - rayonFerme) * forme))
            : AnyShape(UnevenRoundedRectangle(
                cornerRadii: RectangleCornerRadii(
                    topLeading: rayons.topLeading * forme,
                    bottomLeading: rayonFerme + (rayons.bottomLeading - rayonFerme) * forme,
                    bottomTrailing: rayonFerme + (rayons.bottomTrailing - rayonFerme) * forme,
                    topTrailing: rayons.topTrailing * forme),
                style: .continuous))
        return trace.size(width: l, height: h).offset(x: (place.width - l) / 2, y: 0)
    }
}
