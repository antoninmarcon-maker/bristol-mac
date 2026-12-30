import Foundation
import BristolCoeur

/// Le banc audio : l'appel fictif passé par du vrai son.
///
/// Deux pistes de voix de synthèse (aucune voix réelle), la détection de voix de l'app, une vraie
/// transcription (whisper), puis le même moteur et le même verdict que le banc simulé. Ce qui n'est pas
/// couvert ici : le micro, la capture du son du Mac et la transcription d'Apple, qui demandent des
/// autorisations qu'Antonin seul peut donner.
public enum BancAudio {
    /// Un énoncé vu par la détection de voix. `ouvert` et `ferme` sont les instants où l'app le sait.
    public struct Enonce: Sendable, Equatable {
        public var voix: Voix
        public var debut: Double
        public var fin: Double
        public var ouvert: Double
        public var ferme: Double
    }

    /// Ce que la détection de voix a vu sur une piste.
    public static func enonces(_ son: SonPCM, voix: Voix, reglages: DetecteurVoix.Reglages = .init()) -> [Enonce] {
        var detecteur = DetecteurVoix(reglages: reglages)
        let taille = max(1, Int(son.hz * reglages.trame))
        var sortie: [Enonce] = []
        var ouvert = 0.0
        var i = 0
        var trame = 0
        while i + taille <= son.echantillons.count {
            let maintenant = Double(trame + 1) * reglages.trame
            switch detecteur.avancer(db: DetecteurVoix.niveau(son.echantillons[i..<i + taille])) {
            case .debut?:
                ouvert = maintenant
            case .fin(let debut, let fin)?:
                sortie.append(Enonce(voix: voix, debut: debut, fin: fin, ouvert: ouvert, ferme: maintenant))
            case nil:
                break
            }
            i += taille
            trame += 1
        }
        if case .fin(let debut, let fin)? = detecteur.terminer() {
            sortie.append(Enonce(voix: voix, debut: debut, fin: fin, ouvert: ouvert, ferme: son.duree))
        }
        return sortie
    }

    public struct Resultat: Sendable {
        public var evenements: [Horodate]
        public var enonces: [Enonce]
        /// Phrases de « Toi » jetées parce qu'elles répétaient « Eux » (micro qui entend le haut-parleur).
        public var echos: Int
        /// Morceaux de transcription jetés parce qu'ils ne contenaient rien d'utile (texte inventé sur un silence).
        public var inventions: Int
    }

    /// La suite d'événements que le moteur aurait reçue en direct.
    ///
    /// - `latence` : temps de calcul de la transcription après la fin d'un énoncé, en secondes.
    /// - `gardeEcho` : ignore l'activité du micro pendant que l'autre parle plus fort que lui (appel sans casque).
    public static func chronologie(
        toi: SonPCM, eux: SonPCM, fragments: [Fragment], latence: Double, gardeEcho: Bool = false, pas: Double = 0.1
    ) -> Resultat {
        let detectes = enonces(toi, voix: .toi) + enonces(eux, voix: .eux)
        var tous = detectes
        if gardeEcho {
            let autres = tous.filter { $0.voix == .eux }
            tous.removeAll { e in
                guard e.voix == .toi else { return false }
                // Un énoncé du micro entièrement couvert par la voix de l'autre, et bien plus faible : c'est le haut-parleur.
                guard let couvrant = autres.first(where: { $0.debut - 0.3 <= e.debut && e.fin <= $0.fin + 0.5 }) else { return false }
                let micro = DetecteurVoix.niveau(toi.extrait(de: e.debut, a: e.fin)[...])
                let appel = DetecteurVoix.niveau(eux.extrait(de: couvrant.debut, a: couvrant.fin)[...])
                return micro < appel - 6
            }
        }
        var evenements: [Horodate] = []
        for e in tous {
            evenements.append(Horodate(e.ouvert, .activite(e.voix, parle: true)))
            evenements.append(Horodate(e.ferme, .activite(e.voix, parle: false)))
        }

        // Un morceau de texte arrive quand son énoncé est fermé et transcrit.
        // Les instants que whisper donne à ses morceaux sont lâches sur une piste pleine de silences (un morceau peut
        // commencer vingt secondes avant la phrase qu'il porte). Ils ne servent donc qu'à trouver l'énoncé détecté que
        // le morceau recouvre le plus : c'est l'énoncé, mesuré par l'app, qui donne les instants de la phrase.
        var inventions = 0
        var dernier: [Voix: (enonce: Int, texte: String)] = [:]
        var arrivees: [(t: Double, f: Fragment)] = []
        for f in fragments {
            var choisi: (rang: Int, commun: Double)?
            for (rang, e) in detectes.enumerated() where e.voix == f.voix {
                let commun = min(f.fin, e.fin + 0.5) - max(f.debut, e.debut - 0.5)
                if commun > 0.2, commun > (choisi?.commun ?? 0) { choisi = (rang, commun) }
            }
            guard let choisi else {
                // Du texte là où la détection n'a entendu personne : inventé sur un silence.
                inventions += 1
                continue
            }
            let simple = Texte.simple(f.texte)
            if let d = dernier[f.voix], d.enonce == choisi.rang, d.texte == simple {
                // Whisper répète parfois sa dernière phrase sur le silence qui suit.
                inventions += 1
                continue
            }
            dernier[f.voix] = (choisi.rang, simple)
            let e = detectes[choisi.rang]
            let debut = min(max(f.debut, e.debut), e.fin)
            let fin = max(min(f.fin, e.fin), debut)
            arrivees.append((e.ferme + latence, Fragment(voix: f.voix, debut: debut, fin: fin, texte: f.texte)))
        }
        arrivees.sort { ($0.t, $0.f.debut) < ($1.t, $1.f.debut) }

        var decoupeur = Decoupeur()
        let fin = max(toi.duree, eux.duree) + latence + 2
        var file = arrivees[...]
        var voixEux = tous.filter { $0.voix == .eux }.flatMap { [(t: $0.ouvert, parle: true), (t: $0.ferme, parle: false)] }
            .sorted { $0.t < $1.t }[...]
        var t = 0.0
        while t <= fin {
            while let v = voixEux.first, v.t <= t {
                voixEux.removeFirst()
                decoupeur.noterLAutre(parle: v.parle, a: v.t)
            }
            while let a = file.first, a.t <= t {
                file.removeFirst()
                if Decoupeur.nettoyer(a.f.texte) == nil { inventions += 1 }
                for p in decoupeur.recevoir(a.f) { evenements.append(Horodate(t, .parole(p))) }
            }
            for p in decoupeur.vider(a: t) { evenements.append(Horodate(t, .parole(p))) }
            t = ((t + pas) * 1000).rounded() / 1000
        }
        for p in decoupeur.terminer() { evenements.append(Horodate(fin, .parole(p))) }

        let rangees = evenements.enumerated().sorted { ($0.element.t, $0.offset) < ($1.element.t, $1.offset) }.map(\.element)
        return Resultat(evenements: rangees, enonces: tous.sorted { $0.debut < $1.debut }, echos: decoupeur.echos, inventions: inventions)
    }

    /// Comparaison avec la vérité : ce que la détection et la transcription ont réussi, phrase par phrase.
    public struct Qualite: Sendable {
        public struct Ligne: Sendable {
            public var rang: Int
            public var voix: Voix
            /// Retard de la détection du début, et écart sur la fin, en secondes. `nil` : phrase non détectée.
            public var retardDebut: Double?
            public var ecartFin: Double?
            /// Part des mots importants de la phrase retrouvés dans la transcription, de 0 à 1.
            public var motsRetrouves: Double
            public var entendu: String
        }

        public var lignes: [Ligne] = []
        /// Énoncés détectés là où personne ne parlait sur cette piste.
        public var fauxEnonces = 0

        public init(verite: [Parole], enonces: [Enonce], paroles: [Parole]) {
            for (rang, v) in verite.enumerated() {
                let vus = enonces.filter { $0.voix == v.voix && $0.debut < v.fin && $0.fin > v.debut }
                let textes = paroles.filter { $0.voix == v.voix && ($0.debut + $0.fin) / 2 > v.debut - 0.5 && ($0.debut + $0.fin) / 2 < v.fin + 0.5 }
                let entendu = textes.map(\.texte).joined(separator: " ")
                let attendus = Texte.motsCles(v.texte)
                let retrouves = attendus.isEmpty ? 1 : Double(attendus.intersection(Texte.motsCles(entendu)).count) / Double(attendus.count)
                lignes.append(Ligne(
                    rang: rang, voix: v.voix, retardDebut: vus.first.map { $0.ouvert - v.debut },
                    ecartFin: vus.last.map { $0.fin - v.fin }, motsRetrouves: retrouves, entendu: entendu))
            }
            fauxEnonces = enonces.filter { e in !verite.contains { $0.voix == e.voix && $0.debut < e.fin && $0.fin > e.debut } }.count
        }

        public var manquees: Int { lignes.filter { $0.retardDebut == nil }.count }

        public var texte: String {
            var l: [String] = []
            for x in lignes {
                let detection = x.retardDebut.map { String(format: "début vu en %.2f s, fin à %+.2f s", $0, x.ecartFin ?? 0) } ?? "NON DÉTECTÉE"
                l.append(String(format: "%2d %@  %@  mots retrouvés %3.0f %%  « %@ »", x.rang, x.voix.etiquette, detection, x.motsRetrouves * 100, Texte.couper(x.entendu, a: 70)))
            }
            let retards = lignes.compactMap(\.retardDebut).sorted()
            let mots = lignes.map(\.motsRetrouves)
            if let pire = retards.last {
                l.append(String(format: "Détection : %d phrases sur %d, début vu en %.2f s (médiane), %.2f s au pire ; %d faux énoncé(s).",
                                retards.count, lignes.count, retards[retards.count / 2], pire, fauxEnonces))
            }
            if !mots.isEmpty {
                l.append(String(format: "Transcription : %.0f %% des mots importants retrouvés en moyenne, %.0f %% pour la phrase la moins bien rendue.",
                                mots.reduce(0, +) / Double(mots.count) * 100, (mots.min() ?? 0) * 100))
            }
            return l.joined(separator: "\n")
        }
    }

    /// Ce que l'app mesurerait de la voix d'Antonin pendant l'appel : le même `SonDuMicro` que l'écoute en direct,
    /// nourri par les deux pistes à la fois, tampon par tampon.
    public struct VoixDAntonin: Sendable {
        /// Les phrases d'Antonin assez longues pour être mesurées, et les mesures obtenues.
        public var phrases = 0
        public var fenetres: [FenetreVoix] = []
        /// Mesures obtenues sur les phrases de l'autre, ou avec sa piste seule. Doit rester à zéro.
        public var deLAutre = 0
        /// Les mesures sont-elles les mêmes, au chiffre près, quand la piste de l'autre est remplacée par du silence ?
        public var independantes = false

        public init(micro: SonPCM, eux: SonPCM, verite: [Parole], enonces: [Enonce]) {
            let muet = SonPCM(echantillons: [Float](repeating: 0, count: eux.echantillons.count), hz: eux.hz)
            let avec = Self.mesurer(micro: micro, eux: eux, verite: verite, enonces: enonces)
            let sans = Self.mesurer(micro: micro, eux: muet, verite: verite, enonces: enonces)
            let seul = Self.mesurer(micro: nil, eux: eux, verite: verite, enonces: enonces)
            phrases = verite.filter { $0.voix == .toi && $0.fin - $0.debut >= FenetreVoix.dureeMin }.count
            fenetres = avec.toi
            deLAutre = avec.eux + seul.toi.count + seul.eux
            independantes = avec.toi == sans.toi
        }

        private static func mesurer(micro: SonPCM?, eux: SonPCM, verite: [Parole], enonces: [Enonce]) -> (toi: [FenetreVoix], eux: Int) {
            var son = SonDuMicro()
            var toi: [FenetreVoix] = []
            var autres = 0
            let pas = 0.1
            var attente = verite.sorted { $0.fin < $1.fin }[...]
            var tours = enonces.filter { $0.voix == .eux }.flatMap { [($0.ouvert, true), ($0.ferme, false)] }.sorted { $0.0 < $1.0 }[...]
            let fin = max(micro?.duree ?? 0, eux.duree)
            var t = 0.0
            while t < fin {
                let suivant = t + pas
                if let micro { son.recevoir(micro.extrait(de: t, a: suivant), hz: micro.hz, de: .toi, fin: suivant) }
                son.recevoir(eux.extrait(de: t, a: suivant), hz: eux.hz, de: .eux, fin: suivant)
                while let tour = tours.first, tour.0 <= suivant { son.noterLAutre(parle: tour.1, a: tour.0); tours.removeFirst() }
                // La phrase arrive un peu plus d'une seconde après sa fin, comme en direct.
                while let p = attente.first, p.fin + 1.2 <= suivant {
                    attente.removeFirst()
                    guard let f = son.extrait(pour: p)?.mesurer() else { continue }
                    if p.voix == .toi { toi.append(f) } else { autres += 1 }
                }
                t = ((t + pas) * 1000).rounded() / 1000
            }
            return (toi, autres)
        }

        public var reussi: Bool { deLAutre == 0 && independantes && fenetres.count >= max(1, phrases / 2) }

        public var texte: String {
            func mediane(_ v: [Double]) -> Double { v.isEmpty ? 0 : v.sorted()[v.count / 2] }
            return String(
                format: "Voix d'Antonin, sur le son du micro : %d phrases mesurées sur %d ; médianes %.0f mots par minute, %.0f %% de silence, %.0f Hz.",
                fenetres.count, phrases, mediane(fenetres.compactMap(\.debit)), mediane(fenetres.compactMap(\.partSilence)) * 100,
                mediane(fenetres.compactMap(\.hauteur)))
                + "\nPiste de l'autre : \(deLAutre) mesure ; mêmes chiffres quand on la remplace par du silence : \(independantes ? "oui" : "NON")."
        }
    }

    /// La vérité des pistes de synthèse, écrite par `outils/voix.py`.
    public struct Verite: Decodable, Sendable {
        public struct Phrase: Decodable, Sendable {
            public var index: Int
            public var voix: Voix
            public var debut: Double
            public var fin: Double
            public var texte: String
        }
        public var hz: Double
        public var duree: Double
        public var repliques: [Phrase]

        public var paroles: [Parole] { repliques.map { Parole(voix: $0.voix, debut: $0.debut, fin: $0.fin, texte: $0.texte) } }

        public init(fichier: URL) throws {
            self = try JSONDecoder().decode(Verite.self, from: Data(contentsOf: fichier))
        }
    }
}
