import Foundation

/// Range les séances sur le disque, dans la forme que le skill `/bristol` sait lire :
///
///     <racine>/2026-12-25_1403/agent-feed.md   une ligne par phrase, écrite au fil de l'appel
///                             /transcript.md    le même contenu
///                             /notes.md         une note par ligne
///                             /journal.jsonl    tous les événements, pour reprendre après une coupure
///                             /bilan.md         les faits comptés par l'app
///                             /bilan.json       les mêmes chiffres, pour la carte de fin d'appel
///                             /summary.md       le compte rendu rédigé, s'il y a un modèle
///                             /seance.json      la fiche et le résultat, pour l'historique
///     <racine>/current -> le dossier de la séance en cours (lien)
public struct Magasin: Sendable {
    public let racine: URL

    public init(racine: URL) { self.racine = racine }

    public enum Erreur: Error, LocalizedError, Equatable {
        case currentEstUnDossier(String)
        case journalIllisible(String)

        public var errorDescription: String? {
            switch self {
            case .currentEstUnDossier(let chemin):
                return "« \(chemin) » est un vrai dossier, pas un lien : je n'y touche pas. Renomme-le ou choisis un autre dossier de séances."
            case .journalIllisible(let chemin):
                return "Le journal « \(chemin) » est illisible : impossible de reprendre cette séance."
            }
        }
    }

    /// Crée le dossier d'une nouvelle séance et pointe `current` dessus.
    ///
    /// `conseillerPresent` et `reglages` entrent dans l'en-tête du journal : après un plantage, la séance se rebâtit
    /// avec ceux du moment de l'appel, pas ceux du moment de la reprise.
    public func ouvrir(
        _ preparation: Preparation, date: Date, conseillerPresent: Bool? = nil, reglages: Reglages? = nil
    ) throws -> EcritureSeance {
        let fm = FileManager.default
        try fm.createDirectory(at: racine, withIntermediateDirectories: true)
        try verifierCurrent()
        // Le nom reste strictement AAAA-MM-JJ_HHMM : l'envoi des comptes rendus au serveur ignore tout autre nom.
        // Deux appels ouverts dans la même minute : le second prend la minute suivante.
        var nom = Dates.dossier(date)
        var decalage = 0.0
        while fm.fileExists(atPath: racine.appendingPathComponent(nom).path) {
            decalage += 60
            nom = Dates.dossier(date.addingTimeInterval(decalage))
        }
        let dossier = racine.appendingPathComponent(nom, isDirectory: true)
        try fm.createDirectory(at: dossier, withIntermediateDirectories: false)
        try pointerCurrent(vers: dossier)

        let ecriture = EcritureSeance(dossier: dossier, debut: date)
        let entete = "# Réunion · \(Dates.jourCourt(date))\n\n"
        try entete.write(to: ecriture.feed, atomically: true, encoding: .utf8)
        try entete.write(to: ecriture.transcript, atomically: true, encoding: .utf8)
        try Data().write(to: ecriture.notes)
        let tete = EnTeteJournal(
            version: 1, debut: date, preparation: preparation, conseillerPresent: conseillerPresent, reglages: reglages)
        try (Journal.ligne(tete) + "\n").write(to: ecriture.journal, atomically: true, encoding: .utf8)
        return ecriture
    }

    /// Le lien `current` ne remplace jamais un vrai dossier : on ne supprime que des liens.
    private func pointerCurrent(vers dossier: URL) throws {
        let fm = FileManager.default
        let lien = racine.appendingPathComponent("current")
        try verifierCurrent()
        if (try? fm.destinationOfSymbolicLink(atPath: lien.path)) != nil { try fm.removeItem(at: lien) }
        // Lien relatif : le dossier des séances peut être déplacé ou synchronisé sans le casser.
        try fm.createSymbolicLink(atPath: lien.path, withDestinationPath: dossier.lastPathComponent)
    }

    /// Refuse de continuer si `current` est autre chose qu'un lien (un vrai dossier, un fichier).
    private func verifierCurrent() throws {
        let fm = FileManager.default
        let lien = racine.appendingPathComponent("current")
        if (try? fm.destinationOfSymbolicLink(atPath: lien.path)) != nil { return }
        if (try? fm.attributesOfItem(atPath: lien.path)) != nil { throw Erreur.currentEstUnDossier(lien.path) }
    }

    // MARK: Reprise

    /// Une séance interrompue : la fiche, l'heure de début et les événements déjà reçus.
    public struct Interrompue: Sendable {
        public var dossier: URL
        public var debut: Date
        public var preparation: Preparation
        public var evenements: [Horodate]
        /// Ce que le journal dit de l'appel d'origine. `nil` pour un journal écrit par une version plus ancienne.
        public var conseillerPresent: Bool?
        public var reglages: Reglages?

        /// L'instant du dernier événement écrit : c'est là que l'écoute s'est arrêtée.
        public var dernierInstant: Double { evenements.map(\.t).max() ?? 0 }
    }

    /// La dernière séance si elle n'a pas été terminée proprement (plantage, Mac éteint), sinon `nil`.
    public func interrompue() -> Interrompue? {
        guard let dernier = dossiers().first else { return nil }
        guard let lue = try? Journal.lire(dernier.appendingPathComponent("journal.jsonl")) else { return nil }
        if lue.evenements.contains(where: { $0.e == .commande(.fin) }) { return nil }
        // Un appel où rien n'a été dit (app quittée en plein démarrage, autorisation jamais donnée) n'a rien à
        // reprendre : il ne doit ni s'afficher comme « interrompu », ni passer pour un appel suivi.
        let aDuContenu = lue.evenements.contains { h in
            switch h.e {
            case .parole, .conseil, .suggestion: return true
            default: return false
            }
        }
        guard aDuContenu else { return nil }
        return Interrompue(
            dossier: dernier, debut: lue.entete.debut, preparation: lue.entete.preparation, evenements: lue.evenements,
            conseillerPresent: lue.entete.conseillerPresent, reglages: lue.entete.reglages)
    }

    /// Rouvre le dossier d'une séance interrompue pour continuer à y écrire.
    public func reprendre(_ i: Interrompue) throws -> EcritureSeance {
        try pointerCurrent(vers: i.dossier)
        let ecriture = EcritureSeance(dossier: i.dossier, debut: i.debut)
        // Un plantage a pu couper la dernière ligne : on la ferme, pour que la suite ne s'y colle pas.
        for url in [ecriture.journal, ecriture.feed, ecriture.transcript, ecriture.notes] { Self.fermerDerniereLigne(url) }
        return ecriture
    }

    public static func fermerDerniereLigne(_ url: URL) {
        guard let f = try? FileHandle(forUpdating: url) else { return }
        defer { try? f.close() }
        guard let taille = try? f.seekToEnd(), taille > 0, (try? f.seek(toOffset: taille - 1)) != nil,
            let dernier = try? f.read(upToCount: 1), dernier != Data([0x0A])
        else { return }
        _ = try? f.seekToEnd()
        try? f.write(contentsOf: Data([0x0A]))
    }

    // MARK: Historique

    public struct Passee: Codable, Sendable, Equatable {
        public var dossier: String
        public var titre: String
        public var debut: Date?
        public var duree: Double?
        public var objectifsAtteints: Int?
        public var objectifs: Int?
        public var notes: Int?
        public var aUnCompteRendu: Bool
    }

    /// Les dossiers de séance, du plus récent au plus ancien.
    public func dossiers() -> [URL] {
        let fm = FileManager.default
        let contenu = (try? fm.contentsOfDirectory(at: racine, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
        return contenu
            .filter { url in
                let nom = url.lastPathComponent
                guard nom.count >= 15, nom.first?.isNumber == true else { return false }
                return (try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]))
                    .map { $0.isDirectory == true && $0.isSymbolicLink != true } ?? false
            }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    /// L'historique consultable. Lit aussi un dossier sans `seance.json` : son titre vient alors de la transcription.
    public func historique(limite: Int = 50) -> [Passee] {
        let fm = FileManager.default
        return dossiers().prefix(limite).map { dossier in
            let aResume = fm.fileExists(atPath: dossier.appendingPathComponent("summary.md").path)
            if let data = try? Data(contentsOf: dossier.appendingPathComponent("seance.json")),
                var fiche = try? Journal.decodeur.decode(Passee.self, from: data)
            {
                fiche.dossier = dossier.lastPathComponent
                fiche.aUnCompteRendu = aResume
                return fiche
            }
            let premiere = (try? String(contentsOf: dossier.appendingPathComponent("transcript.md"), encoding: .utf8))?
                .split(separator: "\n").first.map(String.init) ?? ""
            let titre = premiere.hasPrefix("# ") ? String(premiere.dropFirst(2)) : dossier.lastPathComponent
            return Passee(dossier: dossier.lastPathComponent, titre: titre, debut: nil, duree: nil, objectifsAtteints: nil, objectifs: nil, notes: nil, aUnCompteRendu: aResume)
        }
    }
}

/// Écrit une séance au fil de l'eau. Chaque écriture ajoute à la fin d'un fichier : un plantage ne perd que la ligne en cours.
///
/// Une erreur d'écriture ne fait jamais tomber l'appel : elle est gardée dans `erreurs` et l'app continue.
public final class EcritureSeance: @unchecked Sendable {
    public let dossier: URL
    public let debut: Date
    private let verrou = NSLock()
    private var _erreurs: [String] = []
    private var notesEcrites: Set<String> = []
    private var finMarquee = false

    public var feed: URL { dossier.appendingPathComponent("agent-feed.md") }
    public var transcript: URL { dossier.appendingPathComponent("transcript.md") }
    public var notes: URL { dossier.appendingPathComponent("notes.md") }
    public var journal: URL { dossier.appendingPathComponent("journal.jsonl") }
    /// Ce que le conseiller du serveur a fait pendant l'appel : ses états et chacune de ses notes, avec l'heure.
    /// Une note de `notes.md` qui n'y figure pas ne vient pas du serveur (session `/bristol` du Mac, ou `bristol note`).
    public var relais: URL { dossier.appendingPathComponent("relais.jsonl") }
    public var bilan: URL { dossier.appendingPathComponent("bilan.md") }
    /// Le bilan chiffré (`BilanChiffre`) : note de l'appel, humeur, tics, moments marquants.
    public var chiffre: URL { dossier.appendingPathComponent("bilan.json") }
    public var summary: URL { dossier.appendingPathComponent("summary.md") }
    public var fiche: URL { dossier.appendingPathComponent("seance.json") }

    init(dossier: URL, debut: Date) {
        self.dossier = dossier
        self.debut = debut
    }

    public var erreurs: [String] {
        verrou.lock(); defer { verrou.unlock() }
        return _erreurs
    }

    /// Ajoute un événement au journal de reprise.
    public func consigner(_ h: Horodate) {
        ajouter(Journal.ligne(h) + "\n", a: journal)
    }

    /// Ajoute une phrase aux deux fichiers lus par le skill, avec l'heure de la montre.
    public func ecrire(_ p: Parole) {
        let ligne = "[\(Dates.heure(debut.addingTimeInterval(p.debut)))] \(p.voix.etiquette): \(p.texte)\n"
        ajouter(ligne, a: feed)
        ajouter(ligne, a: transcript)
    }

    /// Ajoute une note montrée à `notes.md` (une par ligne, sans rien d'autre, comme le skill l'attend).
    public func ecrire(_ n: NoteAffichee) {
        verrou.lock()
        notesEcrites.insert(n.texte)
        verrou.unlock()
        ajouter(n.texte.replacingOccurrences(of: "\n", with: " ") + "\n", a: notes)
    }

    /// Retire de `notes.md` des notes que l'app y avait écrites. Les lignes des autres agents ne bougent pas.
    public func retirer(notes textes: Set<String>) {
        verrou.lock(); defer { verrou.unlock() }
        let aRetirer = textes.intersection(notesEcrites)
        guard !aRetirer.isEmpty, let contenu = try? String(contentsOf: notes, encoding: .utf8) else { return }
        let gardees = contenu.components(separatedBy: "\n").filter { !aRetirer.contains($0) }
        do {
            try gardees.joined(separator: "\n").write(to: notes, atomically: true, encoding: .utf8)
        } catch {
            _erreurs.append("\(notes.lastPathComponent) : \(error.localizedDescription)")
        }
    }

    /// Vrai si cette ligne de `notes.md` vient de l'app elle-même (et pas d'un agent extérieur).
    public func aEcrit(note texte: String) -> Bool {
        verrou.lock(); defer { verrou.unlock() }
        return notesEcrites.contains(texte)
    }

    /// « — Pause (12:05:10) — » : les repères que le skill connaît déjà.
    public func marquer(_ quoi: String, a t: Double, courte: Bool = false) {
        let date = debut.addingTimeInterval(t)
        let heure = courte ? Dates.heureCourte(date) : Dates.heure(date)
        let ligne = "— \(quoi) (\(heure)) —\n"
        ajouter(ligne, a: feed)
        ajouter(ligne, a: transcript)
    }

    /// Écrit ce qui clôt la séance : le repère de fin, le bilan, la fiche pour l'historique, et le compte rendu s'il existe.
    public func terminer(_ s: Seance, redige: String?) {
        verrou.lock()
        let dejaMarquee = finMarquee
        finMarquee = true
        verrou.unlock()
        if !dejaMarquee { marquer("Fin de la réunion", a: s.t, courte: true) }
        remplacer(Bilan.rediger(s, date: debut), a: bilan)
        if let data = BilanChiffre(s).json() {
            do { try data.write(to: chiffre, options: .atomic) } catch { noter(error, chiffre) }
        }
        if let redige, Redaction.estValide(redige) {
            remplacer(Redaction.assembler(titre: s.preparation.titre, date: debut, redige: redige), a: summary)
        }
        let passee = Magasin.Passee(
            dossier: dossier.lastPathComponent, titre: s.preparation.titre, debut: debut, duree: s.t,
            objectifsAtteints: s.objectifs.atteints.count, objectifs: s.preparation.objectifs.count,
            notes: s.notes.historique.count, aUnCompteRendu: redige.map(Redaction.estValide) ?? false)
        if let data = try? Journal.encodeur.encode(passee) {
            do { try data.write(to: fiche, options: .atomic) } catch { noter(error, fiche) }
        }
    }

    /// Ajoute à `notes.md` une ligne venue d'un conseiller extérieur (le serveur). L'ajout passe par le même verrou
    /// que les écritures de l'app, et n'est pas compté parmi les siennes : le pilote la lira comme celle de `/bristol`.
    public func ajouterNoteExterne(_ ligne: String) {
        Magasin.fermerDerniereLigne(notes)
        ajouter(ligne.replacingOccurrences(of: "\n", with: " ") + "\n", a: notes)
    }

    private struct LigneDeRelais: Encodable {
        var quand: String
        var quoi: String
        var origine = "serveur"
        var texte: String
    }

    /// Note dans `relais.jsonl` un état du relais (`quoi` = "etat") ou une note reçue du serveur (`quoi` = "note").
    public func journaliserRelais(_ quoi: String, _ texte: String, maintenant: Date = Date()) {
        let codeur = JSONEncoder()
        codeur.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let ligne = LigneDeRelais(quand: ISO8601DateFormatter().string(from: maintenant), quoi: quoi, texte: texte)
        guard let data = try? codeur.encode(ligne) else { return }
        ajouter(String(decoding: data, as: UTF8.self) + "\n", a: relais)
    }

    private func remplacer(_ texte: String, a url: URL) {
        do { try texte.write(to: url, atomically: true, encoding: .utf8) } catch { noter(error, url) }
    }

    private func ajouter(_ texte: String, a url: URL) {
        verrou.lock(); defer { verrou.unlock() }
        do {
            if !FileManager.default.fileExists(atPath: url.path) { try Data().write(to: url) }
            let f = try FileHandle(forWritingTo: url)
            defer { try? f.close() }
            try f.seekToEnd()
            try f.write(contentsOf: Data(texte.utf8))
        } catch {
            _erreurs.append("\(url.lastPathComponent) : \(error.localizedDescription)")
        }
    }

    private func noter(_ erreur: Error, _ url: URL) {
        verrou.lock(); defer { verrou.unlock() }
        _erreurs.append("\(url.lastPathComponent) : \(erreur.localizedDescription)")
    }
}

/// La première ligne du journal : de quoi rebâtir la séance.
public struct EnTeteJournal: Codable, Sendable, Equatable {
    public var version: Int
    public var debut: Date
    public var preparation: Preparation
    /// Y avait-il un conseiller, et avec quels réglages : sans eux, le rejeu du journal ne redonne pas la même séance.
    public var conseillerPresent: Bool?
    public var reglages: Reglages?
}

/// Le journal de reprise : une ligne JSON par événement.
public enum Journal {
    static let encodeur: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return e
    }()

    /// Combien de phrases de « Toi » d'un appel passé reprennent les mots que « Eux » disait au même instant :
    /// le micro entendait le haut-parleur. Des nombres seulement, jamais le texte.
    public static func mesurerEcho(_ journal: URL) -> (toi: Int, touchees: Int, jetees: Int, mots: Int)? {
        guard let lue = try? lire(journal) else { return nil }
        let paroles: [Parole] = lue.evenements.compactMap { if case .parole(let p) = $0.e { return p } else { return nil } }
        let eux = paroles.filter { $0.voix == .eux }
        var bilan = (toi: 0, touchees: 0, jetees: 0, mots: 0)
        for p in paroles where p.voix == .toi {
            bilan.toi += 1
            let (reste, retires) = Decoupeur.sansEcho(p, eux: eux)
            if retires > 0 { bilan.touchees += 1; bilan.mots += retires }
            if reste == nil { bilan.jetees += 1 }
        }
        return bilan
    }

    /// Le délai de l'app entre la fin d'une phrase et son écriture dans le flux, d'après le journal : chaque ligne y
    /// porte l'instant où elle a été écrite (`t`) et la phrase ses instants de début et de fin. La ligne du flux, elle,
    /// porte l'heure du DÉBUT de la phrase : une phrase de vingt secondes paraît donc vieille de vingt secondes.
    public static func mesurerLatence(_ journal: URL) -> (phrases: Int, mediane: Double, pire: Double, plusLongue: Double)? {
        guard let lue = try? lire(journal) else { return nil }
        var delais: [Double] = []
        var longue = 0.0
        for h in lue.evenements {
            guard case .parole(let p) = h.e else { continue }
            delais.append(max(0, h.t - p.fin))
            longue = max(longue, p.fin - p.debut)
        }
        guard !delais.isEmpty else { return (0, 0, 0, 0) }
        delais.sort()
        return (delais.count, delais[delais.count / 2], delais[delais.count - 1], longue)
    }

    static let decodeur: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    static func ligne<T: Encodable>(_ valeur: T) -> String {
        (try? encodeur.encode(valeur)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }

    /// Lit un journal. Une ligne abîmée (écriture coupée par un plantage) est sautée, pas fatale.
    public static func lire(_ url: URL) throws -> (entete: EnTeteJournal, evenements: [Horodate]) {
        guard let data = try? Data(contentsOf: url) else { throw Magasin.Erreur.journalIllisible(url.path) }
        // On découpe les octets avant de décoder : une dernière ligne coupée au milieu d'une lettre accentuée
        // n'abîme alors qu'elle-même, pas le fichier entier.
        var lignes = data.split(separator: 0x0A, omittingEmptySubsequences: true)[...]
        guard let premiere = lignes.popFirst(), let entete = try? decodeur.decode(EnTeteJournal.self, from: Data(premiere)) else {
            throw Magasin.Erreur.journalIllisible(url.path)
        }
        let evenements = lignes.compactMap { try? decodeur.decode(Horodate.self, from: Data($0)) }
        return (entete, evenements)
    }
}
