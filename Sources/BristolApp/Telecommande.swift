import AppKit
import BristolCoeur

/// Les ordres donnés à l'app depuis le terminal : « bristol suivre », « bristol terminer », « bristol etat », « bristol verifier ».
///
/// C'est ce qu'appelle le skill `/bristol` d'une session Claude Code, et ce qu'un raccourci du téléphone peut lancer
/// sur le Mac. L'ordre passe par une notification entre programmes du Mac : rien n'écoute le réseau, et une page
/// web ne peut pas l'envoyer. Si l'app ne tourne pas, la commande l'ouvre.
///
/// Ce que l'app fait se lit dans le fichier qu'elle écrit elle-même (`EtatApp`), jamais dans le dossier des appels :
/// un appel resté « interrompu » sur le disque n'est pas un appel suivi (28/12/2026).
@MainActor
enum Telecommande {
    enum Ordre: String {
        /// Suivre un vrai appel : comme « Suivre un appel » dans le menu.
        case suivre
        /// Rejouer l'appel d'essai : rien n'est écouté.
        case essai
        /// Le même essai, relié au conseiller du serveur : son texte fictif part sur le serveur.
        case essaiServeur
        case terminer
        /// « C'est un entretien » : coupe et efface l'humeur.
        case entretien
        /// Redire son état, avec le numéro de la question.
        case etat
        /// Refaire le contrôle d'avant appel (sans rien demander à macOS), puis redire son état.
        case verifier
        /// Quitter, seulement si aucun appel n'est en cours.
        case quitter
    }

    /// L'app installée et la copie d'essai ont chacune leur canal : un ordre ne se trompe pas d'app.
    static var identifiant: String { Bundle.main.bundleIdentifier ?? "com.antoninmarcon.bristol.essai" }
    static var canal: Notification.Name { Notification.Name(identifiant + ".commande") }
    static var fichierEtat: URL { EtatApp.fichier(identifiant: identifiant) }

    /// L'app écoute les ordres. Le second argument est le numéro de la question, quand il y en a un.
    static func ecouter(_ recevoir: @escaping @MainActor (Ordre, String?) -> Void) {
        DistributedNotificationCenter.default().addObserver(
            forName: canal, object: nil, queue: .main
        ) { notification in
            guard let texte = notification.object as? String else { return }
            let morceaux = texte.split(separator: "|", maxSplits: 1).map(String.init)
            guard let premier = morceaux.first, let ordre = Ordre(rawValue: premier) else { return }
            let jeton = morceaux.count > 1 ? morceaux[1] : nil
            MainActor.assumeIsolated { recevoir(ordre, jeton) }
        }
    }

    private static var appOuverte: Bool {
        NSRunningApplication.runningApplications(withBundleIdentifier: identifiant)
            .contains { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
    }

    private static func attendre(_ secondes: Double, que condition: () -> Bool) -> Bool {
        let fin = Date().addingTimeInterval(secondes)
        while Date() < fin {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return condition()
    }

    private static func envoyer(_ ordre: Ordre, jeton: String? = nil) {
        let texte = jeton.map { ordre.rawValue + "|" + $0 } ?? ordre.rawValue
        DistributedNotificationCenter.default().postNotificationName(canal, object: texte, userInfo: nil, deliverImmediately: true)
    }

    /// Pose une question à l'app et attend qu'elle y réponde dans son fichier d'état.
    /// `repond` est faux quand elle tourne mais ne répond pas : l'état rendu est alors le dernier qu'elle a écrit.
    private static func interroger(
        _ ordre: Ordre = .etat, delai: Double = 3, pret: (EtatApp, String) -> Bool = { _, _ in true }
    ) -> (etat: EtatApp?, repond: Bool) {
        guard appOuverte else { return (nil, false) }
        let jeton = UUID().uuidString
        envoyer(ordre, jeton: jeton)
        var lu: EtatApp?
        let repond = attendre(delai) {
            lu = EtatApp.lire(fichierEtat)
            guard let lu, lu.repondA(jeton) else { return false }
            return pret(lu, jeton)
        }
        return (lu, repond)
    }

    private static func ligneDeLaFiche(_ seances: URL) -> String {
        FichePreparee.lire(seances.appendingPathComponent(FichePreparee.nom)).ligne()
    }

    /// Ouvre l'app, avec la commande qui démarre tout de suite (« direct » ou « demo ») s'il y en a une.
    private static func ouvrir(_ arguments: [String], seances: String?) -> Bool {
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            print("Bristol n'est pas ouvert. Ouvre-le d'abord (Spotlight, « Bristol »), puis relance la commande.")
            return false
        }
        let reglages = NSWorkspace.OpenConfiguration()
        reglages.arguments = arguments
        reglages.activates = false
        reglages.createsNewApplicationInstance = false
        // Ouverte par une commande, pas par Antonin : l'app ne pose pas « Suivre cet appel ? ».
        var environnement = ["BRISTOL_SANS_QUESTION": "1"]
        if let seances, !seances.isEmpty { environnement["BRISTOL_SEANCES"] = seances }
        reglages.environment = environnement
        var fini = false
        var erreur: Error?
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: reglages) { _, e in
            erreur = e
            fini = true
        }
        _ = attendre(10) { fini }
        if let erreur { print("Impossible d'ouvrir Bristol : \(erreur.localizedDescription)") }
        return fini && erreur == nil
    }

    /// `bristol suivre` (ou `bristol suivre --essai`) : démarre le suivi et dit où s'écrit l'appel.
    /// La dernière ligne, `DOSSIER=…`, est celle que lit le skill. Code 3 : macOS attend une réponse d'Antonin.
    static func suivre(essai: Bool, serveur: Bool = false, seances: URL, seancesChoisies: String?) -> Int32 {
        let depart = Date()
        if essai, serveur, !appOuverte {
            print("Ouvre d'abord Bristol, puis relance : l'essai par le serveur part de l'app ouverte.")
            return 1
        }
        if appOuverte {
            let (etat, repond) = interroger()
            guard repond, let etat else {
                for ligne in EtatApp.rapport(ouverte: true, etat: etat, repond: false, fiche: "") where !ligne.isEmpty { print(ligne) }
                return 1
            }
            switch etat.phase {
            case .appel, .demarrage, .fin:
                if essai {
                    print("Un appel est en cours : termine-le avant de rejouer l'appel d'essai.")
                    return 1
                }
                print("Un appel est déjà suivi.")
                if let dossier = etat.dossier { print("DOSSIER=\(dossier)") }
                return 0
            case .essai:
                if !essai {
                    print("L'appel d'essai est rejoué en ce moment : termine-le (bristol terminer), puis relance.")
                    return 1
                }
                print("L'appel d'essai est déjà rejoué.")
                if let dossier = etat.dossier { print("DOSSIER=\(dossier)") }
                return 0
            case .preparation, .attente:
                if essai {
                    print("Bristol est occupé (il prépare un suivi ou attend une réponse à macOS) : l'appel d'essai n'est pas lancé.")
                    return 1
                }
                // L'app fait le tri : si un suivi se prépare déjà elle ne fait rien, sinon elle garde la demande
                // et démarre dès qu'elle a fini ce qui l'occupe.
                envoyer(.suivre)
            case .repos:
                envoyer(essai ? (serveur ? .essaiServeur : .essai) : .suivre)
            }
        } else if !ouvrir([essai ? "demo" : "direct"], seances: seancesChoisies) {
            return 1
        }

        var dernier: EtatApp?
        var attenteDepuis: Date?
        let fin = Date().addingTimeInterval(30)
        while Date() < fin {
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
            guard let etat = EtatApp.lire(fichierEtat), etat.quand >= depart.addingTimeInterval(-1) else { continue }
            dernier = etat
            if essai, etat.phase == .essai, let dossier = etat.dossier {
                print("Appel d'essai rejoué : rien n'est écouté.")
                print(serveur
                    ? "Cet essai passe par le conseiller du serveur, s'il est réglé : ses notes et ses états sont dans relais.jsonl."
                    : "Cet essai ne passe pas par le conseiller du serveur. Pour l'essayer : bristol suivre --essai --serveur")
                print("DOSSIER=\(dossier)")
                return 0
            }
            if !essai, etat.phase == .appel, let dossier = etat.dossier {
                print("Appel suivi : Bristol écoute et transcrit.")
                print("DOSSIER=\(dossier)")
                return 0
            }
            if etat.phase == .repos, let echec = etat.echec, let le = etat.echecLe, le >= depart.addingTimeInterval(-1) {
                print("Bristol ne suit pas l'appel. " + echec)
                return 1
            }
            if etat.phase == .attente {
                let depuis = attenteDepuis ?? Date()
                attenteDepuis = depuis
                if Date().timeIntervalSince(depuis) > 6 {
                    print("Bristol attend ta réponse à une fenêtre de macOS : \(etat.detail ?? "une autorisation").")
                    print("Réponds « Autoriser » : le suivi démarre aussitôt après. Rien n'est encore suivi.")
                    return 3
                }
            } else {
                attenteDepuis = nil
            }
        }
        print(essai ? "Bristol n'a pas démarré l'appel d'essai." : "Bristol n'a pas démarré le suivi.")
        for ligne in EtatApp.rapport(ouverte: appOuverte, etat: dernier, repond: dernier != nil, fiche: "") where !ligne.isEmpty { print(ligne) }
        return 1
    }

    /// `bristol terminer` : termine l'appel en cours, comme ⌃⌥F.
    static func terminer() -> Int32 {
        guard appOuverte else { print("Bristol n'est pas ouvert : aucun appel à terminer."); return 1 }
        let (etat, repond) = interroger()
        guard repond, let etat else { print("Bristol est ouvert mais ne répond pas : l'appel n'est pas terminé."); return 1 }
        if etat.phase == .preparation || etat.phase == .attente || etat.suiviDemande == true {
            // Le suivi se préparait encore : on y renonce, pour qu'il ne démarre pas après coup.
            envoyer(.terminer)
            guard attendre(5, que: { EtatApp.lire(fichierEtat).map { $0.phase == .repos && $0.suiviDemande != true } ?? false }) else {
                print("Le démarrage n'est pas annulé : regarde le menu de Bristol.")
                return 1
            }
            print("Démarrage annulé : rien n'est suivi.")
            return 0
        }
        guard etat.enCours, let dossier = etat.dossier else { print("Aucun appel en cours."); return 0 }
        envoyer(.terminer)
        // En direct, l'app attend les derniers mots de la transcription avant d'écrire la fin.
        guard attendre(40, que: { EtatApp.lire(fichierEtat).map { !$0.enCours || $0.dossier != dossier } ?? false }) else {
            print("L'appel n'est pas encore terminé : regarde le menu de Bristol.")
            return 1
        }
        print("Appel terminé.")
        print("DOSSIER=\(dossier)")
        return 0
    }

    /// `bristol entretien` : l'appel en cours est un entretien, l'humeur est coupée et effacée.
    static func entretien() -> Int32 {
        guard appOuverte else { print("Bristol n'est pas ouvert."); return 1 }
        envoyer(.entretien)
        print("Demandé : l'humeur de l'échange est coupée et effacée pour cet appel.")
        return 0
    }

    /// `bristol note "texte"` : souffle une note dans l'appel en cours. Elle s'ajoute au bout de `notes.md`, sans
    /// toucher au reste du fichier ; l'app la montre dès qu'Antonin a fini sa phrase.
    ///
    /// `--alerte` : elle passe tout de suite, même s'il parle. `--fait`, `--chiffre`, `--rappel` : la couleur de la
    /// note dit ce qu'elle est. Sans rien : une question à poser.
    static func note(_ texte: String, genre: GenreNote = .question, longueur: Int) -> Int32 {
        let ligne = texte.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        guard !ligne.isEmpty else {
            print("Usage : bristol note [--alerte | --fait | --chiffre | --rappel] \"le texte de la note\"")
            return 2
        }
        let (etat, repond) = interroger()
        guard repond, let etat else {
            print(appOuverte ? "Bristol ne répond pas : la note n'est pas écrite. Relance la commande." : "Bristol n'est pas ouvert : la note n'est pas écrite.")
            return 1
        }
        guard etat.enCours, etat.phase != .fin, let dossier = etat.dossier else {
            print("Aucun appel en cours : la note n'est pas écrite.")
            return 1
        }
        guard ecrire(Soufflee.ligne(ligne, genre: genre), dans: dossier) else { return 1 }
        if genre == .alerte {
            print(ligne.count > longueur
                ? "Alerte soufflée, mais trop longue (\(ligne.count) caractères) : l'encoche la coupe à \(longueur)."
                : "Alerte soufflée : elle s'affiche tout de suite.")
            return 0
        }
        print(ligne.count > longueur
            ? "Note soufflée, mais trop longue (\(ligne.count) caractères) : l'encoche la coupe à \(longueur)."
            : "Note soufflée.")
        return 0
    }

    private static func ecrire(_ ligne: String, dans dossier: String) -> Bool {
        let url = URL(fileURLWithPath: dossier).appendingPathComponent("notes.md")
        Magasin.fermerDerniereLigne(url)
        guard let fichier = try? FileHandle(forWritingTo: url), (try? fichier.seekToEnd()) != nil,
            (try? fichier.write(contentsOf: Data((ligne + "\n").utf8))) != nil
        else {
            print("Impossible d'écrire dans \(url.path).")
            return false
        }
        try? fichier.close()
        return true
    }

    /// `bristol objectif <identifiant> "phrase"` : le conseiller coche un objectif, avec la phrase qui le prouve.
    /// Les indices d'une fiche ne suffisent pas : le 28/12, trois objectifs atteints et dits sont restés à zéro.
    static func objectif(_ id: String, preuve: String) -> Int32 {
        let phrase = preuve.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        let (etat, repond) = interroger()
        guard repond, let etat else {
            print(appOuverte ? "Bristol ne répond pas : rien n'est coché. Relance la commande." : "Bristol n'est pas ouvert : rien n'est coché.")
            return 1
        }
        guard etat.enCours, etat.phase != .fin, let dossier = etat.dossier else {
            print("Aucun appel en cours : rien n'est coché.")
            return 1
        }
        // La première ligne du journal porte la fiche de l'appel : on y lit les objectifs.
        struct Tete: Decodable { var preparation: Preparation }
        let journal = URL(fileURLWithPath: dossier).appendingPathComponent("journal.jsonl")
        let premiere = (try? String(contentsOf: journal, encoding: .utf8))?.split(separator: "\n").first.map(String.init) ?? ""
        let objectifs = (try? JSONDecoder().decode(Tete.self, from: Data(premiere.utf8)))?.preparation.objectifs ?? []
        guard let objectif = objectifs.first(where: { $0.id == id }) else {
            print(objectifs.isEmpty
                ? "Cet appel n'a pas d'objectifs : rien n'est coché."
                : "Objectif inconnu : « \(id) ». Ceux de cet appel : " + objectifs.map { "\($0.id) (\($0.texte))" }.joined(separator: ", ") + ".")
            return 1
        }
        guard !phrase.isEmpty else { print("Il manque la phrase qui prouve l'objectif."); return 2 }
        guard ecrire(Soufflee.ligne(objectif: id, preuve: phrase), dans: dossier) else { return 1 }
        print("Objectif coché : \(objectif.texte).")
        return 0
    }

    /// `bristol etat` : ce que l'app fait en ce moment, d'après elle.
    /// Vrai si l'app ouverte suit ou clôt en ce moment l'appel de ce dossier.
    static func appelEnCours(dans dossier: URL) -> Bool {
        guard appOuverte, let etat = interroger().0, let enCours = etat.dossier else { return false }
        return URL(fileURLWithPath: enCours).resolvingSymlinksInPath().standardizedFileURL.path
            == dossier.resolvingSymlinksInPath().standardizedFileURL.path
    }

    /// `bristol encoche` : ce que l'app ouverte dessine autour de l'encoche, mesuré par elle, à l'instant.
    static func encoche() -> Int32 {
        guard appOuverte else { print("Bristol n'est pas ouvert : rien n'est dessiné."); return 1 }
        let (etat, repond) = interroger()
        guard repond, let lignes = etat?.encoche else { print("Bristol ne répond pas."); return 1 }
        for ligne in lignes { print(ligne) }
        return lignes.contains { $0.contains("DÉPASSE") } ? 1 : 0
    }

    static func etat(seances: URL) -> Int32 {
        let ouverte = appOuverte
        let (etat, repond) = interroger()
        for ligne in EtatApp.rapport(ouverte: ouverte, etat: etat, repond: repond, fiche: ligneDeLaFiche(seances)) { print(ligne) }
        return 0
    }

    /// `bristol verifier` : le contrôle complet d'avant appel. Ouvre l'app s'il le faut, ne demande rien à macOS.
    /// Code 0 et « PRÊT » quand un appel peut être suivi tout de suite ; code 1 et la liste de ce qui manque sinon.
    static func verifier(seances: URL, seancesChoisies: String?) -> Int32 {
        if !appOuverte {
            print("Bristol n'était pas ouvert : je l'ouvre.")
            guard ouvrir([], seances: seancesChoisies), attendre(10, que: { appOuverte }) else {
                print("PAS PRÊT. Bristol ne s'ouvre pas.")
                return 1
            }
            // Le temps qu'il pose son icône et commence à écouter les ordres.
            _ = attendre(1.5) { false }
        }
        let (etat, repond) = interroger(.verifier, delai: 15) { etat, question in
            etat.phase == .attente || etat.jetonVerifie == question
        }
        guard repond, let etat else {
            for ligne in EtatApp.rapport(ouverte: true, etat: etat, repond: false, fiche: "") where !ligne.isEmpty { print(ligne) }
            print("PAS PRÊT. Bristol ne répond pas.")
            return 1
        }
        print("Bristol est ouvert" + (etat.version.map { " (version \($0))." } ?? "."))
        if etat.phase == .attente {
            print("ATTEND macOS attend ta réponse : \(etat.detail ?? "une autorisation").")
            print("PAS PRÊT. Réponds à la fenêtre de macOS, puis relance « bristol verifier ».")
            return 1
        }
        guard let verification = etat.verification else {
            print("PAS PRÊT. Bristol n'a pas pu faire son contrôle.")
            return 1
        }
        for ligne in verification.rapport.dropLast() { print(ligne) }
        switch etat.phase {
        case .appel, .demarrage, .fin: print("       Un appel est suivi en ce moment.")
        case .essai: print("       L'appel d'essai est rejoué en ce moment.")
        default: print("       " + ligneDeLaFiche(seances) + ".")
        }
        print(verification.rapport.last ?? "")
        return verification.pret ? 0 : 1
    }

    /// `bristol quitter` : ferme l'app, sauf si un appel est en cours. C'est ce que lance `installer.sh` avant de la remplacer.
    static func quitter() -> Int32 {
        guard appOuverte else { print("Bristol n'est pas ouvert."); return 0 }
        let (etat, repond) = interroger()
        guard repond, let etat else { print("Bristol est ouvert mais ne répond pas : je ne le ferme pas."); return 1 }
        guard etat.phase == .repos else {
            print("Bristol est occupé (un appel est suivi, ou se prépare) : je ne le ferme pas.")
            return 1
        }
        guard etat.redaction != true else {
            print("Bristol écrit encore le compte rendu du dernier appel : je ne le ferme pas.")
            return 1
        }
        envoyer(.quitter)
        guard attendre(8, que: { !appOuverte }) else { print("Bristol ne s'est pas fermé."); return 1 }
        print("Bristol est fermé.")
        return 0
    }
}
