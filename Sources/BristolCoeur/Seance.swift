import Foundation

/// Le moteur d'un appel. Il reçoit des événements horodatés et décide quoi montrer, et surtout quand.
///
/// Il ne lit ni l'heure, ni le micro, ni le réseau : tout lui arrive par `recevoir`. Les mêmes événements
/// redonnent donc toujours le même état. C'est ce qui permet les tests, le rejeu d'un appel et la reprise
/// après une coupure (on relit le journal de la séance et on se retrouve où on en était).
public struct Seance: Sendable {
    public enum EtatConseiller: Sendable, Equatable {
        /// Pas de conseiller : seules les règles locales parlent.
        case absent
        case pret
        /// Trois échecs de suite. La raison est celle du dernier.
        case muet(String)
    }

    /// Une piste qui n'a plus reçu de son, de `de` à `a` (encore coupée si `a` est nul).
    public struct Incident: Codable, Sendable, Equatable {
        public var voix: Voix
        public var de: Double
        public var a: Double?
    }

    public struct LigneJournal: Codable, Sendable, Equatable {
        public var t: Double
        public var texte: String
    }

    /// La fiche de l'appel. Seul son type peut changer en route, par « C'est un entretien ».
    public private(set) var preparation: Preparation
    public let reglages: Reglages
    public let conseillerPresent: Bool

    public private(set) var t = 0.0
    /// Les phrases entendues, rangées par instant de début.
    public private(set) var paroles: [Parole] = []
    public private(set) var notes = FileDeNotes()
    public private(set) var objectifs: SuiviObjectifs
    public private(set) var journal: [LigneJournal] = []
    public private(set) var incidents: [Incident] = []
    public private(set) var annoncee = false
    /// L'instant du dernier « au revoir », tant que l'autre n'a pas repris la parole.
    private var auRevoirA: Double?
    /// L'instant où chaque objectif a été coché (pas celui de la phrase qui le prouve, qui peut être plus ancienne).
    public private(set) var cochesA: [String: Double] = [:]
    public private(set) var enPause = false
    public private(set) var terminee = false
    /// Le plus long passage d'Antonin sans rendre la parole, mesuré à la fin de l'appel (voir `Monologue`).
    public private(set) var plusLongMonologue = 0.0
    /// L'instant où ce plus long monologue a commencé, pour le retrouver dans la transcription.
    public private(set) var debutPlusLongMonologue: Double?
    /// « Humeur de l'échange », d'après les mots de l'autre. Coupée en entretien : voir `SuiviHumeur`.
    public private(set) var humeur: SuiviHumeur
    /// Le suivi de la voix d'Antonin, et ses conseils. Voir `SuiviTrac`.
    public private(set) var trac = SuiviTrac()
    /// Ses tics de langage depuis le début de l'appel, comptés dans ses phrases seulement. Recomptés à chaque phrase
    /// d'Antonin, et non à chaque lecture : la casquette dépliée les relit plusieurs fois par seconde.
    public private(set) var tics = Tics([])
    /// Nombre de demandes envoyées au conseiller.
    public private(set) var demandes = 0
    public private(set) var etatConseiller: EtatConseiller

    // Qui parle, d'après le son.
    private var parle: [Voix: Bool] = [:]
    private var dernierSon: [Voix: Double] = [:]
    /// Les moments où chaque voix a parlé, d'après la détection sur le son. Le dernier est ouvert si elle parle encore.
    private var activites: [Voix: [Tour]] = [:]
    private var pistesCoupees: Set<Voix> = []
    private var premierSon: Double?
    private var parolesToiSansReponse = 0
    private var questionSansReponse = false
    /// Une phrase finie avant cet instant n'attend plus de réponse (reprise après une pause ou une coupure).
    private var plancherEchange = 0.0
    private var derniereParoleEux = -Double.infinity
    /// L'instant de la dernière alerte « Rends-lui la parole. » : elle ne revient que pour un nouveau monologue.
    private var alerteMonologue = -Double.infinity
    /// Les mises en pause : une phrase se juge sur l'instant où elle a été dite, pas sur celui où elle arrive.
    private var pauses: [Pause] = []

    private struct Pause: Sendable { var de: Double; var a: Double? }
    private struct Tour: Sendable { var de: Double; var a: Double? }
    static let margePause = 0.25

    /// Les alertes déjà données, pour ne pas les répéter.
    private var dejaAlerte: Set<String> = []

    // Cadence du conseiller.
    private var enVol: Vol?
    private var abandonnees: Set<Int> = []
    private var urgentes: Set<Int> = []
    private var demandeDue: Double?
    private var demandeSuspendue = false
    private var urgenceDue = false
    private var questionEnAttente: String?
    private var derniereDemande = -Double.infinity
    private var pauseConseilJusqua = 0.0
    private var echecsDeSuite = 0

    private struct Vol: Sendable { var numero: Int; var depuis: Double }

    static let prenomsConseiller: Set<String> = ["claude", "claud", "clode", "claudes", "clod"]

    public init(_ preparation: Preparation, reglages: Reglages = Reglages(), conseillerPresent: Bool = true) {
        self.preparation = preparation
        self.reglages = reglages
        self.conseillerPresent = conseillerPresent
        self.objectifs = SuiviObjectifs(preparation.objectifs)
        self.humeur = SuiviHumeur(preparation, reglages: reglages)
        self.etatConseiller = conseillerPresent ? .pret : .absent
    }

    // MARK: Entrée

    /// Fait avancer la séance d'un événement. Renvoie ce que le monde extérieur doit faire.
    public mutating func recevoir(_ h: Horodate) -> [Effet] { recevoir(h.e, a: h.t) }

    /// Une correction d'après l'appel : elle passe même sur une séance terminée, et ne touche que les objectifs.
    mutating func corrigerObjectif(_ c: Correction) -> Bool { objectifs.corriger(c, fin: t) }

    public mutating func recevoir(_ evenement: Evenement, a instant: Double) -> [Effet] {
        guard !terminee else { return [] }
        // Le temps ne recule jamais, même si deux sources d'événements se croisent.
        if instant.isFinite { t = max(t, instant) }
        var effets: [Effet] = []
        let dejaAtteints = objectifs.atteints
        // L'instant où chaque objectif a été coché, d'où que vienne la coche : l'encoche le fête quelques secondes.
        defer {
            let maintenant = objectifs.atteints
            for id in maintenant.subtracting(dejaAtteints) { cochesA[id] = t }
            for id in dejaAtteints.subtracting(maintenant) { cochesA[id] = nil }
        }

        switch evenement {
        case .parole(let p):
            if !ditEnPause(p) { entendre(p, &effets) }
        case .activite(let voix, let actif):
            if !enPause { noterActivite(voix, actif) }
        case .piste(let voix, let vivante):
            noterPiste(voix, vivante, &effets)
        case .suggestion(let s):
            guard !enPause else { break }
            if refusee(s, &effets) { break }
            effets += notes.proposer(s, a: t, atteints: objectifs.atteints, reglages: reglages)
        case .constat(let c):
            for o in objectifs.constater([c], a: t) {
                effets.append(.journal("objectif atteint : \(o.texte) (constat du conseiller)"))
            }
        case .conseil(let reponse, let numero):
            recevoirConseil(reponse, numero, &effets)
        case .conseilEchoue(let numero, let raison):
            if enVol?.numero == numero { enVol = nil }
            if !abandonnees.contains(numero) {
                effets.append(.journal("conseiller : \(raison)"))
                noterEchec(raison, &effets)
            }
        case .commande(let c):
            commander(c, &effets)
        case .coupure(let depuis):
            noterCoupure(depuis, &effets)
        case .mesureVoix(let fenetre):
            if !enPause, reglages.trac, fenetre.voix == .toi, seulAParler(de: fenetre.debut, a: fenetre.fin) {
                trac.mesurer(fenetre, reglages: reglages)
            }
        case .tic:
            break
        }

        if !terminee, !enPause {
            surveiller(&effets)
            // Le conseil sur la voix passe par la même file que les notes, après elles : c'est elle qui choisit le moment.
            if let conseil = trac.prendre(a: t, reglages: reglages) {
                relever(conseil.texte, .voix, conseil.genre.cle, &effets)
            }
            let montres = notes.avancer(a: t, toiParle: toiParle, atteints: objectifs.atteints, reglages: reglages)
            for case .montrer(let n) in montres where n.genre == .voix { trac.montrer(n.sujet, a: t) }
            effets += montres
            cadencer(&effets)
        }
        consigner(effets)
        return effets
    }

    // MARK: Lecture

    /// Antonin parle, ou vient de finir sa phrase.
    public var toiParle: Bool {
        if parle[.toi] == true { return true }
        guard let fin = dernierSon[.toi] else { return false }
        return t - fin < reglages.souffle
    }

    /// Vrai si la phrase a été dite pendant une pause : elle n'entre nulle part, même transcrite après la reprise.
    /// Une phrase dite avant la pause et transcrite pendant est gardée.
    public func ditEnPause(_ p: Parole) -> Bool {
        let debut = min(p.debut, p.fin), fin = max(p.debut, p.fin)
        return pauses.contains { pause in
            fin > pause.de + Self.margePause && debut < (pause.a ?? .infinity) - Self.margePause
        }
    }

    public func parleMaintenant(_ voix: Voix) -> Bool { parle[voix] == true }
    public func estCoupee(_ voix: Voix) -> Bool { pistesCoupees.contains(voix) }

    /// Temps restant sur la durée prévue. Négatif si l'appel déborde, nul s'il n'y a pas de durée prévue.
    public var reste: Double? { preparation.dureePrevue > 0 ? preparation.dureePrevue - t : nil }

    /// Durée du monologue en cours, zéro s'il n'y en a pas. Voir `Monologue`.
    public var monologue: Double { monologueEnCours?.duree ?? 0 }

    /// Le monologue en cours, d'après la détection de voix et ce qui est déjà transcrit.
    private var monologueEnCours: Monologue? {
        // Sans le son d'en face, on ne sait pas s'il a répondu : aucun monologue n'est compté.
        guard !pistesCoupees.contains(.eux), !enPause else { return nil }
        func tours(_ voix: Voix) -> [Monologue.Tour] {
            (activites[voix] ?? []).map { Monologue.Tour(de: $0.de, a: $0.a ?? t, mots: nil) } + Self.tours(paroles, voix)
        }
        guard let dernier = monologues(toi: tours(.toi), eux: tours(.eux)).last else { return nil }
        // Fini si l'autre a répondu depuis, ou si le silence dure.
        let repondu = tours(.eux).contains { $0.de >= dernier.fin - 0.05 && ($0.mots ?? 0) >= reglages.motsReponse }
        return repondu || t - dernier.fin > Monologue.silence ? nil : dernier
    }

    private static func tours(_ paroles: [Parole], _ voix: Voix) -> [Monologue.Tour] {
        paroles.filter { $0.voix == voix }.map { Monologue.Tour(de: $0.debut, a: $0.fin, mots: Texte.mots($0.texte).count) }
    }

    private func monologues(toi: [Monologue.Tour], eux: [Monologue.Tour]) -> [Monologue] {
        let phrases = paroles.filter { $0.voix == .toi }.sorted { $0.fin < $1.fin }
        let trous = pauses.map { (de: $0.de, a: $0.a ?? t) } + incidents.filter { $0.voix == .eux }.map { (de: $0.de, a: $0.a ?? t) }
        return Monologue.suite(
            toi: toi, eux: eux, questions: phrases.filter { Texte.estQuestion($0.texte) }.map(\.fin), phrases: phrases.map(\.fin),
            trous: trous, motsReponse: reglages.motsReponse)
    }

    /// Vrai si rien n'indique que la voix de l'autre ait pu entrer dans le micro pendant ce passage. Sans casque, le
    /// micro entend le haut-parleur : une phrase rangée sous « Toi » peut alors être la sienne. On ne la mesure pas
    /// non plus quand sa piste est coupée, puisqu'on ne peut plus savoir s'il parlait.
    func seulAParler(de debut: Double, a fin: Double) -> Bool {
        if pistesCoupees.contains(.eux) { return false }
        func commun(_ de: Double, _ a: Double) -> Double { max(0, min(fin, a) - max(debut, de)) }
        if incidents.contains(where: { $0.voix == .eux && commun($0.de, $0.a ?? t) > 0 }) { return false }
        // La détection signale un début et une fin après coup : mêmes corrections que `SonDuMicro`.
        let parActivite = (activites[.eux] ?? []).reduce(0.0) {
            $0 + commun($1.de - SonDuMicro.retardDebut, $1.a.map { $0 - SonDuMicro.retardFin } ?? .infinity)
        }
        let parPhrase = paroles.reduce(0.0) { $0 + ($1.voix == .eux ? commun($1.debut, $1.fin) : 0) }
        return max(parActivite, parPhrase) <= SonDuMicro.recouvrement
    }

    /// Le conseil sur la voix d'Antonin qui est à l'écran. `nil` la plupart du temps, et toujours en pause.
    public var conseilTrac: ConseilTrac? { notes.affichee?.genre == .voix ? trac.conseils.last : nil }

    // MARK: Phrases et activité

    private mutating func entendre(_ brute: Parole, _ effets: inout [Effet]) {
        var p = brute
        p.texte = p.texte.split { $0.isWhitespace }.joined(separator: " ")
        guard !p.texte.isEmpty, p.debut.isFinite, p.fin.isFinite else { return }
        if p.fin < p.debut { swap(&p.debut, &p.fin) }
        p.debut = max(0, p.debut)
        p.fin = max(p.debut, p.fin)

        let rang = paroles.lastIndex { $0.debut <= p.debut }.map { $0 + 1 } ?? 0
        paroles.insert(p, at: rang)
        dernierSon[p.voix] = max(dernierSon[p.voix] ?? 0, p.fin)
        if premierSon == nil { premierSon = p.debut }

        for o in objectifs.entendre(p) { effets.append(.journal("objectif atteint : \(o.texte)")) }

        // On se dit au revoir : si l'autre se tait ensuite, l'app proposera de terminer. S'il reprend, on oublie.
        if Self.auRevoir(p.texte) {
            auRevoirA = max(auRevoirA ?? 0, p.fin)
        } else if p.voix == .eux, let a = auRevoirA, p.debut > a + 8 {
            auRevoirA = nil
        }

        switch p.voix {
        case .toi:
            if !annoncee, Self.annonce(p.texte) {
                annoncee = true
                effets.append(.journal("transcription annoncée"))
            }
            // Une phrase transcrite en retard, à laquelle l'autre a déjà répondu, ne relance pas la question sans
            // réponse. Rien ne remonte non plus avant une pause ou une coupure.
            if p.fin > derniereParoleEux, p.fin >= plancherEchange {
                parolesToiSansReponse += 1
                if Texte.estQuestion(p.texte) { questionSansReponse = true }
            }
            if reglages.trac, seulAParler(de: p.debut, a: p.fin), let fenetre = FenetreVoix(enonce: p) { trac.mesurer(fenetre, reglages: reglages) }
            tics = Tics(paroles, liste: reglages.tics)
            if let question = Self.demandeDirecte(p.texte), conseillerPresent {
                questionEnAttente = question
                urgenceDue = true
            }
        case .eux:
            let mots = Texte.mots(p.texte).count
            derniereParoleEux = max(derniereParoleEux, p.fin)
            parolesToiSansReponse = 0
            questionSansReponse = false
            dejaAlerte.remove("silence")
            if mots >= reglages.motsMinPourDemander { demandeDue = t + reglages.delaiApresParole }
            // L'humeur ne lit que les mots de cette phrase. En entretien elle est coupée et ne renvoie rien.
            let avant = humeur.actuelle?.etat
            for signal in humeur.entendre(p, paroles: paroles) {
                effets.append(.journal((signal.genre == .objection ? "objection : " : "signe d'intérêt : ") + signal.raison))
                relever(signal.note, signal.genre == .objection ? .signalObjection : .signalInteret, signal.cle, &effets)
            }
            if let point = humeur.actuelle, point.etat != avant {
                effets.append(.journal("humeur de l'échange : \(point.etat.mot) (\(point.raison))"))
            }
        }
    }

    /// Vrai si la phrase annonce la transcription : « je fais transcrire l'appel », « notre échange est enregistré ».
    /// Faux pour « j'ai bien enregistré votre demande » ou « je n'enregistre pas ». Dans le doute, le rappel reste :
    /// il se ferme d'un raccourci, alors qu'une annonce crue à tort ne se rattrape pas.
    static func annonce(_ texte: String) -> Bool {
        let mots = Texte.simple(texte).components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        let objets: Set<String> = [
            "appel", "conversation", "echange", "echanges", "discussion", "reunion", "entretien", "visio", "rendez", "notes", "ia",
        ]
        for (i, mot) in mots.enumerated() {
            let transcrit = mot.hasPrefix("transcri")
            guard transcrit || mot.hasPrefix("enregistr") else { continue }
            // « Je n'enregistre pas », « on ne transcrit rien » : le contraire d'une annonce.
            let avant = mots[max(0, i - 3)..<i]
            let apres = mots[(i + 1)..<min(mots.count, i + 3)]
            if avant.contains("ne") || avant.contains("n") || apres.contains("pas") || apres.contains("rien") || apres.contains("jamais") {
                continue
            }
            if transcrit || mots.contains(where: { objets.contains($0) }) { return true }
        }
        return false
    }

    /// « Claude, combien ils ont payé la dernière fois ? » : la question, sans le prénom. `nil` si ce n'en est pas une.
    static func demandeDirecte(_ texte: String) -> String? {
        let mots = texte.split { $0.isWhitespace }
        guard let premier = mots.first else { return nil }
        let nom = Texte.simple(String(premier)).filter(\.isLetter)
        guard prenomsConseiller.contains(nom) else { return nil }
        let suite = mots.dropFirst().joined(separator: " ")
        return suite.isEmpty ? nil : suite
    }

    private mutating func noterActivite(_ voix: Voix, _ actif: Bool) {
        if actif {
            if parle[voix] != true { activites[voix, default: []].append(Tour(de: t, a: nil)) }
            parle[voix] = true
            if premierSon == nil { premierSon = t }
            if voix == .eux {
                dejaAlerte.remove("silence")
                // Il reprend la parole avant qu'on ait interrogé le conseiller : on attendra sa nouvelle phrase.
                if demandeDue != nil {
                    demandeDue = nil
                    demandeSuspendue = true
                }
            }
        } else {
            if parle[voix] == true { dernierSon[voix] = max(dernierSon[voix] ?? 0, t) }
            taire(voix, a: t)
            if voix == .eux, demandeSuspendue {
                // Le temps que la transcription rende sa phrase ; si elle arrive avant, elle fixe elle-même l'échéance.
                demandeSuspendue = false
                demandeDue = t + reglages.attenteTranscription
            }
        }
    }

    /// La voix s'arrête à l'instant `instant` : son passage se ferme.
    private mutating func taire(_ voix: Voix, a instant: Double) {
        parle[voix] = false
        if let i = activites[voix]?.indices.last, let tour = activites[voix]?[i], tour.a == nil {
            activites[voix]?[i].a = max(tour.de, instant)
        }
    }

    private mutating func noterPiste(_ voix: Voix, _ vivante: Bool, _ effets: inout [Effet]) {
        if vivante {
            guard pistesCoupees.remove(voix) != nil else { return }
            oublierLEchange()
            if let i = incidents.lastIndex(where: { $0.voix == voix && $0.a == nil }) { incidents[i].a = t }
            let texte = voix == .eux ? "J'entends de nouveau l'autre côté." : "Ton micro est revenu."
            alerter("retour-\(voix.rawValue)-\(incidents.count)", texte, genre: .rappel, &effets)
        } else {
            guard pistesCoupees.insert(voix).inserted else { return }
            incidents.append(Incident(voix: voix, de: t, a: nil))
            taire(voix, a: t)
            oublierLEchange()
            let texte = voix == .eux ? "Je n'entends plus l'autre côté." : "Je n'entends plus ton micro."
            alerter("coupure-\(voix.rawValue)-\(incidents.count)", texte, genre: .alerte, &effets)
        }
    }

    /// Après une pause ou une coupure, on ne sait plus qui a répondu à qui : les compteurs de l'échange repartent de zéro.
    private mutating func oublierLEchange() {
        plancherEchange = t
        parolesToiSansReponse = 0
        questionSansReponse = false
        dejaAlerte.remove("silence")
    }

    /// L'app a été relancée après un arrêt brutal : entre `depuis` et maintenant, rien n'a été écouté.
    /// Personne n'est tenu pour « en train de parler », et le trou est noté pour les deux voix.
    private mutating func noterCoupure(_ depuis: Double, _ effets: inout [Effet]) {
        let de = min(max(0, depuis.isFinite ? depuis : t), t)
        for i in incidents.indices where incidents[i].a == nil { incidents[i].a = de }
        pistesCoupees = []
        for voix in Voix.allCases { taire(voix, a: de) }
        oublierLEchange()
        demandeDue = nil
        demandeSuspendue = false
        urgenceDue = false
        questionEnAttente = nil
        if let vol = enVol {
            abandonnees.insert(vol.numero)
            enVol = nil
        }
        effets += notes.vider(raison: "app relancée")
        trac.vider()
        if t - de >= 1 {
            for voix in Voix.allCases { incidents.append(Incident(voix: voix, de: de, a: t)) }
        }
        effets.append(.journal("app relancée : rien n'a été écouté pendant \(Texte.dureeParlee(t - de))"))
    }

    // MARK: Règles locales

    /// Ce que l'app voit sans modèle et sans délai : annonce oubliée, monologue, silence d'en face, temps restant.
    private mutating func surveiller(_ effets: inout [Effet]) {
        // Suivi démarré en retard : l'annonce a pu être faite avant, l'app ne la réclame pas.
        if !annoncee, preparation.annonceVerifiable, let debut = premierSon, t - debut > reglages.annonceAvant {
            let garde = Enregistrement.permis(type: preparation.type, reglage: reglages.audio)
            alerter("annonce", Enregistrement.annonce(enregistre: garde), genre: .rappel, &effets)
        }

        // Pendant que l'autre parle, sa réponse n'est pas encore transcrite : on ne dit rien.
        if toiParle, parle[.eux] != true, let m = monologueEnCours, m.duree > reglages.monologueMax, m.debut >= alerteMonologue {
            alerteMonologue = t
            dejaAlerte.remove("monologue")
            alerter("monologue", "Rends-lui la parole.", genre: .alerte, &effets)
        }

        if !pistesCoupees.contains(.eux), parle[.eux] != true, !toiParle, questionSansReponse, parolesToiSansReponse >= 2,
            let dernier = dernierSon[.eux] ?? premierSon, t - dernier > reglages.silenceEuxMax
        {
            alerter("silence", "Rien entendu d'en face depuis \(Int(reglages.silenceEuxMax)) s.", genre: .alerte, &effets)
        }

        // Appel du 28/12 : l'app est restée à l'écoute après les au revoir et a transcrit de la musique.
        if let a = auRevoirA, parle[.eux] != true, !toiParle, t - max(a, dernierSon[.eux] ?? a) > Self.silenceApresAuRevoir {
            alerter("fin", "L'appel semble fini : ⌃⌥F pour terminer.", genre: .rappel, &effets)
        }

        rappelerLeTemps(&effets)
    }

    /// Silence de l'autre, après un au revoir, au bout duquel l'app propose de terminer.
    static let silenceApresAuRevoir = 20.0

    /// Vrai si la phrase prend congé : « au revoir », « bonne journée », « ciao », « à bientôt ».
    static func auRevoir(_ texte: String) -> Bool {
        let mots = Lexique.mots(texte)
        return [
            "au revoir", "bonne journée", "bonne soirée", "bonne fin de journée", "bon week-end", "bon weekend", "bonnes fêtes",
            "ciao", "à bientôt", "à très vite", "à la prochaine",
        ].contains { !Lexique.places(Lexique.motif($0), dans: mots).isEmpty }
    }

    /// Le plus long monologue de l'appel, recompté sur la transcription rangée.
    private mutating func mesurerLePlusLongMonologue() {
        let tous = monologues(toi: Self.tours(paroles, .toi), eux: Self.tours(paroles, .eux))
        guard let plusLong = tous.max(by: { $0.duree < $1.duree }) else { return }
        plusLongMonologue = plusLong.duree
        debutPlusLongMonologue = plusLong.debut
    }

    private mutating func rappelerLeTemps(_ effets: inout [Effet]) {
        let prevu = preparation.dureePrevue
        guard prevu > 0 else { return }
        let reste = prevu - t
        if reste <= 0 {
            alerter("temps-fin", "Temps prévu dépassé.", genre: .rappel, &effets)
            return
        }
        // Premier rappel au cinquième de la durée (entre 2 et 10 minutes), second à une minute s'il manque un objectif.
        let premier = min(max(0.2 * prevu, 120), 600, prevu / 2)
        if reste <= 60, premier > 60 {
            if !objectifs.manquants.isEmpty { alerter("temps-2", texteDuRappel(reste), genre: .rappel, &effets) }
        } else if reste <= premier {
            alerter("temps-1", texteDuRappel(reste), genre: .rappel, &effets)
        }
    }

    private func texteDuRappel(_ reste: Double) -> String {
        let minutes = max(1, Int((reste / 60).rounded()))
        let tete = "Reste \(minutes) min"
        let manque = objectifs.rappel(limite: reglages.longueurNote - tete.count - 4)
        return manque.isEmpty ? tete + "." : tete + " : " + manque + "."
    }

    /// Propose une alerte une seule fois par clé.
    private mutating func alerter(_ cle: String, _ texte: String, genre: GenreNote, _ effets: inout [Effet]) {
        guard dejaAlerte.insert(cle).inserted else { return }
        let s = Suggestion(texte: texte, genre: genre, sujet: "", source: .regle)
        effets += notes.proposer(s, a: t, atteints: objectifs.atteints, reglages: reglages)
    }

    /// Propose à l'encoche un fait que l'app a relevé elle-même. Un sujet déjà relevé n'est pas proposé de nouveau.
    private mutating func relever(_ texte: String, _ genre: GenreNote, _ sujet: String, _ effets: inout [Effet]) {
        guard !notes.dejaReleve(sujet) else { return }
        let s = Suggestion(texte: texte, genre: genre, sujet: sujet, source: .mesure)
        effets += notes.proposer(s, a: t, atteints: [], reglages: reglages)
    }

    // MARK: Conseiller

    /// Décide s'il faut interroger le conseiller maintenant : quand l'autre a fini de parler, pas à chaque phrase.
    private mutating func cadencer(_ effets: inout [Effet]) {
        guard conseillerPresent else { return }
        if let vol = enVol, t - vol.depuis > reglages.delaiConseilMax {
            abandonnees.insert(vol.numero)
            enVol = nil
            effets.append(.journal("conseiller trop lent : demande \(vol.numero) abandonnée"))
            noterEchec("pas de réponse en \(Int(reglages.delaiConseilMax)) s", &effets)
        }
        // Une question directe n'attend pas derrière une demande ordinaire : celle-ci est abandonnée.
        if urgenceDue, let vol = enVol, !urgentes.contains(vol.numero) {
            abandonnees.insert(vol.numero)
            enVol = nil
            effets.append(.journal("demande \(vol.numero) abandonnée : question directe"))
        }
        let due = urgenceDue || (demandeDue.map { $0 <= t } ?? false)
        guard due, enVol == nil else { return }
        if !urgenceDue {
            guard t >= pauseConseilJusqua, t - derniereDemande >= reglages.ecartDemandes else { return }
            // Il a repris la parole : on attend la fin de sa phrase.
            if parle[.eux] == true { return }
        }
        demandes += 1
        let demande = DemandeConseil(
            numero: demandes, t: t, preparation: preparation, paroles: paroles,
            atteints: objectifs.atteints.sorted(), dejaDit: notes.historique.map(\.texte),
            urgente: urgenceDue, question: questionEnAttente)
        if urgenceDue { urgentes.insert(demandes) }
        enVol = Vol(numero: demandes, depuis: t)
        derniereDemande = t
        demandeDue = nil
        urgenceDue = false
        questionEnAttente = nil
        effets.append(.demanderConseil(demande))
    }

    private mutating func recevoirConseil(_ reponse: ReponseConseil, _ numero: Int, _ effets: inout [Effet]) {
        guard numero >= 1, numero <= demandes else { return }
        if enVol?.numero == numero { enVol = nil }
        let tardive = abandonnees.contains(numero)
        if !tardive {
            echecsDeSuite = 0
            pauseConseilJusqua = 0
            if case .muet = etatConseiller {
                etatConseiller = .pret
                dejaAlerte.remove("conseiller-muet")
                effets.append(.journal("le conseiller répond de nouveau"))
            }
        }
        for o in objectifs.constater(reponse.constats, a: t) {
            effets.append(.journal("objectif atteint : \(o.texte) (constat du conseiller)"))
        }
        guard var note = reponse.note else { return }
        if tardive {
            effets.append(.journal("note écartée (trop tard) : \(note.texte)"))
            return
        }
        if refusee(note, &effets) { return }
        note.source = .conseiller
        note.urgente = urgentes.contains(numero)
        effets += notes.proposer(note, a: t, atteints: objectifs.atteints, reglages: reglages)
    }

    /// En entretien, aucune note ne relève une objection de l'autre, d'où qu'elle vienne. Le journal dit qu'une note a
    /// été refusée, sans la recopier.
    private func refusee(_ s: Suggestion, _ effets: inout [Effet]) -> Bool {
        guard preparation.type == .entretien, s.releveUneObjection else { return false }
        effets.append(.journal("note écartée (en entretien) : l'app ne relève pas d'objection"))
        return true
    }

    /// Après un échec, on espace les demandes. Au troisième de suite, on prévient qu'il ne reste que les règles.
    private mutating func noterEchec(_ raison: String, _ effets: inout [Effet]) {
        echecsDeSuite += 1
        pauseConseilJusqua = t + min(60, 5 * pow(2, Double(echecsDeSuite - 1)))
        guard echecsDeSuite >= 3 else { return }
        etatConseiller = .muet(raison)
        alerter("conseiller-muet", "Conseiller muet : je garde les règles.", genre: .alerte, &effets)
    }

    // MARK: Commandes

    private mutating func commander(_ commande: Commande, _ effets: inout [Effet]) {
        switch commande {
        case .pause:
            guard !enPause else { return }
            enPause = true
            pauses.append(Pause(de: t, a: nil))
            for voix in Voix.allCases { taire(voix, a: t) }
            oublierLEchange()
            demandeDue = nil
            demandeSuspendue = false
            effets += notes.vider(raison: "pause")
            trac.vider()
            effets.append(.journal("pause"))
        case .reprise:
            guard enPause else { return }
            enPause = false
            if let i = pauses.indices.last { pauses[i].a = t }
            // Une phrase d'avant la pause a pu arriver entre-temps : elle ne relance rien non plus.
            oublierLEchange()
            demandeDue = nil
            demandeSuspendue = false
            effets.append(.journal("reprise"))
        case .fin:
            effets += notes.vider(raison: "fin de l'appel")
            for i in incidents.indices where incidents[i].a == nil { incidents[i].a = t }
            mesurerLePlusLongMonologue()
            humeur.clore(a: t, paroles: paroles)
            trac.vider()
            terminee = true
            effets.append(.journal("fin de l'appel"))
            effets.append(.terminer)
        case .masquer:
            effets += notes.masquer()
        case .basculer(let id):
            guard let etat = objectifs.basculer(id, a: t), let o = preparation.objectifs.first(where: { $0.id == id }) else { return }
            let rendue = etat && objectifs.preuves[id]?.par != .main
            effets.append(
                .journal(
                    !etat ? "objectif décoché : \(o.texte)"
                        : rendue ? "objectif recoché, sa preuve est gardée : \(o.texte)" : "objectif coché à la main : \(o.texte)"))
        case .aide:
            // En pause, le conseiller n'écoute pas, et la demande ne partirait qu'à la reprise : on ne la garde pas.
            guard !enPause else {
                effets.append(.journal("aide demandée pendant la pause : ignorée"))
                return
            }
            if conseillerPresent {
                urgenceDue = true
            } else {
                effets.append(.journal("aide demandée, mais aucun conseiller n'est branché"))
            }
        case .entretien:
            guard preparation.type != .entretien else { return }
            preparation.type = .entretien
            humeur.couper(.entretien)
            effets += notes.oublierLesObjections()
            // Ce que le journal en disait disparaît aussi : il finit dans le bilan et dans le compte rendu.
            journal.removeAll { ligne in Self.tracesDHumeur.contains { ligne.texte.contains($0) } }
            effets.append(.journal("c'est un entretien : ni humeur, ni signaux, et ce qui en avait été lu est effacé"))
        case .annonceFaite:
            if !annoncee {
                annoncee = true
                effets.append(.journal("transcription annoncée (marquée à la main)"))
            }
        }
    }

    // MARK: Journal

    /// De quoi reconnaître les lignes du journal qui parlent de l'humeur ou d'un signal.
    static let tracesDHumeur = ["objection : ", "Objection", "signe d'intérêt : ", "Intérêt : ", "humeur de l'échange : "]

    private mutating func consigner(_ effets: [Effet]) {
        for effet in effets {
            switch effet {
            case .journal(let texte):
                journal.append(LigneJournal(t: t, texte: texte))
            case .montrer(let n):
                let attente = n.retenue >= 1 ? " (retenue \(Int(n.retenue.rounded())) s)" : ""
                if n.genre == .voix {
                    let raison = trac.conseils.last.map { " (\($0.raison))" } ?? ""
                    journal.append(LigneJournal(t: t, texte: "conseil de voix : \(n.texte)\(raison)"))
                } else {
                    let origine = n.source == .regle ? "alerte" : n.source == .mesure ? "à l'écran" : "note"
                    journal.append(LigneJournal(t: t, texte: "\(origine) : \(n.texte)\(attente)"))
                }
            case .retirer(let n, let raison):
                if raison != "lue" { journal.append(LigneJournal(t: t, texte: "note retirée (\(raison)) : \(n.texte)")) }
            case .demanderConseil(let d):
                journal.append(LigneJournal(t: t, texte: "demande \(d.numero) au conseiller" + (d.urgente ? " (directe)" : "")))
            case .terminer:
                break
            }
        }
    }
}

/// Ce que l'écran a besoin de savoir à un instant donné. Une photo, sans logique.
public struct EtatSeance: Sendable, Equatable {
    public struct Case: Sendable, Equatable, Identifiable {
        public var id: String
        public var texte: String
        public var atteint: Bool
        /// L'instant où il a été coché, s'il l'est.
        public var depuis: Double?

        public init(id: String, texte: String, atteint: Bool, depuis: Double? = nil) {
            self.id = id; self.texte = texte; self.atteint = atteint; self.depuis = depuis
        }
    }

    public var titre: String
    public var t: Double
    public var reste: Double?
    public var note: NoteAffichee?
    /// Nombre de notes retenues en attendant qu'Antonin se taise.
    public var enAttente: Int
    public var objectifs: [Case]
    public var toiParle: Bool
    public var euxParle: Bool
    public var toiCoupe: Bool
    public var euxCoupe: Bool
    public var annoncee: Bool
    public var enPause: Bool
    public var terminee: Bool
    public var conseiller: Seance.EtatConseiller
    /// L'humeur de l'échange en ce moment. `nil` si elle est coupée ou si l'autre n'a encore rien dit.
    public var humeur: PointHumeur?
    /// Si l'humeur est coupée, la ligne qui dit pourquoi (« Humeur de l'échange coupée : en entretien, … »).
    public var humeurCoupee: String?
    /// Le conseil sur la voix d'Antonin à montrer maintenant.
    public var trac: ConseilTrac?

    public init(_ s: Seance) {
        titre = s.preparation.titre
        t = s.t
        reste = s.reste
        note = s.notes.affichee
        enAttente = s.notes.nombreEnAttente
        objectifs = s.preparation.objectifs.map {
            Case(id: $0.id, texte: $0.texte, atteint: s.objectifs.preuves[$0.id] != nil, depuis: s.cochesA[$0.id])
        }
        toiParle = s.parleMaintenant(.toi)
        euxParle = s.parleMaintenant(.eux)
        toiCoupe = s.estCoupee(.toi)
        euxCoupe = s.estCoupee(.eux)
        annoncee = s.annoncee
        enPause = s.enPause
        terminee = s.terminee
        conseiller = s.etatConseiller
        humeur = s.humeur.actuelle
        humeurCoupee = s.humeur.coupure?.phrase
        trac = s.conseilTrac
    }
}
