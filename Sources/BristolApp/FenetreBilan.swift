import BristolCoeur
import AppKit
import Combine
import AVFoundation
import Charts
import SwiftUI

/// Le bilan de fin d'appel, dans une vraie fenêtre de l'app.
///
/// Deux retours d'Antonin, le 28/12/2026. Sur la carte dessinée : « le visuel fait trop IA et pas assez réel ».
/// Sur la fenêtre en listes grises qui l'a remplacée : « interface fait vieux, plus stylé dynamique, mouvement,
/// transition ». Le bilan est donc une interface d'app, pas une affiche ni un panneau de réglages : un grand bloc
/// en tête pour ce qui compte (la note, la durée, les objectifs), le détail dessous en graphiques, et tout arrive en
/// séquence, une fois, en moins de trois secondes. Aucun décor : le personnage reste dans l'encoche.
///
/// Rien ici n'est animé par SwiftUI : chaque élément calcule où il en est à partir d'une seule horloge
/// (`Deroule.t`). On peut ainsi figer le bilan à n'importe quel instant, le filmer image par image, et le montrer
/// d'un bloc quand « Réduire les animations » est coché.
/// Fait réentendre un passage de l'appel depuis le bilan : les deux pistes gardées dans son dossier, jouées
/// ensemble, à partir de trois secondes avant l'instant demandé. Tout reste sur le Mac.
@MainActor
final class Reecoute: ObservableObject {
    /// L'instant en cours d'écoute, écrit « 2:18 ». `nil` : rien ne joue.
    @Published private(set) var enCours: String?
    let disponible: Bool
    private let fichiers: [URL]
    private var lecteurs: [AVAudioPlayer] = []
    private var veille: Timer?

    init(dossier: URL?) {
        var trouves: [URL] = []
        if let dossier {
            for nom in Enregistrement.pistes.values.sorted() {
                // Compressée si l'appel est fini depuis quelques secondes, sinon la piste encore brute.
                for ext in ["m4a", "wav"] {
                    let url = dossier.appendingPathComponent("\(nom).\(ext)")
                    if FileManager.default.fileExists(atPath: url.path) { trouves.append(url); break }
                }
            }
        }
        fichiers = trouves
        disponible = !trouves.isEmpty
    }

    /// « 2:21 » ou « 1:02:21 » en secondes.
    static func secondes(_ quand: String) -> Double? {
        let parts = quand.split(separator: ":").map { Double($0) }
        guard !parts.isEmpty, parts.count <= 3, !parts.contains(where: { $0 == nil }) else { return nil }
        return parts.compactMap { $0 }.reduce(0) { $0 * 60 + $1 }
    }

    func jouer(_ quand: String) {
        guard let t = Self.secondes(quand) else { return }
        if enCours == quand { arreter(); return }
        arreter()
        let depart = Enregistrement.reprise(a: t)
        // Les fichiers sont relus à chaque écoute : la piste brute a pu devenir un fichier compressé entre-temps.
        let actuels = fichiers.map { url -> URL in
            let m4a = url.deletingPathExtension().appendingPathExtension("m4a")
            return FileManager.default.fileExists(atPath: m4a.path) ? m4a : url
        }
        lecteurs = actuels.compactMap { try? AVAudioPlayer(contentsOf: $0) }.filter { $0.duration > depart }
        guard let premier = lecteurs.first else { return }
        let top = premier.deviceCurrentTime + 0.05
        for lecteur in lecteurs {
            lecteur.currentTime = depart
            lecteur.play(atTime: top)
        }
        enCours = quand
        // Vingt secondes suffisent pour réentendre un passage ; un second clic arrête avant.
        veille = Timer.scheduledTimer(withTimeInterval: 20, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in self?.arreter() }
        }
    }

    /// Où en est chaque piste, en secondes, et si elle joue : pour le contrôle `bristol reecoute-essai`.
    var positions: [(fichier: String, a: Double, joue: Bool)] {
        lecteurs.map { ($0.url?.lastPathComponent ?? "?", $0.currentTime, $0.isPlaying) }
    }

    func arreter() {
        veille?.invalidate()
        veille = nil
        for lecteur in lecteurs { lecteur.stop() }
        lecteurs = []
        enCours = nil
    }
}

@MainActor
final class Deroule: ObservableObject {
    /// Les secondes écoulées depuis l'ouverture. `fin` et au-delà : tout est en place.
    @Published var t: Double
    /// La fenêtre sort d'abord de l'encoche (voir `FenetreBilan.poser`) ; les blocs se déroulent quand elle se pose.
    static let avant = 0.4
    static let fin = 2.4 + avant
    private var minuterie: Timer?

    /// Figé : c'est un film ou une image qui fait avancer le temps, pas l'horloge.
    private let fige: Bool

    init(fige: Double? = nil) {
        t = fige ?? 0
        self.fige = fige != nil
    }

    /// Lance le déroulé une seule fois. Revenir sur la fenêtre ne rejoue rien.
    func jouer() {
        guard !fige, minuterie == nil, t < Self.fin else { return }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { t = Self.fin; return }
        let debut = Date().addingTimeInterval(-t)
        minuterie = Timer.scheduledTimer(withTimeInterval: 1.0 / 120, repeats: true) { [weak self] minuterie in
            Task { @MainActor [weak self] in
                guard let self else { minuterie.invalidate(); return }
                self.t = min(Self.fin, Date().timeIntervalSince(debut))
                if self.t >= Self.fin { minuterie.invalidate() }
            }
        }
    }

    /// De 0 à 1 entre `debut` et `debut + duree`, avec un départ vif et une arrivée douce.
    func part(_ debut: Double, _ duree: Double) -> Double {
        let x = min(1, max(0, (t - Self.avant - debut) / max(0.001, duree)))
        return 1 - pow(1 - x, 3)
    }
}

struct VueBilan: View {
    /// Elle change quand un objectif est corrigé après coup : le bilan est refait et relu sur place.
    @State var carte: Carte
    /// Le dossier de l'appel, quand le bilan vient d'un appel écrit : sa transcription s'ouvre d'un clic.
    var dossier: URL?
    @ObservedObject var deroule: Deroule
    @ObservedObject var reecoute: Reecoute

    private var transcription: URL? {
        guard let url = dossier?.appendingPathComponent("transcript.md"), FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Une cascade courte : la tête, les trois blocs l'un après l'autre, puis l'écran et la courbe.
            tete.modifier(Entree(vu: deroule.part(0, 0.4)))
            // Trois blocs de même hauteur : ce que l'appel a donné, puis la façon de parler.
            HStack(alignment: .top, spacing: 14) {
                if !carte.objectifs.isEmpty { objectifs.modifier(Entree(vu: deroule.part(0.22, 0.4))) }
                parole.modifier(Entree(vu: deroule.part(0.3, 0.4)))
                if !carte.ticsTotal.isEmpty || !carte.tics.isEmpty { tics.modifier(Entree(vu: deroule.part(0.38, 0.4))) }
            }
            .fixedSize(horizontal: false, vertical: true)
            ecrans.modifier(Entree(vu: deroule.part(0.46, 0.4)))
            humeur.modifier(Entree(vu: deroule.part(0.54, 0.4)))
        }
        .padding(.horizontal, 24)
        .padding(.top, 36)
        .padding(.bottom, 20)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { deroule.jouer() }
    }

    // MARK: La tête : ce qui compte, en grand

    /// Sous le titre : la date, précédée du type d'appel quand le titre est celui de la fiche.
    private var sousTitre: String {
        [carte.titre.isEmpty ? "" : carte.type, carte.date].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var tete: some View {
        HStack(alignment: .center, spacing: 28) {
            jauge
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    // Le titre de la fiche quand il y en a une : c'est le nom qu'Antonin a donné à cet appel.
                    Text(carte.titre.isEmpty ? carte.type : carte.titre)
                        .font(.system(size: 26, weight: .semibold))
                        .lineLimit(2).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true)
                    if !sousTitre.isEmpty { Text(sousTitre).font(.title3).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8) }
                }
                HStack(spacing: 10) {
                    chiffre("Durée", carte.duree)
                    if !carte.objectifs.isEmpty { chiffre("Objectifs", carte.objectifsObtenus) }
                    if carte.uneSeuleVoix == true {
                        chiffre("Parole", "une seule voix")
                    } else if let part = carte.partToi {
                        chiffre("Ta parole", "\(Int((part * 100).rounded())) %")
                    }
                }
                raisons
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.quaternary.opacity(0.55)))
    }

    /// La note : un anneau qui se remplit pendant que le chiffre monte.
    private var jauge: some View {
        let note = carte.note.flatMap { Int($0) }
        let avance = deroule.part(0.1, 0.9)
        let teinte: Color = carte.ton == .bas ? .orange : carte.ton == .sans ? .secondary : .green
        return ZStack {
            Circle().stroke(.quaternary, lineWidth: 12)
            if let note {
                Circle()
                    .trim(from: 0, to: Double(note) / 10 * avance)
                    .stroke(teinte, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: -4) {
                    Text("\(Int((Double(note) * avance).rounded()))")
                        .font(.system(size: 66, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("sur 10").font(.title3.weight(.medium)).foregroundStyle(.secondary)
                }
            } else {
                Text("Pas de note").font(.title3.weight(.medium)).foregroundStyle(.secondary)
            }
        }
        .frame(width: 150, height: 150)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(note.map { "Note de l'appel : \($0) sur 10" } ?? "Pas de note pour cet appel")
    }

    private func chiffre(_ nom: String, _ valeur: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(nom).font(.callout).foregroundStyle(.secondary)
            Text(valeur).font(.system(size: 19, weight: .semibold)).monospacedDigit()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(.background.opacity(0.6)))
    }

    /// Ce qui a fait la note, une raison après l'autre.
    @ViewBuilder private var raisons: some View {
        if carte.note == nil {
            Text(carte.sansNote ?? "Pas de note pour cet appel.").foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(carte.raisons.enumerated()), id: \.offset) { rang, raison in
                    let vue = deroule.part(0.4 + 0.12 * Double(rang), 0.35)
                    HStack(alignment: .firstTextBaseline, spacing: 9) {
                        Text(raison.signe)
                            .font(.callout.weight(.semibold)).monospacedDigit()
                            .foregroundStyle(raison.signe.hasPrefix("+") ? Color.green : Color.orange)
                            .frame(width: 30, alignment: .trailing)
                        Text(raison.texte).font(.body)
                    }
                    .opacity(vue)
                    .offset(x: (1 - vue) * -10)
                }
            }
        }
    }

    // MARK: Les objectifs, cochés dans l'ordre où ils l'ont été

    /// Le bouton qui fait réentendre un instant. Absent quand le son de l'appel n'a pas été gardé.
    /// Corriger après coup : cocher un objectif que l'appel a bien obtenu, ou revenir sur cette coche. Le bilan est
    /// refait depuis le journal de l'appel, qui n'est pas modifié.
    private func corriger(_ objectif: Carte.Objectif) {
        guard let dossier, !objectif.obtenu || objectif.apresCoup,
              (try? Corrections.corriger(dossier, Correction(id: objectif.id), retirer: objectif.apresCoup)) != nil,
              let relue = try? Carte(dossier: dossier)
        else { return }
        _ = Images.carte(relue, dans: dossier)
        withAnimation(Mouvement.ressort) { carte = relue }
    }

    @ViewBuilder private func ecouter(_ quand: String) -> some View {
        if reecoute.disponible, Reecoute.secondes(quand) != nil {
            let joue = reecoute.enCours == quand
            Button {
                reecoute.jouer(quand)
            } label: {
                Image(systemName: joue ? "stop.circle.fill" : "play.circle")
                    .font(.system(size: 17))
                    .foregroundStyle(joue ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.plain)
            .help(joue ? "Arrêter" : "Réentendre ce moment (\(quand))")
            .accessibilityLabel(joue ? "Arrêter l'écoute" : "Réentendre ce moment, \(quand)")
        }
    }

    /// Les captures de la fenêtre de visio gardées pendant l'appel, relues dans son dossier.
    private var captures: [Captures.Capture] {
        guard let url = dossier?.appendingPathComponent(Captures.fichier), let data = try? Data(contentsOf: url) else { return [] }
        return ((try? JSONDecoder().decode([Captures.Capture].self, from: data)) ?? []).sorted { $0.t < $1.t }
    }

    /// La bande des instants photographiés : un clic ouvre l'image, le bouton fait réentendre ce moment.
    @ViewBuilder private var ecrans: some View {
        let liste = captures
        if !liste.isEmpty, let dossier {
            bloc("Écran", liste.count == 1 ? "1 capture" : "\(liste.count) captures") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(liste) { capture in
                            let url = dossier.appendingPathComponent(capture.fichier)
                            VStack(alignment: .leading, spacing: 5) {
                                Button {
                                    NSWorkspace.shared.open(url)
                                } label: {
                                    Group {
                                        if let image = NSImage(contentsOf: url) {
                                            Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                                        } else {
                                            Rectangle().fill(.quaternary)
                                        }
                                    }
                                    .frame(width: 176, height: 100)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.quaternary) }
                                }
                                .buttonStyle(.plain)
                                .help("Ouvrir la capture (\(capture.raison.texte))")
                                HStack(spacing: 6) {
                                    Text(Texte.duree(capture.t)).font(.callout.weight(.medium)).monospacedDigit()
                                    Spacer(minLength: 0)
                                    ecouter(Texte.duree(capture.t))
                                }
                                .frame(width: 176)
                            }
                        }
                    }
                }
            }
        }
    }

    /// Un clic sur la courbe : le moment marqué le plus proche s'il y en a un sous le pointeur, sinon l'instant
    /// de l'appel à cet endroit, retrouvé d'après les graduations (« 2:03 » à tant de la largeur).
    private func ecouterLaCourbe(_ courbe: Carte.Courbe, a x: Double) {
        if let moment = courbe.moments.min(by: { abs($0.x - x) < abs($1.x - x) }), abs(moment.x - x) < 0.025 {
            reecoute.jouer(moment.quand)
            return
        }
        guard let duree = duree(courbe) else { return }
        reecoute.jouer(Texte.duree(max(0, min(1, x)) * duree))
    }

    /// La durée que couvre la courbe, retrouvée d'après ses graduations (« 2:03 » à 52 % de la largeur).
    private func duree(_ courbe: Carte.Courbe) -> Double? {
        courbe.graduations.compactMap { g -> Double? in
            guard g.x > 0.05, let t = Reecoute.secondes(g.texte) else { return nil }
            return t / g.x
        }.last
    }

    /// Où se trouve, sur la courbe, le passage en cours d'écoute (de 0 à 1).
    private func ecoute(_ courbe: Carte.Courbe) -> Double? {
        guard let quand = reecoute.enCours, let t = Reecoute.secondes(quand), let duree = duree(courbe), duree > 0 else { return nil }
        return min(1, max(0, t / duree))
    }

    private var objectifs: some View {
        bloc("Objectifs", carte.objectifsObtenus) {
            VStack(spacing: 0) {
                ForEach(Array(carte.objectifs.enumerated()), id: \.element.id) { rang, objectif in
                    let coche = objectif.obtenu ? deroule.part(0.42 + 0.07 * Double(rang), 0.26) : 0
                    HStack(spacing: 10) {
                        Pastille(objectif: objectif, coche: coche, corriger: dossier == nil ? nil : {
                            EssaiDuBilan.recu("bilan.objectif.\(rang)")
                            corriger(objectif)
                        })
                        .ancre(!objectif.obtenu || objectif.apresCoup ? "bilan.objectif.\(rang)" : "bilan.objectif-fixe.\(rang)")
                        Text(objectif.texte).font(.body.weight(.medium))
                        Spacer()
                        Text(objectif.quand).monospacedDigit().foregroundStyle(.secondary).opacity(objectif.obtenu ? coche : 1)
                        if objectif.obtenu { ecouter(objectif.quand).opacity(coche) }
                    }
                    .padding(.vertical, 8)
                    if rang < carte.objectifs.count - 1 { Divider() }
                }
            }
        }
    }

    // MARK: La parole et les tics, en graphiques

    private var parole: some View {
        bloc("Parole", nil) {
            if carte.uneSeuleVoix == true {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Une seule voix entendue").font(.title3.weight(.semibold))
                    Text("Bristol n'a entendu qu'un côté : il n'y a pas de partage de la parole à juger. C'est normal pour un essai seul ; pendant un vrai appel, vérifie le son du Mac.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack(alignment: .top) {
                        legende("Toi", carte.toi, Color.accentColor)
                        Spacer()
                        legende("L'autre", carte.autre, Color.secondary)
                    }
                    if !carte.debit.isEmpty { ligne("Débit", carte.debit) }
                }
            } else if let part = carte.partToi {
                let p = min(max(part, 0), 1), avance = deroule.part(0.5, 0.8)
                VStack(alignment: .leading, spacing: 12) {
                    GeometryReader { place in
                        HStack(spacing: 3) {
                            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.accentColor)
                                .frame(width: max(0, (place.size.width - 3) * p * avance))
                            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.tertiary)
                        }
                    }
                    .frame(height: 22)
                    .accessibilityLabel("Ta part de parole")
                    HStack(alignment: .top) {
                        legende("Toi", carte.toi, Color.accentColor)
                        Spacer()
                        legende("L'autre", carte.autre, Color.secondary)
                    }
                    if !carte.monologue.isEmpty { ligne("Plus long monologue", carte.monologue) }
                    if !carte.debit.isEmpty { ligne("Débit", carte.debit) }
                }
            } else {
                Text("Rien n'a été transcrit.").foregroundStyle(.secondary)
            }
        }
    }

    private func legende(_ nom: String, _ valeur: String, _ teinte: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Circle().fill(teinte).frame(width: 8, height: 8)
            // « 67 % · 2 min 13 s » : la part en clair, la durée dessous, pour ne jamais couper la ligne.
            let morceaux = valeur.components(separatedBy: " · ")
            VStack(alignment: .leading, spacing: 1) {
                Text(nom).font(.callout).foregroundStyle(.secondary)
                Text(morceaux.first ?? valeur).font(.body.weight(.semibold)).monospacedDigit()
                if morceaux.count > 1 {
                    Text(morceaux.dropFirst().joined(separator: " · ")).font(.callout).foregroundStyle(.secondary).monospacedDigit()
                }
            }
        }
    }

    private func ligne(_ nom: String, _ valeur: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(nom).font(.callout).foregroundStyle(.secondary)
            Text(valeur).font(.body)
        }
    }

    private var tics: some View {
        bloc("Tics de langage", nil) {
            if carte.tics.isEmpty {
                Text(carte.ticsTotal).foregroundStyle(.secondary)
            } else {
                let avance = deroule.part(0.6, 0.8)
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(carte.tics) { tic in
                        HStack(spacing: 10) {
                            Text("« \(tic.mot) »").font(.body).frame(width: 84, alignment: .leading)
                            GeometryReader { place in
                                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.orange.opacity(0.85))
                                    .frame(width: max(6, place.size.width * tic.part * avance))
                            }
                            .frame(height: 14)
                            Text("\(tic.nombre)").font(.body.weight(.medium)).monospacedDigit().frame(width: 24, alignment: .trailing)
                        }
                    }
                    if let autres = carte.ticsAutres { Text(autres).font(.callout).foregroundStyle(.secondary) }
                    Text(carte.ticsTotal).font(.callout).foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: L'humeur : la courbe se trace, ses moments arrivent à leur minute

    private var humeur: some View {
        bloc("Humeur de l'échange", nil) {
            VStack(alignment: .leading, spacing: 12) {
                switch carte.humeur {
                case .courbe(let courbe):
                    let trace = deroule.part(0.75, 1.3)
                    GraphiqueHumeur(courbe: courbe, trace: trace, joue: ecoute(courbe), surClic: reecoute.disponible ? { x in ecouterLaCourbe(courbe, a: x) } : nil)
                        .help(reecoute.disponible ? "Clique sur un point ou sur la courbe pour réentendre ce moment ; un second clic arrête" : "")
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 18), GridItem(.flexible())], alignment: .leading, spacing: 10) {
                        ForEach(courbe.moments) { moment in
                            let vu = min(1, max(0, (trace - moment.x) * 8 + 1))
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Circle().fill(moment.objection ? Color.orange : Color.green).frame(width: 8, height: 8)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("\(moment.nature) · \(moment.quand)").font(.body.weight(.medium)).monospacedDigit()
                                    Text(moment.texte).font(.callout).foregroundStyle(.secondary)
                                }
                                ecouter(moment.quand)
                            }
                            .opacity(trace >= moment.x ? vu : 0)
                        }
                    }
                    if !courbe.suite.isEmpty { Text(courbe.suite).font(.callout).foregroundStyle(.secondary) }
                case .coupee(let phrase), .vide(let phrase):
                    Text(phrase).foregroundStyle(.secondary)
                }
                HStack {
                    Text(carte.pied).font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    if let transcription {
                        Button("Ouvrir la transcription") {
                            // En essai, le clic est compté sans ouvrir une autre app sur l'écran d'Antonin.
                            if !EssaiDuBilan.recu("bilan.transcription") { NSWorkspace.shared.open(transcription) }
                        }
                        .ancre("bilan.transcription")
                    }
                }
            }
        }
    }

    private func bloc<Contenu: View>(_ titre: String, _ chiffre: String?, @ViewBuilder _ contenu: () -> Contenu) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(titre).font(.headline)
                Spacer()
                if let chiffre { Text(chiffre).font(.callout).foregroundStyle(.secondary).monospacedDigit() }
            }
            contenu()
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.quaternary.opacity(0.4)))
    }
}

/// L'entrée d'un bloc du bilan : il monte de quelques points en se précisant. Le même geste que dans l'encoche.
struct Entree: ViewModifier {
    let vu: Double

    func body(content: Content) -> some View {
        content
            .opacity(vu)
            .blur(radius: (1 - vu) * 8)
            .offset(y: (1 - vu) * 14)
    }
}

/// La courbe de l'humeur avec le graphique du système. `trace` (0 à 1) dit jusqu'où elle est dessinée : la ligne
/// avance de gauche à droite, et chaque moment apparaît quand elle l'atteint.
private struct GraphiqueHumeur: View {
    let courbe: Carte.Courbe
    let trace: Double
    /// Le passage en cours d'écoute, de 0 à 1 : un trait le marque sur la courbe.
    var joue: Double? = nil
    /// Appelé avec la position du clic, de 0 (début de l'appel) à 1 (fin). `nil` : la courbe ne se clique pas.
    var surClic: ((Double) -> Void)? = nil
    /// Où la souris est posée, de 0 à 1 : un repère la suit, et le point le plus proche grossit.
    @State private var survol: Double?

    /// Le moment que la souris désigne : un clic le rejouera, lui et pas un instant voisin.
    private var vise: Carte.Moment? {
        guard let survol, let proche = courbe.moments.min(by: { abs($0.x - survol) < abs($1.x - survol) }), abs(proche.x - survol) < 0.025
        else { return nil }
        return proche
    }

    var body: some View {
        dessin.chartOverlay { proxy in
            GeometryReader { geometrie in
                if let surClic {
                    Rectangle().fill(.clear).contentShape(Rectangle())
                        .onTapGesture { lieu in
                            guard let cadre = proxy.plotFrame.map({ geometrie[$0] }), cadre.width > 0 else { return }
                            surClic(Double((lieu.x - cadre.minX) / cadre.width))
                        }
                        .onContinuousHover { phase in
                            switch phase {
                            case .active(let lieu):
                                guard let cadre = proxy.plotFrame.map({ geometrie[$0] }), cadre.width > 0 else { return }
                                let x = Double((lieu.x - cadre.minX) / cadre.width)
                                survol = x >= 0 && x <= 1 ? x : nil
                            case .ended: survol = nil
                            }
                        }
                }
            }
        }
    }

    private var dessin: some View {
        Chart {
            RuleMark(y: .value("Seuil", Carte.seuils.froid))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                .foregroundStyle(.tertiary)
            RuleMark(y: .value("Seuil", Carte.seuils.chaud))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                .foregroundStyle(.tertiary)
            ForEach(Array(visibles.enumerated()), id: \.offset) { _, point in
                AreaMark(x: .value("Temps", point.x), y: .value("Humeur", point.y))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(LinearGradient(colors: [Color.accentColor.opacity(0.28), Color.accentColor.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Temps", point.x), y: .value("Humeur", point.y))
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }
            // Sous la souris : un repère fin, accroché au point quand elle en désigne un.
            if let x = repere {
                RuleMark(x: .value("Temps", x))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .foregroundStyle(.secondary.opacity(0.6))
            }
            // Le passage qu'on réentend.
            if let joue {
                RuleMark(x: .value("Temps", joue))
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                    .foregroundStyle(Color.accentColor)
            }
            ForEach(courbe.moments.filter { $0.x <= trace }) { moment in
                PointMark(x: .value("Temps", moment.x), y: .value("Humeur", moment.y))
                    .symbolSize(taille(moment))
                    .foregroundStyle(moment.objection ? Color.orange : Color.green)
            }
        }
        .chartXScale(domain: 0...1)
        .chartYScale(domain: 0...1)
        .chartXAxis {
            AxisMarks(values: courbe.graduations.map(\.x)) { valeur in
                AxisGridLine()
                AxisValueLabel {
                    if let x = valeur.as(Double.self), let g = courbe.graduations.first(where: { abs($0.x - x) < 0.0001 }) {
                        Text(g.texte).monospacedDigit()
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: [0.2, 0.5, 0.8]) { valeur in
                AxisValueLabel {
                    if let y = valeur.as(Double.self) {
                        Text(y < 0.4 ? "se ferme" : y > 0.62 ? "s'ouvre" : "neutre")
                    }
                }
            }
        }
        .frame(height: 128)
        .accessibilityLabel("Courbe de l'humeur de l'échange au fil de l'appel")
    }

    private var repere: Double? { surClic != nil && trace >= 1 ? (vise?.x ?? survol) : nil }

    private func taille(_ moment: Carte.Moment) -> CGFloat {
        let arrive: Double = min(1, max(0, (trace - moment.x) * 10))
        let base: Double = 40 + 70 * arrive
        return CGFloat(vise?.id == moment.id ? base * 1.7 : base)
    }

    /// Les points déjà tracés, plus celui où la ligne s'arrête à cet instant.
    private var visibles: [Carte.Point] {
        let points = courbe.points
        guard trace < 1, let premier = points.first else { return points }
        var vus = points.filter { $0.x <= trace }
        if vus.isEmpty { return [premier] }
        if let suivant = points.first(where: { $0.x > trace }), let dernier = vus.last, suivant.x > dernier.x {
            let k = (trace - dernier.x) / (suivant.x - dernier.x)
            vus.append(Carte.Point(x: trace, y: dernier.y + (suivant.y - dernier.y) * k))
        }
        return vus
    }
}

/// L'essai des boutons du bilan (`bristol demo --touches`) : où ils sont dans la fenêtre, et lesquels ont répondu.
/// Hors essai, rien n'est retenu.
@MainActor enum EssaiDuBilan {
    static var actif = false
    static var zones: [String: CGRect] = [:]
    static var recus: [String] = []

    /// Note le bouton pressé. Vrai en essai : l'action qui sortirait de l'app n'est alors pas faite.
    @discardableResult static func recu(_ nom: String) -> Bool {
        if actif { recus.append(nom) }
        return actif
    }
}

extension View {
    /// Dit à l'essai où est ce bouton, mesuré depuis le coin haut gauche du contenu de la fenêtre.
    func ancre(_ nom: String) -> some View {
        background(
            GeometryReader { geometrie in
                let cadre = geometrie.frame(in: .global)
                Color.clear
                    .onAppear { if EssaiDuBilan.actif { EssaiDuBilan.zones[nom] = cadre } }
                    .onChange(of: cadre) { _, nouveau in if EssaiDuBilan.actif { EssaiDuBilan.zones[nom] = nouveau } }
            })
    }
}

/// Ce qui arrive à la fenêtre du bilan, écrit dans le dossier de l'appel (`fenetres.jsonl`, une ligne par fait) :
/// montrée, masquée par macOS, revenue, fermée et par quoi. Le 29/12/2026, trois bilans de suite n'étaient plus à
/// l'écran quelques secondes après la fin, sans qu'on puisse dire si Antonin les avait fermés. Pas dans
/// `journal.jsonl` : ce journal-là se rejoue pour reprendre un appel, une ligne étrangère le rendrait illisible.
@MainActor final class TemoinDeFenetre: NSObject, NSWindowDelegate {
    static let fichier = "fenetres.jsonl"
    private let dossier: URL?
    private var cause = "programme"
    private var aLEcran: Bool?

    init(dossier: URL?) { self.dossier = dossier }

    func ecrire(_ quoi: String, _ fenetre: NSWindow?, cause: String? = nil) {
        guard let dossier else { return }
        var ligne: [String: Any] = ["quand": ISO8601DateFormatter().string(from: Date()), "quoi": quoi]
        if let cause { ligne["cause"] = cause }
        if let fenetre {
            ligne["aLEcran"] = fenetre.occlusionState.contains(.visible)
            ligne["niveau"] = fenetre.level.rawValue
            ligne["surLeBureauActif"] = fenetre.isOnActiveSpace
        }
        ligne["appAuPremierPlan"] = NSWorkspace.shared.frontmostApplication?.localizedName ?? "?"
        guard let donnees = try? JSONSerialization.data(withJSONObject: ligne, options: [.sortedKeys]),
              let texte = String(data: donnees, encoding: .utf8) else { return }
        let url = dossier.appendingPathComponent(Self.fichier)
        if let f = try? FileHandle(forWritingTo: url) {
            defer { try? f.close() }
            _ = try? f.seekToEnd()
            try? f.write(contentsOf: Data((texte + "\n").utf8))
        } else {
            try? (texte + "\n").write(to: url, atomically: true, encoding: .utf8)
        }
    }

    /// Le bouton rouge ou ⌘W : macOS demande d'abord à la fenêtre. Une fermeture par le programme ne passe pas ici.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        cause = NSApp.currentEvent?.type == .keyDown ? "touche (⌘W)" : "clic sur le bouton rouge"
        return true
    }

    func windowWillClose(_ notification: Notification) {
        ecrire("bilan fermé", notification.object as? NSWindow, cause: cause)
    }

    func windowDidMiniaturize(_ notification: Notification) {
        ecrire("bilan réduit dans le Dock", notification.object as? NSWindow, cause: "clic sur le bouton jaune ou ⌘M")
    }

    func windowDidChangeOcclusionState(_ notification: Notification) {
        guard let fenetre = notification.object as? NSWindow, fenetre.isVisible else { return }
        let visible = fenetre.occlusionState.contains(.visible)
        guard visible != aLEcran else { return }
        aLEcran = visible
        ecrire(visible ? "bilan à l'écran" : "bilan plus à l'écran (recouvert, ou sur un autre bureau)", fenetre, cause: "macOS")
    }
}

/// La fenêtre : une fenêtre macOS, sa barre de titre fondue dans le contenu, un fond translucide.
@MainActor
enum FenetreBilan {
    private static var temoins: [ObjectIdentifier: TemoinDeFenetre] = [:]
    private static var ouvertes: [NSWindow] = []
    /// Les contrôleurs des fenêtres ouvertes : ils doivent vivre aussi longtemps qu'elles.
    private static var hotes: [ObjectIdentifier: NSViewController] = [:]
    private static var poses: [ObjectIdentifier: AnyCancellable] = [:]
    static let largeur: CGFloat = 920

    /// Ouvre le bilan d'un appel. `devant` : la fenêtre passe au premier plan (demandée par le menu) ; sinon elle
    /// s'affiche sans prendre le clavier, pour ne rien interrompre à la fin d'un appel.
    /// - Parameters:
    ///   - dossier: le dossier de l'appel, pour le bouton qui ouvre sa transcription.
    ///   - fige: l'instant du déroulé à montrer, sans le jouer (pour le filmer image par image).
    @discardableResult
    static func ouvrir(_ carte: Carte, dossier: URL? = nil, devant: Bool = true, fige: Double? = nil) -> NSWindow {
        ouvrirAvecDeroule(carte, dossier: dossier, devant: devant, fige: fige).fenetre
    }

    /// L'app se ferme : chaque bilan encore ouvert l'écrit, pour qu'on ne le croie pas fermé à la main.
    static func noterLaFermetureDeLApp() {
        for fenetre in ouvertes where fenetre.isVisible { temoins[ObjectIdentifier(fenetre)]?.ecrire("bilan fermé", fenetre, cause: "Bristol se ferme") }
    }

    static func ouvrirAvecDeroule(
        _ carte: Carte, dossier: URL? = nil, devant: Bool = true, fige: Double? = nil
    ) -> (fenetre: NSWindow, deroule: Deroule) {
        let deroule = Deroule(fige: fige)
        let vue = VueBilan(carte: carte, dossier: dossier, deroule: deroule, reecoute: Reecoute(dossier: dossier)).frame(width: largeur)
        // Toute la hauteur du contenu si l'écran le permet : le bilan se lit sans faire défiler. Sinon il défile.
        let mesure = NSHostingController(rootView: vue)
        let voulue = mesure.sizeThatFits(in: NSSize(width: largeur, height: 4000)).height
        let place = (NSScreen.main?.visibleFrame.height ?? 900) - 40
        // Plus haut que l'écran (un petit écran, une bande de captures en plus) : le bilan est réduit d'un cran pour
        // tenir entier, plutôt que de défiler. Il se lit d'un coup d'œil ou il ne sert pas.
        let reduit = voulue > place
        let echelle = reduit ? max(0.75, place / voulue) : 1
        let hote = NSHostingController(
            rootView: reduit
                ? AnyView(vue.scaleEffect(echelle, anchor: .top).frame(width: largeur, height: min(place, voulue * echelle), alignment: .top))
                : AnyView(vue))
        let taille = NSSize(width: largeur, height: min(voulue * echelle, place))
        // Fin d'appel : un panneau qui n'active pas l'app. C'est la seule sorte de fenêtre que macOS laisse paraître
        // sur le bureau d'une autre app en plein écran sans changer de bureau ; une fenêtre ordinaire y existe sans
        // être à l'écran (constat du 28/12/2026, bilan absent après un essai fini sous une vidéo en plein écran).
        let style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        let fenetre: NSWindow
        if devant {
            fenetre = NSWindow(contentRect: NSRect(origin: .zero, size: taille), styleMask: style, backing: .buffered, defer: false)
        } else {
            let panneau = NSPanel(
                contentRect: NSRect(origin: .zero, size: taille), styleMask: style.union(.nonactivatingPanel),
                backing: .buffered, defer: false)
            panneau.hidesOnDeactivate = false
            panneau.isFloatingPanel = false
            panneau.becomesKeyOnlyIfNeeded = false
            fenetre = panneau
        }
        fenetre.title = "Bilan de l'appel"
        fenetre.titleVisibility = .hidden
        fenetre.titlebarAppearsTransparent = true
        fenetre.isReleasedWhenClosed = false
        fenetre.isMovableByWindowBackground = true
        // Le fond : le matériau du système, recouvert d'un voile presque plein de la couleur de fenêtre. Seule une
        // lueur de ce qui est derrière passe : aucun texte, aucune image de la page du dessous ne se lit sous le bilan.
        let fond = NSVisualEffectView(frame: NSRect(origin: .zero, size: taille))
        fond.material = .underWindowBackground
        fond.blendingMode = .behindWindow
        fond.state = .active
        let plein = NSBox(frame: fond.bounds)
        plein.boxType = .custom
        plein.borderWidth = 0
        plein.fillColor = NSColor.windowBackgroundColor.withAlphaComponent(0.9)
        plein.autoresizingMask = [.width, .height]
        fond.addSubview(plein)
        // Pas de redimensionnement automatique : pendant que la fenêtre grandit, le contenu garde sa taille finale,
        // accroché en haut et au milieu. Rien ne se réorganise pendant le mouvement.
        hote.view.frame = fond.bounds
        let contenu: NSView = hote.view
        contenu.autoresizingMask = []
        fond.addSubview(contenu)
        // Elle sort de l'encoche dans son noir, puis le noir se dissipe sur le matériau de la fenêtre.
        let voile = NSView(frame: fond.bounds)
        voile.wantsLayer = true
        voile.layer?.backgroundColor = NSColor.black.cgColor
        voile.autoresizingMask = [.width, .height]
        voile.alphaValue = 0
        fond.addSubview(voile)
        fenetre.contentView = fond
        hotes[ObjectIdentifier(fenetre)] = hote
        fenetre.center()
        for fermee in ouvertes where !fermee.isVisible {
            hotes[ObjectIdentifier(fermee)] = nil; poses[ObjectIdentifier(fermee)] = nil; temoins[ObjectIdentifier(fermee)] = nil
        }
        let temoin = TemoinDeFenetre(dossier: dossier)
        temoins[ObjectIdentifier(fenetre)] = temoin
        fenetre.delegate = temoin
        ouvertes.removeAll { !$0.isVisible }
        ouvertes.append(fenetre)

        // Elle ne surgit pas : elle sort de l'encoche. La fenêtre part de la taille et de la place de l'encoche et
        // s'étire jusqu'à sa place, portée par le même ressort que l'encoche ; ses blocs se déroulent ensuite.
        let arrivee = fenetre.frame
        let anime = fige != nil || !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if anime {
            let ecran = fenetre.screen ?? NSScreen.main
            let lieu = Placement.lieu()
            let depart = CGSize(width: max(lieu?.largeurEncoche ?? 0, 180), height: max(lieu?.haut ?? 0, 30))
            let haut = ecran?.frame.maxY ?? arrivee.maxY
            let milieu = ecran?.frame.midX ?? arrivee.midX
            let boutons: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
            let poser: (Double) -> Void = { [weak fenetre, weak contenu, weak voile] t in
                guard let fenetre, let vue = contenu else { return }
                let fini = t >= Mouvement.duree + 0.08
                let p = fini ? 1 : CGFloat(Mouvement.position(a: t))
                let l = depart.width + (arrivee.width - depart.width) * p, h = depart.height + (arrivee.height - depart.height) * p
                let x = milieu + (arrivee.midX - milieu) * p, y = haut + (arrivee.maxY - haut) * p
                fenetre.setFrame(NSRect(x: x - l / 2, y: y - h, width: l, height: h), display: true)
                vue.frame = NSRect(x: (l - arrivee.width) / 2, y: h - arrivee.height, width: arrivee.width, height: arrivee.height)
                for bouton in boutons { fenetre.standardWindowButton(bouton)?.alphaValue = fini ? 1 : 0 }
                fenetre.hasShadow = p > 0.15
                voile?.alphaValue = fini ? 0 : CGFloat(1 - Mouvement.lisse((Double(p) - 0.55) / 0.45))
                voile?.isHidden = fini
            }
            poser(deroule.t)
            poses[ObjectIdentifier(fenetre)] = deroule.$t.sink { t in poser(t) }
        }
        if devant {
            NSApp.activate(ignoringOtherApps: true)
            fenetre.makeKeyAndOrderFront(nil)
        } else {
            // Fin d'appel : le bilan sort devant ce qu'Antonin regarde, sans lui prendre le clavier. Bristol 71 : la
            // fenêtre, au niveau ordinaire, restait derrière l'app au premier plan (et invisible si elle était en
            // plein écran). Elle flotte donc, y compris au-dessus d'un plein écran, et suit Antonin d'un bureau à
            // l'autre, jusqu'à ce qu'il la ferme. Elle ne redevient plus une fenêtre ordinaire au premier clic : Bristol
            // n'a pas d'icône dans le Dock, un bilan passé derrière une autre app ne se retrouvait plus (29/12/2026).
            fenetre.level = .floating
            fenetre.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            // Redit après le niveau : un panneau se masque par défaut quand son app n'est plus au premier plan.
            fenetre.hidesOnDeactivate = false
            fenetre.orderFrontRegardless()
        }
        temoin.ecrire("bilan montré", fenetre, cause: devant ? "demande (menu ou commande)" : "fin de l'appel")
        return (fenetre, deroule)
    }
}

/// La pastille d'un objectif dans le bilan. Elle se clique pour corriger après coup : cocher un objectif que l'appel
/// a obtenu sans que Bristol l'entende, ou revenir sur cette coche. Un objectif coché pendant l'appel ne se touche pas.
private struct Pastille: View {
    let objectif: Carte.Objectif
    let coche: Double
    let corriger: (() -> Void)?
    @State private var survol = false

    var body: some View {
        let corrigeable = corriger != nil && (!objectif.obtenu || objectif.apresCoup)
        ZStack {
            Image(systemName: "circle").foregroundStyle(survol && corrigeable ? AnyShapeStyle(Color.green.opacity(0.8)) : AnyShapeStyle(.tertiary))
            // Sous la souris, la coche se devine : c'est ce que le clic fera.
            if corrigeable, !objectif.obtenu {
                Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.green).opacity(survol ? 0.8 : 0)
            }
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                .opacity(coche * (survol && objectif.apresCoup ? 0.55 : 1))
                .scaleEffect(0.6 + 0.4 * coche)
        }
        .font(.system(size: 19))
        .contentShape(Circle())
        .onHover { dessus in withAnimation(Mouvement.bref) { survol = dessus } }
        .onTapGesture { if corrigeable { corriger?() } }
        .help(!corrigeable ? "" : objectif.apresCoup ? "Revenir sur cette coche : le bilan d'origine est rétabli" : "L'appel l'a obtenu ? Clic pour le cocher après coup : le bilan est refait")
        .accessibilityAddTraits(corrigeable ? .isButton : [])
        .accessibilityLabel(!corrigeable ? (objectif.obtenu ? "Obtenu" : "Pas obtenu") : objectif.apresCoup ? "Décocher cet objectif" : "Cocher cet objectif après coup")
    }
}
