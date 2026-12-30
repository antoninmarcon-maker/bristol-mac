import BristolCoeur
import SwiftUI

/// La carte de fin d'appel, dessinée : une feuille de régie.
///
/// Papier clair (celui de la planche des états), encre sombre, police du système, et une seule couleur : le rouge
/// d'antenne, gardé pour la courbe de l'humeur et le témoin de l'en-tête. Tout le reste est du texte aligné sur
/// deux colonnes (le nom de la rangée, puis ce qu'elle dit) et de vrais tracés : la barre de la parole, les
/// barres des tics, la courbe. Aucun texte n'est décidé ici : tout vient de `Carte`, qui est testée sans écran.
///
/// L'image fait 1200 × 1500 points, dessinée à l'échelle 2 : elle se lit sur un téléphone, où elle est montrée
/// trois fois plus petite. D'où des lettres d'au moins 22 points.
struct FeuilleCarte: View {
    let carte: Carte

    static let largeur: CGFloat = 1200
    static let hauteur: CGFloat = 1500
    private static let marge: CGFloat = 76
    /// La colonne des noms de rangée.
    private static let colonne: CGFloat = 214
    private static var contenu: CGFloat { largeur - 2 * marge - colonne }
    /// Une note à plus de quatre raisons prend de la place : les rangées se serrent et la courbe se tasse un peu, pour
    /// que la feuille garde sa taille et son pied.
    private var serree: Bool { carte.raisons.count > 4 }

    private enum Papier {
        static let fond = Color(red: 0.955, green: 0.95, blue: 0.935)
        static let encre = Color(red: 0.09, green: 0.09, blue: 0.10)
        static let second = Color(red: 0.37, green: 0.36, blue: 0.34)
        static let filet = Color(red: 0.09, green: 0.09, blue: 0.10).opacity(0.17)
        static let pale = Color(red: 0.09, green: 0.09, blue: 0.10).opacity(0.13)
        /// Le rouge d'antenne, un peu assombri pour le papier.
        static let accent = Color(red: 0.80, green: 0.19, blue: 0.13)
        /// Les couleurs de l'encoche, reprises sur le papier : vert de l'acquis, jaune du carton, bleu de l'autre.
        static let menthe = Color(red: 0.36, green: 0.86, blue: 0.58)
        static let jaune = Color(red: 1.0, green: 0.8, blue: 0.2)
        static let corail = Color(red: 1.0, green: 0.58, blue: 0.45)
        static let ciel = Color(red: 0.42, green: 0.68, blue: 0.98)
        static let noir = Color(red: 0.04, green: 0.04, blue: 0.05)
        static let creme = Color(red: 0.961, green: 0.949, blue: 0.918)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            entete
            note.padding(.top, 26)
            if let moment = carte.momentFort { fort(moment).padding(.top, 20) }
            rangee("Objectifs", sous: carte.objectifsObtenus) { objectifs }.padding(.top, 8)
            filet
            rangee("Parole") { parole }
            filet
            rangee("Tics de langage") { tics }
            filet
            rangee("Humeur de l'échange") { humeur }
            Spacer(minLength: 0)
            filet
            lettres(carte.pied)
                .font(.system(size: 22))
                .foregroundStyle(Papier.second)
                .padding(.top, 14)
        }
        .padding(.horizontal, Self.marge)
        .padding(.top, 112)
        .padding(.bottom, 44)
        .frame(width: Self.largeur, height: Self.hauteur, alignment: .topLeading)
        .background(Papier.fond)
        // L'encoche, en haut au milieu comme sur le Mac, avec celui qui y vit : c'est la signature de l'app.
        .overlay(alignment: .top) {
            Visage(posture: carte.ton == .haut ? .fete : .ecoute(.devant), taille: 30)
                .padding(.top, 6)
                .frame(width: 330, height: 84)
                .background(Papier.noir)
                .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 34, bottomTrailingRadius: 34, style: .continuous))
        }
    }

    // MARK: L'en-tête

    private var entete: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Circle().fill(Papier.accent).frame(width: 13, height: 13).padding(.trailing, 11).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 3 }
                lettres("Bristol").font(.system(size: 25, weight: .semibold)).foregroundStyle(Papier.encre)
                lettres(" · " + carte.entete).font(.system(size: 25)).foregroundStyle(Papier.second)
                Spacer(minLength: 16)
                lettres(carte.date).font(.system(size: 25)).foregroundStyle(Papier.second)
            }
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                lettres(carte.type)
                    .font(.system(size: 54, weight: .semibold))
                    .foregroundStyle(Papier.encre)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 16)
                lettres("Durée ").font(.system(size: 30)).foregroundStyle(Papier.second)
                lettres(carte.duree).font(.system(size: 30, weight: .semibold)).monospacedDigit().foregroundStyle(Papier.encre)
            }
        }
    }

    // MARK: Les rangées

    private var filet: some View { Rectangle().fill(Papier.filet).frame(height: 1.5) }

    /// Une rangée de la feuille : son nom à gauche, ce qu'elle dit à droite, alignés par le haut.
    private func rangee<Contenu: View>(_ nom: String, sous: String? = nil, @ViewBuilder _ contenu: () -> Contenu) -> some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                lettres(nom)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Papier.encre)
                    .fixedSize(horizontal: false, vertical: true)
                if let sous {
                    lettres(sous).font(.system(size: 23)).foregroundStyle(Papier.second)
                }
            }
            .padding(.top, 3)
            .frame(width: Self.colonne - 18, alignment: .leading)
            .padding(.trailing, 18)
            contenu().frame(width: Self.contenu, alignment: .leading)
        }
        .padding(.vertical, serree ? 14 : 18)
    }

    private func ligne(_ texte: String, second: Bool = false, taille: CGFloat = 28) -> some View {
        lettres(texte)
            .font(.system(size: taille))
            .monospacedDigit()
            .foregroundStyle(second ? Papier.second : Papier.encre)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Note

    private var couleurDeNote: Color {
        switch carte.ton {
        case .haut: return Papier.menthe
        case .moyen: return Papier.jaune
        case .bas: return Papier.corail
        case .sans: return Papier.pale
        }
    }

    /// Le chiffre dans son pavé de couleur, et à côté ce qui l'a fait monter ou descendre : la somme se refait.
    private var note: some View {
        HStack(alignment: .top, spacing: 34) {
            VStack(alignment: .leading, spacing: 0) {
                lettres("Note").font(.system(size: 24, weight: .semibold)).foregroundStyle(Papier.encre)
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    lettres(carte.note ?? "–").font(.system(size: 140, weight: .bold)).monospacedDigit().foregroundStyle(Papier.encre)
                    if carte.note != nil {
                        lettres("sur 10").font(.system(size: 30, weight: .medium)).foregroundStyle(Papier.encre.opacity(0.72))
                    }
                }
                .padding(.bottom, -18)
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 22)
            .frame(width: 310, height: 212, alignment: .topLeading)
            .background(couleurDeNote)
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))

            VStack(alignment: .leading, spacing: serree ? 7 : 12) {
                if let sansNote = carte.sansNote { ligne(sansNote, second: true) }
                ForEach(Array(carte.raisons.enumerated()), id: \.offset) { _, raison in
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        lettres(raison.signe)
                            .font(.system(size: serree ? 22 : 25, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(Papier.encre)
                            .frame(width: 58, height: serree ? 32 : 38)
                            .background(raison.signe.hasPrefix("+") ? Papier.menthe : raison.signe.hasPrefix("−") ? Papier.corail : Papier.pale)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        ligne(raison.texte, taille: serree ? 23 : 27)
                    }
                }
            }
            .padding(.top, 6)
            .frame(maxWidth: .infinity, minHeight: 212, alignment: .leading)
        }
    }

    // MARK: Moment fort

    /// Le moment à retenir, dans le noir de l'encoche : le personnage le regarde, le texte est à côté de lui.
    private func fort(_ moment: Carte.MomentFort) -> some View {
        HStack(alignment: .center, spacing: 30) {
            Visage(posture: .penche(main: false), taille: 46)
            VStack(alignment: .leading, spacing: 6) {
                (lettres("Moment fort").font(.system(size: 24, weight: .bold))
                    + lettres("  ·  \(moment.quand)  ·  \(moment.titre)").font(.system(size: 24, weight: .medium)))
                    .monospacedDigit()
                    .foregroundStyle(Papier.jaune)
                lettres(moment.texte)
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(Papier.creme)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 34)
        .padding(.vertical, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Papier.noir)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
    }

    // MARK: Objectifs

    private var objectifs: some View {
        VStack(alignment: .leading, spacing: 9) {
            if carte.objectifs.isEmpty { ligne("Aucun objectif n'était fixé pour cet appel.", second: true) }
            ForEach(carte.objectifs.prefix(4)) { objectif in
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    ZStack {
                        if objectif.obtenu {
                            Circle().fill(Papier.menthe)
                            Coche(faite: true)
                                .stroke(Papier.encre, style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round))
                                .frame(width: 15, height: 14)
                        } else {
                            Circle().strokeBorder(Papier.second, lineWidth: 2.5)
                        }
                    }
                    .frame(width: 30, height: 30)
                    .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 5 }
                    .frame(width: 50, alignment: .leading)
                    lettres(objectif.texte)
                        .font(.system(size: 28, weight: objectif.obtenu ? .regular : .semibold))
                        .foregroundStyle(Papier.encre)
                        .lineLimit(1)
                    // Des points de conduite, comme sur une feuille de service : l'œil va du mot à l'heure.
                    Conduite().stroke(Papier.second.opacity(0.55), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 9]))
                        .frame(height: 2)
                        .padding(.horizontal, 14)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] + 2 }
                    lettres(objectif.quand)
                        .font(.system(size: 28))
                        .monospacedDigit()
                        .foregroundStyle(objectif.obtenu ? Papier.encre : Papier.second)
                        .fixedSize()
                }
            }
        }
    }

    // MARK: Parole

    private var parole: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let part = carte.partToi {
                let toi = max(6, min(Self.contenu - 6, Self.contenu * part))
                // Une seule barre : ta part pleine, celle de l'autre en creux.
                HStack(spacing: 0) {
                    Rectangle().fill(Papier.encre).frame(width: toi)
                    Rectangle().fill(Papier.ciel)
                }
                .frame(width: Self.contenu, height: 28)
                .clipShape(Capsule())
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    (lettres("Toi  ").font(.system(size: 28, weight: .semibold)) + lettres(carte.toi).font(.system(size: 28)))
                        .monospacedDigit().foregroundStyle(Papier.encre)
                    Spacer(minLength: 12)
                    (lettres("L'autre  ").font(.system(size: 28, weight: .semibold)) + lettres(carte.autre).font(.system(size: 28)))
                        .monospacedDigit().foregroundStyle(Papier.encre)
                }
                .frame(width: Self.contenu)
            } else {
                ligne("Rien n'a été transcrit.", second: true)
            }
            (lettres("Ton plus long monologue  ").font(.system(size: 26, weight: .semibold)) + lettres(carte.monologue).font(.system(size: 26)))
                .monospacedDigit()
                .foregroundStyle(Papier.encre)
                .fixedSize(horizontal: false, vertical: true)
            (lettres("Débit  ").font(.system(size: 26, weight: .semibold)) + lettres(carte.debit).font(.system(size: 26)))
                .monospacedDigit()
                .foregroundStyle(Papier.encre)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, -4)
        }
    }

    // MARK: Tics

    private var tics: some View {
        VStack(alignment: .leading, spacing: 12) {
            ligne(carte.ticsTotal)
            if !carte.tics.isEmpty {
                // Trois colonnes égales : le mot, son compte, et une barre à l'échelle du plus fréquent.
                HStack(alignment: .top, spacing: 26) {
                    ForEach(carte.tics) { tic in
                        let large = (Self.contenu - 2 * 26) / 3
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .firstTextBaseline, spacing: 0) {
                                lettres("« \(tic.mot) »").font(.system(size: 26)).foregroundStyle(Papier.encre).lineLimit(1)
                                Spacer(minLength: 6)
                                lettres("\(tic.nombre)").font(.system(size: 26, weight: .semibold)).monospacedDigit().foregroundStyle(Papier.encre)
                            }
                            ZStack(alignment: .leading) {
                                Rectangle().fill(Papier.pale)
                                Rectangle().fill(Papier.encre).frame(width: max(5, large * tic.part))
                            }
                            .frame(height: 7)
                        }
                        .frame(width: large)
                    }
                }
            }
        }
    }

    // MARK: Humeur

    @ViewBuilder private var humeur: some View {
        switch carte.humeur {
        case .courbe(let courbe):
            VStack(alignment: .leading, spacing: 14) {
                TraceHumeur(courbe: courbe, encre: Papier.encre, second: Papier.second, filet: Papier.filet, accent: Papier.accent, papier: Papier.fond)
                    .frame(width: Self.contenu, height: serree ? 140 : 166)
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(courbe.moments) { moment in
                        HStack(alignment: .firstTextBaseline, spacing: 0) {
                            Repere(plein: !moment.objection, accent: Papier.accent, papier: Papier.fond)
                                .frame(width: 17, height: 17)
                                .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }
                                .frame(width: 34, alignment: .leading)
                            lettres(moment.quand).font(.system(size: 24)).monospacedDigit().foregroundStyle(Papier.second)
                                .frame(width: 70, alignment: .leading)
                            lettres(moment.nature).font(.system(size: 24, weight: .semibold)).foregroundStyle(Papier.encre)
                                .frame(width: 190, alignment: .leading)
                            lettres(moment.texte).font(.system(size: 24)).foregroundStyle(Papier.encre).lineLimit(1)
                        }
                    }
                    if !courbe.suite.isEmpty {
                        lettres(courbe.suite).font(.system(size: 23)).foregroundStyle(Papier.second).padding(.leading, 34)
                    }
                }
            }
        case .coupee(let phrase), .vide(let phrase):
            VStack(alignment: .leading, spacing: 16) {
                ligne(phrase)
                // La place de la courbe reste vide, et cela se voit : rien n'a été tracé parce que rien n'a été lu.
                ZStack {
                    Rectangle().stroke(Papier.filet, style: StrokeStyle(lineWidth: 1.5, dash: [7, 7]))
                    lettres("Pas de courbe pour cet appel").font(.system(size: 24)).foregroundStyle(Papier.second)
                }
                .frame(width: Self.contenu, height: 150)
            }
        }
    }
}

/// Un texte de la carte, avec l'apostrophe typographique : l'image est faite pour être publiée.
private func lettres(_ texte: String) -> Text {
    Text(verbatim: texte.replacingOccurrences(of: "'", with: "’"))
}

/// Une case : cochée d'un trait quand l'objectif est obtenu, vide sinon.
private struct Coche: Shape {
    let faite: Bool

    func path(in r: CGRect) -> Path {
        var p = Path()
        if faite {
            p.move(to: CGPoint(x: r.minX + 0.08 * r.width, y: r.minY + 0.55 * r.height))
            p.addLine(to: CGPoint(x: r.minX + 0.38 * r.width, y: r.maxY - 0.10 * r.height))
            p.addLine(to: CGPoint(x: r.maxX - 0.04 * r.width, y: r.minY + 0.12 * r.height))
        } else {
            p.addRect(r.insetBy(dx: 2.5, dy: 2.5))
        }
        return p
    }
}

/// Le trait horizontal des points de conduite.
private struct Conduite: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.midY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
        return p
    }
}

/// Le repère d'un moment : plein pour un signe d'intérêt, creux pour une objection. La forme fait la différence,
/// pas la couleur.
private struct Repere: View {
    let plein: Bool
    let accent: Color
    let papier: Color

    var body: some View {
        ZStack {
            Circle().fill(plein ? accent : papier)
            Circle().strokeBorder(accent, lineWidth: 3.5)
        }
    }
}

/// La courbe de l'humeur : le temps de gauche à droite, trois bandes de bas en haut (froid, tiède, chaud).
private struct TraceHumeur: View {
    let courbe: Carte.Courbe
    let encre: Color
    let second: Color
    let filet: Color
    let accent: Color
    let papier: Color

    /// La place des noms de bande, à gauche du tracé, et celle des heures, dessous.
    private let gouttiere: CGFloat = 84
    private let pied: CGFloat = 36

    var body: some View {
        GeometryReader { geo in
            let cadre = CGRect(x: gouttiere, y: 8, width: geo.size.width - gouttiere - 10, height: geo.size.height - pied - 8)
            let place = { (x: Double, y: Double) in CGPoint(x: cadre.minX + cadre.width * x, y: cadre.maxY - cadre.height * y) }
            ZStack(alignment: .topLeading) {
                // Les deux seuils, en pointillé : au-dessus du plus haut l'échange est chaud, sous le plus bas il est froid.
                Path { p in
                    for seuil in [Carte.seuils.froid, Carte.seuils.chaud] {
                        p.move(to: place(0, seuil))
                        p.addLine(to: place(1, seuil))
                    }
                }
                .stroke(filet, style: StrokeStyle(lineWidth: 1.5, dash: [5, 6]))
                // L'axe du temps, et un petit trait à chaque heure écrite.
                Path { p in
                    p.move(to: place(0, 0))
                    p.addLine(to: place(1, 0))
                    for g in courbe.graduations {
                        p.move(to: place(g.x, 0))
                        p.addLine(to: CGPoint(x: place(g.x, 0).x, y: cadre.maxY + 7))
                    }
                }
                .stroke(encre, style: StrokeStyle(lineWidth: 2, lineCap: .square))

                bande("chaud", milieu: (1 + Carte.seuils.chaud) / 2, cadre: cadre)
                bande("tiède", milieu: (Carte.seuils.froid + Carte.seuils.chaud) / 2, cadre: cadre)
                bande("froid", milieu: Carte.seuils.froid / 2, cadre: cadre)

                // Du repère jusqu'à l'axe : on lit l'heure du moment sans chercher.
                Path { p in
                    for m in courbe.moments {
                        p.move(to: place(m.x, m.y))
                        p.addLine(to: place(m.x, 0))
                    }
                }
                .stroke(accent.opacity(0.45), style: StrokeStyle(lineWidth: 1.5))

                Path { p in
                    guard let premier = courbe.points.first else { return }
                    p.move(to: place(premier.x, premier.y))
                    for point in courbe.points.dropFirst() { p.addLine(to: place(point.x, point.y)) }
                }
                .stroke(accent, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))

                ForEach(courbe.moments) { m in
                    Repere(plein: !m.objection, accent: accent, papier: papier)
                        .frame(width: 21, height: 21)
                        .position(place(m.x, m.y))
                }

                ForEach(Array(courbe.graduations.enumerated()), id: \.offset) { rang, g in
                    // La première heure s'aligne à gauche de l'axe, la dernière à droite, les autres se centrent.
                    let dernier = rang == courbe.graduations.count - 1
                    lettres(g.texte)
                        .font(.system(size: 22))
                        .monospacedDigit()
                        .foregroundStyle(second)
                        .fixedSize()
                        .frame(width: 100, alignment: rang == 0 ? .leading : dernier ? .trailing : .center)
                        .position(x: place(g.x, 0).x + (rang == 0 ? 50 : dernier ? -50 : 0), y: cadre.maxY + 24)
                }
            }
        }
    }

    private func bande(_ nom: String, milieu: Double, cadre: CGRect) -> some View {
        lettres(nom)
            .font(.system(size: 22))
            .foregroundStyle(second)
            .fixedSize()
            .frame(width: gouttiere - 16, alignment: .leading)
            .position(x: (gouttiere - 16) / 2, y: cadre.maxY - cadre.height * milieu)
    }
}
