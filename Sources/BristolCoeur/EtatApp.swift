import Foundation

/// Ce que l'app fait en ce moment, écrit par elle dans un petit fichier à chaque changement.
///
/// Les commandes du terminal (`bristol etat`, `suivre`, `note`, `terminer`, `verifier`) lisent ce fichier au lieu de
/// deviner d'après le dossier des appels : un appel resté « interrompu » sur le disque n'est pas un appel suivi.
/// Le fichier est hors de Documents (aucune question de macOS pour le lire ou l'écrire).
public struct EtatApp: Codable, Sendable, Equatable {
    public enum Phase: String, Codable, Sendable {
        /// Rien n'est suivi.
        case repos
        /// « Suivre un appel » a été demandé : l'app contrôle le micro, le son du Mac et la transcription.
        case preparation
        /// macOS a posé une question à Antonin et attend sa réponse. `detail` dit laquelle.
        case attente
        /// Le dossier de l'appel est ouvert, les prises de son démarrent.
        case demarrage
        /// Un vrai appel est suivi : l'app écoute et transcrit.
        case appel
        /// L'appel d'essai est rejoué : rien n'est écouté.
        case essai
        /// « Terminer » a été demandé : l'app attend les derniers mots de la transcription.
        case fin
    }

    public var phase: Phase
    /// Le dossier de l'appel en cours (phases `demarrage`, `appel`, `essai`, `fin`).
    public var dossier: String?
    /// Ce que macOS demande (phase `attente`).
    public var detail: String?
    public var enPause: Bool
    /// La raison du dernier démarrage raté, et quand.
    public var echec: String?
    public var echecLe: Date?
    /// Le dernier contrôle fait par l'app.
    public var verification: Verification?
    public var verifieLe: Date?
    /// Le numéro de version interne de l'app qui écrit (le nombre de commits au moment de l'installation).
    public var version: String?
    /// Le numéro de la question à laquelle cet état répond (`bristol etat` en envoie un et attend de le relire).
    public var jeton: String?
    public var quand: Date
    public var pid: Int32
    /// Les dernières questions auxquelles l'app a répondu : deux commandes lancées en même temps retrouvent chacune la sienne.
    public var jetons: [String]?
    /// La question « verifier » dont le contrôle est fini : `verification` est celui qu'elle a demandé.
    public var jetonVerifie: String?
    /// Un suivi a été demandé pendant que l'app faisait autre chose (une question de macOS) : il démarre ensuite.
    public var suiviDemande: Bool?
    /// La question « Suivre cet appel ? » est affichée sous l'encoche : son détail.
    public var propose: String?
    /// Ce que l'app dessine autour de l'encoche en ce moment, mesuré par elle : pour `bristol encoche`.
    public var encoche: [String]?
    /// L'appel est fini mais son compte rendu s'écrit encore : l'app ne doit pas être fermée.
    public var redaction: Bool?

    /// Vrai si cet état répond à la question qui porte ce numéro.
    public func repondA(_ question: String) -> Bool { jeton == question || (jetons ?? []).contains(question) }

    public init(
        phase: Phase, dossier: String? = nil, detail: String? = nil, enPause: Bool = false, echec: String? = nil, echecLe: Date? = nil,
        verification: Verification? = nil, verifieLe: Date? = nil, version: String? = nil, jeton: String? = nil, quand: Date = Date(),
        pid: Int32 = 0
    ) {
        self.verifieLe = verifieLe
        self.version = version
        self.phase = phase
        self.dossier = dossier
        self.detail = detail
        self.enPause = enPause
        self.echec = echec
        self.echecLe = echecLe
        self.verification = verification
        self.jeton = jeton
        self.quand = quand
        self.pid = pid
    }

    /// Vrai quand un appel (réel ou d'essai) a son dossier ouvert.
    public var enCours: Bool { phase == .demarrage || phase == .appel || phase == .essai || phase == .fin }

    // MARK: Le fichier

    /// Où l'app écrit son état : un fichier par identifiant, pour que l'app installée et la copie d'essai ne se mélangent pas.
    public static func fichier(identifiant: String, bibliotheque: URL? = nil) -> URL {
        let base = bibliotheque
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Bristol", isDirectory: true).appendingPathComponent(identifiant + ".json")
    }

    public static func lire(_ url: URL) -> EtatApp? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? Journal.decodeur.decode(EtatApp.self, from: data)
    }

    @discardableResult
    public func ecrire(_ url: URL) -> Bool {
        guard let data = try? Journal.encodeur.encode(self) else { return false }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    // MARK: Ce que disent les commandes du terminal

    /// Ce qu'écrit `bristol etat`.
    /// - Parameters:
    ///   - ouverte: l'app tourne.
    ///   - etat: son dernier état écrit, s'il y en a un.
    ///   - repond: elle a répondu à la question qu'on vient de lui poser. Faux : elle est figée, `etat` date d'avant.
    ///   - fiche: la ligne qui dit quelle fiche servira au prochain appel.
    public static func rapport(ouverte: Bool, etat: EtatApp?, repond: Bool, fiche: String) -> [String] {
        guard ouverte else { return ["Bristol n'est pas ouvert.", "Aucun appel en cours.", fiche] }
        guard let etat, repond else {
            var lignes = ["Bristol est ouvert mais ne répond pas."]
            if let etat, etat.phase == .attente, let detail = etat.detail {
                lignes.append("Avant de se taire, il attendait ta réponse à une fenêtre de macOS : \(detail).")
            } else if let etat, etat.enCours, let dossier = etat.dossier {
                lignes.append("Son dernier état connu : un appel en cours, écrit dans \(dossier).")
            }
            lignes.append("Si une fenêtre de macOS attend une réponse, réponds-y ; sinon quitte Bristol et rouvre-le.")
            return lignes
        }
        var lignes = ["Bristol est ouvert."]
        switch etat.phase {
        case .repos where etat.redaction == true:
            lignes.append("L'appel est terminé, Bristol écrit encore son compte rendu : ne le ferme pas.")
            lignes.append(fiche)
        case .repos:
            lignes.append("Aucun appel en cours.")
            if let propose = etat.propose { lignes.append("Sous l'encoche : « Suivre cet appel ? » (\(propose))") }
            if let verification = etat.verification, !verification.pret { lignes.append(verification.resume) }
            lignes.append(fiche)
        case .preparation:
            lignes.append("Bristol vérifie le micro, le son du Mac et la transcription avant de suivre l'appel.")
        case .attente:
            lignes.append("Bristol attend ta réponse à une fenêtre de macOS : \(etat.detail ?? "une autorisation"). Rien n'est encore suivi.")
        case .demarrage:
            lignes.append("Bristol démarre l'écoute : l'appel n'est pas encore suivi.")
        case .appel:
            lignes.append(etat.enPause ? "Un appel est suivi, en pause : rien n'est transcrit." : "Un appel est suivi.")
        case .essai:
            lignes.append("L'appel d'essai est rejoué : rien n'est écouté.")
        case .fin:
            lignes.append("L'appel se termine : Bristol attend les derniers mots.")
        }
        if etat.enCours, let dossier = etat.dossier { lignes.append("DOSSIER=\(dossier)") }
        return lignes
    }
}
