import Foundation

/// Un appel écrit à l'avance : ce qui se dit, ce que le conseiller répondrait, ce qui tombe en panne,
/// et ce qu'on s'attend à voir. Sert au banc d'essai et à la démonstration dans l'encoche.
public struct Scenario: Codable, Sendable {
    public struct Replique: Codable, Sendable {
        public var voix: Voix
        public var texte: String
        /// Silence avant la phrase, en secondes. Négatif : elle coupe la précédente.
        public var avant: Double?
        /// Débit de cette phrase seule, en mots par seconde, s'il diffère de celui de l'appel (un passage dit vite).
        public var debit: Double?
    }

    /// Ce que le conseiller rejoué répond à la demande qui suit la réplique numéro `apres`.
    public struct Reponse: Codable, Sendable {
        public var apres: Int
        /// Temps de réponse simulé, en secondes.
        public var delai: Double?
        public var note: String?
        public var genre: GenreNote?
        public var sujet: String?
        public var objectifs: [Constat]?
        /// Si présent, la demande échoue avec cette raison.
        public var echec: String?
    }

    /// Une piste qui ne reçoit plus de son, de `de` à `a` (jusqu'à la fin si `a` manque).
    public struct Panne: Codable, Sendable {
        public var voix: Voix
        public var de: Double
        public var a: Double?
    }

    /// Une chose que le banc vérifie. Un seul champ parmi `note`, `ecartee`, `objectif`, `jamais`, `objection`,
    /// `interet`, `signal`, `humeur`, `tic`, `trac`, `carte`.
    public struct Attendu: Codable, Sendable {
        /// Un morceau d'une note qui doit apparaître…
        public var note: String?
        /// … après la fin de la réplique numéro `apres`…
        public var apres: Int?
        /// … et au plus `dans` secondes plus tard.
        public var dans: Double?
        /// Un morceau d'une note qui doit avoir été écartée.
        public var ecartee: String?
        /// L'identifiant d'un objectif qui doit être atteint à la fin.
        public var objectif: String?
        /// Un morceau de texte qui ne doit apparaître dans aucune note.
        public var jamais: String?
        /// Un morceau de la raison d'une objection qui doit avoir été entendue (avec `apres` : dans cette réplique-là).
        public var objection: String?
        /// Un morceau de la raison d'un signe d'intérêt qui doit avoir été entendu (même usage de `apres`).
        public var interet: String?
        /// Un morceau d'une objection ou d'un signe d'intérêt qui doit être passé à l'écran.
        public var signal: String?
        /// L'humeur à la fin de l'appel : « froid », « tiède », « chaud », ou « coupée » si elle ne doit pas être lue.
        public var humeur: String?
        /// Un tic de langage d'Antonin, compté exactement `fois` fois (au moins une fois si `fois` manque).
        public var tic: String?
        public var fois: Int?
        /// Un morceau d'un conseil sur la voix d'Antonin qui doit avoir été montré.
        public var trac: String?
        /// Un morceau de ce que la carte de fin d'appel doit dire (voir `Carte.lignes`).
        public var carte: String?
        /// Vrai si l'attente dépend de l'horloge simulée, à la seconde près, ou du texte exact du scénario : le banc audio ne la vérifie pas.
        public var simule: Bool?
    }

    public var preparation: Preparation
    /// Débit de parole simulé. 2,8 mots par seconde : une conversation posée.
    public var motsParSeconde: Double
    /// Temps que met la transcription à rendre une phrase après sa fin.
    public var latenceTranscription: Double
    public var repliques: [Replique]
    public var reponses: [Reponse]
    public var pannes: [Panne]
    public var attendus: [Attendu]

    private enum Cles: String, CodingKey {
        case preparation, motsParSeconde, latenceTranscription, repliques, reponses, pannes, attendus
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Cles.self)
        preparation = try c.decode(Preparation.self, forKey: .preparation)
        motsParSeconde = max(0.5, try c.decodeIfPresent(Double.self, forKey: .motsParSeconde) ?? 2.8)
        latenceTranscription = max(0, try c.decodeIfPresent(Double.self, forKey: .latenceTranscription) ?? 0.8)
        repliques = try c.decode([Replique].self, forKey: .repliques)
        reponses = try c.decodeIfPresent([Reponse].self, forKey: .reponses) ?? []
        pannes = try c.decodeIfPresent([Panne].self, forKey: .pannes) ?? []
        attendus = try c.decodeIfPresent([Attendu].self, forKey: .attendus) ?? []
    }

    public init(fichier: URL) throws {
        self = try JSONDecoder().decode(Scenario.self, from: Data(contentsOf: fichier))
    }

    /// Les phrases avec leurs instants, déduits du nombre de mots et des silences.
    public var paroles: [Parole] {
        var t = 1.0
        return repliques.map { r in
            let debut = max(0, t + (r.avant ?? 0.6))
            let fin = debut + max(0.4, Double(Texte.mots(r.texte).count) / max(0.5, r.debit ?? motsParSeconde))
            t = fin
            return Parole(voix: r.voix, debut: debut, fin: fin, texte: r.texte)
        }
    }

    public var duree: Double { (paroles.map(\.fin).max() ?? 0) + 4 }

    func enPanne(_ voix: Voix, de debut: Double, a fin: Double) -> Bool {
        pannes.contains { $0.voix == voix && debut < ($0.a ?? .infinity) && fin > $0.de }
    }

    /// Tout ce que les capteurs enverraient au moteur pendant cet appel, dans l'ordre.
    /// Une phrase dite pendant une panne de sa piste n'arrive jamais : c'est exactement ce qu'on veut détecter.
    public var chronologie: [Horodate] {
        var e: [Horodate] = []
        for p in paroles where !enPanne(p.voix, de: p.debut, a: p.fin) {
            e.append(Horodate(p.debut, .activite(p.voix, parle: true)))
            e.append(Horodate(p.fin, .activite(p.voix, parle: false)))
            e.append(Horodate(p.fin + latenceTranscription, .parole(p)))
        }
        for panne in pannes {
            e.append(Horodate(panne.de, .piste(panne.voix, vivante: false)))
            if let retour = panne.a { e.append(Horodate(retour, .piste(panne.voix, vivante: true))) }
        }
        return e.enumerated().sorted { ($0.element.t, $0.offset) < ($1.element.t, $1.offset) }.map(\.element)
    }

    /// Le numéro de la réplique à laquelle correspond une phrase entendue. Le texte exact d'abord ; sinon,
    /// pour une phrase passée par une vraie transcription (mots changés, phrase coupée en deux), la plus ressemblante.
    public func replique(pour p: Parole) -> Int? {
        let net = { (t: String) in t.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        if let exacte = repliques.indices.last(where: { net(repliques[$0].texte) == net(p.texte) }) { return exacte }
        guard Texte.motsCles(p.texte).count >= 3 else { return nil }
        var meilleure: (rang: Int, score: Double)?
        for (i, r) in repliques.enumerated() where r.voix == p.voix {
            let score = Texte.ressemblance(p.texte, r.texte)
            if score >= 0.6, score > (meilleure?.score ?? 0) { meilleure = (i, score) }
        }
        return meilleure?.rang
    }

    /// La réponse écrite pour cette demande : celle qui suit la dernière réplique entendue.
    public func reponse(pour d: DemandeConseil) -> (delai: Double, resultat: Result<ReponseConseil, ErreurConseil>) {
        let derniere = d.paroles.compactMap { replique(pour: $0) }.max()
        guard let r = reponses.first(where: { $0.apres == derniere }) else { return (1.2, .success(ReponseConseil())) }
        let delai = max(0, r.delai ?? 1.2)
        if let echec = r.echec { return (delai, .failure(.reseau(echec))) }
        let texte = (r.note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let note = texte.isEmpty ? nil : Suggestion(texte: texte, genre: r.genre ?? .question, sujet: r.sujet ?? "", source: .conseiller)
        return (delai, .success(ReponseConseil(note: note, constats: r.objectifs ?? [])))
    }
}

/// Le conseiller du rejeu : il répond ce que le scénario a prévu, après le délai prévu.
public struct ConseillerRejoue: Conseiller {
    public let scenario: Scenario
    /// Le rejeu peut aller plus vite que la vraie vie : les délais sont divisés d'autant.
    public let vitesse: Double
    public var nom: String { "rejeu" }

    public init(_ scenario: Scenario, vitesse: Double = 1) {
        self.scenario = scenario
        self.vitesse = max(0.1, vitesse)
    }

    public func conseiller(_ demande: DemandeConseil) async throws -> ReponseConseil {
        let r = scenario.reponse(pour: demande)
        try await Task.sleep(nanoseconds: UInt64(r.delai / vitesse * 1_000_000_000))
        return try r.resultat.get()
    }
}

/// Rejoue un scénario avec une horloge simulée : quatre minutes d'appel en quelques millisecondes,
/// et toujours le même résultat.
public enum Rejeu {
    public struct Trace: Sendable {
        public var seance: Seance
        /// Les phrases du scénario avec leurs vrais instants (la vérité, indépendante du moteur).
        public var paroles: [Parole]
        /// Les demandes faites au conseiller : numéro, instant, temps de réponse.
        public var demandes: [(numero: Int, t: Double, delai: Double)]
    }

    public static func jouer(_ s: Scenario, reglages: Reglages = Reglages(), pas: Double = 0.1, conseiller: Bool = true) -> Trace {
        jouer(s, chronologie: s.chronologie, verite: s.paroles, duree: s.duree, reglages: reglages, pas: pas, conseiller: conseiller)
    }

    /// Le même rejeu sur des événements venus d'ailleurs (le banc audio : détection de voix et transcription réelles).
    /// `verite` donne les vrais instants des phrases, contre lesquels le verdict mesure.
    public static func jouer(
        _ s: Scenario, chronologie: [Horodate], verite: [Parole], duree: Double,
        reglages: Reglages = Reglages(), pas: Double = 0.1, conseiller: Bool = true,
        observateur: ((Double, Seance) -> Void)? = nil
    ) -> Trace {
        var seance = Seance(s.preparation, reglages: reglages, conseillerPresent: conseiller)
        var file = chronologie[...]
        var reponses: [Horodate] = []
        var demandes: [(numero: Int, t: Double, delai: Double)] = []
        let fin = duree

        func traiter(_ effets: [Effet]) {
            for case .demanderConseil(let d) in effets {
                let r = s.reponse(pour: d)
                demandes.append((d.numero, d.t, r.delai))
                switch r.resultat {
                case .success(let reponse): reponses.append(Horodate(d.t + r.delai, .conseil(reponse, demande: d.numero)))
                case .failure(let erreur): reponses.append(Horodate(d.t + r.delai, .conseilEchoue(demande: d.numero, raison: erreur.localizedDescription)))
                }
            }
        }

        var t = 0.0
        while t <= fin {
            while let h = file.first, h.t <= t {
                file.removeFirst()
                traiter(seance.recevoir(h))
            }
            let mures = reponses.filter { $0.t <= t }
            reponses.removeAll { $0.t <= t }
            for h in mures { traiter(seance.recevoir(h)) }
            traiter(seance.recevoir(.tic, a: t))
            observateur?(t, seance)
            t = ((t + pas) * 1000).rounded() / 1000
        }
        _ = seance.recevoir(.commande(.fin), a: fin)
        observateur?(fin, seance)
        return Trace(seance: seance, paroles: verite, demandes: demandes)
    }
}

/// Le résultat du banc d'essai : chaque attente, tenue ou non, avec ce qui a été mesuré.
public struct Verdict: Sendable {
    public struct Ligne: Sendable, Equatable {
        public var ok: Bool
        public var quoi: String
        public var mesure: String
    }

    public var lignes: [Ligne] = []
    public var reussi: Bool { lignes.allSatisfy(\.ok) }

    public var texte: String {
        lignes.map { "\($0.ok ? "ok   " : "RATÉ ") \($0.quoi)" + ($0.mesure.isEmpty ? "" : " · \($0.mesure)") }.joined(separator: "\n")
    }

    /// `audio` : le verdict porte sur un rejeu passé par le vrai son ; les attentes marquées `simule` sont sautées.
    public init(_ trace: Rejeu.Trace, _ s: Scenario, reglages: Reglages = Reglages(), audio: Bool = false) {
        let seance = trace.seance
        let montrees = seance.notes.historique
        func trouve(_ morceau: String) -> NoteAffichee? { montrees.first { Texte.simple($0.texte).contains(Texte.simple(morceau)) } }
        func tenir(_ ok: Bool, _ quoi: String, _ mesure: String = "") { lignes.append(Ligne(ok: ok, quoi: quoi, mesure: mesure)) }

        for a in s.attendus {
            if audio, a.simule == true { continue }
            if let morceau = a.note {
                guard let n = trouve(morceau) else { tenir(false, "note attendue : « \(morceau) »", "jamais montrée"); continue }
                var ok = true
                var mesure = "montrée à \(Texte.duree(n.depuis))"
                if let i = a.apres, trace.paroles.indices.contains(i) {
                    let ecart = n.depuis - trace.paroles[i].fin
                    mesure += String(format: ", %.1f s après la fin de la phrase", ecart)
                    ok = ecart >= 0 && ecart <= (a.dans ?? .infinity)
                    if let limite = a.dans { mesure += String(format: " (limite %.0f s)", limite) }
                    // Sur le vrai son, il faut près de quatre secondes pour détecter la fin de la phrase, la transcrire
                    // et recevoir la réponse du conseiller. Si Antonin a repris la parole entre-temps, la note attend
                    // exprès qu'il se taise : le délai se compte alors depuis ce silence, et la ligne le dit.
                    if audio, !ok, ecart >= 0, let limite = a.dans,
                        let reprise = trace.paroles.last(where: { $0.voix == .toi && $0.debut > trace.paroles[i].fin && $0.fin <= n.depuis }),
                        n.depuis - reprise.fin <= limite
                    {
                        ok = true
                        mesure += String(format: " ; retenue pendant qu'il parlait, sortie %.1f s après", n.depuis - reprise.fin)
                    }
                }
                tenir(ok, "note attendue : « \(morceau) »", mesure)
            }
            if let morceau = a.ecartee {
                let ligne = seance.journal.first { $0.texte.hasPrefix("note écartée") && Texte.simple($0.texte).contains(Texte.simple(morceau)) }
                tenir(ligne != nil && trouve(morceau) == nil, "note écartée : « \(morceau) »", ligne.map { "\(Texte.duree($0.t)) · \($0.texte)" } ?? "pas écartée")
            }
            if let morceau = a.signal {
                let n = seance.notes.releves.first { Texte.simple($0.texte).contains(Texte.simple(morceau)) }
                tenir(n != nil, "signal à l'écran : « \(morceau) »", n.map { "montré à \(Texte.duree($0.depuis))" } ?? "jamais montré")
            }
            if let id = a.objectif {
                let preuve = seance.objectifs.preuves[id]
                tenir(preuve != nil, "objectif atteint : \(id)", preuve.map { "à \(Texte.duree($0.a)), par \($0.par.rawValue)" } ?? "non atteint")
            }
            if let morceau = a.jamais {
                tenir(trouve(morceau) == nil, "jamais montrée : « \(morceau) »", trouve(morceau).map { "montrée à \(Texte.duree($0.depuis))" } ?? "")
            }
            for (genre, morceau, nom) in [(SignalHumeur.Genre.objection, a.objection, "objection"), (.interet, a.interet, "signe d'intérêt")] {
                guard let morceau else { continue }
                let signal = seance.humeur.signaux.first { s in
                    guard s.genre == genre, Texte.simple(s.raison).contains(Texte.simple(morceau)) else { return false }
                    guard let i = a.apres, trace.paroles.indices.contains(i) else { return true }
                    return s.t >= trace.paroles[i].debut - 0.5 && s.t <= trace.paroles[i].fin
                }
                tenir(signal != nil, "\(nom) entendu : « \(morceau) »", signal.map { "à \(Texte.duree($0.t)) · \($0.raison)" } ?? "pas entendu")
            }
            if let attendue = a.humeur {
                if Texte.simple(attendue).hasPrefix("coupe") {
                    let rien = seance.humeur.historique.isEmpty && seance.humeur.signaux.isEmpty
                    tenir(seance.humeur.coupure != nil && rien, "humeur de l'échange coupée", seance.humeur.coupure?.phrase ?? "elle a été lue")
                } else {
                    let finale = seance.humeur.actuelle
                    tenir(finale.map { Texte.simple($0.etat.rawValue) == Texte.simple(attendue) } ?? false, "humeur à la fin : \(attendue)",
                          finale.map { "\($0.etat.mot) · \($0.raison)" } ?? (seance.humeur.coupure?.phrase ?? "rien de lu"))
                }
            }
            if let mot = a.tic {
                let tics = seance.tics
                let nombre = tics.detail.first { Texte.simple($0.mot) == Texte.simple(mot) }?.nombre ?? 0
                tenir(a.fois.map { $0 == nombre } ?? (nombre > 0), "tic compté : « \(mot) »" + (a.fois.map { " \($0) fois" } ?? ""),
                      "\(nombre) fois, \(tics.total) tics en tout")
            }
            if let morceau = a.trac {
                let conseil = seance.trac.conseils.first { Texte.simple($0.texte).contains(Texte.simple(morceau)) }
                tenir(conseil != nil, "conseil de voix : « \(morceau) »", conseil.map { "montré à \(Texte.duree($0.depuis)) · \($0.raison)" } ?? "jamais montré")
            }
        }

        // La carte de fin d'appel : ce qu'elle doit dire, et ce qu'elle ne dit jamais (le nom de l'autre).
        let carte = Carte(BilanChiffre(seance), date: nil)
        let surLaCarte = carte.lignes.joined(separator: "\n")
        for a in s.attendus {
            if audio, a.simule == true { continue }
            guard let morceau = a.carte else { continue }
            let ligne = carte.lignes.first { Texte.simple($0).contains(Texte.simple(morceau)) }
            tenir(ligne != nil, "la carte dit : « \(morceau) »", ligne.map { Texte.couper($0, a: 70) } ?? "absent de la carte")
        }
        // Cherché mot à mot dans la carte, sans passer par le code qui retire les noms : sinon il se jugerait lui-même.
        let prenom = s.preparation.interlocuteur.split { !$0.isLetter && $0 != "-" }.first.map(String.init) ?? ""
        if prenom.count > 2, prenom.first?.isUppercase == true {
            let ecrits = surLaCarte.split { !$0.isLetter && $0 != "-" }.filter { $0 == prenom || $0 == prenom.uppercased() }
            tenir(ecrits.isEmpty, "la carte ne nomme pas l'autre", "« \(prenom) » : \(ecrits.count) fois")
        }

        // Les règles qui valent pour tout appel, mesurées contre la vérité du scénario et non contre le moteur.
        let duConseiller = montrees.filter { $0.source != .regle }
        let pendant = duConseiller.filter { n in trace.paroles.contains { $0.voix == .toi && $0.debut <= n.depuis && n.depuis < $0.fin } }
        tenir(pendant.isEmpty, "aucune note du conseiller pendant qu'il parle", "\(pendant.count) sur \(duConseiller.count)")

        let longues = montrees.filter { $0.texte.count > reglages.longueurNote }
        tenir(longues.isEmpty, "toutes les notes tiennent en \(reglages.longueurNote) caractères", "la plus longue : \(montrees.map(\.texte.count).max() ?? 0)")

        var doublons = 0
        for (i, n) in duConseiller.enumerated() where duConseiller[..<i].contains(where: { Texte.ressemblance($0.texte, n.texte) >= reglages.ressemblanceMax }) {
            doublons += 1
        }
        tenir(doublons == 0, "aucune note répétée", "\(doublons) doublon(s)")

        let retenues = duConseiller.map(\.retenue).sorted()
        if let pire = retenues.last {
            tenir(pire <= reglages.attenteMax, "aucune note montrée après plus de \(Int(reglages.attenteMax)) s d'attente",
                  String(format: "attente médiane %.1f s, la plus longue %.1f s", retenues[retenues.count / 2], pire))
        }
        // Ce que l'app relève elle-même (objection, signe d'intérêt, conseil de voix) suit les mêmes règles.
        let releves = seance.notes.releves
        let releveEnParlant = releves.filter { n in trace.paroles.contains { $0.voix == .toi && $0.debut <= n.depuis && n.depuis < $0.fin } }
        tenir(releveEnParlant.isEmpty, "aucun signal ni conseil de voix pendant qu'il parle", "\(releveEnParlant.count) sur \(releves.count)")
        tenir(Set(releves.map(\.sujet)).count == releves.count, "aucun signal ni conseil de voix répété",
              releves.isEmpty ? "aucun montré" : releves.map { "\(Texte.duree($0.depuis)) \($0.texte)" }.joined(separator: " ; "))
        // Un conseil sur la voix ne s'affiche jamais par-dessus une note.
        let surUneNote = seance.trac.conseils.filter { c in
            montrees.contains { n in
                let retrait = seance.journal.first { $0.t >= n.depuis && $0.texte.hasPrefix("note retirée") && $0.texte.hasSuffix(n.texte) }?.t
                return n.depuis < c.depuis && c.depuis < min(retrait ?? .infinity, n.depuis + reglages.affichageMax)
            }
        }
        if !seance.trac.conseils.isEmpty {
            tenir(surUneNote.isEmpty, "aucun conseil de voix par-dessus une note", "\(surUneNote.count) sur \(seance.trac.conseils.count)")
        }
        let delais = trace.demandes.map(\.delai).sorted()
        if !delais.isEmpty {
            tenir(true, "\(trace.demandes.count) demandes au conseiller", String(format: "réponse médiane %.1f s (simulée)", delais[delais.count / 2]))
        }
    }
}
