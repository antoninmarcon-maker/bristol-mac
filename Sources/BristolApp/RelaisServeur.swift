import BristolCoeur
import Foundation

/// Le fil entre l'appel suivi sur le Mac et le conseiller du serveur.
///
/// Le Mac ouvre la connexion (`ssh`, par Tailscale) ; rien n'écoute sur le Mac. Il y envoie la fiche puis les
/// phrases de `agent-feed.md` à mesure qu'elles s'écrivent, et recopie dans `notes.md` les lignes que le serveur
/// renvoie : l'app les lit comme celles de `/bristol`. Si le serveur ne répond pas, l'appel continue sans lui, une
/// note le dit une fois, et le relais réessaie toutes les trente secondes en renvoyant tout le flux.
final class RelaisServeur {
    /// `muet` : relié, mais le serveur dit qu'un passage du modèle a échoué (quota, proxy) : aucune note ne vient.
    enum Etat: Equatable { case connexion, relie, muet, absent }

    private let lancement: [String]
    private let fiche: Preparation
    private let feed: URL
    private let noter: (String) -> Void
    private let surEtat: (Etat) -> Void
    /// Ce que le serveur a déjà soufflé : rappelé dans l'en-tête à chaque nouvelle connexion.
    private var donnees: [String] = []
    private var dernierEnvoi = Date()
    /// Le processus en cours, lisible hors de la file pour pouvoir le tuer sans attendre une écriture bloquée.
    private let verrou = NSLock()
    private var aTuer: Process?
    private var raccroche = false
    private let file = DispatchQueue(label: "bristol.relais")
    private var processus: Process?
    private var entree: FileHandle?
    private var lu: UInt64 = 0
    private var restant = RelaisConseiller.Lignes()
    private var recues = RelaisConseiller.Lignes()
    private var etat: Etat = .connexion
    private var absenceDite = false
    private var arrete = false
    private var battement: DispatchSourceTimer?
    private var depuis = Date()
    private var prochainEssai = Date.distantPast

    /// Combien de temps le serveur a pour dire qu'il est prêt, et l'attente entre deux essais.
    /// Le serveur répond d'ordinaire en une seconde ; la première connexion après un long silence du réseau privé
    /// peut être bien plus lente (constaté le 28/12). D'où un accueil patient, et un second essai tout de suite
    /// avant de dire que le conseiller est absent.
    static let delaiDAccueil = 10.0
    static let attenteAvantReessai = 30.0
    static let secondEssai = 2.0
    private var echecsDeSuite = 0

    /// - Parameter lancement: la commande et ses arguments. En vrai : `ssh` vers le serveur.
    /// - Parameter noter: écrit une ligne dans `notes.md` (par `EcritureSeance`, sous son verrou).
    init(lancement: [String], fiche: Preparation, feed: URL, noter: @escaping (String) -> Void, surEtat: @escaping (Etat) -> Void) {
        self.lancement = lancement
        self.fiche = fiche
        self.feed = feed
        self.noter = noter
        self.surEtat = surEtat
    }

    /// La commande qui joint le serveur : sans mot de passe demandé, trois secondes pour se connecter.
    static func ssh(_ hote: String) -> [String] {
        [
            "/usr/bin/ssh", "-T", "-o", "BatchMode=yes", "-o", "ConnectTimeout=8", "-o", "ServerAliveInterval=10",
            "-o", "ServerAliveCountMax=2", hote, RelaisConseiller.commande,
        ]
    }

    func demarrer() {
        // Écrire à un serveur qui vient de raccrocher ne doit pas tuer l'app.
        signal(SIGPIPE, SIG_IGN)
        file.async { [self] in
            let minuterie = DispatchSource.makeTimerSource(queue: file)
            minuterie.schedule(deadline: .now(), repeating: 0.4)
            minuterie.setEventHandler { [weak self] in self?.battre() }
            battement = minuterie
            minuterie.resume()
        }
    }

    func arreter() {
        // Tué tout de suite, hors de la file : une écriture bloquée sur un tuyau plein ne retarde pas la fin.
        verrou.lock()
        raccroche = true
        let vivant = aTuer
        aTuer = nil
        verrou.unlock()
        if let vivant, vivant.isRunning { vivant.terminate() }
        file.async { [self] in
            arrete = true
            battement?.cancel()
            battement = nil
            raccrocher()
        }
    }

    private func battre() {
        guard !arrete else { return }
        if processus == nil {
            if Date() >= prochainEssai { appeler() }
            return
        }
        if processus?.isRunning != true {
            perdre()
            return
        }
        if etat == .connexion, Date().timeIntervalSince(depuis) > Self.delaiDAccueil {
            perdre()
            return
        }
        envoyerLaSuite()
        // Un battement toutes les dix secondes : le serveur sait que le Mac est toujours là, et s'arrête sinon.
        if Date().timeIntervalSince(dernierEnvoi) >= 10 { ecrire("") }
    }

    private func appeler() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: lancement[0])
        p.arguments = Array(lancement.dropFirst())
        let versLui = Pipe(), deLui = Pipe()
        p.standardInput = versLui
        p.standardOutput = deLui
        // Ce que le serveur écrit sur sa sortie d'erreur n'est jamais affiché ni gardé : il sert seulement à savoir
        // qu'un passage du modèle a échoué, pour ne pas laisser croire que le conseiller écoute.
        let sesErreurs = Pipe()
        p.standardError = sesErreurs
        sesErreurs.fileHandleForReading.readabilityHandler = { [weak self] poignee in
            let morceau = poignee.availableData
            guard !morceau.isEmpty else {
                poignee.readabilityHandler = nil
                return
            }
            guard String(decoding: morceau, as: UTF8.self).contains(RelaisConseiller.panne) else { return }
            self?.file.async { [weak p] in
                guard let self, let p, !self.arrete, self.processus === p, self.etat == .relie else { return }
                self.changer(.muet)
            }
        }
        deLui.fileHandleForReading.readabilityHandler = { [weak self] poignee in
            let morceau = poignee.availableData
            guard !morceau.isEmpty else {
                poignee.readabilityHandler = nil
                return
            }
            self?.file.async { [weak p] in
                // Ce qui arrive après la fin de l'appel, ou d'une connexion déjà remplacée, est ignoré.
                guard let self, let p, !self.arrete, self.processus === p else { return }
                self.recevoir(morceau)
            }
        }
        do {
            try p.run()
        } catch {
            prochainEssai = Date().addingTimeInterval(Self.attenteAvantReessai)
            direAbsent()
            return
        }
        processus = p
        verrou.lock()
        aTuer = p
        verrou.unlock()
        entree = versLui.fileHandleForWriting
        depuis = Date()
        // À chaque connexion le flux repart du début : le serveur reprend avec ce qu'il a manqué.
        lu = 0
        restant = RelaisConseiller.Lignes()
        recues = RelaisConseiller.Lignes()
        changer(.connexion)
        ecrire(RelaisConseiller.entete(fiche, notes: donnees))
    }

    private func recevoir(_ morceau: Data) {
        for ligne in recues.ajouter(morceau) {
            if ligne.trimmingCharacters(in: .whitespaces) == RelaisConseiller.pret {
                echecsDeSuite = 0
                changer(.relie)
            } else if let note = RelaisConseiller.note(ligne) {
                donnees.append(note)
                noter(note)
            }
        }
    }

    private func envoyerLaSuite() {
        guard let fichier = try? FileHandle(forReadingFrom: feed) else { return }
        defer { try? fichier.close() }
        guard (try? fichier.seek(toOffset: lu)) != nil, let morceau = try? fichier.readToEnd(), !morceau.isEmpty else { return }
        lu += UInt64(morceau.count)
        let entretien = fiche.type == .entretien
        for ligne in restant.ajouter(morceau) where RelaisConseiller.aEnvoyer(ligne, entretien: entretien) { ecrire(ligne) }
    }

    private func ecrire(_ ligne: String) {
        guard let entree else { return }
        dernierEnvoi = Date()
        do {
            try entree.write(contentsOf: Data((ligne + "\n").utf8))
        } catch {
            perdre()
        }
    }

    /// Vrai dès que l'app a raccroché, avant même que la file l'apprenne : une écriture qui échoue parce qu'on
    /// vient de tuer `ssh` n'est pas une absence du serveur.
    private var aRaccroche: Bool {
        verrou.lock(); defer { verrou.unlock() }
        return raccroche
    }

    private func perdre() {
        raccrocher()
        guard !aRaccroche else { return }
        echecsDeSuite += 1
        if echecsDeSuite == 1 {
            // Un premier échec ne dit rien encore : on réessaie tout de suite, sans inquiéter.
            prochainEssai = Date().addingTimeInterval(Self.secondEssai)
            return
        }
        prochainEssai = Date().addingTimeInterval(Self.attenteAvantReessai)
        direAbsent()
    }

    private func direAbsent() {
        guard !aRaccroche else { return }
        changer(.absent)
        guard !absenceDite else { return }
        absenceDite = true
        noter(RelaisConseiller.absent)
    }

    private func raccrocher() {
        try? entree?.close()
        entree = nil
        if let p = processus, p.isRunning { p.terminate() }
        processus = nil
        verrou.lock()
        aTuer = nil
        verrou.unlock()
    }

    private func changer(_ nouvel: Etat) {
        guard nouvel != etat || nouvel == .connexion else { return }
        let avant = etat
        etat = nouvel
        if nouvel != avant { DispatchQueue.main.async { [surEtat] in surEtat(nouvel) } }
    }
}
