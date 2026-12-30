import AppKit
import SwiftUI
import BristolAudio
import BristolCoeur

#if AVEC_DIRECT
import BristolDirect
#endif

// Bristol : l'app de l'encoche et ses commandes.
//
//   bristol                       l'app, en attente dans la barre des menus
//   bristol demo [scenario.json]  l'app, qui rejoue tout de suite l'appel fictif dans l'encoche
//   bristol direct                l'app, qui suit tout de suite un vrai appel
//   bristol etats <image.png>     dessine les états de l'encoche dans une image, sans rien afficher
//   bristol suivre [--essai]      démarre le suivi d'un appel (ou rejoue l'appel d'essai) et dit où il s'écrit
//   bristol note "texte"          souffle une note dans l'appel en cours
//   bristol note --alerte "texte" une alerte : elle passe tout de suite (aussi --fait, --chiffre, --rappel)
//   bristol objectif <id> "phrase" coche un objectif de l'appel en cours, avec la phrase qui le prouve
//   bristol terminer              termine l'appel en cours
//   bristol entretien             l'appel en cours est un entretien : coupe et efface l'humeur
//   bristol etat                  ce que l'app fait en ce moment, d'après elle
//   bristol verifier              le contrôle d'avant appel : « PRÊT », ou la liste de ce qui manque
//   bristol quitter               ferme l'app, sauf si un appel est en cours
//   bristol emprise               mesure ce que la casquette cache de la barre des menus, sans rien afficher
//   bristol historique            la liste des appels passés
//   bristol bilan <dossier>       ouvre le bilan d'un appel dans sa fenêtre
//   bristol carte <dossier>       refait la carte de fin d'un appel (carte.png), sans rien afficher
//   bristol voix <son.wav>        (expérimental) débit, pauses et hauteur d'une voix : la tienne ou une voix de synthèse
//   bristol icone <x.iconset>     dessine l'icône de l'app à toutes ses tailles (pour iconutil)
//   bristol diagnostic            ce que l'app voit de ce Mac, sans rien demander
//
// Options : --seances <dossier>  --fiche <fiche.json>  --vitesse <n>  --captures <dossier>  --photo <image.png>
//           --depliee <image.png>  --quitter
// --depliee (démonstration) simule la souris sur la casquette et y presse deux touches : pendant ces deux
// secondes le panneau prend aussi les vrais clics faits sur lui, mieux vaut ne pas toucher à la souris.

@MainActor
enum Lancement {
    static let aide = """
        Bristol suit un appel et souffle des notes dans l'encoche.
        L'app installée se lance depuis Spotlight ; « bristol » est le nom de son programme dans le terminal.

          bristol                       l'app, en attente dans la barre des menus
          bristol demo [scenario.json]  rejoue l'appel fictif dans l'encoche (--vitesse 4 pour aller plus vite)
                                        --touches presse chaque bouton (repos, appel, bilan), referme tout et sort seul : code 1 si l'un n'a pas répondu
          bristol direct                suit tout de suite un vrai appel (--fiche fiche.json pour les objectifs)
          bristol suivre                démarre le suivi d'un appel, comme « Suivre un appel » dans le menu
          bristol suivre --essai        rejoue l'appel d'essai à la place : rien n'est écouté
          bristol suivre --essai --serveur   le même essai, relié au conseiller du serveur
          bristol note "texte"          souffle une note dans l'appel en cours (60 caractères au plus)
          bristol note --alerte "texte" une alerte : elle passe tout de suite (aussi --fait, --chiffre, --rappel)
          bristol objectif <id> "phrase" coche un objectif de l'appel en cours, avec la phrase qui le prouve
          bristol echo <dossier>        sur un appel passé : combien de phrases reprenaient l'écho de l'autre
          bristol latence <dossier>     sur un appel passé : le délai d'écriture du flux
          bristol terminer              termine l'appel en cours
          bristol entretien             l'appel en cours est un entretien : coupe et efface l'humeur
          bristol etat                  ce que l'app fait en ce moment, d'après elle
          bristol verifier              le contrôle d'avant appel : « PRÊT », ou la liste de ce qui manque et quoi faire
          bristol quitter               ferme l'app, sauf si un appel est en cours
          bristol etats <image.png>     dessine les états de l'encoche dans une image
          bristol encoche               ce que l'app ouverte dessine autour de l'encoche en ce moment, en points
          bristol emprise               mesure ce que la casquette cache de la barre des menus
          bristol historique            la liste des appels passés
          bristol carte <dossier de l'appel> [image.png]   refait la carte de fin de cet appel (carte.png dans son dossier)
          bristol voix <son.wav>        (expérimental) débit, pauses, hauteur : ta voix ou une voix de synthèse
          bristol diagnostic            ce que l'app voit de ce Mac, sans rien demander
          bristol transcrire <fichier audio>  transcrit un enregistrement fait ailleurs (Dictaphone), sur ce Mac
          bristol corriger <dossier> <objectif> ["phrase"] [--a 12:34] [--retirer]   corrige un objectif après l'appel
          bristol supprimer <dossier>       met un appel à la corbeille
          bristol installer-transcription   télécharge le modèle français d'Apple (une fois)

        Le dossier des appels se change avec --seances <dossier> ou la variable BRISTOL_SEANCES.
        --sans-humeur coupe l'« humeur de l'échange » (lue d'après les mots de l'autre, jamais sa voix ; toujours coupée en entretien).
        """

    static func executer(_ arguments: [String]) -> Int32 {
        var libres: [String] = []
        var valeurs: [String: String] = [:]
        var drapeaux: Set<String> = []
        let avecValeur: Set<String> = ["--seances", "--fiche", "--vitesse", "--captures", "--photo", "--depliee", "--mots", "--secondes", "--image", "--film", "--a", "--film-debut", "--film-duree"]
        var i = 0
        while i < arguments.count {
            let a = arguments[i]
            if avecValeur.contains(a), i + 1 < arguments.count {
                valeurs[a] = arguments[i + 1]
                i += 2
            } else if a.hasPrefix("--") {
                drapeaux.insert(a)
                i += 1
            } else {
                libres.append(a)
                i += 1
            }
        }
        if drapeaux.contains("--aide") || drapeaux.contains("--help") {
            print(aide)
            return 0
        }

        let commande = libres.first ?? "app"
        let racine = racineDuProjet()
        let seances: URL
        var demos = FileManager.default.temporaryDirectory.appendingPathComponent("bristol-essais", isDirectory: true)
        let choisi = valeurs["--seances"] ?? ProcessInfo.processInfo.environment["BRISTOL_SEANCES"]
        seances = Magasin.dossierDesAppels(choisi: choisi, depot: racine, maison: FileManager.default.homeDirectoryForCurrentUser)
        if let racine { demos = racine.appendingPathComponent("sorties/demo", isDirectory: true) }
        func fichier(_ chemin: String) -> URL { URL(fileURLWithPath: (chemin as NSString).expandingTildeInPath) }

        var options = Options(seances: seances, demos: demos)
        options.fiche = valeurs["--fiche"].map(fichier)
        options.vitesse = valeurs["--vitesse"].flatMap { Double($0) } ?? 1
        options.captures = valeurs["--captures"].map(fichier)
        options.film = valeurs["--film"].map(fichier)
        if let debut = valeurs["--film-debut"].flatMap({ Double($0) }) { options.filmDebut = debut }
        if let duree = valeurs["--film-duree"].flatMap({ Double($0) }) { options.filmDuree = duree }
        options.photoEcran = valeurs["--photo"].map(fichier)
        options.photoDepliee = valeurs["--depliee"].map(fichier)
        options.quitterALaFin = drapeaux.contains("--quitter")
        options.touches = drapeaux.contains("--touches")
        options.bilanALaFin = drapeaux.contains("--bilan")
        // La passe des boutons ouvre le bilan, le referme, et rend la main seule (code 1 si un bouton n'a pas répondu).
        if options.touches { options.quitterALaFin = true; options.bilanALaFin = true }
        options.sansHumeur = drapeaux.contains("--sans-humeur")
        options.scenario = ressource("appel-fictif", "json", sinon: "scenarios/appel-fictif.json", racine)
        options.ficheModele = ressource("fiche-essai", "json", sinon: "scenarios/fiche-essai.json", racine)
        options.manuel = ressource("manuel", "html", sinon: "MANUEL.md", racine)
        options.installee = racine == nil && (choisi ?? "").isEmpty

        switch commande {
        case "app":
            options.mode = .veille
        case "demo":
            options.mode = .demo
            if libres.count > 1 { options.scenario = fichier(libres[1]) }
        case "direct":
            options.mode = .direct
        case "etats":
            guard libres.count > 1 else { print("Usage : bristol etats <image.png> [scenario.json]"); return 2 }
            return etats(vers: fichier(libres[1]), scenario: libres.count > 2 ? fichier(libres[2]) : options.scenario)
        case "suivre":
            return Telecommande.suivre(
                essai: drapeaux.contains("--essai"), serveur: drapeaux.contains("--serveur"),
                seances: seances, seancesChoisies: choisi)
        case "terminer":
            return Telecommande.terminer()
        case "verifier":
            return Telecommande.verifier(seances: seances, seancesChoisies: choisi)
        case "quitter":
            return Telecommande.quitter()
        case "entretien":
            return Telecommande.entretien()
        case "etat":
            return Telecommande.etat(seances: seances)
        case "note":
            let longueur = Reglages().longueurNote
            let genre = Soufflee.types.first { drapeaux.contains("--" + $0.rawValue) } ?? .question
            return Telecommande.note(libres.dropFirst().joined(separator: " "), genre: genre, longueur: longueur)
        case "objectif":
            guard libres.count > 2 else {
                print("Usage : bristol objectif <identifiant> \"la phrase qui le prouve\"")
                return 2
            }
            return Telecommande.objectif(libres[1], preuve: libres.dropFirst(2).joined(separator: " "))
        case "latence":
            guard libres.count > 1 else { print("Usage : bristol latence <dossier de l'appel>"); return 2 }
            guard let m = Journal.mesurerLatence(fichier(libres[1]).appendingPathComponent("journal.jsonl")) else {
                print("Journal illisible dans \(libres[1]).")
                return 2
            }
            func s(_ x: Double) -> String { String(format: "%.1f", x).replacingOccurrences(of: ".", with: ",") + " s" }
            print("\(m.phrases) phrases. Écrites dans le flux \(s(m.mediane)) après leur fin (médiane), \(s(m.pire)) au pire.")
            print("L'heure d'une ligne du flux est celle du début de la phrase ; la plus longue a duré \(s(m.plusLongue)).")
            return 0
        case "echo":
            guard libres.count > 1 else { print("Usage : bristol echo <dossier de l'appel>"); return 2 }
            guard let m = Journal.mesurerEcho(fichier(libres[1]).appendingPathComponent("journal.jsonl")) else {
                print("Journal illisible dans \(libres[1]).")
                return 2
            }
            print("\(m.toi) phrases de « Toi » : \(m.touchees) reprennent des mots de « Eux » dits au même instant (\(m.mots) mots), dont \(m.jetees) qui n'étaient que cela.")
            if m.toi > 0, m.touchees * 10 >= m.toi { print("Le micro entend le haut-parleur : un casque évite ces reprises.") }
            return 0
        case "encoche":
            return Telecommande.encoche()
        case "emprise":
            return emprise(scenario: libres.count > 1 ? fichier(libres[1]) : options.scenario)
        case "corriger":
            // Corrige après coup un objectif d'un appel clos et refait son bilan. Le journal n'est pas modifié.
            guard libres.count > 2 else {
                print("Usage : bristol corriger <dossier de l'appel> <identifiant de l'objectif> [\"la phrase qui le prouve\"] [--a 12:34] [--retirer]")
                return 2
            }
            let dossier = fichier(libres[1])
            if Telecommande.appelEnCours(dans: dossier) { print("Cet appel est en cours : termine-le d'abord."); return 1 }
            let phrase = libres.dropFirst(3).joined(separator: " ")
            let correction = Correction(id: libres[2], preuve: phrase.isEmpty ? nil : phrase, a: valeurs["--a"].flatMap(Reecoute.secondes))
            do {
                let s = try Corrections.corriger(dossier, correction, retirer: arguments.contains("--retirer"))
                if let carte = try? Carte(dossier: dossier) { _ = Images.carte(carte, dans: dossier) }
                print("Bilan refait : \(s.objectifs.atteints.count) objectif(s) obtenu(s) sur \(s.preparation.objectifs.count).")
                return 0
            } catch Corrections.Erreur.objectifInconnu(let id, let connus) {
                print("Objectif inconnu : \(id). Ceux de cet appel : \(connus.joined(separator: ", ")).")
                return 1
            } catch Corrections.Erreur.appelEnCours {
                print("Cet appel n'est pas clos : rien n'est corrigé.")
                return 1
            } catch {
                print("Correction impossible : \(error.localizedDescription)")
                return 1
            }
        case "visages-essai":
            // Ce que le lecteur de visages dit d'une image ou d'une vidéo : pour régler ses seuils avant de le brancher.
            guard libres.count > 1 else { print("Usage : bristol visages-essai <image ou vidéo>"); return 2 }
            return LecteurDeVisages.essai(fichier(libres[1]))
        case "supprimer":
            // Met un appel à la corbeille (dossier, transcription, son). Jamais l'appel en cours.
            guard libres.count > 1 else { print("Usage : bristol supprimer <dossier de l'appel>"); return 2 }
            let dossier = fichier(libres[1])
            if Telecommande.appelEnCours(dans: dossier) { print("Cet appel est en cours : termine-le d'abord."); return 1 }
            guard Application.mettreALaCorbeille(dossier, racine: seances) else {
                print("Pas supprimé : \(dossier.path) n'est pas un dossier d'appel de \(seances.path).")
                return 1
            }
            print("Appel \(dossier.lastPathComponent) mis à la corbeille (récupérable tant qu'elle n'est pas vidée).")
            return 0
        case "historique":
            return historique(Magasin(racine: seances))
        case "bilan":
            guard libres.count > 1 else { print("Usage : bristol bilan <dossier de l'appel, ou scenario.json> [--secondes 20]"); return 2 }
            return bilan(
                fichier(libres[1]), secondes: valeurs["--secondes"].flatMap { Double($0) },
                image: valeurs["--image"].map { fichier($0) }, film: valeurs["--film"].map { fichier($0) })
        case "carte":
            guard libres.count > 1 else { print("Usage : bristol carte <dossier de l'appel, ou scenario.json> [image.png]"); return 2 }
            return carte(fichier(libres[1]), image: libres.count > 2 ? fichier(libres[2]) : nil)
        case "voix":
            guard libres.count > 1 else { print("Usage : bristol voix <son.wav> [--mots 42]"); return 2 }
            return voix(fichier(libres[1]), mots: valeurs["--mots"].flatMap { Int($0) } ?? 0)
        case "piste-essai":
            // Contrôle de l'écriture d'une piste audio : un son d'essai avec un trou, écrit, compressé, relu.
            guard libres.count > 1 else { print("Usage : bristol piste-essai <dossier>"); return 2 }
            #if AVEC_DIRECT
            let dossier = fichier(libres[1])
            try? FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
            let url = dossier.appendingPathComponent("audio-toi.wav")
            guard let piste = PisteAudio(vers: url) else { print("Piste : PAS OUVERTE"); return 1 }
            let seconde = (0..<48_000).map { Float(sin(Double($0) * 2 * .pi * 440 / 48_000)) * 0.3 }
            piste.recevoir(seconde, hz: 48_000, fin: 1)
            piste.recevoir(seconde, hz: 48_000, fin: 2)
            // Une pause de huit secondes : le fichier doit quand même durer onze secondes.
            piste.recevoir(seconde, hz: 48_000, fin: 11)
            let duree = piste.fermer()
            let lu = (try? FichierWAV.lire(url))?.duree ?? -1
            let brut = ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int) ?? 0
            let m4a = PisteAudio.compresser(url)
            let compresse = m4a.flatMap { (try? FileManager.default.attributesOfItem(atPath: $0.path))?[.size] as? Int } ?? 0
            print("Piste écrite : \(duree) s, relue : \(lu) s, \(brut) octets en WAV, \(compresse) octets en m4a, WAV retiré : \(!FileManager.default.fileExists(atPath: url.path))")
            return abs(duree - 11) < 0.01 && abs(lu - 11) < 0.01 && compresse > 0 ? 0 : 1
            #else
            return 2
            #endif
        case "reecoute-essai":
            // Contrôle de la réécoute : joue un instant d'un appel gardé et dit où en sont les pistes une seconde après.
            guard libres.count > 2 else { print("Usage : bristol reecoute-essai <dossier de l'appel> <2:21>"); return 2 }
            let reecoute = Reecoute(dossier: fichier(libres[1]))
            guard reecoute.disponible else { print("Aucune piste audio dans ce dossier."); return 1 }
            reecoute.jouer(libres[2])
            RunLoop.current.run(until: Date().addingTimeInterval(1.2))
            let positions = reecoute.positions
            for p in positions { print("\(p.fichier) : à \(String(format: "%.1f", p.a)) s, \(p.joue ? "joue" : "ARRÊTÉE")") }
            reecoute.arreter()
            guard let voulu = Reecoute.secondes(libres[2]) else { return 2 }
            let depart = Enregistrement.reprise(a: voulu)
            let bon = !positions.isEmpty && positions.allSatisfy { $0.joue && $0.a >= depart + 0.5 && $0.a <= depart + 1.6 }
            print(bon ? "Réécoute : les pistes jouent ensemble depuis \(Texte.duree(depart))." : "Réécoute : PAS BON")
            return bon ? 0 : 1
        case "note-film":
            // Une note arrive pendant l'appel puis se retire : le même mouvement, image par image.
            guard libres.count > 1 else { print("Usage : bristol note-film <film.mp4> [--depliee]"); return 2 }
            return noteFilm(scenario: options.scenario, film: fichier(libres[1]), depliee: drapeaux.contains("--depliee"))
        case "repos":
            // L'encoche hors appel : image ouverte, et film repos → survol → repli (`--film`).
            guard libres.count > 1 else { print("Usage : bristol repos <image.png> [--film film.mp4]"); return 2 }
            return repos(image: fichier(libres[1]), film: valeurs["--film"].map(fichier))
        case "icone":
            guard libres.count > 1 else { print("Usage : bristol icone <dossier.iconset> [planche.png]"); return 2 }
            return icone(dans: fichier(libres[1]), planche: libres.count > 2 ? fichier(libres[2]) : nil)
        case "diagnostic":
            return diagnostic(options)
        case "transcrire":
            // Un enregistrement fait ailleurs (Dictaphone de l'iPhone) : sa transcription, écrite à côté du fichier.
            guard libres.count > 1 else { print("Usage : bristol transcrire <fichier audio>"); return 2 }
            return transcrire(fichier(libres[1]))
        case "installer-transcription":
            return installerTranscription()
        default:
            print("Commande inconnue : \(commande)\n\n\(aide)")
            return 2
        }

        let app = NSApplication.shared
        let delegue = Application(options: options)
        app.delegate = delegue
        // Pas d'icône dans le Dock, pas de fenêtre : seulement la barre des menus et l'encoche.
        app.setActivationPolicy(.accessory)
        app.run()
        return 0
    }

    /// Le dossier du projet quand l'app tourne depuis lui (`.build/debug/bristol`, ou lancée à sa racine).
    /// Une app rangée dans un `.app` ne regarde que là où elle est posée : installée, elle ne dépend pas du dépôt.
    static func racineDuProjet() -> URL? {
        let ici = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        var candidats = Bundle.main.bundleURL.pathExtension == "app" ? [] : [ici]
        var dossier = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().deletingLastPathComponent()
        for _ in 0..<5 {
            candidats.append(dossier)
            dossier = dossier.deletingLastPathComponent()
        }
        return candidats.first { FileManager.default.fileExists(atPath: $0.appendingPathComponent("scenarios/appel-fictif.json").path) }
    }

    /// Une ressource embarquée dans l'app, ou le fichier du dépôt quand on lance le programme seul.
    static func ressource(_ nom: String, _ type: String, sinon chemin: String, _ racine: URL?) -> URL? {
        Bundle.main.url(forResource: nom, withExtension: type) ?? racine?.appendingPathComponent(chemin)
    }

    // MARK: Commandes sans fenêtre

    /// Dessine l'icône de l'app, et une planche pour la regarder à toutes ses tailles.
    static func icone(dans dossier: URL, planche: URL?) -> Int32 {
        _ = NSApplication.shared
        guard Icone.ecrire(dans: dossier), planche.map({ Images.dessiner(PlancheIcone(), vers: $0) }) ?? true else {
            print("Impossible d'écrire l'icône dans \(dossier.path).")
            return 1
        }
        print("Icône dessinée dans \(dossier.path).")
        return 0
    }

    static func etats(vers image: URL, scenario: URL?) -> Int32 {
        guard let scenario, let lu = try? Scenario(fichier: scenario) else {
            print("Appel d'essai introuvable ou illisible.")
            return 2
        }
        _ = NSApplication.shared
        let etats = EtatsTemoins.tirer(du: lu)
        guard Images.dessiner(FeuilleEtats(etats: etats), vers: image) else {
            print("Impossible d'écrire l'image \(image.path).")
            return 1
        }
        print("\(etats.count) états de l'encoche dessinés dans \(image.path) :")
        for etat in etats { print("  \(etat.legende)  →  \(etat.affiche.phrase)") }
        return 0
    }

    /// Filme, image par image, le bloc qui sort de l'encoche pendant un appel : une note qui arrive et se retire, ou
    /// (`depliee`) la casquette qui se déplie sous la souris et se replie.
    static func noteFilm(scenario: URL?, film: URL, depliee: Bool) -> Int32 {
        guard let scenario, let lu = try? Scenario(fichier: scenario) else { print("Appel d'essai introuvable ou illisible."); return 2 }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let encoche = Placement.lieu()?.encoche ?? Encoche(largeur: 185, haut: 33)
        let etats = EtatsTemoins.tirer(du: lu)
        let choisi = depliee ? etats.first { $0.depliee != nil } : etats.first { $0.legende.contains("question à poser") }
        guard let choisi, let repos = etats.first(where: { $0.legende.contains("anneau des objectifs") }) else {
            print("Film : l'état à filmer n'est pas dans l'appel d'essai."); return 1
        }
        let taille = NSSize(width: 760, height: depliee ? 470 : 200)
        func vue(_ p: Double) -> some View {
            ZStack(alignment: .top) {
                Color(white: 0.93)
                // Replié, c'est l'état de repos qui se voit ; ouvert, la note (ou la casquette dépliée).
                if depliee {
                    Casquette(affiche: choisi.affiche, encoche: encoche, depliee: choisi.depliee, anime: false, deploiement: p)
                } else {
                    Casquette(affiche: p > 0.001 ? choisi.affiche : repos.affiche, encoche: encoche, anime: false, eclosion: p)
                }
                UnevenRoundedRectangle(
                    cornerRadii: RectangleCornerRadii(topLeading: 0, bottomLeading: 9, bottomTrailing: 9, topTrailing: 0), style: .continuous
                )
                .fill(Color.black)
                .frame(width: encoche.largeur, height: encoche.haut)
            }
            .frame(width: taille.width, height: taille.height, alignment: .top)
            .coordinateSpace(name: RacineEncoche.repere)
        }
        let hote = NSHostingView(rootView: AnyView(vue(1)))
        hote.frame = NSRect(origin: .zero, size: taille)
        let fenetre = NSWindow(contentRect: hote.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        fenetre.contentView = hote
        func prendre(_ p: Double) -> CGImage? {
            hote.rootView = AnyView(vue(p))
            hote.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
            return Film.photo(hote)
        }
        guard let ouverte = prendre(1),
              let pellicule = Film(vers: film, taille: CGSize(width: ouverte.width, height: ouverte.height), parSeconde: 120)
        else { print("Film : PAS OUVERT"); return 1 }
        let pas = Int(Mouvement.duree * 120) + 12
        if let i = prendre(0) { pellicule.ajouter(i, fois: 90) }
        for i in 1...pas { if let image = prendre(Mouvement.position(a: Double(i) / 120)) { pellicule.ajouter(image) } }
        if let i = prendre(1) { pellicule.ajouter(i, fois: 220) }
        for i in 1...pas { if let image = prendre(1 - Mouvement.position(a: Double(i) / 120)) { pellicule.ajouter(image) } }
        if let i = prendre(0) { pellicule.ajouter(i, fois: 90) }
        print(pellicule.finir() ? "Film : \(film.path) (\(pellicule.images) images)" : "Film : PAS ÉCRIT")
        return 0
    }

    /// Mesure, sur la casquette dessinée hors écran, ce qu'elle noircit de la barre des menus de chaque côté de
    /// l'encoche de l'écran intégré. Code 1 si elle cache plus que ce qu'elle écrit.
    static func emprise(scenario: URL?) -> Int32 {
        guard let scenario, let lu = try? Scenario(fichier: scenario) else {
            print("Appel d'essai introuvable ou illisible.")
            return 2
        }
        _ = NSApplication.shared
        let encoche = Encoche(largeur: 185, haut: 33)
        var rates = 0
        func mesurer(_ legende: String, _ affiche: Affiche, _ depliee: Depliee? = nil, auPlus: CGFloat? = nil) {
            guard let m = Images.emprise(affiche, encoche: encoche, depliee: depliee) else {
                print("  ÉCHEC, dessin impossible : \(legende)")
                rates += 1
                return
            }
            var defaut: String?
            if abs(m.gauche - m.droite) > 1 { defaut = "les deux ailes n'ont pas la même largeur" }
            if depliee != nil, abs(m.gauche - Mesure.aile) > 1 { defaut = "dépliée, l'aile devrait faire \(Int(Mesure.aile)) points" }
            if depliee == nil, m.gauche > Mesure.aile + 1 { defaut = "l'aile dépasse sa place" }
            if let auPlus, m.gauche > auPlus || m.droite > auPlus { defaut = "plus de \(Int(auPlus)) points cachés de chaque côté" }
            if defaut != nil { rates += 1 }
            print(String(format: "  %3.0f pt à gauche, %3.0f pt à droite · %@%@", m.gauche, m.droite, legende, defaut.map { "  ← ÉCHEC : " + $0 } ?? ""))
        }
        // Au repos, pas plus de 24 points de chaque côté de l'encoche : la place d'un témoin, rien de plus.
        let reposMax: CGFloat = 24
        print("Ce que la casquette cache de la barre des menus, de chaque côté d'une encoche de 185 points :")
        // Un appel lancé sans fiche : la lampe d'un côté, le temps de l'autre. Presque rien ne doit être caché.
        var sansFiche = Seance(Preparation(titre: "Appel", interlocuteur: "", objectifs: []), conseillerPresent: false)
        _ = sansFiche.recevoir(.tic, a: 12 * 60)
        mesurer("appel sans fiche, au repos", Affiche(EtatSeance(sansFiche)), auPlus: reposMax)
        _ = sansFiche.recevoir(.commande(.pause), a: 12 * 60 + 1)
        mesurer("appel sans fiche, en pause", Affiche(EtatSeance(sansFiche)), auPlus: reposMax)
        for etat in EtatsTemoins.tirer(du: lu) {
            // Au repos (rien à lire, casquette repliée, les deux voix entendues), presque rien ne dépasse de l'encoche.
            let a = etat.affiche
            // Avec une note ou une voix perdue aussi : elle pend sous la barre, le bandeau ne s'élargit pas sur les icônes.
            mesurer(etat.legende, a, etat.depliee, auPlus: etat.depliee == nil ? reposMax : nil)
        }
        print(rates == 0 ? "EMPRISE : repliée, la casquette ne cache que ce qu'elle écrit." : "EMPRISE : \(rates) défaut(s).")
        return rates == 0 ? 0 : 1
    }

    /// Photographie l'encoche hors appel, ouverte sous la souris, et filme repos → survol → repli. L'encoche
    /// physique est dessinée en noir au-dessus, à sa taille sur ce Mac (ou une encoche type s'il n'en a pas).
    static func repos(image: URL, film: URL?) -> Int32 {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let lieu = Placement.lieu()
        let encoche = lieu?.encoche ?? Encoche(largeur: 200, haut: 32)
        let taille = NSSize(width: 620, height: 230)
        func vue(_ ouverture: Double) -> some View {
            let repos = Repos(
                etat: "Prêt à suivre un appel.", pret: true, fiche: "Fiche prête : Point avec Claire, 3 objectifs", bilan: true,
                ouverture: ouverture)
            return ZStack(alignment: .top) {
                Color(white: 0.93)
                VueRepos(repos: repos, encoche: encoche, fige: true)
                // L'encoche physique : ce qui reste visible quand tout est replié.
                UnevenRoundedRectangle(
                    cornerRadii: RectangleCornerRadii(topLeading: 0, bottomLeading: 9, bottomTrailing: 9, topTrailing: 0), style: .continuous
                )
                .fill(Color.black)
                .frame(width: encoche.largeur, height: encoche.haut)
            }
            .frame(width: taille.width, height: taille.height, alignment: .top)
            .coordinateSpace(name: RacineEncoche.repere)
        }
        let hote = NSHostingView(rootView: AnyView(vue(1)))
        hote.frame = NSRect(origin: .zero, size: taille)
        let fenetre = NSWindow(contentRect: hote.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        fenetre.contentView = hote
        func prendre(_ ouverture: Double) -> CGImage? {
            hote.rootView = AnyView(vue(ouverture))
            hote.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
            return Film.photo(hote)
        }
        guard let ouverte = prendre(1) else { print("Image du repos : PAS PRISE"); return 1 }
        let rep = NSBitmapImageRep(cgImage: ouverte)
        guard let png = rep.representation(using: .png, properties: [:]), (try? png.write(to: image)) != nil else {
            print("Image du repos : PAS ÉCRITE"); return 1
        }
        print("Image du repos : \(image.path)")
        guard let film else { return 0 }
        guard let pellicule = Film(vers: film, taille: CGSize(width: ouverte.width, height: ouverte.height), parSeconde: 120) else {
            print("Film du repos : PAS OUVERT"); return 1
        }
        // Le même ressort que celui de l'app, image par image, à 60 images par seconde.
        let pas = Int(Mouvement.duree * 120) + 12
        if let repliee = prendre(0) { pellicule.ajouter(repliee, fois: 90) }
        for i in 1...pas { if let p = prendre(Mouvement.position(a: Double(i) / 120)) { pellicule.ajouter(p) } }
        if let p = prendre(1) { pellicule.ajouter(p, fois: 200) }
        for i in 1...pas { if let p = prendre(1 - Mouvement.position(a: Double(i) / 120)) { pellicule.ajouter(p) } }
        if let repliee = prendre(0) { pellicule.ajouter(repliee, fois: 90) }
        // Interrompue : la souris ressort puis revient en plein mouvement, la forme repart de là où elle en est.
        for i in 1...28 { if let p = prendre(Mouvement.position(a: Double(i) / 120)) { pellicule.ajouter(p) } }
        let ou = Mouvement.position(a: 28.0 / 120)
        for i in 1...20 { if let p = prendre(ou * (1 - Mouvement.position(a: Double(i) / 120))) { pellicule.ajouter(p) } }
        let bas = ou * (1 - Mouvement.position(a: 20.0 / 120))
        for i in 1...pas { if let p = prendre(bas + (1 - bas) * Mouvement.position(a: Double(i) / 120)) { pellicule.ajouter(p) } }
        if let p = prendre(1) { pellicule.ajouter(p, fois: 120) }
        print(pellicule.finir() ? "Film du repos : \(film.path) (\(pellicule.images) images)" : "Film du repos : PAS ÉCRIT")
        return 0
    }

    /// Ouvre le bilan d'un appel dans sa fenêtre, comme le menu. `FENETRE=` donne son numéro, pour la photographier
    /// seule (`screencapture -l`). Avec `--secondes`, la fenêtre se ferme d'elle-même.
    /// Avec `--image`, l'app photographie sa propre fenêtre telle qu'elle est affichée (barre de titre comprise,
    /// sans l'ombre) : rien d'autre que cette fenêtre ne peut entrer dans l'image.
    /// Avec `--film`, elle filme de la même façon le déroulé du bilan, image par image (30 par seconde), puis tient
    /// la dernière image une seconde et demie.
    static func bilan(_ source: URL, secondes: Double?, image: URL? = nil, film: URL? = nil) -> Int32 {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let carte: Carte
        if source.pathExtension.lowercased() == "json" {
            guard let scenario = try? Scenario(fichier: source) else { print("Scénario introuvable ou illisible : \(source.path)"); return 2 }
            carte = Carte(BilanChiffre(Rejeu.jouer(scenario).seance), date: Date())
        } else {
            guard let lue = try? Carte(dossier: source) else { print("Pas de bilan chiffré lisible dans \(source.path)."); return 2 }
            carte = lue
        }
        var dossier: URL?
        if source.pathExtension.lowercased() != "json" { dossier = source }
        let (fenetre, deroule) = FenetreBilan.ouvrirAvecDeroule(carte, dossier: dossier, fige: film == nil ? nil : 0)
        print("FENETRE=\(fenetre.windowNumber)")
        fflush(stdout)
        if let film, let cadre = fenetre.contentView?.superview ?? fenetre.contentView {
            // La taille du film est celle de la fenêtre posée ; pendant qu'elle sort de l'encoche, chaque image
            // est placée en haut et au milieu, comme la fenêtre l'est sous l'encoche.
            deroule.t = Deroule.fin
            RunLoop.current.run(until: Date().addingTimeInterval(0.6))
            let echelle = fenetre.backingScaleFactor
            let taille = CGSize(width: cadre.bounds.width * echelle, height: cadre.bounds.height * echelle)
            // La fenêtre photographiée est reposée sur une toile à la taille finale, sous une encoche dessinée, avec
            // les coins arrondis que macOS lui donne : le film montre ce que l'écran montre.
            let encoche = Placement.lieu()
            func sur(_ photo: CGImage) -> CGImage? {
                guard let toile = CGContext(
                    data: nil, width: Int(taille.width), height: Int(taille.height), bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                else { return nil }
                // Le même fond d'écran sombre que les films de l'encoche. Sur un fond clair, les coins arrondis de la
                // fenêtre laissaient quatre triangles clairs, lus comme des défauts sur les planches d'images.
                toile.setFillColor(CGColor(red: 0.2, green: 0.22, blue: 0.26, alpha: 1))
                toile.fill(CGRect(origin: .zero, size: taille))
                let place = CGRect(
                    x: (taille.width - CGFloat(photo.width)) / 2, y: taille.height - CGFloat(photo.height), width: CGFloat(photo.width),
                    height: CGFloat(photo.height))
                let rayon = min(16 * echelle, place.height / 2, place.width / 2)
                toile.saveGState()
                toile.addPath(CGPath(roundedRect: place, cornerWidth: rayon, cornerHeight: rayon, transform: nil))
                toile.clip()
                toile.draw(photo, in: place)
                toile.restoreGState()
                if photo.width != Int(taille.width) {
                    let l = max(encoche?.largeurEncoche ?? 0, 180) * echelle, h = max(encoche?.haut ?? 0, 30) * echelle
                    toile.setFillColor(CGColor(gray: 0, alpha: 1))
                    toile.addPath(CGPath(
                        roundedRect: CGRect(x: (taille.width - l) / 2, y: taille.height - h, width: l, height: h + 10 * echelle),
                        cornerWidth: 9 * echelle, cornerHeight: 9 * echelle, transform: nil))
                    toile.clip(to: CGRect(x: 0, y: taille.height - h, width: taille.width, height: h))
                    toile.fillPath()
                    toile.resetClip()
                }
                return toile.makeImage()
            }
            if let pellicule = Film(vers: film, taille: taille, parSeconde: 60) {
                let derniere = Int(Deroule.fin * 60)
                for rang in 0...derniere {
                    deroule.t = Double(rang) / 60
                    RunLoop.current.run(until: Date().addingTimeInterval(0.02))
                    if let photo = Film.photo(cadre), let image = sur(photo) {
                        pellicule.ajouter(image, fois: rang == 0 ? 30 : rang == derniere ? 90 : 1)
                    }
                }
                print(pellicule.finir() ? "Film du bilan : \(film.path) (\(pellicule.images) images)" : "Film du bilan : PAS ÉCRIT")
            } else {
                print("Film du bilan : PAS ÉCRIT")
            }
        }
        if let image {
            deroule.t = max(deroule.t, film == nil ? deroule.t : Deroule.fin)
            RunLoop.current.run(until: Date().addingTimeInterval(film == nil ? Deroule.fin + 0.6 : 0.3))
            let cadre = fenetre.contentView?.superview ?? fenetre.contentView
            let ecrite = cadre.map { Images.photographier($0, vers: image) } ?? false
            print(ecrite ? "Image de la fenêtre : \(image.path)" : "Image de la fenêtre : PAS ÉCRITE")
        }
        // Un film ou une image demandés sans durée : la fenêtre ne reste pas ouverte à l'écran une fois le fichier écrit.
        let fin = (secondes ?? (film != nil || image != nil ? 0 : nil)).map { Date().addingTimeInterval($0) }
        while fenetre.isVisible, fin.map({ Date() < $0 }) ?? true {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return 0
    }

    /// La carte de fin d'un appel déjà écrit, refaite à partir de son `bilan.json`. Avec un scénario à la place
    /// du dossier (un fichier `.json`), l'appel est rejoué en mémoire : il faut alors dire où écrire l'image.
    static func carte(_ source: URL, image: URL?) -> Int32 {
        _ = NSApplication.shared
        let carte: Carte
        var dossier = source
        if source.pathExtension.lowercased() == "json" {
            guard let image else { print("Avec un scénario, donne aussi l'image à écrire : bristol carte scenario.json image.png"); return 2 }
            guard let scenario = try? Scenario(fichier: source) else { print("Scénario introuvable ou illisible : \(source.path)"); return 2 }
            carte = Carte(BilanChiffre(Rejeu.jouer(scenario).seance), date: Date())
            dossier = image.deletingLastPathComponent()
        } else {
            do {
                carte = try Carte(dossier: source)
            } catch let erreur as Carte.Erreur {
                print(erreur.errorDescription ?? "Pas de bilan chiffré dans ce dossier.")
                return 2
            } catch {
                print("Bilan chiffré illisible dans \(source.path) : \(error.localizedDescription)")
                return 2
            }
        }
        guard let ecrite = Images.carte(carte, dans: dossier, image: image) else {
            print("Impossible d'écrire la carte dans \((image ?? dossier).path).")
            return 1
        }
        print("Carte de fin d'appel écrite : \(ecrite.path)")
        for ligne in carte.lignes { print("  " + ligne) }
        return 0
    }

    static func historique(_ magasin: Magasin) -> Int32 {
        let passes = magasin.historique()
        guard !passes.isEmpty else {
            print("Aucun appel dans \(magasin.racine.path).")
            return 0
        }
        print("Appels dans \(magasin.racine.path), du plus récent au plus ancien :")
        for p in passes {
            var morceaux = [p.dossier, Texte.couper(p.titre, a: 50)]
            if let duree = p.duree { morceaux.append(Texte.dureeParlee(duree)) }
            if let objectifs = p.objectifs, objectifs > 0 { morceaux.append("\(p.objectifsAtteints ?? 0)/\(objectifs) objectifs") }
            if let notes = p.notes { morceaux.append("\(notes) note\(notes > 1 ? "s" : "")") }
            morceaux.append(p.aUnCompteRendu ? "compte rendu écrit" : "sans compte rendu")
            print("  " + morceaux.joined(separator: " · "))
        }
        return 0
    }

    static func voix(_ url: URL, mots: Int) -> Int32 {
        do {
            let son = try FichierWAV.lire(url)
            let mesure = MesureVoix(echantillons: son.echantillons, hz: son.hz, mots: mots)
            print("Essai, à faire sur ta voix ou sur une voix de synthèse, jamais sur l'enregistrement de quelqu'un d'autre.")
            print("\(url.lastPathComponent) : \(mesure.phrase)")
            if mots == 0 { print("(Donne le nombre de mots avec --mots pour avoir le débit.)") }
            print("Ce sont des mesures physiques : des mots, des secondes, des hertz. Rien d'autre n'en est déduit.")
            return 0
        } catch {
            print((error as? LocalizedError)?.errorDescription ?? "Son illisible.")
            return 2
        }
    }

    static func diagnostic(_ options: Options) -> Int32 {
        _ = NSApplication.shared
        if let lieu = Placement.lieu() { print("Encoche : " + Placement.description(lieu)) } else { print("Encoche : aucun écran trouvé") }
        print("Dossier des appels : \(options.seances.path)")
        let magasin = Magasin(racine: options.seances)
        print("Appels passés : \(magasin.dossiers().count) ; appel interrompu à reprendre : \(magasin.interrompue() == nil ? "non" : "oui")")
        print("Clé API : \(CleAPI.presente ? "trouvée" : "absente (l'app marche avec ses règles seules)")")
        print("Appel d'essai : \(options.scenario?.path ?? "introuvable")")
        print("Écoute en direct : \(Application.ecouteCompilee ? "compilée" : "non compilée dans cette version")")
        print("Photo d'écran déjà autorisée pour ce programme : \(CGPreflightScreenCaptureAccess() ? "oui" : "non")")
        #if AVEC_DIRECT
        // Lancé depuis un terminal, ce programme répond pour le terminal, pas pour l'app : seul « bristol verifier », qui
        // interroge l'app ouverte, dit ce que macOS lui accorde vraiment.
        print("Micro et son du Mac : lance « bristol verifier » (l'app répond elle-même).")
        // L'état du modèle de transcription se lit en asynchrone : on attend la réponse, puis on sort.
        Task { @MainActor in
            print("Transcription : \(await EcouteDirecte.etatTranscription())")
            exit(0)
        }
        RunLoop.main.run()
        #endif
        return 0
    }

    /// Télécharge le modèle de transcription en français d'Apple. Une seule fois, et c'est Antonin qui le lance.
    static func transcrire(_ audio: URL) -> Int32 {
        #if AVEC_DIRECT
        guard FileManager.default.fileExists(atPath: audio.path) else { print("Fichier introuvable : \(audio.path)"); return 1 }
        print("Transcription sur ce Mac (rien ne part ailleurs)…")
        Task { @MainActor in
            do {
                let phrases = try await EcouteDirecte.transcrire(fichier: audio)
                guard !phrases.isEmpty else { print("Aucune parole reconnue dans ce fichier."); exit(1) }
                var lignes = ["# Transcription · \(audio.deletingPathExtension().lastPathComponent)", ""]
                for phrase in phrases { lignes.append("**\(Texte.duree(phrase.debut))** \(phrase.texte)") ; lignes.append("") }
                let sortie = audio.deletingPathExtension().appendingPathExtension("transcription.md")
                try Data(lignes.joined(separator: "\n").utf8).write(to: sortie, options: .atomic)
                print("\(phrases.count) phrase(s), jusqu'à \(Texte.duree(phrases.last?.fin ?? 0)).\nTranscription : \(sortie.path)")
                exit(0)
            } catch {
                print("Transcription impossible : \((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)")
                exit(1)
            }
        }
        RunLoop.main.run()
        return 0
        #else
        print("Cette version a été compilée sans l'écoute en direct.")
        return 1
        #endif
    }

    static func installerTranscription() -> Int32 {
        #if AVEC_DIRECT
        print("Installation du modèle de transcription en français (fourni par Apple, gardé sur ce Mac)…")
        Task { @MainActor in
            do {
                print(try await EcouteDirecte.installerTranscription())
                exit(0)
            } catch {
                print("Installation impossible : \((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)")
                exit(1)
            }
        }
        RunLoop.main.run()
        return 0
        #else
        print("Cette version a été compilée sans l'écoute en direct.")
        return 1
        #endif
    }
}

let code = MainActor.assumeIsolated { Lancement.executer(Array(CommandLine.arguments.dropFirst())) }
exit(code)
