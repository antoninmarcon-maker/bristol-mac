import AppKit
import BristolAudio
import BristolCoeur
import SwiftUI

#if AVEC_DIRECT
import BristolDirect
#endif

/// Ce que la ligne de commande a demandé.
struct Options {
    enum Mode: Equatable {
        /// L'app attend dans la barre des menus.
        case veille
        /// Elle rejoue tout de suite l'appel fictif.
        case demo
        /// Elle écoute tout de suite un vrai appel.
        case direct
    }

    var mode = Mode.veille
    var scenario: URL?
    var fiche: URL?
    var vitesse = 1.0
    /// Dossier où l'app photographie sa propre encoche à chaque changement (démonstration).
    var captures: URL?
    /// Démonstration : filme l'encoche (les photos que l'app prend d'elle-même, 20 par seconde) dans ce fichier,
    /// de `filmDebut` à `filmDebut + filmDuree` secondes de l'appel rejoué.
    var film: URL?
    var filmDebut = 0.0
    var filmDuree = 20.0
    /// Fichier où mettre une vraie photo d'écran, seulement si macOS l'autorise déjà.
    var photoEcran: URL?
    /// Démonstration : déplie la casquette comme si la souris s'y posait, presse ses touches, et la photographie ici.
    var photoDepliee: URL?
    var quitterALaFin = false
    /// `--touches` : en démonstration, presse chaque bouton de l'encoche, au repos puis en appel, par un clic posté
    /// dans la file de l'app (le chemin d'un vrai clic à partir de la fenêtre), et dit pour chacun s'il a été pris.
    var touches = false
    /// `--bilan` : en démonstration avec `--quitter`, la fenêtre du bilan s'ouvre quand même, le temps de la voir.
    var bilanALaFin = false
    /// `--sans-humeur` : coupe l'humeur de l'échange pour ce lancement, quel que soit le type d'appel.
    var sansHumeur = false
    /// Le dossier des appels, celui que lit le skill /bristol.
    var seances: URL
    /// Le dossier des appels rejoués, à part pour ne pas salir l'historique.
    var demos: URL
    /// La fiche d'exemple que « Préparer le prochain appel » recopie, et le manuel. Embarqués dans l'app installée.
    var ficheModele: URL?
    var manuel: URL?
    /// Vrai pour l'app installée, qui range ses appels dans `~/Documents/Bristol`.
    var installee = false
}

/// Les modèles utilisés. Changeables sans recompiler : BRISTOL_MODELE_DIRECT, BRISTOL_MODELE_COMPTE_RENDU.
enum Modeles {
    static var direct: String { ProcessInfo.processInfo.environment["BRISTOL_MODELE_DIRECT"] ?? "claude-sonnet-5-6" }
    static var compteRendu: String { ProcessInfo.processInfo.environment["BRISTOL_MODELE_COMPTE_RENDU"] ?? "claude-opus-5-6" }
}

/// L'application : elle relie l'encoche, la régie (menu et raccourcis) et le pilote de l'appel en cours.
@MainActor
final class Application: NSObject, NSApplicationDelegate {
    let options: Options
    let magasin: Magasin
    private let ecran = ModeleEcran()
    private var panneau: PanneauEncoche?
    private var hote: NSView?
    private var regie: Regie?
    private let raccourcis = Raccourcis()
    private(set) var pilote: Pilote?
    private var demo: Demo?
    private var battement: Task<Void, Never>?
    private var derniere: Affiche?
    private var captures = 0
    private var photoFaite = false
    /// Le dernier message à montrer dans le menu : une erreur de démarrage, le compte rendu écrit…
    private(set) var message: String?
    private let interrupteurs = Interrupteurs()
    /// Le dernier contrôle d'avant appel : micro, son du Mac, modèle français, dossier des appels.
    private(set) var verification: Verification?
    private var verifieLe: Date?
    /// « Suivre un appel » a été demandé : le contrôle est en cours, l'appel n'a pas encore son dossier.
    private var preparation: Task<Void, Never>?
    /// macOS a posé une question et attend la réponse d'Antonin : ce qu'elle demande.
    private(set) var attenteDeMacOS: String?
    /// Les prises de son sont ouvertes : l'appel est vraiment suivi.
    private var ecouteActive = false
    /// Le dossier des appels a répondu dans ce lancement de l'app : le fil principal peut y lire sans risquer d'attendre
    /// une fenêtre de macOS.
    private var dossierOuvert = false
    /// La raison du dernier démarrage raté, pour le terminal.
    private var dernierEchec: (raison: String, quand: Date)?
    /// Le numéro de la dernière question posée depuis le terminal.
    private var jeton: String?
    /// Le numéro de l'annonce affichée sous l'encoche hors appel : une annonce plus récente ne se fait pas retirer par l'ancienne.
    private var rangDAnnonce = 0
    private var annonceAffichee = false
    /// Le suivi proposé sous l'encoche à l'heure d'un rendez-vous, tant qu'Antonin n'a pas répondu.
    private var proposition: Proposition?
    private var propositionsEcartees: Set<String> = []
    /// La question posée parce qu'Antonin vient d'ouvrir l'app, et jusqu'à quand elle vaut.
    private var auLancement: (proposition: Proposition, fin: Date)?
    private var lancements = 0
    private var clicsHorsApp: Any?
    private var veille: Task<Void, Never>?
    /// Le fil vers le conseiller du serveur pendant un appel, et ce que le menu en dit.
    private var relais: RelaisServeur?
    /// `bristol suivre --essai --serveur` : l'appel d'essai (texte fictif) passe aussi par le conseiller du serveur.
    private var essaiParLeServeur = false
    private(set) var conseillerServeur: String?
    /// Le modèle est en train de se télécharger.
    private(set) var installation = false
    #if AVEC_DIRECT
    private var ecoute: EcouteDirecte?
    #endif
    /// « Quitter » a été demandé pendant un appel : on part dès que le bilan (et le compte rendu, s'il y en a un) est écrit.
    private var quitteDesQuePossible = false
    /// Vrai entre « Terminer » et la fin réelle : on attend les derniers mots, un second appui ne fait rien.
    private var finEnCours = false
    /// Les appels finis dont le compte rendu est encore en cours de rédaction : on ne quitte pas sans eux.
    private var redactions: [Pilote] = []
    /// La raison d'un démarrage raté, à montrer sous l'encoche à la place de « Appel terminé ».
    private var echecEcoute: String?
    /// La carte de fin de l'appel qui vient de se terminer (l'image `carte.png`), une fois écrite dans son dossier.
    private var carteEcrite: URL?
    /// La casquette se déplie quand la souris se pose dessus.
    private var survol = Survol()
    private var suivi: Task<Void, Never>?
    /// Démonstration : où l'on fait comme si le pointeur était, au lieu de le lire. `nil` : le vrai pointeur.
    private var pointeurSimule: Bool?
    private var survolMontre = false
    /// Le numéro du dernier clic simulé : chaque clic porte le sien, comme ceux de la souris.
    private var numeroDeClic = 0
    /// Les boutons dont l'action a réellement été appelée, dans l'ordre : ce que `--touches` vérifie après chaque clic.
    private var touchesRecues: [String] = []
    /// Combien de boutons n'ont pas répondu : `--touches` sort avec le code 1 s'il y en a.
    private var touchesRatees = 0
    /// Combien de clics de la passe ont dû être refaits.
    private var reessais = 0
    /// L'appel d'essai en cours a été lancé par une commande (`bristol suivre --essai`), pas par le menu : rien ne
    /// sort de l'encoche, même à la fin. Antonin recevait un bilan sur son écran à chaque essai lancé par une session
    /// (29/12/2026, « j'ai pas mal de pages qui s'ouvrent de manière intempestive »).
    private var essaiParCommande = false
    private var essaiDuBilanEnCours = false

    init(options: Options) {
        self.options = options
        magasin = Magasin(racine: options.seances)
        super.init()
    }

    var enAppel: Bool { pilote.map { !$0.seance.terminee } ?? false }
    var enPreparation: Bool { preparation != nil }
    /// Les questions du terminal auxquelles l'app a répondu, les plus récentes à la fin.
    private var jetons: [String] = []
    private var jetonVerifie: String?
    /// Chaque préparation a son numéro : une préparation annulée qui se réveille plus tard ne touche plus à rien.
    private var rangDePreparation = 0
    /// La préparation en cours mène à un suivi (et non à une simple demande d'autorisations).
    private var preparationDeSuivi = false
    /// « Suivre » a été demandé pendant que l'app faisait autre chose : le suivi démarre dès qu'elle a fini.
    private var suiviDemande = false
    /// Un compte rendu s'écrit encore pour un appel terminé.
    var redactionEnCours: Bool { redactions.contains { $0.redactionEnCours } }
    /// Le modèle de transcription en français manque sur ce Mac : le menu propose de l'installer.
    var transcriptionManque: Bool { verification?.constats.modele == .aInstaller }
    var enDemo: Bool { demo != nil }
    var raccourcisRefuses: [String] { raccourcis.refusees }

    static var ecouteCompilee: Bool {
        #if AVEC_DIRECT
        return true
        #else
        return false
        #endif
    }

    // MARK: Vie de l'app

    func applicationDidFinishLaunching(_ notification: Notification) {
        ecran.actions = ActionsCasquette(
            toucher: { [weak self] touche in self?.toucher(touche) },
            basculer: { [weak self] rang in self?.basculer(objectif: rang) },
            accepter: { [weak self] in
                // Pendant un appel, le clic répond à « Personne en face » ; hors appel, à « Suivre cet appel ? ».
                if self?.enAppel == true { self?.continuerLEcoute() } else { self?.accepterLaProposition() }
            })
        let vue = HoteEncoche(rootView: RacineEncoche(modele: ecran))
        vue.sizingOptions = []
        vue.frame = NSRect(origin: .zero, size: Placement.taille)
        hote = vue
        let panneau = PanneauEncoche(vue: vue)
        // En démonstration on veut pouvoir photographier l'encoche ; en appel, elle reste hors du partage d'écran.
        panneau.partage(visible: options.mode == .demo)
        self.panneau = panneau
        if options.mode == .demo { print("FENETRE_ENCOCHE=\(panneau.windowNumber)"); fflush(stdout) }
        if options.mode != .demo { purgerLAudio() }
        veillerSurLeRepos()
        placer()

        regie = Regie(application: self)
        installerRaccourcis()
        // Les ordres du terminal (« Bristol suivre », « Bristol terminer ») : ce que lance le skill /bristol.
        Telecommande.ecouter { [weak self] ordre, jeton in
            guard let self else { return }
            if let jeton {
                self.jeton = jeton
                self.jetons = Array((self.jetons + [jeton]).suffix(16))
            }
            switch ordre {
            case .suivre: self.demarrerEcoute(origine: "commande « bristol suivre »")
            case .essai:
                self.essaiParLeServeur = false
                self.essaiParCommande = true
                self.rejouer()
                if !self.enAppel { self.essaiParCommande = false }
            case .essaiServeur:
                self.essaiParLeServeur = true
                self.essaiParCommande = true
                self.rejouer()
                if !self.enAppel { self.essaiParCommande = false }
            case .terminer: self.terminerAppel()
            case .entretien: self.commander(.entretien)
            case .etat: break
            case .verifier:
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    _ = await self.verifier(demander: false)
                    // Le contrôle de cette question est fini : la commande peut le lire sans comparer des heures.
                    self.jetonVerifie = jeton
                    self.publier()
                }
            case .quitter:
                // Jamais pendant un appel : c'est `quitter()`, dans le menu, qui sait le terminer proprement.
                // Ni pendant qu'un compte rendu s'écrit : il serait perdu.
                if !self.enAppel, !self.finEnCours, !self.enPreparation, !self.redactionEnCours { NSApp.terminate(nil) }
            }
            self.publier()
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(ecransChanges), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        // Au réveil du Mac, l'écran peut avoir changé pendant la veille sans que macOS le redise : l'encoche se replace.
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(ecransChanges), name: NSWorkspace.didWakeNotification, object: nil)
        for nom in [NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(ecransChanges), name: nom, object: nil)
        }
        // Le déverrouillage de la session n'a pas d'autre annonce que celle-ci.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(ecransChanges), name: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil)

        if let lieu = Placement.lieu(), options.mode == .demo { print("Encoche : " + Placement.description(lieu)) }
        publier()
        switch options.mode {
        case .veille:
            controlerALOuverture()
            // Rouverte par l'installateur ou par une commande, pas par Antonin : aucune question. Le 28/12/2026, la
            // question posée après une réinstallation a été validée par mégarde et l'écoute a duré 34 minutes.
            if ProcessInfo.processInfo.environment["BRISTOL_SANS_QUESTION"] == nil { proposerAuLancement() }
            veillerSurLHeure()
            ecouterLesClicsSurLEncoche()
        case .demo:
            if options.touches {
                Task { @MainActor [weak self] in
                    await self?.essayerLesTouchesDuRepos()
                    self?.rejouer()
                    self?.filmerLEncoche()
                }
            } else {
                rejouer()
                filmerLEncoche()
            }
        case .direct: demarrerEcoute(origine: "app lancée en mode direct")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        FenetreBilan.noterLaFermetureDeLApp()
        // Une app fermée ne laisse pas derrière elle un état qui dirait qu'elle suit un appel.
        try? FileManager.default.removeItem(at: Telecommande.fichierEtat)
    }

    @objc private func ecransChanges() {
        placer()
        relancerLaVeilleDuRepos()
    }

    /// L'app est relancée (Spotlight, Finder) alors qu'elle tourne : on montre où elle est.
    /// Au repos, sans question déjà à l'écran : « Suivre cet appel ? », comme à l'ouverture. Sinon, le menu.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        // Ouverte par Antonin (Spotlight, Finder), l'app passe au premier plan ; rouverte en arrière-plan par un script
        // (`open -g`), non. Dans ce second cas rien ne se montre : le 29/12/2026 à 12 h 36, une relance faite par une
        // session a posé « Suivre cet appel ? » sous l'encoche pendant qu'il travaillait.
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard let self, NSApp.isActive else { return }
            if self.options.mode == .veille, !self.enAppel, !self.finEnCours, self.preparation == nil, self.attenteDeMacOS == nil,
               self.proposition == nil, self.verification?.pret ?? true {
                self.proposerAuLancement()
                self.regarderLHeure()
            } else {
                self.regie?.ouvrirLeMenu()
            }
        }
        return false
    }

    /// Antonin ouvre l'app au début de son appel : la question arrive tout de suite, et se retire seule.
    private func proposerAuLancement() {
        lancements += 1
        auLancement = (Proposition.auLancement(rang: lancements), Date().addingTimeInterval(Proposition.dureeAuLancement))
    }

    /// Sans icône dans la barre des menus, un clic sur l'encoche ouvre le menu. L'encoche ne reçoit rien de macOS :
    /// on regarde donc les clics faits ailleurs que dans l'app, et on ne retient que ceux qui tombent sur elle.
    private func ecouterLesClicsSurLEncoche() {
        clicsHorsApp = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let lieu = Placement.lieu(), lieu.aUneEncoche, lieu.largeurEncoche > 0 else { return }
                // Souris en butée contre le haut de l'écran comprise : voir `Pointeur`.
                let surLEncoche = Pointeur.surLEncoche(
                    NSEvent.mouseLocation, ecran: lieu.ecran.frame, largeurEncoche: lieu.largeurEncoche, haut: lieu.haut)
                if surLEncoche { self.regie?.ouvrirLeMenu() }
            }
        }
    }

    /// Ce que le menu dira sur sa dernière ligne d'information.
    func dire(_ texte: String?) { message = texte }

    // MARK: Le dossier des appels, les interrupteurs, le manuel

    /// macOS demande la permission la première fois qu'une app lit dans Documents. L'app installée n'y touche donc
    /// pas tant qu'on ne s'en est pas servi : ouvrir l'app ou son menu ne pose aucune question.
    ///
    /// Lire dans Documents attend la réponse d'Antonin quand macOS pose sa question, et une lecture faite sur le fil
    /// principal fige alors toute l'app (28/12/2026 : même « Quitter » ne répondait plus). Le fil principal n'y lit donc
    /// qu'une fois que `sonderDossier` a obtenu une réponse, hors du fil principal, dans ce lancement de l'app.
    private static let cleDossier = "dossierDesAppelsUtilise"
    private var dossierDejaUtilise: Bool { !options.installee || UserDefaults.standard.bool(forKey: Self.cleDossier) }
    private var dossierLisible: Bool { dossierOuvert }
    func dossierUtilise() { if options.installee { UserDefaults.standard.set(true, forKey: Self.cleDossier) } }

    /// Touche le dossier des appels hors du fil principal. Si macOS pose sa question, l'app le dit et continue de
    /// répondre en attendant.
    private func sonderDossier() async -> Verification.Dossier {
        if dossierOuvert { return .accessible }
        let racine = options.seances
        let sonde = Task.detached(priority: .userInitiated) { () -> Bool in
            do {
                try FileManager.default.createDirectory(at: racine, withIntermediateDirectories: true)
                _ = try FileManager.default.contentsOfDirectory(atPath: racine.path)
                return true
            } catch {
                return false
            }
        }
        let garde = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if !Task.isCancelled { self?.attendreMacOS("l'accès au dossier Documents") }
        }
        let accessible = await sonde.value
        garde.cancel()
        finDAttente()
        if accessible {
            dossierOuvert = true
            dossierUtilise()
        }
        return accessible ? .accessible : .refuse
    }

    /// Ouvre le dossier des appels dans le Finder (menu). Le dossier est d'abord touché hors du fil principal.
    func ouvrirDossierDesAppels() {
        Task { @MainActor [weak self] in
            guard let self, await self.sonderDossier() == .accessible else {
                self?.message = "macOS refuse à Bristol l'accès au dossier Documents."
                self?.publier()
                return
            }
            NSWorkspace.shared.open(self.pilote?.ecriture?.dossier ?? self.magasin.racine)
        }
    }

    // MARK: Le contrôle d'avant appel

    /// Lit ce qu'il faut pour suivre un appel : micro, son du Mac, modèle français, dossier des appels.
    /// `demander` : fait poser par macOS les questions qu'il n'a pas encore posées, et attend les réponses sans rien
    /// figer. Sans lui, rien n'est demandé et aucune fenêtre de macOS n'apparaît.
    @discardableResult
    func verifier(demander: Bool) async -> Verification {
        #if AVEC_DIRECT
        var micro = Autorisations.etatMicro
        if micro == .pasDemandee, demander, !Task.isCancelled {
            attendreMacOS("l'autorisation du micro")
            _ = await Autorisations.demanderMicro()
            finDAttente()
            micro = Autorisations.etatMicro
        }
        var son = Autorisations.etatSonDuMac
        if son == .pasDemandee, demander, !Task.isCancelled {
            attendreMacOS("l'autorisation d'écouter le son du Mac")
            await Autorisations.demanderSonDuMac()
            finDAttente()
            son = Autorisations.etatSonDuMac
        }
        var modele = await EcouteDirecte.modele()
        // Le modèle français manque à cette app (nouvelle installation, ou l'inventaire d'Apple qui se trompe) : elle
        // le réserve et le fait installer seule, une fois par contrôle. Antonin n'a pas à passer par le menu avant un
        // appel (sa demande du 28/12/2026).
        if modele == .aInstaller, !installation {
            installation = true
            message = "Transcription : installation du modèle français…"
            publier()
            do { message = try await EcouteDirecte.installerTranscription() } catch {
                message = "Transcription : installation impossible (\((error as? LocalizedError)?.errorDescription ?? error.localizedDescription))."
            }
            installation = false
            modele = await EcouteDirecte.modele()
            if modele == .installe { message = nil }
        }
        let dossier: Verification.Dossier = demander || dossierDejaUtilise ? await sonderDossier() : .jamaisUtilise
        let constats = Verification.Constats(micro: micro, sonDuMac: son, modele: modele, dossier: dossier, survol: survolVivant)
        #else
        let constats = Verification.Constats(ecouteCompilee: false, micro: .inconnue, sonDuMac: .inconnue, modele: .indisponible, dossier: .jamaisUtilise)
        #endif
        let resultat = Verification(constats)
        verification = resultat
        verifieLe = Date()
        publier()
        return resultat
    }

    /// À l'ouverture : l'app regarde ce qui lui manque et le dit tout de suite, sous l'encoche et dans son menu.
    private func controlerALOuverture() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let resultat = await self.verifier(demander: false)
            guard !resultat.pret, !self.enAppel, !self.enPreparation else { return }
            self.annoncer("Bristol n'est pas prêt", resultat.resume + " Clique sur l'encoche : le menu dit quoi faire.", secondes: 10)
        }
    }

    /// Le menu : fait poser par macOS les questions qui manquent, maintenant plutôt qu'au début d'un appel.
    func demanderLesAutorisations() {
        guard !enAppel, !enPreparation else { return }
        // L'enregistrement de l'écran sert aux captures de la visio. C'est ce geste d'Antonin qui pose la question.
        if !Photographe.autorise { Photographe.demander() }
        rangDePreparation += 1
        let rang = rangDePreparation
        preparationDeSuivi = false
        preparation = Task { @MainActor [weak self] in
            guard let self else { return }
            let resultat = await self.verifier(demander: true)
            // Annulée ou remplacée entre-temps : ce n'est plus à elle de parler.
            guard self.rangDePreparation == rang, !Task.isCancelled else { return }
            self.preparation = nil
            if self.suiviDemande {
                self.reprendreLeSuiviDemande()
            } else {
                self.annoncer(resultat.pret ? "Bristol est prêt" : "Bristol n'est pas prêt", resultat.pret ? "Tu peux suivre un appel." : resultat.resume, secondes: 8)
            }
            self.publier()
        }
        publier()
    }

    /// Le menu : refait le contrôle sans rien demander.
    func recontroler() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let resultat = await self.verifier(demander: false)
            guard !self.enAppel, !self.enPreparation else { return }
            self.annoncer(resultat.pret ? "Bristol est prêt" : "Bristol n'est pas prêt", resultat.pret ? "Tu peux suivre un appel." : resultat.resume, secondes: 8)
        }
    }

    /// macOS pose une question : l'app le dit sous l'encoche, dans son menu et au terminal, et passe devant pour que
    /// la fenêtre de macOS ne reste pas cachée derrière une app en plein écran.
    private func attendreMacOS(_ quoi: String) {
        attenteDeMacOS = quoi
        annoncer("macOS te pose une question", "Réponds « Autoriser » : \(quoi).", secondes: nil)
        NSApp.activate(ignoringOtherApps: true)
        publier()
    }

    private func finDAttente() {
        guard attenteDeMacOS != nil else { return }
        attenteDeMacOS = nil
        retirerAnnonce()
        publier()
        reprendreLeSuiviDemande()
    }

    /// « Suivre » avait été demandé pendant une question de macOS venue d'ailleurs (contrôle, dossier, autorisations) :
    /// maintenant que l'app est libre, le suivi démarre.
    private func reprendreLeSuiviDemande() {
        guard suiviDemande, preparation == nil, attenteDeMacOS == nil else { return }
        suiviDemande = false
        demarrerEcoute(origine: origineDuSuivi + ", parti après une question de macOS")
    }

    /// Une annonce sous l'encoche en dehors de tout appel. `secondes` nil : elle reste jusqu'à `retirerAnnonce`.
    private func annoncer(_ titre: String, _ detail: String, secondes: Double?) {
        guard !enAppel else { return }
        rangDAnnonce += 1
        annonceAffichee = true
        let rang = rangDAnnonce
        panneau?.partage(visible: true)
        montrer(Affiche(annonce: titre, detail: Texte.couper(detail, a: 110)))
        guard let secondes else { return }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(secondes * 1_000_000_000))
            guard let self, self.rangDAnnonce == rang else { return }
            self.retirerAnnonce()
        }
    }

    private func retirerAnnonce() {
        rangDAnnonce += 1
        guard annonceAffichee else { return }
        annonceAffichee = false
        if !enAppel { montrer(nil) }
    }

    // MARK: Le conseiller du serveur

    /// Le nom du serveur, s'il est écrit dans `reglages.json` (`"conseillerServeur": "mon-serveur"`). Sans lui,
    /// rien ne quitte le Mac.
    private var hoteDuConseiller: String? {
        struct Lu: Decodable { var conseillerServeur: String? }
        let url = options.seances.appendingPathComponent("reglages.json")
        guard dossierLisible, let data = try? Data(contentsOf: url), let lu = try? JSONDecoder().decode(Lu.self, from: data) else {
            return nil
        }
        return RelaisConseiller.hote(lu.conseillerServeur)
    }

    /// Raccroche : à la fin de l'appel, quand il est abandonné, et avant toute nouvelle connexion.
    private func couperLeConseiller() {
        relais?.arreter()
        relais = nil
        conseillerServeur = nil
    }

    /// Ouvre le fil vers le conseiller du serveur pour un vrai appel. Pour l'appel d'essai, seulement vers une
    /// commande d'essai (`BRISTOL_RELAIS_COMMANDE`) : une démonstration ne part pas sur le serveur.
    private func relierLeConseiller(_ pilote: Pilote) {
        couperLeConseiller()
        guard let ecriture = pilote.ecriture else { return }
        let lancement: [String]
        if let essai = ProcessInfo.processInfo.environment["BRISTOL_RELAIS_COMMANDE"], !essai.isEmpty {
            lancement = essai.split(separator: " ").map(String.init)
        } else if !enDemo || essaiParLeServeur, let hote = hoteDuConseiller {
            lancement = RelaisServeur.ssh(hote)
        } else {
            return
        }
        conseillerServeur = "connexion au serveur"
        // Après « C'est un entretien », le relais repart sans les notes déjà données : elles peuvent venir des mots
        // de l'autre, et ne doivent pas être rappelées au serveur.
        weak var celuiCi: RelaisServeur?
        let nouveau = RelaisServeur(
            lancement: lancement, fiche: pilote.seance.preparation, feed: ecriture.feed,
            noter: { [ecriture] ligne in
                ecriture.ajouterNoteExterne(ligne)
                ecriture.journaliserRelais("note", ligne)
            }
        ) { [weak self] etat in
            // L'état d'un relais déjà remplacé ne compte plus.
            guard let self, let relais = self.relais, relais === celuiCi else { return }
            switch etat {
            case .connexion: self.conseillerServeur = "connexion au serveur"
            case .relie: self.conseillerServeur = "sur le serveur"
            case .muet: self.conseillerServeur = "sur le serveur, mais il ne répond pas ; /bristol sur le Mac marche"
            case .absent: self.conseillerServeur = "serveur injoignable, /bristol sur le Mac marche"
            }
            print("Conseiller : \(self.conseillerServeur ?? "")")
            if let pilote = self.pilote { self.rafraichir(pilote.seance) }
            fflush(stdout)
            let nom: String
            switch etat {
            case .connexion: nom = "connexion"
            case .relie: nom = "relié"
            case .muet: nom = "muet"
            case .absent: nom = "injoignable"
            }
            ecriture.journaliserRelais("etat", nom)
            self.publier()
        }
        celuiCi = nouveau
        relais = nouveau
        nouveau.demarrer()
    }

    // MARK: Le suivi proposé à l'heure du rendez-vous

    /// Toutes les quinze secondes, hors appel : la fiche préparée a-t-elle une heure, et est-ce maintenant ?
    private func veillerSurLHeure() {
        veille?.cancel()
        veille = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                self?.regarderLHeure()
                try? await Task.sleep(nanoseconds: 15_000_000_000)
            }
        }
    }

    private func regarderLHeure() {
        // Rien n'est lu dans Documents tant que macOS n'a pas répondu dans ce lancement (cf. `sonderDossier`).
        let libre = !enAppel && !finEnCours && preparation == nil && attenteDeMacOS == nil
        if let lancement = auLancement, lancement.fin < Date() || propositionsEcartees.contains(lancement.proposition.cle) {
            auLancement = nil
        }
        // Le rendez-vous préparé d'abord : il porte un nom. Sinon la question de l'ouverture, tant qu'elle vaut.
        let prevue = dossierLisible || options.fiche != nil
            ? Proposition.pour(fichePreparee.preparation, maintenant: Date(), ecartees: propositionsEcartees) : nil
        let voulue = libre ? prevue ?? (verification?.pret ?? true ? auLancement?.proposition : nil) : nil
        if let voulue, let montree = proposition, montree.cle != voulue.cle { retirerLaProposition() }
        if let voulue, proposition == nil, !annonceAffichee {
            proposition = voulue
            annoncer(voulue.titre, voulue.detail, secondes: nil)
            // Le nom du rendez-vous ne part pas dans un partage d'écran.
            panneau?.partage(visible: ProcessInfo.processInfo.environment["BRISTOL_PROPOSITION_VISIBLE"] != nil)
            suivreLePointeur()
            print("Suivi proposé : \(voulue.detail)")
            fflush(stdout)
            publier()
        } else if let voulue, proposition != nil, !annonceAffichee {
            // Une autre annonce a pris la place puis s'est retirée : la question revient tant qu'elle vaut.
            annoncer(voulue.titre, voulue.detail, secondes: nil)
            panneau?.partage(visible: ProcessInfo.processInfo.environment["BRISTOL_PROPOSITION_VISIBLE"] != nil)
        } else if voulue == nil, proposition != nil {
            // L'heure est passée, ou l'app est occupée ailleurs : la question se retire sans réponse.
            retirerLaProposition()
        }
    }

    private func retirerLaProposition() {
        guard proposition != nil else { return }
        proposition = nil
        if !enAppel { lacherLePointeur() }
        retirerAnnonce()
        publier()
    }

    /// Antonin dit oui (clic sur la bulle, ⌃⌥S, menu) : le suivi démarre. Sans proposition à l'écran, rien ne se passe.
    func accepterLaProposition() {
        guard let p = proposition else { return }
        propositionsEcartees.insert(p.cle)
        let detail = p.detail
        retirerLaProposition()
        demarrerEcoute(origine: "question « Suivre cet appel ? » acceptée (\(detail))")
    }

    /// Antonin passe (⌃⌥Espace, menu) : ce rendez-vous ne sera plus proposé.
    func ecarterLaProposition() {
        guard let p = proposition else { return }
        propositionsEcartees.insert(p.cle)
        retirerLaProposition()
    }

    var suiviPropose: String? { proposition?.detail }

    // MARK: Ce que l'app dit d'elle-même

    private var phase: EtatApp.Phase {
        if finEnCours { return .fin }
        if enAppel { return enDemo ? .essai : ecouteActive ? .appel : .demarrage }
        if attenteDeMacOS != nil { return .attente }
        if preparation != nil { return .preparation }
        return .repos
    }

    /// Met à jour l'icône, et écrit ce que l'app fait dans son fichier d'état : c'est lui que lisent `bristol etat`,
    /// `suivre`, `note`, `terminer` et `verifier`.
    func publier() {
        regie?.rafraichir()
        let dossier = enAppel || finEnCours ? pilote?.ecriture?.dossier.resolvingSymlinksInPath().path : nil
        var etat = EtatApp(
            phase: phase, dossier: dossier, detail: attenteDeMacOS, enPause: pilote?.seance.enPause ?? false,
            echec: dernierEchec?.raison, echecLe: dernierEchec?.quand, verification: verification, verifieLe: verifieLe,
            version: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String, jeton: jeton, quand: Date(),
            pid: ProcessInfo.processInfo.processIdentifier
        )
        etat.jetons = jetons
        etat.jetonVerifie = jetonVerifie
        etat.suiviDemande = suiviDemande
        etat.propose = suiviPropose
        etat.encoche = mesuresDeLEncoche()
        etat.redaction = redactionEnCours
        etat.ecrire(Telecommande.fichierEtat)
    }

    var appelInterrompu: Magasin.Interrompue? { dossierLisible ? magasin.interrompue() : nil }

    func interrupteur(_ cle: Interrupteurs.Cle) -> Bool { interrupteurs.allume(cle, reglages: reglagesDuFichier()) }

    func basculer(interrupteur cle: Interrupteurs.Cle) {
        let allume = interrupteurs.basculer(cle, reglages: reglagesDuFichier())
        // Un appel garde les réglages de son début : son journal doit pouvoir être rejoué à l'identique.
        message = enAppel ? "\(cle.titre) : \(allume ? "allumé" : "coupé") à partir du prochain appel." : nil
    }

    func ouvrirManuel() {
        guard let manuel = options.manuel else { return }
        NSWorkspace.shared.open(manuel)
    }

    /// Ouvre la fiche du prochain appel dans TextEdit. La première fois, elle est recopiée depuis la fiche d'exemple.
    func preparerProchainAppel() {
        guard let modele = options.ficheModele else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            guard await self.sonderDossier() == .accessible else {
                self.message = "macOS refuse à Bristol l'accès au dossier Documents : la fiche n'est pas écrite."
                self.publier()
                return
            }
            let fiche = self.options.seances.appendingPathComponent(FichePreparee.nom)
            do {
                if !FileManager.default.fileExists(atPath: fiche.path) { try Data(contentsOf: modele).write(to: fiche) }
                self.message = nil
                NSWorkspace.shared.open([fiche], withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"), configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
            } catch {
                self.message = "Impossible d'écrire la fiche : \(error.localizedDescription)"
            }
        }
    }

    /// Télécharge le modèle de transcription d'Apple, une fois, quand Antonin le demande dans le menu.
    func installerTranscription() {
        #if AVEC_DIRECT
        guard !installation else { return }
        installation = true
        message = "Transcription : téléchargement en cours…"
        Task { @MainActor [weak self] in
            do {
                self?.message = try await EcouteDirecte.installerTranscription()
            } catch {
                self?.message = "Installation impossible : \((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)"
            }
            self?.installation = false
            _ = await self?.verifier(demander: false)
        }
        #endif
    }

    private func placer() {
        guard let panneau, let lieu = Placement.lieu() else { return }
        ecran.encoche = lieu.encoche
        panneau.setFrame(lieu.cadre, display: true)
    }

    // MARK: Mesures : ce que l'app dessine autour de l'encoche

    /// Ce que l'app dessine en ce moment, comparé à l'encoche physique de l'écran. Lu par `bristol encoche`.
    func mesuresDeLEncoche() -> [String] {
        guard let lieu = Placement.lieu() else { return ["Aucun écran."] }
        var lignes = [Placement.description(lieu)]
        guard let panneau, panneau.isVisible, ecran.affiche != nil || ecran.repos != nil else {
            lignes.append("Fenêtre de Bristol : masquée. Rien n'est dessiné.")
            lignes.append("Dépasse l'encoche de 0 pt à gauche, 0 pt à droite, 0 pt dessous.")
            lignes.append(etatDuSurvol(lieu))
            return lignes
        }
        let quoi: String
        if ecran.repos != nil {
            quoi = "hors appel, ouverte sous la souris"
        } else if ecran.depliee != nil {
            quoi = "dépliée sous la souris"
        } else if let a = ecran.affiche, a.note != nil || a.fin != nil || a.accueil != nil || a.fete != nil {
            quoi = proposition != nil ? "une question est posée" : "une note ou une annonce est affichée"
        } else {
            quoi = "au repos"
        }
        // Les zones sont mesurées depuis le coin haut gauche du panneau, lui-même centré sur l'écran.
        let dessinees = ecran.zones.filter { ($0.key.hasPrefix("casquette.") || $0.key == "repos.bloc") && $0.value.height >= 1 && $0.value.width >= 1 }
        let union = dessinees.values.reduce(CGRect.null) { $0.union($1) }
        let cadre = panneau.frame
        let hautDuPanneau = lieu.ecran.frame.maxY - cadre.maxY
        let dessin: (x: Double, y: Double, largeur: Double, hauteur: Double)? = union.isNull ? nil
            : (Double(cadre.minX - lieu.ecran.frame.minX + union.minX), Double(hautDuPanneau + union.minY), Double(union.width), Double(union.height))
        let d = Depassement(
            dessin: dessin, milieu: Double(lieu.ecran.frame.width / 2), encoche: Double(max(lieu.largeurEncoche, 1)), haut: Double(lieu.haut))
        lignes.append("Fenêtre de Bristol : visible, \(quoi).")
        if let dessin {
            lignes.append(String(
                format: "Dessiné : de x=%.0f à x=%.0f (%.0f pt de large), jusqu'à %.0f pt sous le haut de l'écran.", dessin.x,
                dessin.x + dessin.largeur, dessin.largeur, dessin.y + dessin.hauteur))
        }
        lignes.append(String(format: "Dépasse l'encoche de %.0f pt à gauche, %.0f pt à droite, %.0f pt dessous.", d.gauche, d.droite, d.dessous))
        // Dans la barre des menus, seul le bandeau compte : ce qui pend dessous ne touche aucune icône.
        if let bandeau = ecran.zones["casquette.bandeau"], bandeau.width >= 1, ecran.repos == nil {
            let x = Double(cadre.minX - lieu.ecran.frame.minX + bandeau.minX)
            let b = Depassement(
                dessin: (x, 0, Double(bandeau.width), Double(min(bandeau.height, lieu.haut))), milieu: Double(lieu.ecran.frame.width / 2),
                encoche: Double(max(lieu.largeurEncoche, 1)), haut: Double(lieu.haut))
            lignes.append(String(format: "Dans la barre des menus : %.0f pt à gauche de l'encoche, %.0f pt à droite.", b.gauche, b.droite))
            if let libre = Self.placeAvantLaPremiereIcone(lieu) {
                lignes.append(String(
                    format: "Première icône de la barre à droite de l'encoche : à %.0f pt de son bord. %@", libre,
                    b.droite < libre ? "Bristol ne la recouvre pas." : "BRISTOL LA RECOUVRE."))
            }
        }
        if quoi == "au repos" { lignes.append(d.tientAuRepos ? "AU REPOS : tient dans la place d'un témoin." : "AU REPOS : DÉPASSE.") }
        return lignes
    }

    /// La place entre le bord droit de l'encoche et la première icône de la barre des menus (le témoin orange du
    /// micro, les icônes des apps). macOS donne la place des fenêtres sans autorisation ; aucun contenu n'est lu.
    static func placeAvantLaPremiereIcone(_ lieu: Placement.Lieu) -> Double? {
        guard lieu.aUneEncoche, let principal = NSScreen.screens.first,
              let fenetres = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        // CGWindowList compte depuis le coin haut gauche de l'écran principal.
        let gauche = Double(lieu.ecran.frame.minX), haut = Double(principal.frame.maxY - lieu.ecran.frame.maxY)
        let bordDroit = gauche + Double(lieu.ecran.frame.width / 2 + lieu.largeurEncoche / 2)
        let moi = ProcessInfo.processInfo.processIdentifier
        var plusProche: Double?
        for fenetre in fenetres {
            guard let couche = fenetre[kCGWindowLayer as String] as? Int, couche > 0, couche < 1000,
                  (fenetre[kCGWindowOwnerPID as String] as? Int32) != moi,
                  let cadre = fenetre[kCGWindowBounds as String] as? [String: Double],
                  let x = cadre["X"], let y = cadre["Y"], let l = cadre["Width"], let h = cadre["Height"]
            else { continue }
            // Une icône de la barre : petite, dans la hauteur de la barre, à droite de l'encoche.
            guard y >= haut, y + h <= haut + Double(lieu.haut) + 2, l < 400, x >= bordDroit - 1, x < gauche + Double(lieu.ecran.frame.width) else { continue }
            plusProche = min(plusProche ?? .infinity, x - bordDroit)
        }
        return plusProche
    }

    // MARK: Captures d'écran de l'appel

    private var photographe: Photographe?

    // MARK: Écoute oubliée

    private var dernierePhrase = Date()
    private var veilleDemandee = false
    private var rondeDeVeille: Task<Void, Never>?
    /// Le temps passé en pause depuis la dernière phrase ne compte pas comme du silence.
    private var debutDePause: Date?

    /// Appel du 28/12/2026 : deux objectifs sans indice, aucun conseiller, et personne pour le dire. Quinze secondes
    /// après le début, si rien ne pourra cocher un objectif, l'encoche le dit une fois.
    private func prevenirSansConseiller(_ pilote: Pilote) {
        Task { @MainActor [weak self, weak pilote] in
            try? await Task.sleep(nanoseconds: 15_000_000_000)
            guard let self, let pilote, self.pilote === pilote, !pilote.seance.terminee, self.conseillerServeur != "sur le serveur" else { return }
            let seance = pilote.seance
            let muets = seance.preparation.objectifs.filter {
                !BilanChiffre.suivable($0, conseillerPresent: seance.conseillerPresent) && !seance.objectifs.atteints.contains($0.id)
            }
            guard !muets.isEmpty else { return }
            let texte = muets.count == 1 ? "Pas de conseiller : coche « \(Texte.couper(muets[0].texte, a: 18)) » à la main." : "Pas de conseiller : coche tes objectifs à la main."
            pilote.recevoir(.suggestion(Suggestion(texte: texte, genre: .rappel, sujet: "sans-conseiller", source: .regle, urgente: false)))
        }
    }

    /// Antonin clique sur la question : il est bien en appel (ou il teste seul). Bristol ne redemande pas avant un quart d'heure.
    func continuerLEcoute() {
        guard enAppel, veilleDemandee else { return }
        veilleDemandee = false
        dernierePhrase = Date().addingTimeInterval(Veille.repit - Veille.avantLaQuestion)
        pilote?.recevoir(.commande(.masquer))
    }

    /// Toutes les dix secondes d'un appel : aucune phrase d'en face depuis cinq minutes, Bristol demande ; deux de plus, il termine.
    private func veillerSurLEcoute(_ pilote: Pilote) {
        dernierePhrase = Date()
        veilleDemandee = false
        debutDePause = nil
        rondeDeVeille?.cancel()
        rondeDeVeille = Task { @MainActor [weak self, weak pilote] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                guard let self, let pilote, self.enAppel, !self.finEnCours, self.pilote === pilote else { return }
                let enPause = pilote.seance.enPause
                if enPause {
                    if self.debutDePause == nil { self.debutDePause = Date() }
                } else if let debut = self.debutDePause {
                    self.dernierePhrase += Date().timeIntervalSince(debut)
                    self.debutDePause = nil
                }
                switch Veille.avis(silence: Date().timeIntervalSince(self.dernierePhrase), enPause: enPause, demande: self.veilleDemandee) {
                case .rien: break
                case .demander:
                    self.veilleDemandee = true
                    // Le délai de réponse part de la question, pas du début du silence.
                    self.dernierePhrase = Date().addingTimeInterval(-Veille.avantLaQuestion)
                    pilote.recevoir(.suggestion(Suggestion(texte: Veille.question, genre: .rappel, sujet: "veille", source: .regle, urgente: true)))
                case .arreter:
                    print("Aucune phrase d'en face depuis \(Int((Veille.avantLaQuestion + Veille.delaiDeReponse) / 60)) minutes : l'appel est terminé.")
                    self.terminerAppel()
                    return
                }
            }
        }
    }

    /// Prend une capture de la fenêtre de la visio, si un appel est suivi et que les captures y sont permises.
    func capturer(_ raison: Captures.Raison) {
        guard enAppel, let photographe else { return }
        Task { @MainActor in
            let prise = await photographe.capturer(raison)
            if raison == .demande { self.message = prise ? "Capture prise." : "Pas de capture : \(photographe.empechement ?? "trop proche de la précédente")." }
        }
    }

    // MARK: Repos : hors appel, l'encoche s'agrandit sous la souris

    private var veilleDuRepos: Timer?
    private var surLEncocheDepuis: Double?
    private var horsDuReposDepuis: Double?

    /// Regarde, seize fois par seconde, si la souris est posée sur l'encoche. Lire sa position ne demande aucune
    /// autorisation. Rien ne s'ouvre pendant un appel, une annonce ou une question : la casquette y suffit.
    private func veillerSurLeRepos() {
        guard options.mode == .veille, veilleDuRepos == nil else { return }
        ecran.actionsRepos = ActionsRepos(
            suivre: { [weak self] in self?.fermerLeRepos(); self?.demarrerEcoute(origine: "bouton « Suivre un appel » de l'encoche au survol") },
            bilan: { [weak self] in self?.fermerLeRepos(); self?.ouvrirDerniereCarte() },
            menu: { [weak self] in self?.fermerLeRepos(); self?.regie?.ouvrirLeMenu() })
        veilleArmeeA = ProcessInfo.processInfo.systemUptime
        veilleDuRepos = Timer.scheduledTimer(withTimeInterval: 0.0625, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.regarderLeRepos() }
        }
    }

    /// Le dernier regard du minuteur, où il a vu la souris, et ce qu'il en a conclu : lu par `bristol encoche`.
    private var dernierRegardDuRepos: Double?
    private var veilleArmeeA: Double?
    private var derniereSourisVue: CGPoint?

    /// Le minuteur repart de zéro : au réveil du Mac, au déverrouillage, quand l'écran change. Un minuteur qui ne
    /// battrait plus après une veille laisserait l'encoche sourde sans que rien ne le dise.
    private func relancerLaVeilleDuRepos() {
        guard options.mode == .veille else { return }
        veilleDuRepos?.invalidate()
        veilleDuRepos = nil
        veillerSurLeRepos()
    }

    var survolVivant: Bool? {
        guard options.mode == .veille else { return nil }
        let maintenant = ProcessInfo.processInfo.systemUptime
        guard let veilleDuRepos, veilleDuRepos.isValid else { return false }
        // Juste armé, il n'a pas encore regardé : on lui laisse deux secondes avant de le dire mort.
        if let arme = veilleArmeeA, maintenant - arme < 2 { return true }
        return Pointeur.regardVivant(dernier: dernierRegardDuRepos, maintenant: maintenant)
    }

    /// Une ligne pour `bristol encoche` : le survol bat-il, où est la souris, où est la zone qui ouvre.
    private func etatDuSurvol(_ lieu: Placement.Lieu) -> String {
        guard options.mode == .veille else { return "Survol au repos : sans objet (app lancée pour un essai)." }
        let maintenant = ProcessInfo.processInfo.systemUptime
        let e = lieu.ecran.frame
        let zone = Pointeur.zoneDuRepos(ecran: e, largeurEncoche: lieu.largeurEncoche, haut: lieu.haut)
        let age = dernierRegardDuRepos.map { String(format: "dernier regard il y a %.2f s", maintenant - $0) } ?? "jamais regardé"
        let vivant = survolVivant ?? false
        var texte = "Survol au repos : " + (vivant ? "actif" : "MORT") + " (\(age))."
        if !lieu.aUneEncoche {
            return "Survol au repos : " + (vivant ? "actif" : "MORT") + " (\(age)). Cet écran n'a pas d'encoche en ce moment : le survol n'ouvre rien."
        }
        // En points comptés depuis le coin haut gauche de l'écran, comme une capture.
        texte += String(format: " Zone qui ouvre : de x=%.0f à x=%.0f, jusqu'à y=%.0f.", zone.minX - e.minX, zone.maxX - e.minX, e.maxY - zone.minY)
        if let p = derniereSourisVue {
            texte += String(format: " Souris vue en x=%.0f y=%.0f : ", p.x - e.minX, e.maxY - p.y) + (zone.contains(p) ? "dans la zone." : "hors de la zone.")
        }
        if ecran.affiche != nil { texte += " Ignoré en ce moment : un appel ou une annonce occupe l'encoche." }
        return texte
    }

    private func regarderLeRepos() {
        dernierRegardDuRepos = ProcessInfo.processInfo.systemUptime
        guard let panneau, ecran.affiche == nil, let lieu = Placement.lieu() else {
            if ecran.repos != nil { rangDeRepli += 1; ecran.repos = nil }
            surLEncocheDepuis = nil
            return
        }
        let maintenant = ProcessInfo.processInfo.systemUptime
        let e = lieu.ecran.frame
        // Ramenée dans l'écran : jetée tout en haut, la souris bute sur le bord, que `contains` exclut.
        let pointeur = Pointeur.ramener(NSEvent.mouseLocation, dans: e)
        derniereSourisVue = pointeur
        let zone = Pointeur.zoneDuRepos(ecran: e, largeurEncoche: lieu.largeurEncoche, haut: lieu.haut)
        // En train de se replier et la souris revient sur l'encoche : elle se rouvre depuis l'état courant.
        if let repos = ecran.repos, repos.ouverture == 0 {
            if lieu.aUneEncoche, zone.contains(pointeur), NSEvent.pressedMouseButtons == 0 {
                rangDeRepli += 1
                ecran.repos?.ouverture = 1
                horsDuReposDepuis = nil
                panneau.ignoresMouseEvents = false
            }
            return
        }
        if ecran.repos == nil {
            // Zone généreuse : l'encoche et quelques points autour. Sans encoche (un jeu a changé la résolution),
            // rien ne s'ouvre : voir `Pointeur.ouvreLeRepos`.
            let ouvre = Pointeur.ouvreLeRepos(
                pointeur, ecran: e, largeurEncoche: lieu.largeurEncoche, haut: lieu.haut, aUneEncoche: lieu.aUneEncoche)
            guard ouvre, NSEvent.pressedMouseButtons == 0 else { surLEncocheDepuis = nil; return }
            // Un passage rapide vers la barre des menus n'ouvre rien : il faut s'y arrêter un instant.
            guard let depuis = surLEncocheDepuis else { surLEncocheDepuis = maintenant; return }
            guard maintenant - depuis >= 0.15 else { return }
            placer()
            ecran.repos = reposActuel()
            publier()
            horsDuReposDepuis = nil
            panneau.ignoresMouseEvents = false
            panneau.orderFrontRegardless()
        } else {
            let cadre = panneau.frame
            let ici = CGPoint(x: pointeur.x - cadre.minX, y: cadre.maxY - pointeur.y)
            let dessus = ecran.zones["repos.bloc"].map { $0.insetBy(dx: -10, dy: -10).contains(ici) } ?? true
            if dessus { horsDuReposDepuis = nil; return }
            // Un petit délai avant de se replier : sortir d'un point ne la fait pas clignoter.
            guard let depuis = horsDuReposDepuis else { horsDuReposDepuis = maintenant; return }
            if maintenant - depuis >= 0.15 { fermerLeRepos() }
        }
    }

    /// Où est le conseiller, en une ligne courte pour l'encoche.
    private var etatDuConseiller: String? {
        // Écrit pour qui jette un œil pendant l'appel : d'où viennent les notes, et quoi faire s'il n'y en a pas.
        // « Conseil : dans Claude Code, sur ce Mac » ne disait rien à Antonin (29/12/2026).
        if let serveur = conseillerServeur {
            if serveur == "sur le serveur" { return "soufflées par le serveur" }
            if serveur.hasPrefix("connexion") { return "le serveur se connecte…" }
            return serveur.hasPrefix("serveur injoignable") ? "serveur injoignable : coche tes objectifs à la main"
                : "le serveur ne répond pas : coche tes objectifs à la main"
        }
        guard let pilote else { return nil }
        return pilote.seance.conseillerPresent ? "soufflées par Claude, sur ce Mac" : "aucune : coche tes objectifs à la main"
    }

    private func reposActuel() -> Repos {
        let pret = verification?.pret ?? true
        let fiche: String?
        if case .prete = fichePreparee { fiche = ligneDeLaFiche } else { fiche = nil }
        return Repos(
            etat: verification?.resume ?? "Prêt à suivre un appel.", pret: pret, fiche: fiche, bilan: dossierDuDernierAppel != nil)
    }

    private func fermerLeRepos() {
        surLEncocheDepuis = nil
        horsDuReposDepuis = nil
        guard ecran.repos != nil, ecran.repos?.ouverture != 0 else { return }
        // Elle se referme en mouvement : le contenu part, la forme rentre dans l'encoche, puis la fenêtre s'efface.
        // Si la souris revient entre-temps, `regarderLeRepos` la rouvre depuis là où elle en est.
        ecran.repos?.ouverture = 0
        panneau?.ignoresMouseEvents = true
        rangDeRepli += 1
        let rang = rangDeRepli
        Task { @MainActor [weak self] in
            // La forme est rentrée dans l'encoche avant la fin du ressort : la fenêtre part dès qu'elle ne se voit plus.
            try? await Task.sleep(nanoseconds: 420_000_000)
            guard let self, self.rangDeRepli == rang, self.ecran.repos?.ouverture == 0 else { return }
            self.retirerLeRepos()
        }
    }

    private var rangDeRepli = 0

    /// Le bloc du repos disparaît tout de suite (un appel commence, une annonce arrive).
    private func retirerLeRepos() {
        rangDeRepli += 1
        guard ecran.repos != nil else { return }
        ecran.repos = nil
        publier()
        if ecran.affiche == nil {
            panneau?.ignoresMouseEvents = true
            panneau?.orderOut(nil)
        }
    }

    private func montrer(_ affiche: Affiche?) {
        if affiche != nil, ecran.repos != nil { ecran.repos = nil }
        ecran.affiche = affiche
        guard let panneau else { return }
        if affiche == nil {
            lacherLePointeur()
            panneau.orderOut(nil)
        } else if !panneau.isVisible {
            placer()
            panneau.orderFrontRegardless()
            suivreLePointeur()
        }
    }

    // MARK: Survol : la casquette se déplie sous la souris

    /// Regarde où est le pointeur tant que la casquette est à l'écran. Lire sa position ne demande aucune
    /// autorisation, et rien n'est écouté : ni clics, ni clavier.
    private func suivreLePointeur() {
        guard suivi == nil else { return }
        suivi = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                // De près, on regarde trente fois par seconde ; de loin, huit fois suffisent.
                let pres = self.regarderLePointeur()
                try? await Task.sleep(nanoseconds: pres ? 33_000_000 : 120_000_000)
            }
        }
    }

    private func lacherLePointeur() {
        suivi?.cancel()
        suivi = nil
        survol.ranger()
        pointeurSimule = nil
        ecran.depliee = nil
        panneau?.ignoresMouseEvents = true
    }

    /// Dit au survol où est le pointeur. Renvoie vrai s'il faut le regarder souvent : il est près de la
    /// casquette, ou elle est ouverte (un clic lancé de loin sur une touche doit trouver le panneau prêt).
    private func regarderLePointeur() -> Bool {
        guard let panneau, panneau.isVisible else { return false }
        let cadre = panneau.frame
        let pointeur = Pointeur.ramener(NSEvent.mouseLocation, dans: panneau.screen?.frame ?? cadre.insetBy(dx: -4000, dy: -4000))
        let aSuivre = survol.ouverte || cadre.insetBy(dx: -120, dy: -120).contains(pointeur)
        // Un bouton de la souris est enfoncé : un glisser qui passe par là n'ouvre pas la casquette, et rien ne
        // change au milieu d'un clic.
        if pointeurSimule == nil, NSEvent.pressedMouseButtons != 0 { return aSuivre }
        // Les zones sont mesurées depuis le coin haut gauche du panneau ; l'écran, lui, compte depuis le bas.
        let ici = CGPoint(x: pointeur.x - cadre.minX, y: cadre.maxY - pointeur.y)
        func dessus(marge: CGFloat) -> Bool {
            ecran.zones.contains { nom, zone in nom.hasPrefix("casquette.") && zone.insetBy(dx: -marge, dy: -marge).contains(ici) }
        }
        // Pour s'ouvrir et rester ouverte, quatre points de marge : un tremblement au bord ne la referme pas.
        let sur = pointeurSimule ?? dessus(marge: 4)
        if survol.pointeur(sur: sur, a: ProcessInfo.processInfo.systemUptime) { rafraichirDepliee() }
        // Le panneau ne prend les clics que si le pointeur est sur la casquette dessinée dépliée, sans la marge :
        // partout ailleurs, et tant qu'elle est repliée, ils vont à ce qui est dessous.
        // Une question posée sous l'encoche (« Suivre cet appel ? ») se répond aussi d'un clic sur la bulle.
        let surLaQuestion = proposition != nil && (ecran.zones["casquette.bloc"]?.contains(ici) ?? false)
        let prenable = ((pointeurSimule ?? dessus(marge: 0)) && ecran.depliee != nil) || surLaQuestion
        if panneau.ignoresMouseEvents == prenable { panneau.ignoresMouseEvents = !prenable }
        return survol.ouverte || cadre.insetBy(dx: -120, dy: -120).contains(pointeur)
    }

    /// Met à jour ce que la casquette montre dépliée (ou la replie).
    private func rafraichirDepliee() {
        var nouvelle: Depliee?
        // Pendant une annonce hors appel, rien ne se déplie : le fil du dernier appel n'a pas à réapparaître.
        if survol.ouverte, !annonceAffichee, let pilote {
            nouvelle = Depliee(
                pilote.seance, epinglee: survol.epinglee, dossier: pilote.ecriture != nil, finEnCours: finEnCours, carte: carteEcrite != nil)
            // L'état du conseiller se lit ici pendant l'appel, sans ouvrir le menu.
            if !pilote.seance.terminee { nouvelle?.conseiller = etatDuConseiller }
        }
        if nouvelle != ecran.depliee { ecran.depliee = nouvelle }
    }

    /// Une touche de la casquette dépliée a été pressée.
    func toucher(_ touche: Depliee.Touche) {
        touchesRecues.append("touche." + touche.rawValue)
        switch touche {
        case .pause, .reprendre: basculerPause()
        case .note: commander(.aide)
        case .annonce: commander(.annonceFaite)
        case .terminer: terminerAppel()
        case .garder: survol.garder()
        case .refermer: survol.refermer()
        case .dossier:
            if let dossier = pilote?.ecriture?.dossier { NSWorkspace.shared.activateFileViewerSelecting([dossier]) }
        case .carte:
            if carteEcrite != nil { ouvrirDerniereCarte() }
        }
        rafraichirDepliee()
    }

    private func installerRaccourcis() {
        raccourcis.installer()
        raccourcis.ajouter(Raccourcis.espace) { [weak self] in
            guard let self else { return }
            if self.proposition != nil { self.ecarterLaProposition() } else { self.commander(.masquer) }
        }
        raccourcis.ajouter(Raccourcis.s) { [weak self] in self?.accepterLaProposition() }
        raccourcis.ajouter(Raccourcis.p) { [weak self] in self?.basculerPause() }
        raccourcis.ajouter(Raccourcis.c) { [weak self] in self?.capturer(.demande) }
        raccourcis.ajouter(Raccourcis.n) { [weak self] in self?.commander(.aide) }
        raccourcis.ajouter(Raccourcis.t) { [weak self] in self?.commander(.annonceFaite) }
        raccourcis.ajouter(Raccourcis.f) { [weak self] in self?.terminerAppel() }
        for (rang, touche) in Raccourcis.chiffres.enumerated() {
            raccourcis.ajouter(touche) { [weak self] in self?.basculer(objectif: rang) }
        }
    }

    // MARK: Commandes (menu et raccourcis)

    func commander(_ commande: Commande) {
        guard enAppel else { return }
        // « C'est un entretien » : plus rien de l'autre ne doit partir. Le fil vers le serveur est coupé avant que
        // le type change (le conseiller du serveur disparaît avec ce qu'il avait lu), puis rouvert avec la fiche
        // corrigée : seules les phrases d'Antonin y repartent.
        let relie = commande == .entretien && relais != nil
        if relie { couperLeConseiller() }
        pilote?.recevoir(.commande(commande))
        #if AVEC_DIRECT
        // En entretien rien n'est gardé : ce qui l'avait été est effacé.
        if commande == .entretien { ecoute?.cesserDeGarder(effacer: true) }
        if commande == .entretien { photographe?.effacer(); photographe = nil }
        #endif
        if relie, let pilote { relierLeConseiller(pilote) }
    }

    func basculerPause() {
        guard let pilote, enAppel else { return }
        let versLaPause = !pilote.seance.enPause
        #if AVEC_DIRECT
        // La pause coupe l'écoute à la source : ce qui se dit alors n'est ni transcrit ni écrit.
        ecoute?.enPause = versLaPause
        photographe?.pause(versLaPause)
        #endif
        commander(versLaPause ? .pause : .reprise)
        publier()
    }

    func basculer(objectif rang: Int) {
        guard let pilote, enAppel else { return }
        let objectifs = pilote.seance.preparation.objectifs
        guard objectifs.indices.contains(rang) else { return }
        touchesRecues.append("objectif.\(rang)")
        commander(.basculer(objectif: objectifs[rang].id))
    }

    /// Termine l'appel. En direct, on coupe d'abord les prises de son et on attend les derniers mots
    /// de la transcription : ils doivent entrer dans le compte rendu.
    func terminerAppel(puis suite: (@MainActor () -> Void)? = nil) {
        guard !finEnCours else { return }
        // « Terminer » pendant que le suivi se prépare : on y renonce, rien ne démarrera après coup.
        if !enAppel, enPreparation || suiviDemande {
            annulerPreparation()
            suite?()
            return
        }
        #if AVEC_DIRECT
        if let ecoute {
            self.ecoute = nil
            finEnCours = true
            message = "Je termine : j'attends les derniers mots."
            publier()
            // La casquette dépliée le dit aussi, et retire les touches qui n'ont plus d'effet.
            rafraichirDepliee()
            // La fin va à cet appel-ci, quoi qu'il arrive pendant l'attente.
            let pilote = self.pilote
            Task { @MainActor [weak self] in
                await ecoute.terminer()
                self?.message = nil
                self?.finEnCours = false
                pilote?.recevoir(.commande(.fin))
                self?.publier()
                self?.rafraichirDepliee()
                suite?()
            }
            return
        }
        #endif
        commander(.fin)
        suite?()
    }

    /// Relance les prises de son sans toucher à l'appel : à faire après avoir branché ou changé un casque,
    /// si l'app dit qu'elle n'entend plus une voix.
    func relancerEcoute() {
        #if AVEC_DIRECT
        guard enAppel, !finEnCours, let pilote, let ancienne = ecoute else { return }
        ancienne.arreter()
        ecoute = nil
        ecouteActive = false
        message = nil
        brancherEcoute(sur: pilote, reprise: false)
        #endif
    }

    /// Quitter pendant un appel le termine proprement : le bilan est écrit avant de partir, et si un compte rendu
    /// est en cours de rédaction, on l'attend. Un second « Quitter » part tout de suite.
    func quitter() {
        redactions.removeAll { !$0.redactionEnCours }
        if quitteDesQuePossible || !(enAppel || !redactions.isEmpty) {
            NSApp.terminate(nil)
            return
        }
        quitteDesQuePossible = true
        if enAppel {
            terminerAppel()
        } else {
            message = "Je quitte dès que le compte rendu est écrit."
            publier()
        }
    }

    // MARK: Démarrer un appel

    /// Rejoue l'appel fictif dans l'encoche.
    func rejouer() {
        guard !enAppel, !finEnCours, !enPreparation else { return }
        message = nil
        guard let url = options.scenario else {
            message = "Appel d'essai introuvable."
            return
        }
        do {
            let scenario = try Scenario(fichier: url)
            let demo = Demo(scenario: scenario, vitesse: options.vitesse)
            let debut = Date()
            let ecriture = try? Magasin(racine: options.demos).ouvrir(scenario.preparation, date: debut)
            let pilote = Pilote(
                seance: Seance(scenario.preparation, reglages: chargerReglages(), conseillerPresent: true), debut: debut,
                conseiller: ConseillerRejoue(scenario, vitesse: demo.vitesse), ecriture: ecriture,
                // L'appel rejoué lit aussi les notes soufflées par une session (`notes.md`) : c'est ainsi qu'on
                // essaie le skill /bristol de bout en bout sans rien écouter.
                notesExternes: true, horloge: { demo.horloge })
            self.demo = demo
            panneau?.partage(visible: true)
            lancer(pilote)
        } catch {
            message = "Appel d'essai illisible : \(error.localizedDescription)"
        }
    }

    /// Écoute un vrai appel : micro, son du Mac, transcription. Demande les autorisations de macOS la première fois.
    ///
    /// Rien n'est ouvert avant le contrôle : s'il manque une autorisation ou le modèle français, l'app le dit sous
    /// l'encoche et dans son menu, et aucun dossier d'appel vide n'est laissé derrière. Si macOS doit poser une question,
    /// l'app l'annonce et attend la réponse sans se figer ; le suivi démarre dès qu'elle est donnée.
    /// Ce qui a lancé le suivi en cours, écrit dans le dossier de l'appel (`origine.txt`) : le 28/12/2026, deux
    /// écoutes sont parties sans qu'on puisse dire d'où.
    private var origineDuSuivi = "inconnue"

    func demarrerEcoute(origine: String) {
        guard !enAppel, !finEnCours else { return }
        origineDuSuivi = origine
        // L'app est déjà occupée : si c'est par un suivi, rien à faire ; sinon la demande est gardée et part ensuite.
        if preparation != nil || attenteDeMacOS != nil {
            if !(preparation != nil && preparationDeSuivi) { suiviDemande = true }
            publier()
            return
        }
        message = nil
        #if AVEC_DIRECT
        annoncer("Je prépare l'écoute", "micro, son du Mac, transcription", secondes: nil)
        rangDePreparation += 1
        let rang = rangDePreparation
        preparationDeSuivi = true
        preparation = Task { @MainActor [weak self] in
            guard let self else { return }
            let resultat = await self.verifier(demander: true)
            // Annulée ou remplacée entre-temps : ce n'est plus à elle d'ouvrir un appel.
            guard self.rangDePreparation == rang, !Task.isCancelled else { return }
            // La clé est lue une fois, hors du fil principal, et reste en mémoire le temps de l'appel.
            let cle = await Task.detached { CleAPI.lire() }.value
            guard self.rangDePreparation == rang, !Task.isCancelled else { return }
            self.preparation = nil
            self.preparationDeSuivi = false
            if resultat.pret {
                self.ouvrirAppel(cle: cle)
            } else {
                self.echouer([resultat.resume, resultat.premierGeste].compactMap { $0 }.joined(separator: " "))
            }
            self.publier()
        }
        publier()
        #else
        message = "Cette version a été compilée sans l'écoute en direct."
        #endif
    }

    /// Abandonne un démarrage qui attend (menu, « Annuler »).
    func annulerPreparation() {
        preparation?.cancel()
        preparation = nil
        rangDePreparation += 1
        preparationDeSuivi = false
        suiviDemande = false
        attenteDeMacOS = nil
        retirerAnnonce()
        publier()
    }

    /// Un démarrage qui n'aboutit pas : la raison va sous l'encoche, dans le menu et au terminal.
    private func echouer(_ raison: String) {
        message = "Je ne peux pas suivre l'appel. " + raison
        dernierEchec = (raison, Date())
        annoncer("Je ne peux pas suivre l'appel", raison, secondes: 12)
    }

    #if AVEC_DIRECT
    private func ouvrirAppel(cle: String?) {
        guard !enAppel, !finEnCours else { return }
        let fiche = fichePreparee
        message = fiche.avertissement
        let reglages = chargerReglages()
        let debut = Date()
        let preparation = fiche.preparation.demarree(debut)
        do {
            let ecriture = try magasin.ouvrir(preparation, date: debut, conseillerPresent: cle != nil, reglages: reglages)
            let seance = Seance(preparation, reglages: reglages, conseillerPresent: cle != nil)
            ecouter(seance, debut: debut, ecriture: ecriture, cle: cle, coupeeDepuis: nil)
        } catch {
            echouer("Impossible d'ouvrir le dossier de l'appel : \(error.localizedDescription)")
        }
    }
    #endif

    /// Reprend l'appel coupé (plantage, Mac éteint) là où il en était.
    func reprendreInterrompu() {
        guard !enAppel, !finEnCours, !enPreparation, let interrompu = appelInterrompu else { return }
        message = nil
        #if AVEC_DIRECT
        do {
            let ecriture = try magasin.reprendre(interrompu)
            let cle = CleAPI.lire()
            // La séance se rebâtit avec le conseiller et les réglages de l'appel d'origine, écrits dans son journal.
            let seance = interrompu.rebatir(conseillerPresent: cle != nil, reglages: chargerReglages())
            ecouter(seance, debut: interrompu.debut, ecriture: ecriture, cle: cle, coupeeDepuis: interrompu.dernierInstant)
        } catch {
            message = "Reprise impossible : \(error.localizedDescription)"
        }
        #else
        message = "Cette version a été compilée sans l'écoute en direct."
        #endif
    }

    /// Clôt l'appel coupé sans le reprendre : écrit son bilan avec ce qui a été entendu.
    func cloreInterrompu() {
        guard !enAppel, !finEnCours, let interrompu = appelInterrompu else { return }
        do {
            let ecriture = try magasin.reprendre(interrompu)
            var seance = interrompu.rebatir(conseillerPresent: false, reglages: chargerReglages())
            let t = max(seance.t, interrompu.dernierInstant)
            _ = seance.recevoir(.commande(.fin), a: t)
            ecriture.consigner(Horodate(t, .commande(.fin)))
            ecriture.terminer(seance, redige: nil)
            let carte = Images.carte(Carte(BilanChiffre(seance), date: interrompu.debut), dans: ecriture.dossier)
            message = "Appel interrompu clos : son bilan est écrit" + (carte == nil ? "." : ", sa carte aussi.")
        } catch {
            message = "Impossible de clore l'appel interrompu : \(error.localizedDescription)"
        }
    }

    /// Les réglages : ceux de `reglages.json` dans le dossier des appels s'il existe, sinon ceux par défaut.
    /// Les deux interrupteurs du menu passent devant.
    private func chargerReglages() -> Reglages {
        var reglages = interrupteurs.appliquer(a: reglagesDuFichier { [weak self] in
            self?.message = "Réglages illisibles (reglages.json) : réglages par défaut."
        })
        if options.sansHumeur { reglages.humeur = false }
        return reglages
    }

    private func reglagesDuFichier(illisible: () -> Void = {}) -> Reglages {
        let url = options.seances.appendingPathComponent("reglages.json")
        guard dossierLisible, let data = try? Data(contentsOf: url) else { return Reglages() }
        if let lus = try? JSONDecoder().decode(Reglages.self, from: data) { return lus }
        illisible()
        return Reglages()
    }

    /// La fiche du prochain appel : celle donnée en argument et elle seule, sinon celle que le menu a fait préparer.
    /// Si elle manque, l'appel démarre sans fiche et le menu le dit ; une autre ne prend jamais sa place en silence.
    private var fichePreparee: FichePreparee {
        if let fiche = options.fiche {
            let lue = FichePreparee.lire(fiche)
            return lue == .aucune ? .illisible("Fiche introuvable (\(fiche.lastPathComponent)) : appel sans objectifs, humeur de l'échange coupée.") : lue
        }
        return FichePreparee.lire(options.seances.appendingPathComponent(FichePreparee.nom))
    }

    /// Ce que le menu dit de la fiche avant de démarrer. `nil` tant que l'app ne doit pas lire dans Documents.
    var ligneDeLaFiche: String? { dossierLisible || options.fiche != nil ? fichePreparee.ligne() : nil }

    #if AVEC_DIRECT
    /// `coupeeDepuis` : pour un appel repris après un arrêt brutal, l'instant où l'écoute s'était arrêtée.
    private func ecouter(_ seance: Seance, debut: Date, ecriture: EcritureSeance, cle: String?, coupeeDepuis: Double?) {
        let conseiller: ClientClaude? = cle == nil ? nil : ClientClaude(modele: Modeles.direct, effort: "low", cle: { cle })
        let redacteur: ClientClaude? =
            cle == nil ? nil : ClientClaude(modele: Modeles.compteRendu, effort: "medium", delai: 120, cle: { cle })
        let pilote = Pilote(
            seance: seance, debut: debut, conseiller: conseiller, redacteur: redacteur, ecriture: ecriture, notesExternes: true,
            horloge: { Date().timeIntervalSince(debut) })
        panneau?.partage(visible: false)
        lancer(pilote)
        // Avant le premier battement : le trou est noté, et personne n'est tenu pour « en train de parler ».
        if let coupeeDepuis { pilote.recevoir(.coupure(depuis: coupeeDepuis)) }
        brancherEcoute(sur: pilote, reprise: coupeeDepuis != nil)
    }

    /// Ouvre les prises de son et les relie à cet appel. Un échec est dit sous l'encoche, pas seulement dans le menu.
    private func brancherEcoute(sur pilote: Pilote, reprise: Bool) {
        let ecoute = EcouteDirecte(debut: pilote.debut)
        // Les événements vont à cet appel-ci, jamais à celui qui l'aurait remplacé entre-temps.
        ecoute.surEvenement = { [weak pilote, weak self] evenement in
            pilote?.recevoir(evenement)
            // Seule une phrase d'en face prouve qu'il y a un appel.
            if case .parole(let parole) = evenement, parole.voix == .eux {
                self?.dernierePhrase = Date()
                self?.veilleDemandee = false
            }
            // Une phrase qui désigne l'écran, ou « Claude, capture » dans la bouche d'Antonin.
            if case .parole(let parole) = evenement, let raison = Captures.declencheur(parole.texte, voix: parole.voix) {
                self?.capturer(raison)
            }
        }
        if !reprise, let dossier = pilote.ecriture?.dossier,
           Captures.permises(type: pilote.seance.preparation.type, reglage: pilote.seance.reglages.captures) {
            let photographe = Photographe(dossier: dossier, debut: pilote.debut)
            photographe.demarrer()
            self.photographe = photographe
        }
        ecoute.enPause = pilote.seance.enPause
        // Le son de l'appel est gardé dans son dossier, sauf en entretien ou si le réglage l'éteint.
        if Enregistrement.permis(type: pilote.seance.preparation.type, reglage: pilote.seance.reglages.audio) {
            ecoute.dossierAudio = pilote.ecriture?.dossier
        }
        self.ecoute = ecoute
        veillerSurLEcoute(pilote)
        prevenirSansConseiller(pilote)
        if !reprise, let dossier = pilote.ecriture?.dossier {
            let ligne = "Suivi lancé par : \(origineDuSuivi).\n"
            try? ligne.write(to: dossier.appendingPathComponent("origine.txt"), atomically: true, encoding: .utf8)
        }
        Task { @MainActor [weak self] in
            do {
                try await ecoute.demarrer()
                // Les prises de son sont ouvertes : c'est seulement maintenant que l'appel est dit « suivi ».
                if let self, self.ecoute === ecoute, self.pilote === pilote {
                    self.ecouteActive = true
                    self.rafraichir(pilote.seance)
                    self.publier()
                }
                // L'appel a vraiment commencé : sa fiche est rangée avec lui et ne servira pas au suivant.
                if let self, !reprise, self.options.fiche == nil, case .prete = self.fichePreparee, let dossier = pilote.ecriture?.dossier {
                    FichePreparee.ranger(self.options.seances.appendingPathComponent(FichePreparee.nom), dans: dossier)
                }
            } catch {
                // Une écoute déjà remplacée ou arrêtée exprès n'a rien à dire.
                guard let self, self.ecoute === ecoute else { return }
                self.ecoute = nil
                if error is CancellationError { return }
                let raison = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self.message = "Écoute impossible : \(raison)"
                // La raison va aussi dans l'état de l'app : `bristol suivre` la redit.
                self.dernierEchec = ("Écoute impossible : \(raison).", Date())
                self.ecouteActive = false
                guard self.pilote === pilote, self.enAppel else {
                    self.publier()
                    return
                }
                if reprise {
                    // L'appel interrompu reste à reprendre : sa fin n'est pas écrite dans son journal.
                    self.abandonner(raison)
                } else {
                    // Sans son, l'appel n'a pas commencé : on le termine tout de suite, le dossier garde la trace.
                    self.echecEcoute = raison
                    self.commander(.fin)
                }
            }
        }
    }

    /// Lâche l'appel repris sans l'écrire comme terminé, et dit pourquoi sous l'encoche pendant six secondes.
    private func abandonner(_ raison: String) {
        battement?.cancel()
        couperLeConseiller()
        let lache = pilote
        pilote = nil
        // Sans appel, la casquette n'a plus rien à déplier : elle se replie et rend les clics.
        survol.ranger()
        rafraichirDepliee()
        var carte = derniere
        carte?.note = nil
        carte?.fin = Affiche.Fin(titre: "Écoute impossible", detail: Texte.couper(raison, a: 70))
        derniere = nil
        montrer(carte)
        publier()
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            guard let self, self.pilote == nil || self.pilote === lache else { return }
            if self.pilote == nil, !self.annonceAffichee { self.montrer(nil) }
        }
    }
    #endif

    // MARK: Pendant l'appel

    private func lancer(_ pilote: Pilote) {
        self.pilote = pilote
        // Une annonce encore à l'écran (« Je prépare l'écoute ») laisse la place à l'appel.
        rangDAnnonce += 1
        annonceAffichee = false
        ecouteActive = false
        derniere = nil
        echecEcoute = nil
        carteEcrite = nil
        captures = 0
        photoFaite = false
        survolMontre = false
        // L'épingle de l'appel précédent ne passe pas à celui-ci : il commence replié.
        survol.ranger()
        pilote.surChangement = { [weak self] seance in self?.rafraichir(seance) }
        pilote.surFin = { [weak self] seance in self?.finir(seance) }
        pilote.surCompteRendu = { [weak self] resultat in self?.noter(resultat) }
        rafraichir(pilote.seance)
        publier()
        relierLeConseiller(pilote)

        battement?.cancel()
        let pas: UInt64 = demo == nil ? 200_000_000 : 40_000_000
        battement = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: pas)
                self?.battre()
            }
        }
    }

    private func battre() {
        guard let pilote, !pilote.seance.terminee else { return }
        if let demo, !demo.avancer(pilote) { return }
        if let demo, let image = options.photoDepliee ?? (options.touches ? options.demos.appendingPathComponent("depliee-touches.png") : nil),
           !survolMontre, demo.horloge >= 0.6 * demo.scenario.duree {
            survolMontre = true
            montrerLeSurvol(vers: image)
        }
        pilote.tic()
    }

    private func rafraichir(_ seance: Seance) {
        let ecritureSaine = pilote?.ecriture.map { $0.erreurs.isEmpty } ?? false
        var affiche = Affiche(
            EtatSeance(seance), bilanEcrit: ecritureSaine, carteEcrite: carteEcrite != nil, demarrage: !enDemo && !ecouteActive && !seance.terminee)
        // Le conseiller du serveur passe devant celui de la séance : c'est lui qui répond, ou qui manque.
        if affiche.conseil != nil, let serveur = conseillerServeur { affiche.conseil = serveur == "sur le serveur" ? .present : .peine }
        // Un appel fini faute de son le dit, au lieu d'annoncer un appel terminé.
        if let echecEcoute, affiche.fin != nil {
            affiche.fin = Affiche.Fin(titre: "Écoute impossible", detail: Texte.couper(echecEcoute, a: 70))
        }
        // Dépliée, la casquette suit l'appel : chaque phrase entre au fil dès qu'elle est entendue.
        rafraichirDepliee()
        guard affiche != derniere else { return }
        raconter(avant: derniere, apres: affiche, a: seance.t)
        derniere = affiche
        montrer(affiche)
        photographier(affiche, a: seance.t)
    }

    /// Supprime le son des appels plus vieux que la durée de conservation (`conservationAudio`, 30 jours par
    /// défaut). Seuls les fichiers audio partent : le compte rendu, la transcription et le bilan restent.
    private func purgerLAudio() {
        let jours = chargerReglages().conservationAudio
        let racine = options.seances
        DispatchQueue.global(qos: .utility).async {
            let gestion = FileManager.default
            let lecture = DateFormatter()
            lecture.dateFormat = "yyyy-MM-dd_HHmm"
            lecture.locale = Locale(identifier: "en_US_POSIX")
            var appels: [String: Date] = [:]
            for nom in (try? gestion.contentsOfDirectory(atPath: racine.path)) ?? [] {
                if let date = lecture.date(from: String(nom.prefix(15))) { appels[nom] = date }
            }
            for nom in Enregistrement.aPurger(appels, maintenant: Date(), jours: jours) {
                let dossier = racine.appendingPathComponent(nom)
                for fichier in (try? gestion.contentsOfDirectory(atPath: dossier.path)) ?? [] where Enregistrement.estUnFichierAudio(fichier) {
                    try? gestion.removeItem(at: dossier.appendingPathComponent(fichier))
                }
            }
        }
    }

    private func finir(_ seance: Seance) {
        couperLeConseiller()
        // Les captures sont triées avant que le bilan ne s'ouvre : il montre ce qui reste.
        photographe?.terminer()
        photographe = nil
        essaiParLeServeur = false
        // La carte de fin : l'image de l'appel, écrite dans son dossier à côté du bilan. Rien à dessiner quand
        // l'écoute n'a jamais démarré.
        if echecEcoute == nil, let pilote, let dossier = pilote.ecriture?.dossier {
            let carte = Carte(BilanChiffre(seance), date: pilote.debut)
            carteEcrite = Images.carte(carte, dans: dossier)
            if enDemo { print(carteEcrite.map { "Carte de fin d'appel : \($0.path)" } ?? "Carte de fin d'appel : PAS ÉCRITE") }
            // Le bilan s'ouvre dans sa fenêtre, sans prendre le clavier : rien n'est interrompu.
            // Un vrai appel, ou l'essai demandé dans le menu : le bilan sort. Un essai lancé par une commande
            // (`suivre --essai`, `demo`) ne fait rien surgir, sauf `--bilan`.
            let parCommande = options.mode == .demo || essaiParCommande
            essaiParCommande = false
            if !parCommande || options.bilanALaFin {
                let fenetre = FenetreBilan.ouvrir(carte, dossier: dossier, devant: false)
                if enDemo { print("FENETRE_BILAN=\(fenetre.windowNumber)"); fflush(stdout) }
                if options.touches {
                    // Le bilan de l'essai ne se montre pas : il est là pour que ses boutons soient pressés, pas pour
                    // surgir sur l'écran d'Antonin, qui le fermait au bouton rouge avant la fin de la passe.
                    fenetre.alphaValue = 0
                    fenetre.ignoresMouseEvents = true
                    essaiDuBilanEnCours = true
                    Task { @MainActor [weak self] in await self?.cliquerLeBilan(fenetre) }
                }
            }
        }
        rafraichir(seance)
        #if AVEC_DIRECT
        ecoute?.arreter()
        ecoute = nil
        if let dossier = pilote?.ecriture?.dossier { EcouteDirecte.compresserLesPistes(dans: dossier) }
        #endif
        ecouteActive = false
        if enDemo, let dossier = pilote?.ecriture?.dossier { print("Dossier de l'appel rejoué : \(dossier.path)") }
        demo = nil
        battement?.cancel()
        if let pilote, pilote.redactionEnCours { redactions.append(pilote) }
        publier()
        if quitteDesQuePossible {
            if !redactions.isEmpty {
                message = "Je quitte dès que le compte rendu est écrit."
                publier()
            } else {
                NSApp.terminate(nil)
            }
            return
        }
        let aQuitter = options.quitterALaFin
        let fini = pilote
        Task { @MainActor [weak self] in
            // La carte de fin reste six secondes, puis l'encoche se range. Tant que la souris est dessus,
            // ou qu'elle est gardée ouverte, elle reste : on est peut-être en train de relire le fil.
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            while let self, self.pilote === fini, self.survol.ouverte {
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
            guard let self, self.pilote === fini else { return }
            // Une annonce arrivée entre-temps (ce qui manque, une question de macOS) garde la place.
            if !self.annonceAffichee { self.montrer(nil) }
            // `--touches` : la passe finit par les boutons du bilan, puis rend la main avec son verdict.
            while self.essaiDuBilanEnCours { try? await Task.sleep(nanoseconds: 300_000_000) }
            if self.options.touches {
                // L'écran s'est éteint ou verrouillé en cours de route : ce que la passe a vu ne compte pas.
                if let empechement = Self.ecranIndisponible() {
                    print("\(empechement) pendant la passe : elle est nulle, à rejouer.")
                    fflush(stdout)
                    exit(2)
                }
                let refaits = self.reessais == 0 ? "" : " \(self.reessais) clic(s) ont dû être refaits."
                print((self.touchesRatees == 0 ? "Tous les boutons ont répondu." : "\(self.touchesRatees) bouton(s) n'ont pas répondu.") + refaits)
                fflush(stdout)
                if self.touchesRatees > 0 { exit(1) }
            }
            if aQuitter { NSApp.terminate(nil) }
        }
    }

    private func noter(_ resultat: Result<URL, ErreurConseil>) {
        switch resultat {
        case .success: message = "Compte rendu écrit dans le dossier de l'appel."
        case .failure(let erreur):
            message = "Compte rendu non rédigé (\(erreur.errorDescription ?? "erreur")). Le bilan, lui, est écrit."
        }
        redactions.removeAll { !$0.redactionEnCours }
        publier()
        if quitteDesQuePossible, redactions.isEmpty { NSApp.terminate(nil) }
    }

    // MARK: La carte du dernier appel

    /// Le dossier du dernier appel terminé : celui de cette session s'il y en a un, sinon le plus récent du
    /// dossier des appels. `nil` tant qu'aucun appel n'a laissé de bilan chiffré.
    var dossierDuDernierAppel: URL? {
        if let pilote, pilote.seance.terminee, let dossier = pilote.ecriture?.dossier { return dossier }
        guard dossierLisible else { return nil }
        return magasin.dossiers().first { FileManager.default.fileExists(atPath: $0.appendingPathComponent("bilan.json").path) }
    }

    /// Ouvre la carte du dernier appel. Si l'image manque (appel clos avant cette version, image effacée), elle
    /// est refaite à partir du bilan chiffré.
    func ouvrirDerniereCarte() {
        guard let dossier = dossierDuDernierAppel else {
            message = "Aucun appel terminé n'a encore de carte."
            return
        }
        guard let carte = try? Carte(dossier: dossier) else {
            message = "Impossible de relire le bilan de l'appel \(dossier.lastPathComponent)."
            return
        }
        FenetreBilan.ouvrir(carte, dossier: dossier)
    }

    /// Le menu : met le dernier appel à la corbeille (dossier, transcription, son), après confirmation d'Antonin.
    func supprimerLeDernierAppel() {
        guard !enAppel, !finEnCours, let dossier = magasin.dossiers().first else {
            message = enAppel ? "Termine d'abord l'appel en cours." : "Aucun appel à supprimer."
            return
        }
        let alerte = NSAlert()
        alerte.messageText = "Supprimer l'appel \(dossier.lastPathComponent) ?"
        alerte.informativeText = "Son dossier part à la corbeille avec sa transcription, son bilan et son enregistrement. Tu peux encore le récupérer tant que la corbeille n'est pas vidée."
        alerte.addButton(withTitle: "Supprimer")
        alerte.addButton(withTitle: "Annuler")
        NSApp.activate(ignoringOtherApps: true)
        guard alerte.runModal() == .alertFirstButtonReturn else { return }
        message = Self.mettreALaCorbeille(dossier, racine: magasin.racine) ? "Appel \(dossier.lastPathComponent) mis à la corbeille." : "Impossible de supprimer \(dossier.lastPathComponent)."
        publier()
    }

    /// Met un dossier d'appel à la corbeille, s'il est bien dans le dossier des appels. Retire aussi le lien « current ».
    static func mettreALaCorbeille(_ dossier: URL, racine: URL) -> Bool {
        let fm = FileManager.default
        let cible = dossier.resolvingSymlinksInPath().standardizedFileURL
        guard cible.deletingLastPathComponent().path == racine.resolvingSymlinksInPath().standardizedFileURL.path,
              (try? cible.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
        else { return false }
        let lien = racine.appendingPathComponent("current")
        if let vers = try? fm.destinationOfSymbolicLink(atPath: lien.path),
           URL(fileURLWithPath: vers, relativeTo: racine).resolvingSymlinksInPath().standardizedFileURL.path == cible.path {
            try? fm.removeItem(at: lien)
        }
        return (try? fm.trashItem(at: cible, resultingItemURL: nil)) != nil
    }

    // MARK: Démonstration : traces et images

    /// En démonstration, chaque changement de l'encoche est écrit sur la sortie : c'est le film de l'appel.
    private func raconter(avant: Affiche?, apres: Affiche, a t: Double) {
        guard enDemo else { return }
        let heure = Texte.duree(t)
        if apres.note != avant?.note {
            if let note = apres.note {
                print("[\(heure)] \(Self.nom(note.forme)) : \(note.texte)")
            } else if avant?.note != nil, apres.fin == nil {
                print("[\(heure)] la note se retire")
            }
        }
        let dejaObtenus = Set((avant?.objectifs ?? []).filter(\.atteint).map(\.id))
        for objectif in apres.objectifs where objectif.atteint && !dejaObtenus.contains(objectif.id) {
            print("[\(heure)] objectif obtenu : \(objectif.texte)")
        }
        if apres.lampe != avant?.lampe, case .coupee(let quoi) = apres.lampe { print("[\(heure)] \(quoi)") }
        if let fin = apres.fin, avant?.fin == nil { print("[\(heure)] \(fin.titre) · \(fin.detail)") }
        if let carte = apres.fin?.carte, avant?.fin?.carte == nil { print("[\(heure)] \(carte)") }
        fflush(stdout)
    }

    private static func nom(_ forme: Affiche.Forme) -> String {
        switch forme {
        case .souffle: return "note soufflée"
        case .fait: return "fait vérifié"
        case .chiffre: return "chiffre"
        case .objectif: return "objectif atteint"
        case .rappel: return "rappel"
        case .carton: return "carton"
        case .objection: return "objection relevée"
        case .interet: return "signe d'intérêt relevé"
        case .voix: return "conseil sur ta voix"
        }
    }

    private var pellicule: Film?
    private var prises: Timer?

    /// Filme l'encoche pendant l'extrait demandé de la démonstration, puis ferme le fichier.
    private func filmerLEncoche() {
        guard let url = options.film, let hote else { return }
        let echelle = panneau?.backingScaleFactor ?? 2
        // Le haut du panneau seulement : dessous, il n'y a que du vide.
        let taille = CGSize(width: hote.bounds.width * echelle, height: min(hote.bounds.height, 230) * echelle)
        let debut = options.filmDebut, fin = options.filmDebut + options.filmDuree
        prises = Timer.scheduledTimer(withTimeInterval: 1.0 / 20, repeats: true) { [weak self] minuterie in
            Task { @MainActor [weak self] in
                guard let self, let t = self.demo?.horloge, let vue = self.hote else { return }
                if t >= debut, t <= fin {
                    if self.pellicule == nil { self.pellicule = Film(vers: url, taille: taille, parSeconde: 20) }
                    if let photo = Film.photo(vue) { self.pellicule?.ajouter(photo) }
                } else if t > fin, let pellicule = self.pellicule {
                    minuterie.invalidate()
                    self.pellicule = nil
                    print(pellicule.finir() ? "Film de l'encoche : \(url.path) (\(pellicule.images) images)" : "Film de l'encoche : PAS ÉCRIT")
                    fflush(stdout)
                }
            }
        }
    }

    private func photographier(_ affiche: Affiche, a t: Double) {
        if let dossier = options.captures, captures < 40, let hote {
            captures += 1
            let heure = Texte.duree(t).replacingOccurrences(of: ":", with: "m")
            let url = dossier.appendingPathComponent(String(format: "%02d-%@.png", captures, heure))
            Task { @MainActor in
                // Le temps que la note finisse de monter.
                try? await Task.sleep(nanoseconds: 400_000_000)
                Images.photographier(hote, vers: url)
            }
        }
        // Une vraie photo d'écran, une seule, et seulement si macOS l'autorise déjà : on ne demande rien.
        if let photo = options.photoEcran, !photoFaite, affiche.note?.forme == .souffle, CGPreflightScreenCaptureAccess() {
            photoFaite = true
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 600_000_000)
                self?.photographierEcran(vers: photo, hauteur: Mesure.hauteurNote)
            }
        }
    }

    /// En démonstration : déplie la casquette comme si la souris s'y posait, presse deux de ses touches par de
    /// vrais clics (ils traversent le panneau comme ceux de la souris), la photographie, puis la replie.
    private func montrerLeSurvol(vers image: URL) {
        pointeurSimule = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 900_000_000)
            guard let self else { return }
            guard let depliee = self.ecran.depliee else {
                print("Casquette dépliée : elle ne s'est PAS ouverte.")
                self.pointeurSimule = nil
                return
            }
            let touches = depliee.touches.map(\.libelle).joined(separator: ", ")
            print("Casquette dépliée : \(depliee.fil.count) lignes au fil, \(depliee.objectifs.count) objectifs, touches : \(touches)")
            var garder = await self.cliquer("touche.garder")
            if garder, !self.survol.epinglee, self.options.touches {
                self.reessais += 1
                print("Clic sur « Garder ouvert » : manqué, je recommence")
                try? await Task.sleep(nanoseconds: 700_000_000)
                garder = await self.cliquer("touche.garder")
            }
            print("Clic sur « Garder ouvert » : " + (self.survol.epinglee ? "pris" : garder ? "PAS PRIS" : "PAS PRIS (touche introuvable)"))
            if !self.survol.epinglee { self.touchesRatees += 1 }
            if self.options.touches {
                // Un objectif coché puis décoché, la pause puis la reprise, une note demandée : chaque bouton à son tour.
                // Deux pressions au même endroit à moins d'une demi-seconde n'en font qu'une (garde du double clic) :
                // la seconde attend donc, comme le ferait une main.
                let pose: UInt64 = 650_000_000
                await self.presser("objectif.0", "le premier objectif (cocher)")
                try? await Task.sleep(nanoseconds: pose)
                await self.presser("objectif.0", "le premier objectif (décocher)")
                await self.presser("touche.pause", "Pause")
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                await self.presser("touche.reprendre", "Reprendre")
                await self.presser("touche.note", "Une note")
            }
            try? await Task.sleep(nanoseconds: 350_000_000)
            if let hote = self.hote, let dossier = self.options.captures {
                Images.photographier(hote, vers: dossier.appendingPathComponent("depliee.png"))
            }
            if CGPreflightScreenCaptureAccess() { self.photographierEcran(vers: image, hauteur: Mesure.hauteurMax) }
            // La photo a retenu l'app un instant : on laisse l'encoche se redessiner avant de viser.
            try? await Task.sleep(nanoseconds: 400_000_000)
            var refermer = await self.cliquer("touche.refermer")
            if refermer, self.survol.ouverte, self.options.touches {
                self.reessais += 1
                print("Clic sur « Refermer » : manqué, je recommence")
                try? await Task.sleep(nanoseconds: 700_000_000)
                refermer = await self.cliquer("touche.refermer")
            }
            print("Clic sur « Refermer » : " + (!self.survol.ouverte ? "pris" : refermer ? "PAS PRIS" : "PAS PRIS (touche introuvable)"))
            if self.survol.ouverte { self.touchesRatees += 1 }
            fflush(stdout)
            self.pointeurSimule = nil
            if self.options.touches {
                // La souris s'en va, revient, et termine l'appel par sa touche : le dernier bouton de l'appel.
                try? await Task.sleep(nanoseconds: 700_000_000)
                self.pointeurSimule = true
                try? await Task.sleep(nanoseconds: 900_000_000)
                // « Terminer » demande deux pressions : la première l'arme (« Terminer ? »), la seconde met fin à l'appel.
                let arme = await self.cliquer("touche.terminer")
                if !(arme && self.enAppel) { self.touchesRatees += 1 }
                print("Clic sur « Terminer » (première pression, qui arme) : " + (arme && self.enAppel ? "l'appel continue" : "INATTENDU"))
                // La confirmation : si la première pression s'est perdue, celle-ci arme seulement, et on recommence.
                var fini = false
                for essai in 1...4 where !fini {
                    try? await Task.sleep(nanoseconds: 650_000_000)
                    let avant = self.touchesRecues.count
                    _ = await self.cliquer("touche.terminer")
                    fini = self.touchesRecues.count > avant && self.touchesRecues.last == "touche.terminer"
                    if fini { print("Clic sur « Confirmer » : pris" + (essai > 1 ? " (au \(essai)e essai)" : "")) }
                    else if essai < 4 { self.reessais += 1; print("Clic sur « Confirmer » : manqué, je recommence") }
                }
                if !fini { self.touchesRatees += 1; print("Clic sur « Confirmer » : PAS PRIS") }
                fflush(stdout)
                self.pointeurSimule = nil
            }
        }
    }

    /// `--touches` : un clic au milieu du bilan qui vient de s'ouvrir, puis ce que la fenêtre est devenue. Un clic
    /// dessus ne doit ni la fermer ni l'envoyer derrière les autres.
    private func cliquerLeBilan(_ fenetre: NSWindow) async {
        defer { essaiDuBilanEnCours = false }
        // Le bilan se déroule (2,8 s) avant que ses boutons soient à leur place : on attend qu'ils ne bougent plus
        // (deux mesures égales à 0,3 s d'écart), dix secondes au plus.
        var precedentes: [String: CGRect] = [:]
        for _ in 0..<33 {
            try? await Task.sleep(nanoseconds: 300_000_000)
            let zones = EssaiDuBilan.zones
            if !zones.isEmpty, zones == precedentes, fenetre.isVisible { break }
            precedentes = zones
        }
        try? await Task.sleep(nanoseconds: 2_600_000_000)
        func cliquer(_ point: CGPoint) async {
            numeroDeClic += 1
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                if let e = NSEvent.mouseEvent(
                    with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: fenetre.windowNumber, context: nil, eventNumber: numeroDeClic, clickCount: 1,
                    pressure: type == .leftMouseDown ? 1 : 0) { NSApp.postEvent(e, atStart: false) }
                try? await Task.sleep(nanoseconds: 80_000_000)
            }
            try? await Task.sleep(nanoseconds: 700_000_000)
        }
        func dire(_ titre: String, _ pris: Bool, _ sinon: String = "PAS PRIS") {
            if !pris { touchesRatees += 1 }
            print("Clic sur « \(titre) » : " + (pris ? "pris" : sinon))
            fflush(stdout)
        }
        // Un clic au milieu du titre : le bilan ne doit ni se fermer ni passer derrière.
        await cliquer(CGPoint(x: fenetre.frame.width / 2, y: fenetre.frame.height - 30))
        dire("le bilan (il reste ouvert, au niveau flottant)", fenetre.isVisible && fenetre.level == .floating)
        let haut = fenetre.contentView?.bounds.height ?? fenetre.frame.height
        func presserDansLeBilan(_ nom: String, _ titre: String) async {
            guard let zone = EssaiDuBilan.zones[nom] else { return dire(titre, false, "PAS PRIS (bouton introuvable)") }
            for essai in 1...3 {
                guard let zone = EssaiDuBilan.zones[nom] else { break }
                let avant = EssaiDuBilan.recus.count
                await cliquer(CGPoint(x: zone.midX, y: haut - zone.midY))
                if EssaiDuBilan.recus.count == avant + 1, EssaiDuBilan.recus.last == nom {
                    print("Clic sur « \(titre) » : pris" + (essai > 1 ? " (au \(essai)e essai)" : ""))
                    fflush(stdout)
                    return
                }
                if essai < 3 { reessais += 1; print("Clic sur « \(titre) » : manqué, je recommence") }
            }
            dire(titre, false)
        }
        // L'objectif que l'appel n'a pas obtenu : coché après coup, puis décoché (le bilan d'origine revient).
        // Seulement s'il en reste un : un objectif coché pendant l'appel ne se corrige pas, sa pastille ne répond pas.
        let relue = dossierDuDernierAppel.flatMap { try? Carte(dossier: $0) }
        let aCorriger = (relue?.objectifs ?? []).enumerated().filter { !$0.element.obtenu || $0.element.apresCoup }.map(\.offset)
        if aCorriger.isEmpty {
            print("Objectif du bilan : aucun à corriger dans cet appel (tous obtenus pendant l'appel), rien à presser.")
        } else if let rang = aCorriger.first {
            await presserDansLeBilan("bilan.objectif.\(rang)", "un objectif du bilan (cocher après coup)")
            await presserDansLeBilan("bilan.objectif.\(rang)", "un objectif du bilan (revenir sur la coche)")
        }
        if EssaiDuBilan.zones["bilan.transcription"] != nil {
            await presserDansLeBilan("bilan.transcription", "Ouvrir la transcription")
        }
        // La pastille rouge de la fenêtre, en dernier.
        if let fermer = fenetre.standardWindowButton(.closeButton) {
            let cadre = fermer.convert(fermer.bounds, to: nil)
            await cliquer(CGPoint(x: cadre.midX, y: cadre.midY))
            dire("fermer le bilan", !fenetre.isVisible)
        }
        print("Non pressés ici : réentendre un passage et les captures (l'appel d'essai n'a ni son ni capture).")
        fflush(stdout)
    }

    /// Presse un bouton et dit si son action a été appelée : le clic a trouvé le bouton, et le bouton a répondu.
    ///
    /// Un clic posté peut se perdre quand quelqu'un se sert du Mac en même temps (constat du 29/12/2026, une passe sur
    /// deux avec un clic manqué) : il est refait, deux fois au plus, et chaque réessai est dit et compté. Les
    /// événements de souris reçus pendant un clic manqué sont écrits, pour qu'on sache ce qui l'a dérangé.
    private func presser(_ zone: String, _ titre: String) async {
        var vise = false
        for essai in 1...3 {
            let avant = touchesRecues.count
            var recus: [String] = []
            let ecoute = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp, .leftMouseDragged, .mouseMoved, .mouseEntered, .mouseExited]) { e in
                recus.append("\(e.type.rawValue)@\(e.windowNumber)")
                return e
            }
            vise = await cliquer(zone)
            if let ecoute { NSEvent.removeMonitor(ecoute) }
            if touchesRecues.count == avant + 1, touchesRecues.last == zone {
                print("Clic sur « \(titre) » : pris" + (essai > 1 ? " (au \(essai)e essai)" : ""))
                fflush(stdout)
                return
            }
            guard vise, essai < 3 else { break }
            reessais += 1
            print("Clic sur « \(titre) » : manqué, je recommence (événements reçus : \(recus.joined(separator: " ")))")
            try? await Task.sleep(nanoseconds: 700_000_000)
        }
        touchesRatees += 1
        print("Clic sur « \(titre) » : " + (vise ? "PAS PRIS" : "PAS PRIS (bouton introuvable)"))
        fflush(stdout)
    }

    /// `--touches`, avant l'appel d'essai : la carte du repos s'ouvre comme sous la souris et ses trois boutons sont
    /// pressés. Leur action est ici remplacée par un témoin : la vraie ouvrirait le micro (« Suivre un appel »), un
    /// menu qui retient l'app, ou la fenêtre du dernier bilan. Ce qui est prouvé : le clic atteint le bouton, et le
    /// bouton appelle son action.
    /// Pourquoi rien ne peut être cliqué à l'écran en ce moment, ou `nil`. Le verrouillage se lit lui-même, pas
    /// seulement l'état de l'écran : un écran rallumé sur la fenêtre de mot de passe reste verrouillé.
    static func ecranIndisponible() -> String? {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return "Pas de session à l'écran" }
        let vrai: (String) -> Bool = { cle in (session[cle] as? NSNumber)?.boolValue ?? (session[cle] as? Bool) ?? false }
        if vrai("CGSSessionScreenIsLocked") { return "Session verrouillée" }
        if let surConsole = session["kCGSSessionOnConsoleKey"] as? NSNumber, !surConsole.boolValue { return "Session pas à l'écran (autre utilisateur)" }
        if CGDisplayIsAsleep(CGMainDisplayID()) != 0 { return "Écran éteint" }
        return nil
    }

    private func essayerLesTouchesDuRepos() async {
        EssaiDuBilan.actif = true
        // Écran éteint ou session verrouillée : rien n'est dessiné, aucun bouton ne peut répondre. La passe le dit et
        // s'arrête, au lieu d'annoncer quinze boutons en panne (29/12/2026, 12 h 49 : l'écran venait de s'éteindre).
        if let empechement = Self.ecranIndisponible() {
            print("\(empechement) : la passe des boutons ne peut pas se jouer. Rien n'a été essayé.")
            fflush(stdout)
            exit(2)
        }
        guard let panneau else { return }
        let avant = ecran.actionsRepos
        ecran.actionsRepos = ActionsRepos(
            suivre: { [weak self] in self?.touchesRecues.append("repos.touche.suivre") },
            bilan: { [weak self] in self?.touchesRecues.append("repos.touche.bilan") },
            menu: { [weak self] in self?.touchesRecues.append("repos.touche.menu") })
        placer()
        ecran.repos = Repos(etat: "Prêt à suivre un appel.", pret: true, fiche: nil, bilan: true)
        panneau.partage(visible: true)
        panneau.ignoresMouseEvents = false
        panneau.orderFrontRegardless()
        try? await Task.sleep(nanoseconds: 900_000_000)
        await presser("repos.touche.suivre", "Suivre un appel")
        await presser("repos.touche.bilan", "Dernier bilan")
        await presser("repos.touche.menu", "Menu")
        ecran.repos?.ouverture = 0
        try? await Task.sleep(nanoseconds: 450_000_000)
        ecran.repos = nil
        ecran.actionsRepos = avant
        panneau.ignoresMouseEvents = true
        panneau.orderOut(nil)
        try? await Task.sleep(nanoseconds: 200_000_000)
    }

    /// Presse une touche de la casquette par un vrai événement de souris, posté dans la file de l'app :
    /// il suit le même chemin qu'un clic, sans toucher au pointeur ni demander d'autorisation.
    @discardableResult
    private func cliquer(_ nom: String) async -> Bool {
        // La place des touches arrive du dessin avec un temps de retard : on la laisse se poser avant de viser.
        try? await Task.sleep(nanoseconds: 150_000_000)
        guard let panneau, let zone = ecran.zones[nom] else { return false }
        let point = CGPoint(x: zone.midX, y: Placement.taille.height - zone.midY)
        // L'appui et le relâchement d'un même clic partagent un numéro ; le clic suivant en prend un autre.
        numeroDeClic += 1
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            guard
                let evenement = NSEvent.mouseEvent(
                    with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: panneau.windowNumber, context: nil, eventNumber: numeroDeClic, clickCount: 1,
                    pressure: type == .leftMouseDown ? 1 : 0)
            else { return false }
            NSApp.postEvent(evenement, atStart: false)
            try? await Task.sleep(nanoseconds: 80_000_000)
        }
        try? await Task.sleep(nanoseconds: 150_000_000)
        return true
    }

    private func photographierEcran(vers url: URL, hauteur: CGFloat) {
        guard let lieu = Placement.lieu(), let principal = NSScreen.screens.first else { return }
        let cadre = lieu.cadre
        // screencapture compte depuis le coin haut gauche de l'écran principal.
        let x = Int(cadre.minX - 150)
        let y = Int(principal.frame.maxY - lieu.ecran.frame.maxY)
        let zone = "\(x),\(y),\(Int(cadre.width + 300)),\(Int(lieu.haut + hauteur + Mesure.ombre + 20))"
        let outil = Process()
        outil.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        outil.arguments = ["-x", "-R", zone, url.path]
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try outil.run()
            outil.waitUntilExit()
            print(outil.terminationStatus == 0 ? "Photo d'écran : \(url.path) (zone \(zone))" : "Photo d'écran : échec")
        } catch {
            print("Photo d'écran impossible : \(error.localizedDescription)")
        }
    }
}
