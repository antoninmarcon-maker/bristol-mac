import Foundation

/// Fait vivre une séance en temps réel : donne l'heure au moteur, exécute ce qu'il demande
/// (interroger le conseiller, écrire les fichiers) et prévient l'écran quand quelque chose change.
///
/// Le moteur (`Seance`) reste pur ; tout ce qui touche au monde passe par ici.
@MainActor
public final class Pilote {
    public private(set) var seance: Seance
    public let debut: Date
    public let ecriture: EcritureSeance?
    private let conseiller: (any Conseiller)?
    private let redacteur: (any Redacteur)?
    private let horloge: @MainActor () -> Double

    /// Appelé après chaque événement qui a pu changer l'écran.
    public var surChangement: (@MainActor (Seance) -> Void)?
    /// Appelé une fois, quand l'appel est fini et le bilan écrit.
    public var surFin: (@MainActor (Seance) -> Void)?
    /// Appelé quand le compte rendu rédigé est écrit, ou a échoué (le message dit pourquoi).
    public var surCompteRendu: (@MainActor (Result<URL, ErreurConseil>) -> Void)?
    /// Vrai entre la fin de l'appel et l'arrivée du compte rendu rédigé (ou de son échec).
    public private(set) var redactionEnCours = false

    /// Temps de réponse mesurés du conseiller, en secondes.
    public private(set) var latences: [Double] = []
    private var departs: [Int: Double] = [:]
    private var lecteurNotes: LecteurNotes?
    private var derniereLecture = 0.0

    public init(
        seance: Seance, debut: Date, conseiller: (any Conseiller)? = nil, redacteur: (any Redacteur)? = nil,
        ecriture: EcritureSeance? = nil, notesExternes: Bool = false, horloge: @escaping @MainActor () -> Double
    ) {
        self.seance = seance
        self.debut = debut
        self.conseiller = conseiller
        self.redacteur = redacteur
        self.ecriture = ecriture
        self.horloge = horloge
        if notesExternes, let ecriture { lecteurNotes = LecteurNotes(ecriture.notes) }
    }

    /// Un événement qui arrive maintenant.
    public func recevoir(_ evenement: Evenement) { recevoir(evenement, a: horloge()) }

    /// L'horloge avance. À appeler quatre fois par seconde environ.
    public func tic() {
        let t = horloge()
        if let lecteur = lecteurNotes, let ecriture, t - derniereLecture >= 1 {
            derniereLecture = t
            for ligne in lecteur.nouvelles() where !ecriture.aEcrit(note: ligne) {
                switch Soufflee.lire(ligne) {
                case .note(let note): recevoir(.suggestion(note), a: t)
                case .objectif(let constat): recevoir(.constat(constat), a: t)
                case nil: break
                }
            }
        }
        recevoir(.tic, a: t)
    }

    public func recevoir(_ evenement: Evenement, a t: Double) {
        guard !seance.terminee else { return }
        let enPause = seance.enPause
        let enAttente = seance.notes.nombreEnAttente
        let notesAvant = seance.notes.historique
        // Ce que le moteur ignore ne laisse aucune trace, ni dans la transcription ni dans le journal de reprise :
        // une phrase dite pendant une pause (même transcrite après la reprise), un bruit ou une note arrivés en pause.
        let ignore: Bool
        switch evenement {
        case .parole(let p): ignore = seance.ditEnPause(p)
        case .activite, .suggestion, .mesureVoix: ignore = enPause
        // Un objectif coché par le conseiller pendant une pause reste coché : c'est un fait, pas une note.
        default: ignore = false
        }
        let effets = seance.recevoir(evenement, a: t)

        // Le journal de reprise garde tout ce qui change l'état. Un tic n'y entre que s'il a eu un effet
        // ou mis une note en attente : rejoué, le journal redonne alors la même séance, à la note près.
        // Un événement ignoré y entre comme un tic, aux mêmes conditions, sans son contenu.
        let trace: Evenement = ignore ? .tic : evenement
        if trace != .tic || !effets.isEmpty || seance.notes.nombreEnAttente != enAttente {
            ecriture?.consigner(Horodate(t, trace))
        }

        switch evenement {
        case .parole(let p):
            if !ignore, p.texte.contains(where: { !$0.isWhitespace }) { ecriture?.ecrire(p) }
        case .commande(.entretien):
            // Les objections soufflées avant la correction sortent aussi de `notes.md`.
            let retirees = Set(notesAvant.map(\.texte)).subtracting(seance.notes.historique.map(\.texte))
            if !retirees.isEmpty {
                ecriture?.retirer(notes: retirees)
                lecteurNotes?.recaler()
            }
        case .commande(.pause):
            if !enPause { ecriture?.marquer("Pause", a: t) }
        case .commande(.reprise):
            if enPause { ecriture?.marquer("Reprendre", a: t) }
        case .conseil(_, let numero), .conseilEchoue(let numero, _):
            if let depart = departs.removeValue(forKey: numero) { latences.append(t - depart) }
        default:
            break
        }

        for effet in effets {
            switch effet {
            case .montrer(let note):
                // Une note soufflée par le skill est déjà dans `notes.md` : on ne l'y écrit pas deux fois.
                // Un relevé de l'app non plus : `notes.md` ne garde que les notes, le reste va au bilan.
                if note.source != .externe, note.source != .mesure { ecriture?.ecrire(note) }
            case .demanderConseil(let demande):
                interroger(demande, a: t)
            case .terminer:
                finir()
            case .retirer, .journal:
                break
            }
        }
        surChangement?(seance)
    }

    private func interroger(_ demande: DemandeConseil, a t: Double) {
        guard let conseiller else {
            recevoir(.conseilEchoue(demande: demande.numero, raison: "aucun conseiller branché"), a: t)
            return
        }
        departs[demande.numero] = t
        Task { [weak self] in
            do {
                let reponse = try await conseiller.conseiller(demande)
                self?.recevoir(.conseil(reponse, demande: demande.numero))
            } catch {
                let raison = (error as? LocalizedError)?.errorDescription ?? "erreur inattendue"
                self?.recevoir(.conseilEchoue(demande: demande.numero, raison: raison))
            }
        }
    }

    /// Fin de l'appel : le bilan tout de suite, le compte rendu rédigé ensuite s'il y a un rédacteur.
    private func finir() {
        ecriture?.terminer(seance, redige: nil)
        redactionEnCours = redacteur != nil && ecriture != nil && !seance.paroles.isEmpty
        surFin?(seance)
        guard redactionEnCours, let redacteur, let ecriture else { return }
        let figee = seance
        let date = debut
        Task { [weak self] in
            do {
                let texte = try await redacteur.rediger(consignes: Redaction.consignes, demande: Redaction.demande(figee, date: date))
                guard Redaction.estValide(texte) else { throw ErreurConseil.reponseIllisible("sections manquantes") }
                ecriture.terminer(figee, redige: texte)
                self?.redactionEnCours = false
                self?.surCompteRendu?(.success(ecriture.summary))
            } catch let erreur as ErreurConseil {
                self?.redactionEnCours = false
                self?.surCompteRendu?(.failure(erreur))
            } catch {
                self?.redactionEnCours = false
                self?.surCompteRendu?(.failure(.reseau(error.localizedDescription)))
            }
        }
    }
}

extension Seance {
    /// Applique une correction faite après l'appel (voir `Corrections`).
    @discardableResult
    public mutating func corriger(_ c: Correction) -> Bool { corrigerObjectif(c) }

    /// Rebâtit une séance à partir de son journal : les mêmes événements redonnent le même état.
    public static func rebatir(_ preparation: Preparation, reglages: Reglages = Reglages(), conseillerPresent: Bool, evenements: [Horodate]) -> Seance {
        var s = Seance(preparation, reglages: reglages, conseillerPresent: conseillerPresent)
        for h in evenements { _ = s.recevoir(h) }
        return s
    }
}

extension Magasin.Interrompue {
    /// La séance telle qu'elle était à l'arrêt, rebâtie avec le conseiller et les réglages de l'appel d'origine
    /// (ceux donnés ici ne servent que pour un journal ancien, qui ne les contient pas).
    ///
    /// Deux réglages échappent à cette règle : l'humeur de l'échange et les conseils de voix. Si Antonin les a coupés
    /// depuis, ils restent coupés à la reprise ; un refus ne s'annule pas parce que l'app s'est arrêtée.
    public func rebatir(conseillerPresent defaut: Bool, reglages autres: Reglages = Reglages()) -> Seance {
        var retenus = reglages ?? autres
        retenus.humeur = retenus.humeur && autres.humeur
        retenus.trac = retenus.trac && autres.trac
        return Seance.rebatir(
            preparation, reglages: retenus, conseillerPresent: conseillerPresent ?? defaut, evenements: evenements)
    }
}

/// Lit les lignes ajoutées à `notes.md` par quelqu'un d'autre que l'app : c'est ainsi que le skill `/bristol`
/// actuel souffle ses notes. Elles passent par la même file que les autres, donc au bon moment.
final class LecteurNotes {
    private let url: URL
    private var lu: UInt64 = 0
    private var reste = ""

    init(_ url: URL) {
        self.url = url
        lu = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? UInt64) ?? 0
    }

    /// Le fichier vient d'être réécrit par l'app : on repart de sa nouvelle fin.
    func recaler() {
        lu = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? UInt64) ?? 0
    }

    func nouvelles() -> [String] {
        guard let f = try? FileHandle(forReadingFrom: url) else { return [] }
        defer { try? f.close() }
        guard let taille = try? f.seekToEnd(), taille > lu else { return [] }
        guard (try? f.seek(toOffset: lu)) != nil, let data = try? f.readToEnd() else { return [] }
        lu = taille
        reste += String(decoding: data, as: UTF8.self)
        var lignes = reste.components(separatedBy: "\n")
        reste = lignes.removeLast()
        return lignes.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}
