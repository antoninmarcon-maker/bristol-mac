import Foundation

/// Ce qu'il faut à Bristol pour suivre un vrai appel, et ce qui manque.
///
/// L'app lit les faits sur le Mac (sans rien demander) ; les phrases se décident ici, pour qu'on les teste et qu'on
/// les relise d'un coup. Le menu, la casquette et la commande `bristol verifier` disent toutes la même chose.
public struct Verification: Codable, Sendable, Equatable {
    /// Une autorisation de macOS, telle que le système la rapporte.
    public enum Autorisation: String, Codable, Sendable {
        case accordee, refusee
        /// macOS n'a pas encore posé la question : elle viendra au premier appel, ou par le menu.
        case pasDemandee
        /// Un réglage du Mac l'interdit (profil, contrôle parental).
        case bloquee
        /// macOS ne dit pas où elle en est : on ne le saura qu'en écoutant.
        case inconnue
    }

    /// Le modèle de transcription en français d'Apple.
    public enum Modele: String, Codable, Sendable {
        case installe, aInstaller, telechargement, indisponible
    }

    /// Le dossier des appels, dans Documents.
    public enum Dossier: String, Codable, Sendable {
        case accessible
        /// L'app ne s'en est encore jamais servie : il sera créé au premier appel.
        case jamaisUtilise
        case refuse
        /// macOS a posé sa question et attend la réponse.
        case attente
    }

    /// Les faits lus sur le Mac.
    public struct Constats: Codable, Sendable, Equatable {
        public var ecouteCompilee: Bool
        public var micro: Autorisation
        public var sonDuMac: Autorisation
        public var modele: Modele
        public var dossier: Dossier
        /// Le survol de l'encoche au repos : son minuteur bat-il encore ? `nil` quand la question ne se pose pas
        /// (app lancée pour un essai, version plus ancienne).
        public var survol: Bool?

        public init(
            ecouteCompilee: Bool = true, micro: Autorisation, sonDuMac: Autorisation, modele: Modele, dossier: Dossier, survol: Bool? = nil
        ) {
            self.survol = survol
            self.ecouteCompilee = ecouteCompilee
            self.micro = micro
            self.sonDuMac = sonDuMac
            self.modele = modele
            self.dossier = dossier
        }
    }

    public enum Etat: String, Sendable, Equatable {
        case bon
        /// Il manque quelque chose : l'appel ne peut pas être suivi.
        case manque
        /// macOS attend une réponse d'Antonin.
        case attente
        /// Ni bon ni mauvais : on ne peut pas le savoir d'avance.
        case inconnu
    }

    /// Un point contrôlé : ce qu'on a vu, et le geste à faire s'il manque.
    public struct Ligne: Sendable, Equatable {
        /// Le nom du point, tel qu'il s'écrit dans « Il manque : … ».
        public var nom: String
        public var etat: Etat
        public var constat: String
        public var geste: String?
    }

    public var constats: Constats

    public init(_ constats: Constats) { self.constats = constats }

    private static let reglages = "Réglages Système, Confidentialité et sécurité"
    static let gesteDemander = "Menu de Bristol, « Demander les autorisations à macOS », puis réponds « Autoriser »."

    public var lignes: [Ligne] {
        var lignes: [Ligne] = []
        if !constats.ecouteCompilee {
            lignes.append(Ligne(
                nom: "l'écoute", etat: .manque, constat: "Écoute : cette version a été compilée sans l'écoute en direct.",
                geste: "Réinstalle Bristol avec ./installer.sh."))
        }
        lignes.append(Self.autorisation(
            constats.micro, nom: "le micro", titre: "Micro",
            ou: "\(Self.reglages), Micro : allume Bristol."))
        lignes.append(Self.autorisation(
            constats.sonDuMac, nom: "le son du Mac", titre: "Son du Mac",
            ou: "\(Self.reglages), Enregistrement de l'écran et de l'audio système, « Enregistrement de l'audio système uniquement » : allume Bristol."))
        switch constats.modele {
        case .installe:
            lignes.append(Ligne(nom: "la transcription", etat: .bon, constat: "Transcription : le modèle français est installé.", geste: nil))
        case .aInstaller:
            lignes.append(Ligne(
                nom: "la transcription", etat: .manque, constat: "Transcription : le modèle français n'est pas installé.",
                geste: "Menu de Bristol, « Installer la transcription en français » (une fois, quelques minutes)."))
        case .telechargement:
            lignes.append(Ligne(
                nom: "la transcription", etat: .manque, constat: "Transcription : le modèle français est en cours de téléchargement.",
                geste: "Attends la fin du téléchargement, puis relance la vérification."))
        case .indisponible:
            lignes.append(Ligne(
                nom: "la transcription", etat: .manque, constat: "Transcription : indisponible sur ce Mac ou pour le français.", geste: nil))
        }
        switch constats.dossier {
        case .accessible:
            lignes.append(Ligne(nom: "le dossier des appels", etat: .bon, constat: "Dossier des appels : accessible.", geste: nil))
        case .jamaisUtilise:
            lignes.append(Ligne(
                nom: "le dossier des appels", etat: .inconnu,
                constat: "Dossier des appels : pas encore utilisé, il sera créé au premier appel (macOS demandera l'accès à Documents).",
                geste: nil))
        case .refuse:
            lignes.append(Ligne(
                nom: "le dossier des appels", etat: .manque, constat: "Dossier des appels : macOS refuse à Bristol l'accès à Documents.",
                geste: "\(Self.reglages), Fichiers et dossiers, Bristol : allume « Dossier Documents »."))
        case .attente:
            lignes.append(Ligne(
                nom: "le dossier des appels", etat: .attente, constat: "Dossier des appels : macOS attend ta réponse pour l'accès à Documents.",
                geste: "Réponds « Autoriser » à la fenêtre de macOS."))
        }
        // Un survol mort ne se voit pas sans souris : le contrôle le dit (demande du 29/12/2026).
        if let survol = constats.survol {
            lignes.append(survol
                ? Ligne(nom: "le survol de l'encoche", etat: .bon, constat: "Survol de l'encoche : actif.", geste: nil)
                : Ligne(
                    nom: "le survol de l'encoche", etat: .manque, constat: "Survol de l'encoche : il ne répond plus.",
                    geste: "Quitte Bristol (bristol quitter) puis rouvre-le."))
        }
        return lignes
    }

    private static func autorisation(_ a: Autorisation, nom: String, titre: String, ou: String) -> Ligne {
        switch a {
        case .accordee: return Ligne(nom: nom, etat: .bon, constat: "\(titre) : autorisé.", geste: nil)
        case .refusee: return Ligne(nom: nom, etat: .manque, constat: "\(titre) : refusé à Bristol.", geste: ou)
        case .pasDemandee:
            return Ligne(nom: nom, etat: .manque, constat: "\(titre) : macOS n'a pas encore demandé l'autorisation.", geste: gesteDemander)
        case .bloquee: return Ligne(nom: nom, etat: .manque, constat: "\(titre) : bloqué par un réglage du Mac.", geste: ou)
        case .inconnue:
            return Ligne(
                nom: nom, etat: .inconnu, constat: "\(titre) : macOS ne dit pas si c'est autorisé ; on le saura au premier appel.", geste: nil)
        }
    }

    /// Ce qui empêche de suivre un appel maintenant.
    public var manques: [Ligne] { lignes.filter { $0.etat == .manque || $0.etat == .attente } }

    /// Vrai quand rien ne manque : un appel peut être suivi tout de suite.
    public var pret: Bool { manques.isEmpty }

    /// Vrai quand une autorisation n'a pas encore été demandée : le menu propose de la demander.
    public var aDemander: Bool { constats.micro == .pasDemandee || constats.sonDuMac == .pasDemandee }

    /// En une phrase : « Prêt à suivre un appel. », ou ce qui manque.
    public var resume: String {
        pret ? "Prêt à suivre un appel." : "Il manque : " + manques.map(\.nom).joined(separator: ", ") + "."
    }

    /// Le premier geste à faire, s'il y en a un.
    public var premierGeste: String? { manques.compactMap(\.geste).first }

    /// Ce qu'écrit `bristol verifier` : une ligne par point, le geste sous ce qui manque, puis le verdict.
    public var rapport: [String] {
        var sortie: [String] = []
        for ligne in lignes {
            let marque: String
            switch ligne.etat {
            case .bon: marque = "ok     "
            case .manque: marque = "MANQUE "
            case .attente: marque = "ATTEND "
            case .inconnu: marque = "?      "
            }
            sortie.append(marque + ligne.constat)
            if ligne.etat != .bon, let geste = ligne.geste { sortie.append("       → " + geste) }
        }
        sortie.append(pret ? "PRÊT : Bristol peut suivre un appel." : "PAS PRÊT. " + resume)
        return sortie
    }
}
