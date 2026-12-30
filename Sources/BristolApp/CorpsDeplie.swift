import BristolCoeur
import SwiftUI

/// Ce que la casquette demande à l'app quand on presse une de ses touches.
@MainActor
struct ActionsCasquette {
    var toucher: @MainActor (Depliee.Touche) -> Void
    /// Coche ou décoche l'objectif de ce rang.
    var basculer: @MainActor (Int) -> Void
    /// Un clic sur la bulle : il accepte le suivi proposé, s'il y en a un.
    var accepter: @MainActor () -> Void = {}
}

/// Le corps de la casquette dépliée, sous la bulle du personnage.
/// En haut les objectifs, côte à côte, chacun avec ce qui le prouve ; dessous le fil de l'appel sur toute la largeur ;
/// puis ce que l'app a compté, et les touches. Rien ici ne bouge tout seul : la hauteur est fixe.
struct CorpsDeplie: View {
    let depliee: Depliee
    /// L'appel est terminé : les objectifs ne se cochent plus.
    let fini: Bool
    var actions: ActionsCasquette?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ListeObjectifs(objectifs: depliee.objectifs, fini: fini, actions: actions)
                .frame(height: Mesure.jalons, alignment: .top)
            Fil(depliee: depliee)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            VStack(alignment: .leading, spacing: 4) {
                Rangee(nom: "Humeur", texte: depliee.humeurTexte, jauge: depliee.humeur)
                Rangee(nom: "Toi", texte: depliee.toiTexte)
                if let conseiller = depliee.conseiller { Rangee(nom: "Notes", texte: conseiller) }
            }
            Touches(depliee: depliee, actions: actions)
        }
        .padding(.horizontal, Mesure.marge + 4)
        .padding(.top, 6)
        .padding(.bottom, 16)
    }
}

/// Une rangée fixe sous le fil : un nom, puis ce que l'app a compté. Une ligne, jamais deux.
private struct Rangee: View {
    let nom: String
    let texte: String
    var jauge: PointHumeur.Etat?

    var body: some View {
        HStack(spacing: 8) {
            Text(verbatim: nom)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Encre.second)
                .frame(width: 46, alignment: .leading)
            if let jauge { Jauge(etat: jauge) }
            Text(verbatim: texte)
                .font(.system(size: 11.5))
                .monospacedDigit()
                .foregroundStyle(Encre.texte)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .frame(height: Mesure.rangee)
        .accessibilityElement(children: .combine)
    }
}

/// Le fil : les dernières phrases et les notes passées, la plus récente en bas.
private struct Fil: View {
    let depliee: Depliee

    var body: some View {
        // Le fil pend du haut et ne coupe jamais une ligne en deux : s'il ne tient pas en entier, il lâche ses
        // entrées les plus anciennes une à une, jusqu'à tenir. Le plus récent se lit toujours.
        ViewThatFits(in: .vertical) {
            lignes(sans: 0)
            lignes(sans: 1)
            lignes(sans: 2)
            lignes(sans: 3)
            lignes(sans: 4)
            // Dernier recours (une seule entrée plus haute que la place) : on garde le bas.
            Color.clear
                .overlay(alignment: .bottomLeading) { lignes(sans: 5).fixedSize(horizontal: false, vertical: true) }
                .clipped()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Le fil sans ses `n` entrées les plus anciennes (il en reste toujours au moins une).
    private func lignes(sans n: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let vide = depliee.vide {
                Text(verbatim: vide)
                    .font(.system(size: 12))
                    .foregroundStyle(Encre.eteint)
            }
            ForEach(depliee.fil.suffix(max(1, depliee.fil.count - n))) { entree in
                LigneDeFil(entree: entree)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Une ligne du fil : l'instant, puis qui parle et ce qui a été dit, ou la note avec son repère.
private struct LigneDeFil: View {
    let entree: Depliee.Entree

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: entree.quand)
                .font(.system(size: 10.5))
                .monospacedDigit()
                .foregroundStyle(Encre.eteint)
                .frame(width: 30, alignment: .trailing)
            contenu
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var contenu: some View {
        switch entree.auteur {
        case .toi, .eux:
            Text(phrase)
                .lineSpacing(1)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        case .note(let forme):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Repere(forme: forme)
                    .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                Text(verbatim: entree.texte)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Marque.encre(forme))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Le nom en gras, la phrase à la suite. Les mots de l'autre sont clairs : c'est eux qu'on vient relire.
    private var phrase: AttributedString {
        let encre = entree.auteur == .eux ? Encre.texte : Encre.second
        var nom = AttributedString(entree.nom + "  ")
        nom.swiftUI.font = Font.system(size: 12, weight: .semibold)
        nom.swiftUI.foregroundColor = encre
        var texte = AttributedString(entree.texte)
        texte.swiftUI.font = Font.system(size: 12, weight: .regular)
        texte.swiftUI.foregroundColor = encre
        return nom + texte
    }
}

/// Le repère d'une note passée, en petit : le même signe que dans la bulle.
private struct Repere: View {
    let forme: Affiche.Forme

    var body: some View {
        switch forme {
        case .objection, .interet, .voix:
            RepereDeReleve(forme: forme, encre: Encre.second, taille: 6)
        default:
            Marque(forme: forme, taille: 11)
        }
    }
}

/// Les objectifs côte à côte, comme les jalons de l'appel : un trait clair au-dessus de celui qui est obtenu, avec la
/// phrase qui le prouve ; un trait sourd et le nom en gras pour celui qui reste. Un clic coche ou décoche, comme ⌃⌥1, 2, 3.
private struct ListeObjectifs: View {
    let objectifs: [Depliee.Detail]
    let fini: Bool
    var actions: ActionsCasquette?
    /// Un double-clic sur un objectif ne le coche pas pour le décocher aussitôt.
    @State private var garde = GardeDePression(ecart: Mesure.doubleClic)

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if objectifs.isEmpty {
                Text(verbatim: "Appel sans fiche : pas d'objectifs à suivre.")
                    .font(.system(size: 12))
                    .foregroundStyle(Encre.eteint)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(Array(objectifs.enumerated()), id: \.element.id) { rang, objectif in
                Button {
                    if garde.accepte("objectif.\(rang)", a: ProcessInfo.processInfo.systemUptime) { actions?.basculer(rang) }
                } label: {
                    LigneObjectif(objectif: objectif)
                }
                .buttonStyle(StyleDeLigne())
                .disabled(fini)
                .accessibilityLabel(Text(verbatim: objectif.texte))
                .accessibilityValue(Text(verbatim: objectif.atteint ? "obtenu. " + objectif.preuve : "à obtenir"))
                .zone("objectif.\(rang)")
            }
        }
    }
}

private struct LigneObjectif: View {
    let objectif: Depliee.Detail

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Capsule(style: .continuous)
                .fill(objectif.atteint ? Encre.texte : Encre.texte.opacity(0.2))
                .frame(height: 3)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Coche(faite: objectif.atteint)
                    .frame(width: 10, height: 10)
                    .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 0.5 }
                Text(verbatim: objectif.texte)
                    .font(.system(size: 12.5, weight: objectif.atteint ? .regular : .semibold))
                    .foregroundStyle(objectif.atteint ? Encre.second : Encre.texte)
                    .lineLimit(1)
            }
            Text(verbatim: objectif.preuve.isEmpty ? "à obtenir" : objectif.quand + " · " + objectif.preuve)
                .font(.system(size: 10.5))
                .foregroundStyle(Encre.eteint)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
    }
}

/// La case d'un objectif : vide tant qu'il reste à obtenir, cochée d'un trait une fois obtenu.
private struct Coche: View {
    let faite: Bool

    var body: some View {
        ZStack {
            Circle()
                .stroke(faite ? Encre.eteint : Encre.texte, lineWidth: 1.2)
            if faite {
                TraitDeCoche()
                    .stroke(Encre.second, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                    .padding(2.6)
            }
        }
    }
}

struct TraitDeCoche: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.midY + r.height * 0.05))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.38, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        return p
    }
}

/// La rangée de touches. « Terminer » demande une seconde pression : on ne met pas fin à un appel par un clic de travers.
private struct Touches: View {
    let depliee: Depliee
    var actions: ActionsCasquette?
    /// Un double-clic ne presse pas deux fois : « Terminer » puis « Confirmer », « Pause » puis « Reprendre ».
    @State private var garde = GardeDePression(ecart: Mesure.doubleClic)
    /// « Terminer » a été pressée une fois : la touche attend la confirmation.
    @State private var finArmee = false
    @State private var armement = 0
    /// « Une note » vient d'être pressée : la touche le dit deux secondes.
    @State private var accusee: Depliee.Touche?
    @State private var rangDAccuse = 0

    var body: some View {
        HStack(spacing: 6) {
            // Une plaque par place : quand « Pause » devient « Reprendre », c'est la même plaque qui change de mot.
            ForEach(rangees, id: \.place) { touche in
                if touche == .terminer { Spacer(minLength: 6) }
                let armee = touche == .terminer && finArmee
                let mot = motAffiche(touche, armee: armee)
                let eteinte = depliee.eteintes.contains(touche)
                Button {
                    presser(touche)
                } label: {
                    // La plaque a la largeur du plus long des mots qu'elle peut porter : rien ne glisse sous la souris.
                    ZStack {
                        ForEach(touche.gabarit, id: \.self) { Text(verbatim: $0).hidden() }
                        Text(verbatim: mot)
                    }
                }
                .buttonStyle(StyleDeTouche(forte: armee))
                .disabled(eteinte)
                .opacity(eteinte ? 0.4 : 1)
                .accessibilityLabel(Text(verbatim: mot))
                .accessibilityHint(Text(verbatim: touche.aide))
                .zone("touche." + touche.rawValue)
            }
            if let attente = depliee.attente {
                Text(verbatim: attente)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Encre.second)
                    .lineLimit(1)
                    .padding(.leading, 6)
            }
            if !depliee.touches.contains(.terminer) { Spacer(minLength: 0) }
        }
        .frame(height: Mesure.touche)
    }

    /// Les touches dans l'ordre où elles se posent : « Terminer » en dernier, seule au bout de la rangée, loin des
    /// autres. On ne met pas fin à un appel en visant « Pause ».
    private var rangees: [Depliee.Touche] {
        depliee.touches.filter { $0 != .terminer } + depliee.touches.filter { $0 == .terminer }
    }

    /// Le mot écrit sur la plaque à cet instant.
    private func motAffiche(_ touche: Depliee.Touche, armee: Bool) -> String {
        if armee, let confirmation = touche.confirmation { return confirmation }
        if accusee == touche, let recu = touche.accuse { return recu }
        return touche.libelle
    }

    private func presser(_ touche: Depliee.Touche) {
        guard garde.accepte(touche.place, a: ProcessInfo.processInfo.systemUptime) else { return }
        guard touche == .terminer, !finArmee else {
            finArmee = false
            actions?.toucher(touche)
            accuser(touche)
            return
        }
        finArmee = true
        armement += 1
        let mien = armement
        Task { @MainActor in
            // Sans confirmation au bout de quatre secondes, la touche redevient « Terminer ».
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if armement == mien { finArmee = false }
        }
    }

    /// Montre deux secondes que la pression a été prise, pour une touche dont l'effet ne se voit pas tout de suite.
    private func accuser(_ touche: Depliee.Touche) {
        guard touche.accuse != nil else { return }
        accusee = touche
        rangDAccuse += 1
        let mien = rangDAccuse
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if rangDAccuse == mien { accusee = nil }
        }
    }
}

/// Une touche : une pastille à peine claire sur le noir, sans bord. Pressée, elle s'éclaire.
private struct StyleDeTouche: ButtonStyle {
    /// La touche attend une confirmation : elle prend le jaune du carton.
    var forte = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(forte ? Encre.noir : Encre.texte)
            .lineLimit(1)
            .fixedSize()
            // Neuf points de chaque côté : cinq touches tiennent encore sous une encoche étroite.
            .padding(.horizontal, 11)
            .frame(height: Mesure.touche)
            .background(forte ? Encre.carton.opacity(configuration.isPressed ? 0.8 : 1) : Encre.texte.opacity(configuration.isPressed ? 0.26 : 0.12))
            .clipShape(Capsule(style: .continuous))
            .contentShape(Rectangle())
    }
}

/// Une ligne qu'on peut presser (un objectif) : elle pâlit sous le clic.
private struct StyleDeLigne: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.55 : 1)
    }
}
