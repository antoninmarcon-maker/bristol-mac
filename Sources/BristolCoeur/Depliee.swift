import Foundation

/// Ce que la casquette montre une fois dépliée, quand Antonin passe la souris dessus.
///
/// Dépliée, elle répond à trois besoins du milieu d'un appel : relire ce qui vient d'être dit (une note
/// partie trop vite, un chiffre, un nom), voir où en sont les objectifs et ce qui les prouve, et agir sans
/// chercher un raccourci. Comme pour `Affiche`, tout le texte se décide ici, sans dessin.
public struct Depliee: Sendable, Equatable {
    /// Qui a écrit une ligne du fil.
    public enum Auteur: Sendable, Equatable {
        case toi
        case eux
        /// Une note montrée dans l'encoche, avec la forme qu'elle avait.
        case note(Affiche.Forme)
    }

    /// Une ligne du fil de l'appel : une phrase entendue ou une note montrée.
    public struct Entree: Sendable, Equatable, Identifiable {
        public var id: String
        /// L'instant, écrit « 2:14 ».
        public var quand: String
        public var auteur: Auteur
        /// « Toi », le prénom de l'autre, ou rien pour une note.
        public var nom: String
        public var texte: String
    }

    /// Un objectif avec ce qui le prouve.
    public struct Detail: Sendable, Equatable, Identifiable {
        public var id: String
        public var texte: String
        public var atteint: Bool
        /// La phrase qui le prouve, entre guillemets, ou « coché à la main ». Vide tant qu'il reste à obtenir.
        public var preuve: String
        /// L'instant de la preuve, écrit « 2:14 ». Vide tant qu'il reste à obtenir.
        public var quand: String
    }

    /// Une touche de la casquette dépliée.
    public enum Touche: String, Sendable, Equatable, CaseIterable, Identifiable {
        case pause, reprendre, note, garder, refermer, terminer, annonce, dossier, carte

        public var id: String { rawValue }

        /// Le mot écrit sur la touche.
        public var libelle: String {
            switch self {
            case .pause: return "Pause"
            case .reprendre: return "Reprendre"
            case .note: return "Une note"
            case .garder: return "Garder ouvert"
            case .refermer: return "Refermer"
            case .terminer: return "Terminer"
            case .annonce: return "Annonce faite"
            case .dossier: return "Ouvrir le dossier"
            case .carte: return "Voir la carte"
            }
        }

        /// Le mot qui remplace le libellé quand la touche attend une seconde pression. `nil` : elle agit du premier coup.
        public var confirmation: String? { self == .terminer ? "Confirmer" : nil }

        /// Le mot qui remplace le libellé un instant après la pression, quand rien d'autre ne montre qu'elle a été prise.
        public var accuse: String? { self == .note ? "Note demandée" : nil }

        /// La place de la touche dans la rangée. Deux touches qui se remplacent (« Pause » et « Reprendre »,
        /// « Garder ouvert » et « Refermer ») ont la même : le dessin garde la même plaque.
        public var place: String {
            switch self {
            case .pause, .reprendre: return "ecoute"
            case .garder, .refermer: return "epingle"
            case .note, .terminer, .annonce, .dossier, .carte: return rawValue
            }
        }

        /// Tous les mots que cette place peut porter. La plaque prend la largeur du plus long : quand le mot
        /// change, les touches voisines ne glissent pas sous la souris.
        public var gabarit: [String] {
            switch self {
            case .pause, .reprendre: return [Touche.pause.libelle, Touche.reprendre.libelle]
            case .garder, .refermer: return [Touche.garder.libelle, Touche.refermer.libelle]
            case .note, .terminer, .annonce, .dossier, .carte: return [libelle] + [confirmation, accuse].compactMap { $0 }
            }
        }

        /// Ce que la touche fait, en une phrase : ce que lit VoiceOver.
        public var aide: String {
            switch self {
            case .pause: return "Met l'écoute en pause : rien n'est transcrit ni écrit."
            case .reprendre: return "Reprend l'écoute."
            case .note: return "Demande une note au conseiller tout de suite."
            case .garder: return "Garde la casquette ouverte quand la souris s'en va."
            case .refermer: return "Replie la casquette."
            case .terminer: return "Termine l'appel et écrit le bilan. Demande une confirmation."
            case .annonce: return "Note que la transcription a été annoncée à l'autre personne."
            case .dossier: return "Ouvre le dossier de l'appel dans le Finder."
            case .carte: return "Ouvre la carte de fin d'appel, l'image que l'app vient d'écrire."
            }
        }
    }

    /// La dernière note partie, rappelée en haut en demi-teinte tant qu'aucune autre ne l'a remplacée : c'est
    /// elle qu'on vient relire quand on a levé les yeux trop tard. `nil` quand une note est affichée (elle se
    /// lit déjà en grand) et une fois l'appel terminé (la carte de fin a pris la place).
    public var rappel: Entree?
    /// Les dernières lignes de l'appel, la plus récente en bas.
    public var fil: [Entree]
    public var objectifs: [Detail]
    /// L'état de l'humeur de l'échange (chaud, tiède, froid). `nil` : coupée, ou rien d'entendu de l'autre.
    public var humeur: PointHumeur.Etat?
    /// Ce qui suit le mot « Humeur » : l'état et sa raison, ou pourquoi elle n'est pas lue.
    public var humeurTexte: String
    /// Ce qui suit le mot « Toi » : ta part de parole, ton débit, tes tics. Des comptes, rien d'autre.
    public var toiTexte: String
    /// Où est le conseiller en ce moment : « sur le serveur », « serveur injoignable… ». `nil` : pas de rangée.
    public var conseiller: String? = nil
    /// Les touches, dans l'ordre où elles s'alignent.
    public var touches: [Touche]
    /// Les touches dessinées mais éteintes : elles gardent leur place, une pression n'y fait rien.
    public var eteintes: Set<Touche>
    /// Ce que la rangée dit à la place des touches pendant que l'appel se termine.
    public var attente: String?
    /// Ce qu'on lit à la place du fil tant que rien n'a été entendu.
    public var vide: String?

    /// Largeur d'une ligne du fil, en caractères : sert à choisir combien de lignes tiennent.
    static let caracteresParLigne = 42
    /// Une phrase ne prend jamais plus de trois lignes : au-delà elle est coupée.
    static let lignesParEntree = 3
    /// Hauteur du fil, en lignes. Le compte est fait large : la vue lâche les entrées les plus anciennes
    /// si elles ne tiennent pas, alors qu'elle ne peut pas en inventer s'il en manque.
    static let lignesDuFil = 9

    /// - Parameters:
    ///   - epinglee: la casquette est gardée ouverte (la touche propose alors de la refermer).
    ///   - dossier: l'appel s'écrit dans un dossier qu'on peut ouvrir une fois terminé.
    ///   - finEnCours: la fin a été demandée, l'app attend les derniers mots de la transcription.
    ///   - carte: l'image de fin d'appel est écrite dans le dossier ; une touche l'ouvre une fois l'appel terminé.
    public init(_ s: Seance, epinglee: Bool = false, dossier: Bool = false, finEnCours: Bool = false, carte: Bool = false) {
        rappel = Self.derniereNote(s).map(Self.entree)
        fil = Self.tisser(s)
        vide = fil.isEmpty ? "Rien d'entendu pour l'instant." : nil

        objectifs = s.preparation.objectifs.map { o in
            guard let p = s.objectifs.preuves[o.id] else {
                return Detail(id: o.id, texte: o.texte, atteint: false, preuve: "", quand: "")
            }
            // Pour un objectif coché par ses indices, on garde le bout de phrase où l'indice a été entendu.
            let indice = p.par == .indices ? Texte.contient(p.texte, o.indices) : nil
            let preuve = p.par == .main ? p.texte : "«\u{00A0}" + Texte.extrait(p.texte, autour: indice, limite: 58) + "\u{00A0}»"
            return Detail(id: o.id, texte: o.texte, atteint: true, preuve: preuve, quand: Texte.duree(p.a))
        }

        humeur = s.humeur.actuelle?.etat
        if let coupure = s.humeur.coupure {
            humeurTexte = coupure.suite
        } else if let point = s.humeur.actuelle {
            humeurTexte = Texte.couper("\(SyntheseHumeur.Niveau(point.etat).mot) · \(point.raison)", a: Self.caracteresParRangee)
        } else {
            humeurTexte = "pas encore lue, l'autre n'a rien dit"
        }
        toiTexte = Self.toi(s)

        let epingle: Touche = epinglee ? .refermer : .garder
        eteintes = []
        attente = nil
        if s.terminee {
            touches = (carte ? [.carte] : []) + (dossier ? [.dossier] : []) + [epingle]
        } else if finEnCours {
            // Plus rien à commander : on dit ce qui se passe, pour que la touche pressée ne paraisse pas en panne.
            touches = [epingle]
            attente = "Je termine : j'attends les derniers mots."
        } else {
            var rangee: [Touche] = [s.enPause ? .reprendre : .pause]
            // Sans conseiller, demander une note ne donnerait rien : la touche n'existe pas.
            if s.conseillerPresent {
                rangee.append(.note)
                // En pause, le conseiller n'écoute pas : la touche garde sa place, éteinte.
                if s.enPause { eteintes.insert(.note) }
            }
            rangee.append(epingle)
            rangee.append(.terminer)
            // La touche de l'annonce vient en dernier : quand elle disparaît, aucune autre ne change de place.
            if !s.annoncee { rangee.append(.annonce) }
            touches = rangee
        }
    }

    /// Ce qu'une rangée « Humeur » ou « Toi » peut porter sans être coupée sous l'encoche la plus étroite (150 points).
    static let caracteresParRangee = 72

    /// « 54 % de la parole · 170 mots par minute · 5 tics, surtout « du coup » ».
    static func toi(_ s: Seance) -> String {
        guard s.paroles.contains(where: { $0.voix == .toi }), let part = Mesures(s.paroles).partToi else { return "tu n'as encore rien dit" }
        var morceaux = ["\(Int((part * 100).rounded())) % de la parole"]
        if let debit = s.trac.debitRecent { morceaux.append("\(SuiviTrac.arrondi(debit)) mots par minute") }
        if let premier = s.tics.plusFrequent {
            morceaux.append("\(s.tics.total) tic\(s.tics.total > 1 ? "s" : "")" + (s.tics.total > 1 ? ", surtout" : " :") + " « \(premier.mot) »")
        } else {
            morceaux.append("aucun tic")
        }
        return Texte.couper(morceaux.joined(separator: " · "), a: caracteresParRangee)
    }

    /// Le fil : les phrases entendues et les notes montrées, mêlées dans l'ordre du temps. On garde les plus
    /// récentes, autant qu'il en tient dans la hauteur du fil.
    static func tisser(_ s: Seance) -> [Entree] {
        var brutes: [(t: Double, entree: Entree)] = []
        let autre = prenom(s.preparation.interlocuteur)
        // Chaque entrée prend au moins une ligne : les dernières phrases et les dernières notes suffisent, on ne
        // relit pas tout l'appel à chaque rafraîchissement. Les phrases sont rangées par instant dans la séance.
        for p in s.paroles.suffix(lignesDuFil) {
            let nom = p.voix == .toi ? Voix.toi.etiquette : autre
            let texte = Texte.couper(p.texte, a: caracteresParLigne * lignesParEntree - nom.count - 3)
            guard !texte.isEmpty else { continue }
            brutes.append((
                p.debut,
                Entree(
                    id: "p-\(p.voix.rawValue)-\(Int((p.debut * 10).rounded()))", quand: Texte.duree(p.debut),
                    auteur: p.voix == .toi ? .toi : .eux, nom: nom, texte: texte)
            ))
        }
        // La note qui se lit en haut (celle qui est affichée, ou la dernière partie quand il n'y en a pas)
        // n'est pas répétée dans le fil : elle y entre quand une autre prend sa place.
        let enHaut = s.notes.affichee ?? derniereNote(s)
        for n in s.notes.historique.suffix(lignesDuFil + 1) where n != enHaut {
            brutes.append((n.depuis, entree(n)))
        }
        // Tri stable : à instant égal, l'ordre d'arrivée est gardé.
        let rangees = brutes.enumerated()
            .sorted { $0.element.t != $1.element.t ? $0.element.t < $1.element.t : $0.offset < $1.offset }
            .map { $0.element.entree }

        var gardees: [Entree] = []
        var lignes = 0
        for entree in rangees.reversed() {
            let cout = Self.lignes(entree)
            if !gardees.isEmpty, lignes + cout > lignesDuFil { break }
            gardees.append(entree)
            lignes += cout
        }
        // Deux lignes nées au même dixième de seconde auraient le même identifiant : la seconde est numérotée.
        var vus: [String: Int] = [:]
        return gardees.reversed().map { entree in
            var entree = entree
            let deja = vus[entree.id, default: 0]
            vus[entree.id] = deja + 1
            if deja > 0 { entree.id += "-\(deja)" }
            return entree
        }
    }

    /// La dernière note partie, quand aucune n'est affichée et que l'appel n'est pas terminé.
    static func derniereNote(_ s: Seance) -> NoteAffichee? {
        guard !s.terminee, s.notes.affichee == nil else { return nil }
        return s.notes.historique.last
    }

    /// Une note montrée dans l'encoche, écrite comme une ligne du fil.
    static func entree(_ n: NoteAffichee) -> Entree {
        let forme = Affiche.Forme(n.genre)
        return Entree(id: "n-\(Int((n.depuis * 10).rounded()))", quand: Texte.duree(n.depuis), auteur: .note(forme), nom: "", texte: n.texte)
    }

    /// Le nombre de lignes qu'une entrée prendra, à peu près.
    static func lignes(_ entree: Entree) -> Int {
        let longueur = entree.texte.count + (entree.nom.isEmpty ? 2 : entree.nom.count + 2)
        return min(lignesParEntree, max(1, (longueur + caracteresParLigne - 1) / caracteresParLigne))
    }

    /// Le prénom de l'autre, tiré de la fiche : « Claire » pour « Claire, gérante de l'atelier ».
    /// Sans prénom lisible (« Un prospect », « Dr Martin »), on écrit « Eux », comme dans les fichiers de l'appel.
    static func prenom(_ interlocuteur: String) -> String {
        let debut = interlocuteur.trimmingCharacters(in: .whitespacesAndNewlines)
        let mot = String(debut.prefix { $0.isLetter || $0 == "-" || $0 == "'" || $0 == "’" })
        guard mot.count >= 2, mot.count <= 14, mot.first?.isUppercase == true else { return Voix.eux.etiquette }
        guard !pasUnPrenom.contains(Texte.simple(mot)), !Texte.simple(mot).hasPrefix("l'"), !Texte.simple(mot).hasPrefix("d'") else {
            return Voix.eux.etiquette
        }
        return mot
    }

    /// Ce qui ouvre une fiche sans être un prénom : les articles et les titres.
    static let pasUnPrenom: Set<String> = [
        "un", "une", "le", "la", "les", "des", "mon", "ma", "mes", "notre", "nos", "dr", "docteur", "me", "maitre", "mme", "mlle", "mr",
        "mm", "madame", "mademoiselle", "monsieur", "messieurs", "pr", "professeur", "client", "cliente", "prospect", "responsable",
        "gerant", "gerante", "directeur", "directrice", "societe", "entreprise", "equipe",
    ]
}
