import Foundation

/// Le « bilan chiffré » : tout ce que l'app a compté sur un appel, dans une seule structure.
///
/// Elle est calculée à la fin de l'appel, sans modèle, et écrite dans `bilan.json` à côté de `bilan.md` et de
/// `seance.json`. La carte de fin d'appel la dessine ; `bilan.md` en reprend les lignes en clair. Rien ici ne
/// change les fichiers que lit le skill `/bristol` (`agent-feed.md`, `notes.md`, `summary.md`).
public struct BilanChiffre: Codable, Sendable, Equatable {
    /// Une ligne de la note : ce qu'elle ajoute ou retire, et pourquoi, en clair.
    public struct Raison: Codable, Sendable, Equatable {
        public var points: Int
        public var texte: String
    }

    /// La note de l'appel. `sur10` est `nil` quand rien n'a été transcrit : on ne note pas ce qu'on n'a pas entendu.
    public struct Note: Codable, Sendable, Equatable {
        public var sur10: Int?
        public var raisons: [Raison]
        /// Ce qui rend la note moins sûre (une partie de l'appel non entendue, par exemple). Vide le plus souvent.
        public var reserves: [String]
        /// La formule, en une phrase, pour qu'on puisse la refaire à la main. Elle ne cite que les règles de cet appel.
        public var formule: String
        /// D'où part la note : 10 moins les points que cet appel pouvait rapporter. Tout réussi donne donc toujours 10.
        public var depart: Int?
    }

    public struct ObjectifCompte: Codable, Sendable, Equatable {
        public var id: String
        public var texte: String
        public var atteint: Bool
        /// L'instant où il a été obtenu, la phrase qui le prouve, et qui l'a constaté (indices, conseiller, main).
        public var a: Double?
        public var preuve: String?
        public var par: String?
        /// `false` quand rien ne pouvait le cocher pendant l'appel : aucun indice sur la fiche et pas de conseiller.
        /// Le bilan dit alors « non suivi », pas « pas obtenu », et ne le compte pas dans la note (appel du
        /// 28/12/2026 : 0 sur 3 annoncé alors que deux objectifs étaient obtenus, personne ne pouvait le constater).
        public var suivi: Bool?
    }

    /// Vrai si quelque chose pouvait cocher cet objectif pendant l'appel sans la main d'Antonin.
    public static func suivable(_ o: Objectif, conseillerPresent: Bool) -> Bool {
        conseillerPresent || !o.indices.isEmpty
    }

    public struct TempsDeParole: Codable, Sendable, Equatable {
        /// Part du temps de parole prise par Antonin, de 0 à 1. `nil` si rien n'a été transcrit.
        public var partToi: Double?
        public var secondesToi: Double
        public var secondesEux: Double
        public var questionsToi: Int
        public var questionsEux: Int
    }

    public struct Monologue: Codable, Sendable, Equatable {
        /// Le plus long passage d'Antonin sans rendre la parole, en secondes, et l'instant où il a commencé.
        public var duree: Double
        public var debut: Double?
    }

    public struct HumeurDeLAppel: Codable, Sendable, Equatable {
        public var active: Bool
        /// Si elle était coupée, la phrase qui dit pourquoi. C'est elle qu'on affiche à la place de la courbe.
        public var coupure: String?
        public var courbe: [PointHumeur]
        public var signaux: [SignalHumeur]
        public var finale: PointHumeur?
    }

    public struct VoixDAntonin: Codable, Sendable, Equatable {
        /// La voix d'Antonin : son débit au début de l'appel et en moyenne (mots par minute), et les conseils montrés.
        public var debitDeBase: Double?
        public var debitMoyen: Double?
        public var conseils: [ConseilTrac]
    }

    /// Un moment à retrouver dans la transcription.
    public struct Moment: Codable, Sendable, Equatable {
        public enum Genre: String, Codable, Sendable { case objection, interet, objectif, monologue, voix, coupure }
        public var t: Double
        public var genre: Genre
        public var texte: String
    }

    public var version = 1
    public var titre: String
    public var interlocuteur: String
    public var type: TypeAppel
    public var duree: Double
    public var note: Note
    public var objectifs: [ObjectifCompte]
    public var parole: TempsDeParole
    public var monologue: Monologue
    public var tics: Tics
    public var humeur: HumeurDeLAppel
    public var voix: VoixDAntonin
    /// Les moments marquants, dans l'ordre de l'appel.
    public var moments: [Moment]

    /// Sous ces durées, l'appel est trop court pour une note : elle ne dirait que le hasard.
    static let paroleMinimale = 60.0

    /// Ce que cet appel pouvait rapporter, et la formule écrite avec ces règles-là seulement.
    static func bareme(objectifs: Bool, ecoute: Bool, humeur: Bool) -> (depart: Int, formule: String) {
        let possibles = (objectifs ? 3 : 0) + (ecoute ? 1 : 0) + 1 + (humeur ? 1 : 0)
        var regles: [String] = []
        if objectifs { regles.append("Objectifs obtenus : jusqu'à +3.") }
        if ecoute { regles.append("Parole laissée à l'autre : +1, −1 au-delà de 65 % pour toi.") }
        regles.append("Aucun long monologue : +1, −1 au-delà du double de la limite.")
        if humeur { regles.append("L'échange s'ouvre à la fin : +1, se ferme : −1.") }
        regles.append("Plus de 4 tics par minute : −1. Transcription non annoncée : −1.")
        return (10 - possibles, "On part de \(10 - possibles). " + regles.joined(separator: " ") + " Le tout entre 0 et 10, sans décimale.")
    }

    static func ecoute(_ type: TypeAppel) -> Bool { type == .prospect || type == .client || type == .expert }

    public init(_ s: Seance) {
        let p = s.preparation
        let mesures = Mesures(s.paroles)
        titre = p.titre
        interlocuteur = p.interlocuteur
        type = p.type
        duree = s.t

        objectifs = p.objectifs.map { o in
            let preuve = s.objectifs.preuves[o.id]
            return ObjectifCompte(
                id: o.id, texte: o.texte, atteint: preuve != nil, a: preuve?.a,
                preuve: preuve.flatMap { $0.par == .main || $0.texte == SuiviObjectifs.apresCoup ? nil : $0.texte }, par: preuve?.par.rawValue,
                suivi: preuve == nil && !Self.suivable(o, conseillerPresent: s.conseillerPresent) ? false : nil)
        }
        parole = TempsDeParole(
            partToi: mesures.partToi, secondesToi: mesures.paroleToi, secondesEux: mesures.paroleEux,
            questionsToi: mesures.questionsToi, questionsEux: mesures.questionsEux)
        monologue = Monologue(duree: s.plusLongMonologue, debut: s.debutPlusLongMonologue)
        tics = s.tics
        humeur = HumeurDeLAppel(
            active: s.humeur.active, coupure: s.humeur.coupure?.phrase, courbe: s.humeur.historique,
            signaux: s.humeur.signaux, finale: s.humeur.actuelle)
        voix = VoixDAntonin(debitDeBase: s.trac.base.debit, debitMoyen: s.trac.debitMoyen, conseils: s.trac.conseils)

        var m: [Moment] = []
        for signal in s.humeur.signaux {
            m.append(Moment(t: signal.t, genre: signal.genre == .objection ? .objection : .interet, texte: signal.raison))
        }
        for o in objectifs where o.atteint {
            m.append(Moment(t: o.a ?? 0, genre: .objectif, texte: "Objectif obtenu : \(o.texte)"))
        }
        if s.plusLongMonologue >= 30, let debut = s.debutPlusLongMonologue {
            m.append(Moment(t: debut, genre: .monologue, texte: "\(Texte.dureePrecise(s.plusLongMonologue)) sans lui rendre la parole"))
        }
        for c in s.trac.conseils { m.append(Moment(t: c.depuis, genre: .voix, texte: "\(c.texte) \(c.raison)")) }
        for i in s.incidents {
            let piste = i.voix == .eux ? "l'autre côté" : "ton micro"
            m.append(Moment(t: i.de, genre: .coupure, texte: "Plus de son pour \(piste)" + (i.a.map { " pendant \(Texte.dureePrecise($0 - i.de))" } ?? "")))
        }
        // À instant égal, l'ordre d'écriture ci-dessus est gardé : le résultat est le même d'un calcul à l'autre.
        moments = m.enumerated().sorted { ($0.element.t, $0.offset) < ($1.element.t, $1.offset) }.map(\.element)

        note = Self.noter(s, mesures: mesures, tics: tics)
    }

    /// La note sur 10 et ses raisons. Des points entiers, peu de règles, chacune dite en clair : on doit pouvoir la
    /// refaire de tête en lisant la carte. Ce n'est pas un jugement sur l'appel, c'est un résumé de ce qui a été compté.
    static func noter(_ s: Seance, mesures: Mesures, tics: Tics) -> Note {
        let ecoute = Self.ecoute(s.preparation.type)
        let bareme = Self.bareme(objectifs: !s.preparation.objectifs.isEmpty, ecoute: ecoute, humeur: s.humeur.active)
        func sansNote(_ raison: String) -> Note { Note(sur10: nil, raisons: [], reserves: [raison], formule: bareme.formule, depart: nil) }
        guard !s.paroles.isEmpty else { return sansNote("Rien n'a été transcrit : pas de note.") }
        guard mesures.paroleToi > 0, mesures.paroleEux > 0 else {
            return sansNote("Une seule des deux voix a été transcrite : pas de note.")
        }
        guard mesures.paroleToi + mesures.paroleEux >= paroleMinimale else {
            return sansNote("Appel trop court, moins d'une minute de parole : pas de note.")
        }
        var raisons: [Raison] = []
        func compter(_ points: Int, _ texte: String) { raisons.append(Raison(points: points, texte: texte)) }

        // Un objectif que rien ne pouvait cocher (pas d'indice, pas de conseiller) et qu'Antonin n'a pas coché ne
        // compte ni pour ni contre : on ne sait pas.
        let atteints = s.objectifs.atteints.count
        let nonSuivis = s.preparation.objectifs.filter {
            s.objectifs.preuves[$0.id] == nil && !Self.suivable($0, conseillerPresent: s.conseillerPresent)
        }.count
        let prevus = s.preparation.objectifs.count - nonSuivis
        if s.preparation.objectifs.isEmpty {
            compter(0, "Aucun objectif n'était fixé.")
        } else if prevus == 0 {
            compter(0, nonSuivis == 1 ? "Ton objectif n'a pas été suivi : à cocher à la main." : "Tes \(nonSuivis) objectifs n'ont pas été suivis : à cocher à la main.")
        } else {
            let points = Int((3 * Double(atteints) / Double(prevus)).rounded())
            compter(points, atteints == prevus ? (prevus == 1 ? "Ton objectif est obtenu." : "Tes \(prevus) objectifs sont obtenus.") : (atteints == 0 ? "Aucun objectif obtenu sur \(prevus)." : "Objectifs obtenus : \(atteints) sur \(prevus)."))
            if nonSuivis > 0 { compter(0, nonSuivis == 1 ? "Un objectif non suivi : sans indice ni conseiller." : "\(nonSuivis) objectifs non suivis : sans indice ni conseiller.") }
        }

        // Le partage de la parole ne se juge que là où l'on vient écouter l'autre. En entretien, c'est à Antonin de parler.
        if let part = mesures.partToi {
            let pourcent = Int((part * 100).rounded())
            if !ecoute {
                compter(0, "Tu as parlé \(pourcent) % du temps (non jugé pour ce type d'appel).")
            } else if part <= 0.5 {
                compter(1, "Tu as laissé parler : \(pourcent) % du temps pour toi.")
            } else if part <= 0.65 {
                compter(0, "Tu as parlé \(pourcent) % du temps.")
            } else {
                compter(-1, "Tu as beaucoup parlé : \(pourcent) % du temps.")
            }
        }

        let limite = s.reglages.monologueMax
        let long = s.plusLongMonologue
        if long <= limite {
            compter(1, "Aucun long monologue : \(Texte.dureePrecise(long)) au plus.")
        } else if long <= 2 * limite {
            compter(0, "Un passage de \(Texte.dureePrecise(long)) sans lui rendre la parole.")
        } else {
            compter(-1, "Un très long passage sans lui rendre la parole : \(Texte.dureePrecise(long)).")
        }

        if let finale = s.humeur.actuelle {
            switch finale.etat {
            case .chaud: compter(1, "L'échange s'ouvre à la fin : \(finale.raison).")
            case .tiede: compter(0, "Échange neutre à la fin : \(finale.raison).")
            case .froid: compter(-1, "L'échange se ferme à la fin : \(finale.raison).")
            }
        }

        if let rythme = tics.parMinute, rythme > 4, let premier = tics.plusFrequent {
            compter(-1, "Beaucoup de tics : \(Self.virgule(rythme)) par minute, surtout « \(premier.mot) ».")
        } else if tics.total > 0, let premier = tics.plusFrequent {
            compter(0, "\(tics.total) tic\(tics.total > 1 ? "s" : "") de langage, surtout « \(premier.mot) ».")
        }

        if !s.annoncee {
            if s.preparation.annonceVerifiable {
                compter(-1, "Tu n'as pas annoncé la transcription.")
            } else {
                compter(0, "Annonce de la transcription non vérifiable : le suivi a démarré \(Texte.dureeParlee(s.preparation.retard)) après le début.")
            }
        }

        var reserves: [String] = []
        let manque = Self.reunion(s.incidents.map { (de: $0.de, a: $0.a ?? s.t) })
        if s.t > 0, manque / s.t > 0.1 {
            reserves.append("L'app n'a pas tout entendu (\(Texte.dureePrecise(manque)) de coupure) : note à prendre avec prudence.")
        }
        if let coupure = s.humeur.coupure { reserves.append(coupure.phrase) }

        return Note(
            sur10: Self.total(bareme.depart, raisons), raisons: raisons, reserves: reserves, formule: bareme.formule, depart: bareme.depart)
    }

    static func total(_ depart: Int, _ raisons: [Raison]) -> Int { min(10, max(0, depart + raisons.reduce(0) { $0 + $1.points })) }

    /// La durée couverte par des intervalles : deux pistes coupées en même temps ne comptent qu'une fois.
    static func reunion(_ intervalles: [(de: Double, a: Double)]) -> Double {
        var total = 0.0
        var fin = -Double.infinity
        for i in intervalles.sorted(by: { $0.de < $1.de }) where i.a > fin {
            total += i.a - max(i.de, fin)
            fin = i.a
        }
        return total
    }

    /// Le même bilan, débarrassé de l'humeur et de ses signaux si le type de l'appel ne les permet pas. Le type d'un
    /// appel passé se corrige dans `bilan.json` ; la carte refaite suit, note comprise.
    public func sansHumeurInterdite() -> BilanChiffre {
        guard type == .entretien || type == .autre, let coupure = SuiviHumeur.coupure(pour: type) else { return self }
        guard humeur.active || !humeur.courbe.isEmpty || !humeur.signaux.isEmpty || humeur.coupure == nil else { return self }
        var b = self
        b.humeur = HumeurDeLAppel(active: false, coupure: coupure.phrase, courbe: [], signaux: [], finale: nil)
        b.moments.removeAll { $0.genre == .objection || $0.genre == .interet }
        guard b.note.sur10 != nil else { return b }
        b.note.raisons.removeAll { $0.texte.hasPrefix("Échange ") }
        // Le partage de la parole n'est pas jugé non plus pour ces appels.
        for i in b.note.raisons.indices where b.note.raisons[i].texte.hasPrefix("Tu as laissé parler") || b.note.raisons[i].texte.hasPrefix("Tu as beaucoup parlé") {
            let pourcent = Int(((parole.partToi ?? 0) * 100).rounded())
            b.note.raisons[i] = Raison(points: 0, texte: "Tu as parlé \(pourcent) % du temps (non jugé pour ce type d'appel).")
        }
        let bareme = Self.bareme(objectifs: !objectifs.isEmpty, ecoute: false, humeur: false)
        b.note.depart = bareme.depart
        b.note.formule = bareme.formule
        b.note.sur10 = Self.total(bareme.depart, b.note.raisons)
        b.note.reserves.append(coupure.phrase)
        return b
    }

    /// « 4,5 » : la virgule française, une décimale.
    static func virgule(_ x: Double) -> String {
        String(format: "%.1f", x).replacingOccurrences(of: ".", with: ",")
    }

    /// Le fichier `bilan.json`, lisible à l'œil et stable d'une écriture à l'autre.
    public func json() -> Data? {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try? e.encode(self)
    }

    /// Relit un `bilan.json`.
    public init(fichier: URL) throws {
        self = try JSONDecoder().decode(BilanChiffre.self, from: Data(contentsOf: fichier))
    }

    public enum Erreur: LocalizedError, Equatable {
        case tropRecent(Int)
        public var errorDescription: String? {
            switch self {
            case .tropRecent(let v): return "Ce bilan a été écrit par une version plus récente de l'app (format \(v)) : mets Bristol à jour."
            }
        }
    }

    /// Un champ absent (bilan d'une version précédente, fichier retouché) laisse sa case vide au lieu de faire perdre
    /// tout le bilan. Seule la durée est exigée : sans elle, ce n'est pas un bilan.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        guard version <= 1 else { throw Erreur.tropRecent(version) }
        duree = try c.decode(Double.self, forKey: .duree)
        titre = try c.decodeIfPresent(String.self, forKey: .titre) ?? ""
        interlocuteur = try c.decodeIfPresent(String.self, forKey: .interlocuteur) ?? ""
        type = TypeAppel.lire(try c.decodeIfPresent(String.self, forKey: .type) ?? "")
        note = try c.decodeIfPresent(Note.self, forKey: .note)
            ?? Note(sur10: nil, raisons: [], reserves: ["Pas de note dans ce bilan."], formule: "", depart: nil)
        objectifs = try c.decodeIfPresent([ObjectifCompte].self, forKey: .objectifs) ?? []
        parole = try c.decodeIfPresent(TempsDeParole.self, forKey: .parole)
            ?? TempsDeParole(partToi: nil, secondesToi: 0, secondesEux: 0, questionsToi: 0, questionsEux: 0)
        monologue = try c.decodeIfPresent(Monologue.self, forKey: .monologue) ?? Monologue(duree: 0, debut: nil)
        tics = try c.decodeIfPresent(Tics.self, forKey: .tics) ?? Tics([])
        humeur = try c.decodeIfPresent(HumeurDeLAppel.self, forKey: .humeur)
            ?? HumeurDeLAppel(active: false, coupure: "Humeur de l'échange absente de ce bilan.", courbe: [], signaux: [], finale: nil)
        voix = try c.decodeIfPresent(VoixDAntonin.self, forKey: .voix) ?? VoixDAntonin(debitDeBase: nil, debitMoyen: nil, conseils: [])
        moments = try c.decodeIfPresent([Moment].self, forKey: .moments) ?? []
    }

    /// Les sections que `bilan.md` ajoute à ses faits : la note, l'humeur, les tics, la voix, les moments marquants.
    public var lignes: [String] {
        var l: [String] = []
        l.append("## Note de l'appel")
        if let sur10 = note.sur10 {
            l.append("**\(sur10) sur 10.** La note part de \(note.depart ?? 4) ; voici ce qui l'a fait bouger :")
            for r in note.raisons {
                let signe = r.points > 0 ? "+\(r.points)" : r.points < 0 ? "−\(-r.points)" : "0"
                l.append("- \(signe) · \(r.texte)")
            }
        }
        for r in note.reserves { l.append("- \(r)") }
        l.append("")
        l.append("Formule : \(note.formule)")
        l.append("")

        l.append("## Humeur de l'échange")
        if let coupure = humeur.coupure {
            l.append(coupure)
        } else if humeur.courbe.isEmpty {
            l.append("Rien à lire : l'autre n'a rien dit, ou rien n'a été transcrit.")
        } else {
            l.append("D'après les mots de l'autre seulement, jamais sa voix.")
            // Un point par changement : la courbe complète est dans `bilan.json`.
            var dernier: PointHumeur.Etat?
            for point in humeur.courbe where point.etat != dernier {
                dernier = point.etat
                l.append("- \(Texte.duree(point.t)) · \(point.etat.mot) · \(point.raison)")
            }
            let objections = humeur.signaux.filter { $0.genre == .objection }
            let interets = humeur.signaux.filter { $0.genre == .interet }
            if !objections.isEmpty {
                l.append("")
                l.append("Objections (\(objections.count)) :")
                for o in objections { l.append("- \(Texte.duree(o.t)) · \(o.raison)") }
            }
            if !interets.isEmpty {
                l.append("")
                l.append("Signes d'intérêt (\(interets.count)) :")
                for i in interets { l.append("- \(Texte.duree(i.t)) · \(i.raison)") }
            }
        }
        l.append("")

        l.append("## Tes tics de langage")
        if tics.total == 0 {
            l.append("Aucun dans ce qui a été transcrit.")
        } else {
            let rythme = tics.parMinute.map { ", soit \(Self.virgule($0)) par minute de parole" } ?? ""
            l.append("\(tics.total) au total\(rythme) : " + tics.detail.map { "« \($0.mot) » \($0.nombre) fois" }.joined(separator: ", ") + ".")
        }
        l.append("La transcription n'écrit pas tous les « euh » : ce compte est un minimum.")
        l.append("")

        l.append("## Ta voix")
        if let base = voix.debitDeBase, let moyen = voix.debitMoyen {
            l.append("Débit : \(SuiviTrac.arrondi(base)) mots par minute au début, \(SuiviTrac.arrondi(moyen)) en moyenne.")
        } else {
            l.append("Pas assez de phrases pour mesurer ton débit.")
        }
        for c in voix.conseils { l.append("- \(Texte.duree(c.depuis)) · \(c.texte) \(c.raison).") }
        l.append("")

        l.append("## Moments marquants")
        if moments.isEmpty { l.append("Aucun.") }
        for m in moments { l.append("- \(Texte.duree(m.t)) · \(m.texte)") }
        l.append("")
        return l
    }
}
