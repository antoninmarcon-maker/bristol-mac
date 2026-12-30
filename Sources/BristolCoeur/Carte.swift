import Foundation

/// La carte de fin d'appel : ce que l'image `carte.png` montre, mot pour mot et point pour point.
///
/// Comme pour `Affiche` et `Depliee`, tout se décide ici, sans dessin : les textes, la place des points de la
/// courbe, la largeur des barres. La vue de l'app (`FeuilleCarte`) ne fait que poser. C'est ce qui permet de
/// vérifier, sans écran, que l'image dit bien ce que `bilan.json` a compté.
///
/// La carte est faite pour être montrée à d'autres. Deux règles en découlent :
/// - le nom de l'autre n'y est jamais écrit : son prénom, son nom et son entreprise, tels que la fiche les donne,
///   sont remplacés partout, objectifs compris (voir `Anonymat`), et le titre de l'appel n'y figure pas ;
/// - elle rappelle en bas d'où vient l'humeur de l'échange : des mots, jamais de la voix de l'autre.
/// Un nom qu'Antonin aurait écrit dans un objectif sans qu'il soit dans « interlocuteur » reste : l'app l'ignore.
public struct Carte: Sendable, Equatable {
    /// Une raison de la note : « +3 », « Tes 3 objectifs sont obtenus. »
    public struct Raison: Sendable, Equatable {
        public var signe: String
        public var texte: String
    }

    public struct Objectif: Sendable, Equatable, Identifiable {
        public var id: String
        public var texte: String
        public var obtenu: Bool
        /// L'instant de l'appel où il a été obtenu, écrit « 2:21 ». « pas obtenu » sinon, ou « non suivi » si rien ne pouvait le cocher.
        public var quand: String
        /// Vrai s'il a été coché après l'appel : le bilan permet alors de revenir dessus.
        public var apresCoup = false
    }

    public struct Tic: Sendable, Equatable, Identifiable {
        public var mot: String
        public var nombre: Int
        /// De 0 à 1, par rapport au tic le plus fréquent : la longueur de sa barre.
        public var part: Double
        public var id: String { mot }
    }

    /// Un point de la courbe. `x` : de 0 (début de l'appel) à 1 (fin). `y` : de 0 (l'échange se ferme) à 1 (il s'ouvre).
    public struct Point: Sendable, Equatable {
        public var x: Double
        public var y: Double
        public init(x: Double, y: Double) { self.x = x; self.y = y }
    }

    /// Une objection ou un signe d'intérêt, posé sur la courbe et écrit dessous.
    public struct Moment: Sendable, Equatable, Identifiable {
        public var id: Int
        public var x: Double
        public var y: Double
        public var objection: Bool
        /// « 2:03 »
        public var quand: String
        /// « Objection » ou « Signe d'intérêt ».
        public var nature: String
        /// « l'autre dit « trop cher » »
        public var texte: String
    }

    /// Une heure écrite sous l'axe du temps.
    public struct Graduation: Sendable, Equatable {
        public var x: Double
        public var texte: String
    }

    public struct Courbe: Sendable, Equatable {
        public var points: [Point]
        public var moments: [Moment]
        public var graduations: [Graduation]
        /// Les moments que la carte n'écrit pas, faute de place : « et 2 autres moments, dans bilan.md ». Vide sinon.
        public var suite: String
    }

    public enum Humeur: Sendable, Equatable {
        case courbe(Courbe)
        /// Elle n'a pas été lue : la phrase dit pourquoi (en entretien, toujours).
        case coupee(String)
        /// Elle était allumée, mais l'autre n'a rien dit qui ait été transcrit.
        case vide(String)
    }

    /// Où la courbe change de bande, de 0 à 1 : sous le premier seuil l'échange est froid, au-dessus du second il est chaud.
    public static let seuils = (froid: 0.40, chaud: 0.62)
    /// Le nom du fichier, dans le dossier de l'appel.
    public static let fichier = "carte.png"
    /// Combien de moments la carte écrit sous la courbe. Les autres restent dans `bilan.md`.
    public static let momentsMax = 4
    public static let piedHabituel = "Humeur lue dans les mots, jamais dans la voix de l'autre."

    public var entete = "carte de fin d'appel"

    /// Le moment de l'appel à retenir, mis en avant sur la carte.
    public struct MomentFort: Sendable, Equatable {
        /// « 3:47 ».
        public var quand: String
        /// « Signe d'intérêt », « Objectif obtenu ».
        public var titre: String
        /// « L'autre demande la date de démarrage », « Date de démarrage ».
        public var texte: String
    }

    /// Le moment fort, s'il y en a un : le signe d'intérêt entendu au plus haut de la courbe, sinon le dernier
    /// objectif obtenu. Rien n'est inventé : sans l'un ni l'autre, la carte n'en montre pas.
    public var momentFort: MomentFort?
    /// Le ton de la note, pour la couleur de son pavé : sans la couleur, le chiffre dit la même chose.
    public enum Ton: Sendable, Equatable { case haut, moyen, bas, sans }
    public var ton: Ton
    /// « Appel avec un prospect », « Entretien ».
    public var type: String
    /// Le titre de la fiche de l'appel (« Premier échange · … »), tel qu'Antonin l'a écrit ; vide sans fiche.
    /// Il nomme l'interlocuteur : la fenêtre du bilan le montre, la feuille à partager s'en tient au type.
    public var titre: String
    /// « 25 décembre 2026 à 12 h 40 ». Vide si la date de l'appel n'est pas connue.
    public var date: String
    /// « 3 min 59 s »
    public var duree: String
    /// « 7 », ou `nil` quand rien n'a été transcrit.
    public var note: String?
    public var raisons: [Raison]
    /// Ce qu'on lit à la place des raisons quand il n'y a pas de note.
    public var sansNote: String?
    /// « 3 sur 3 »
    public var objectifsObtenus: String
    public var objectifs: [Objectif]
    /// La part de parole d'Antonin, de 0 à 1 : la longueur de sa barre. `nil` si rien n'a été transcrit.
    public var partToi: Double?
    /// Vrai quand une seule des deux voix a parlé (un essai seul, ou l'autre côté jamais entendu) : un partage
    /// « 100 % » n'apprendrait rien, on le dit en clair à la place.
    public var uneSeuleVoix: Bool?
    /// « 67 % » et « 2 min 13 s », pour lui et pour l'autre.
    public var toi: String
    public var autre: String
    /// « 1 min 17 s sans rendre la parole, à 0:45 »
    public var monologue: String
    /// « 6 au total, soit 2,7 par minute de parole »
    public var ticsTotal: String
    /// Les trois premiers.
    public var tics: [Tic]
    /// Ce que les lignes affichées ne détaillent pas (« et 1 autre »), pour que leur somme rejoigne le total.
    public var ticsAutres: String?
    /// « 170 mots par minute en moyenne, 170 au début de l'appel »
    public var debit: String
    public var humeur: Humeur
    public var pied: String

    /// - Parameters:
    ///   - date: le début de l'appel. Elle n'est pas dans `bilan.json` : elle vient de `seance.json` ou du nom du dossier.
    ///   - fuseau: pour écrire l'heure. Celui du Mac, sauf dans les essais.
    public init(_ bilan: BilanChiffre, date debut: Date?, fuseau: TimeZone = .current) {
        // Dernière barrière : un bilan dont le type a été corrigé après coup perd ici ce qui n'est pas permis.
        let b = bilan.sansHumeurInterdite()
        let anonymat = Anonymat(interlocuteur: b.interlocuteur)
        func anonyme(_ s: String) -> String { anonymat.retirer(s) }

        switch b.type {
        case .prospect: type = "Appel avec un prospect"
        case .client: type = "Appel avec un client"
        case .expert: type = "Appel avec un expert"
        case .entretien: type = "Entretien"
        case .autre: type = "Appel"
        }
        let ecrit = b.titre.trimmingCharacters(in: .whitespacesAndNewlines)
        titre = ecrit == Preparation.libre().titre ? "" : ecrit
        date = debut.map { Self.jour($0, fuseau: fuseau) } ?? ""
        duree = Self.duree(b.duree)

        note = b.note.sur10.map(String.init)
        ton = b.note.sur10.map { $0 >= 7 ? .haut : $0 >= 5 ? .moyen : .bas } ?? .sans
        raisons = Self.choisir(b.note.raisons).map { r in
            Raison(signe: r.points > 0 ? "+\(r.points)" : r.points < 0 ? "−\(-r.points)" : "0", texte: anonyme(r.texte))
        }
        sansNote = b.note.sur10 == nil ? (b.note.reserves.first ?? "Pas de note pour cet appel.") : nil

        let obtenus = b.objectifs.filter(\.atteint).count
        let suivis = b.objectifs.filter { $0.atteint || $0.suivi != false }.count
        objectifsObtenus = b.objectifs.isEmpty ? "aucun n'était fixé" : suivis == 0 ? "non suivis" : "\(obtenus) sur \(suivis)"
        objectifs = b.objectifs.map { o in
            Objectif(id: o.id, texte: anonyme(o.texte), obtenu: o.atteint, quand: !o.atteint ? (o.suivi == false ? "non suivi" : "pas obtenu")
                    : o.par == "relecture" && o.preuve == nil ? "après l'appel" : Texte.duree(o.a ?? 0),
                apresCoup: o.atteint && o.par == "relecture")
        }

        partToi = b.parole.partToi
        let seule = b.parole.partToi != nil && (b.parole.secondesEux < 1 || b.parole.secondesToi < 1)
        uneSeuleVoix = seule ? true : nil
        if seule {
            let toiSeul = b.parole.secondesEux < 1
            toi = toiSeul ? Self.duree(b.parole.secondesToi) : "rien entendu"
            autre = toiSeul ? "rien entendu" : Self.duree(b.parole.secondesEux)
        } else if let part = b.parole.partToi {
            let pourcent = Int((part * 100).rounded())
            toi = "\(pourcent) % · \(Self.duree(b.parole.secondesToi))"
            autre = "\(100 - pourcent) % · \(Self.duree(b.parole.secondesEux))"
        } else {
            toi = "rien de transcrit"
            autre = "rien de transcrit"
        }

        if b.monologue.duree < 1 {
            monologue = "Aucun passage mesuré."
        } else {
            monologue = "\(Self.duree(b.monologue.duree)) sans rendre la parole" + (b.monologue.debut.map { ", à \(Texte.duree($0))" } ?? "")
        }

        if b.tics.total == 0 {
            ticsTotal = "Aucun dans ce qui a été transcrit."
        } else {
            ticsTotal = "\(b.tics.total) au total" + (b.tics.parMinute.map { ", soit \(BilanChiffre.virgule($0)) par minute de parole" } ?? "")
        }
        let plusFrequent = Double(b.tics.detail.first?.nombre ?? 1)
        tics = b.tics.detail.prefix(3).map { Tic(mot: $0.mot, nombre: $0.nombre, part: Double($0.nombre) / max(1, plusFrequent)) }
        ticsAutres = Self.autres(total: b.tics.total, montres: tics.map(\.nombre))

        if let moyen = b.voix.debitMoyen {
            debit = "\(SuiviTrac.arrondi(moyen)) mots par minute en moyenne"
                + (b.voix.debitDeBase.map { ", \(SuiviTrac.arrondi($0)) au début de l'appel" } ?? "")
        } else {
            debit = "Pas assez de phrases pour le mesurer."
        }

        // Le moment fort : ce que l'autre a dit de plus engageant, là où l'échange était le plus chaud.
        func degre(a t: Double) -> Int { b.humeur.courbe.last { $0.t <= t }?.degre ?? b.humeur.courbe.first?.degre ?? 0 }
        let interets = b.humeur.coupure == nil ? b.humeur.signaux.filter { $0.genre != .objection } : []
        if let s = interets.max(by: { (degre(a: $0.t), $0.t) < (degre(a: $1.t), $1.t) }) {
            let raison = anonyme(s.raison)
            momentFort = MomentFort(quand: Texte.duree(s.t), titre: "Signe d'intérêt", texte: raison.prefix(1).uppercased() + raison.dropFirst())
        } else if let o = b.objectifs.filter(\.atteint).max(by: { ($0.a ?? 0) < ($1.a ?? 0) }) {
            momentFort = MomentFort(quand: Texte.duree(o.a ?? 0), titre: "Objectif obtenu", texte: anonyme(o.texte))
        }

        if let coupure = b.humeur.coupure {
            // « Humeur de l'échange coupée : en entretien, … » : la rangée s'appelle déjà « Humeur de l'échange ».
            let prefixe = "Humeur de l'échange "
            let phrase = coupure.hasPrefix(prefixe) ? String(coupure.dropFirst(prefixe.count)) : coupure
            humeur = .coupee(phrase.prefix(1).uppercased() + phrase.dropFirst())
            pied = "Humeur de l'échange coupée pour cet appel. Rien n'est jamais lu dans la voix de l'autre."
        } else if b.humeur.courbe.isEmpty || b.duree <= 0 {
            humeur = .vide("Rien à lire : l'autre n'a rien dit, ou rien n'a été transcrit.")
            pied = Self.piedHabituel
        } else {
            humeur = .courbe(Self.tracer(b, anonyme: anonyme))
            pied = Self.piedHabituel
        }
    }

    // MARK: La courbe

    static func tracer(_ b: BilanChiffre, anonyme: (String) -> String) -> Courbe {
        func x(_ t: Double) -> Double { min(1, max(0, t / b.duree)) }
        var points = b.humeur.courbe.map { Point(x: x($0.t), y: min(1, max(0, Double($0.degre) / 100))) }
        // Le dernier état tient jusqu'à la fin de l'appel : la courbe va au bout de l'axe.
        if let dernier = points.last, dernier.x < 1 { points.append(Point(x: 1, y: dernier.y)) }

        let tous = b.humeur.signaux.sorted { $0.t < $1.t }
        let moments = tous.prefix(momentsMax).enumerated().map { rang, s in
            Moment(
                id: rang, x: x(s.t), y: hauteur(points, a: x(s.t)), objection: s.genre == .objection, quand: Texte.duree(s.t),
                nature: s.genre == .objection ? "Objection" : "Signe d'intérêt", texte: Self.minuscule(anonyme(s.raison)))
        }
        let reste = tous.count - moments.count
        let suite = reste <= 0 ? "" : "et \(reste) autre\(reste > 1 ? "s" : "") moment\(reste > 1 ? "s" : ""), dans bilan.md"

        // Sous l'axe : le début, la fin, et l'heure de chaque moment quand elle a la place de s'écrire.
        let ecart = 0.075
        var graduations = [Graduation(x: 0, texte: "0:00")]
        for m in moments where m.x - (graduations.last?.x ?? 0) >= ecart && 1 - m.x >= ecart {
            graduations.append(Graduation(x: m.x, texte: m.quand))
        }
        graduations.append(Graduation(x: 1, texte: Texte.duree(b.duree)))
        return Courbe(points: points, moments: moments, graduations: graduations, suite: suite)
    }

    /// La hauteur de la courbe à l'abscisse `x`, lue sur le trait qui relie les points. Avant le premier point,
    /// c'est la sienne : un moment entendu avant que l'humeur ait été lue se pose à la hauteur du départ.
    static func hauteur(_ points: [Point], a x: Double) -> Double {
        guard let premier = points.first, let dernier = points.last else { return 0.5 }
        if x <= premier.x { return premier.y }
        if x >= dernier.x { return dernier.y }
        for (a, b) in zip(points, points.dropFirst()) where x >= a.x && x <= b.x {
            guard b.x > a.x else { return b.y }
            return a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x)
        }
        return dernier.y
    }

    // MARK: Les mots

    /// Toutes les raisons qui ont fait bouger la note, dans l'ordre du bilan : la somme se refait en lisant la carte.
    /// S'il y en a moins de deux, on complète avec celles qui ne comptent ni pour ni contre, pour que la note ne reste
    /// pas sans explication.
    static func choisir(_ raisons: [BilanChiffre.Raison]) -> [BilanChiffre.Raison] {
        var gardees = Set(raisons.indices.filter { raisons[$0].points != 0 })
        for i in raisons.indices where gardees.count < 2 { gardees.insert(i) }
        return raisons.indices.filter(gardees.contains).map { raisons[$0] }
    }

    /// « L'autre dit » devient « l'autre dit » : sous la courbe, la raison suit sa nature sur la même ligne.
    /// « et 1 autre », « et 4 autres » : ce qui manque aux lignes montrées pour faire le total. `nil` s'il ne manque rien.
    static func autres(total: Int, montres: [Int]) -> String? {
        let reste = total - montres.reduce(0, +)
        guard reste > 0, !montres.isEmpty else { return nil }
        return reste == 1 ? "et 1 autre" : "et \(reste) autres"
    }

    static func minuscule(_ s: String) -> String {
        s.hasPrefix("L'autre") ? "l" + s.dropFirst() : s
    }

    /// « 45 s », « 4 min », « 3 min 59 s ». Les secondes sont gardées : sur la carte, rien ne bouge.
    public static func duree(_ secondes: Double) -> String { Texte.dureePrecise(secondes) }

    /// « 25 décembre 2026 à 12 h 40 »
    static func jour(_ date: Date, fuseau: TimeZone) -> String {
        var calendrier = Calendar(identifier: .gregorian)
        calendrier.timeZone = fuseau
        let mois = [
            "janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre",
        ]
        let c = calendrier.dateComponents([.day, .month, .year, .hour, .minute], from: date)
        let quantieme = c.day == 1 ? "1er" : "\(c.day ?? 0)"
        return "\(quantieme) \(mois[max(0, min(11, (c.month ?? 1) - 1))]) \(c.year ?? 0) à \(c.hour ?? 0) h \(String(format: "%02d", c.minute ?? 0))"
    }

    // MARK: À partir d'un dossier

    public enum Erreur: LocalizedError, Equatable {
        case sansBilan(String)

        public var errorDescription: String? {
            switch self {
            case .sansBilan(let dossier):
                return "Pas de bilan chiffré (bilan.json) dans \(dossier) : la carte se fait pour un appel terminé avec cette version de l'app."
            }
        }
    }

    /// La carte d'un appel déjà écrit : `bilan.json` donne les chiffres, `seance.json` ou le nom du dossier
    /// (`AAAA-MM-JJ_HHMM`) donne la date.
    public init(dossier: URL, fuseau: TimeZone = .current) throws {
        let chiffre = dossier.appendingPathComponent("bilan.json")
        guard FileManager.default.fileExists(atPath: chiffre.path) else { throw Erreur.sansBilan(dossier.path) }
        self.init(try BilanChiffre(fichier: chiffre), date: Self.debut(dossier, fuseau: fuseau), fuseau: fuseau)
    }

    /// Le début de l'appel rangé dans ce dossier, s'il se retrouve.
    static func debut(_ dossier: URL, fuseau: TimeZone) -> Date? {
        if let data = try? Data(contentsOf: dossier.appendingPathComponent("seance.json")),
            let fiche = try? Journal.decodeur.decode(Magasin.Passee.self, from: data), let debut = fiche.debut
        {
            return debut
        }
        // « 2026-12-25_1240 »
        let nom = dossier.lastPathComponent
        let chiffres = nom.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard chiffres.count >= 4, nom.count >= 15 else { return nil }
        var calendrier = Calendar(identifier: .gregorian)
        calendrier.timeZone = fuseau
        return calendrier.date(from: DateComponents(year: chiffres[0], month: chiffres[1], day: chiffres[2], hour: chiffres[3] / 100, minute: chiffres[3] % 100))
    }

    /// Ce que la carte dit, en quelques lignes : pour le banc, et pour relire sans ouvrir l'image.
    public var lignes: [String] {
        var l = ["\(type) · \(date.isEmpty ? "date inconnue" : date) · \(duree)"]
        l.append("Note : " + (note.map { "\($0) sur 10" } ?? (sansNote ?? "pas de note")) + raisons.map { " · \($0.signe) \($0.texte)" }.joined())
        if let m = momentFort { l.append("Moment fort : \(m.quand) · \(m.titre.lowercased()) · \(m.texte)") }
        l.append("Objectifs : \(objectifsObtenus)" + objectifs.map { " · \($0.texte) (\($0.quand))" }.joined())
        l.append("Parole : toi \(toi) ; l'autre \(autre) · plus long monologue : \(monologue)")
        l.append("Tics : \(ticsTotal)" + tics.map { " · \($0.mot) × \($0.nombre)" }.joined())
        l.append("Débit : \(debit)")
        switch humeur {
        case .courbe(let c):
            l.append("Humeur de l'échange : courbe de \(c.points.count) points" + c.moments.map { " · \($0.quand) \($0.nature.lowercased()), \($0.texte)" }.joined()
                + (c.suite.isEmpty ? "" : " · \(c.suite)"))
        case .coupee(let phrase), .vide(let phrase):
            l.append("Humeur de l'échange : \(phrase)")
        }
        l.append(pied)
        return l
    }
}
