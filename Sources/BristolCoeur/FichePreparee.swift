import Foundation

/// La fiche préparée avant un appel, et ce qu'elle devient.
///
/// Une fiche ne sert qu'à un appel. Laissée en place, elle donnerait ses objectifs et surtout son type au suivant :
/// un entretien suivi avec la fiche du prospect de la veille serait lu, alors que c'est interdit. Elle est donc rangée
/// dans le dossier de l'appel dès que l'écoute a démarré, et sans fiche l'app ne calcule ni humeur, ni objection, ni signe d'intérêt.
public enum FichePreparee: Sendable, Equatable {
    /// Il n'y en a pas : l'appel démarre sans objectifs, humeur coupée.
    case aucune
    /// Elle existe mais ne se lit pas, avec la phrase à montrer.
    case illisible(String)
    case prete(Preparation, ecrite: Date?)

    /// Le nom du fichier préparé, dans le dossier des appels.
    public static let nom = "prochain-appel.json"
    /// Son nom une fois rangé dans le dossier de l'appel qu'il a servi.
    public static let rangee = "fiche.json"

    /// Lit une fiche, et elle seule : si elle manque ou ne se lit pas, aucune autre ne la remplace en silence.
    public static func lire(_ url: URL) -> FichePreparee {
        guard FileManager.default.fileExists(atPath: url.path) else { return .aucune }
        guard let data = try? Data(contentsOf: url), let fiche = try? JSONDecoder().decode(Preparation.self, from: data) else {
            return .illisible("Fiche illisible (\(url.lastPathComponent)) : appel sans objectifs, humeur de l'échange coupée.")
        }
        let ecrite = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
        return .prete(fiche, ecrite: ecrite)
    }

    /// La fiche avec laquelle l'appel démarre.
    public var preparation: Preparation {
        if case .prete(let fiche, _) = self { return fiche }
        return .libre()
    }

    /// Ce qu'il faut dire en démarrant sans fiche utilisable. `nil` quand tout va bien.
    public var avertissement: String? {
        switch self {
        case .prete: return nil
        case .aucune: return "Appel démarré sans fiche : pas d'objectifs, humeur de l'échange coupée."
        case .illisible(let phrase): return phrase
        }
    }

    /// La ligne du menu, avant de démarrer : quelle fiche servira. La date n'est écrite que si elle n'est pas d'aujourd'hui.
    public func ligne(aujourdHui: Date = Date(), fuseau: TimeZone = .current) -> String {
        switch self {
        case .aucune: return "Aucune fiche prête : appel sans objectifs"
        case .illisible: return "Fiche illisible : appel sans objectifs"
        case .prete(let fiche, let ecrite):
            let type = fiche.type == .autre ? "type d'appel non précisé" : fiche.type.rawValue
            var texte = "Fiche prête : \(Texte.couper(fiche.titre, a: 44)) (\(type))"
            var calendrier = Calendar(identifier: .gregorian)
            calendrier.timeZone = fuseau
            if let ecrite, !calendrier.isDate(ecrite, inSameDayAs: aujourdHui) {
                texte += ", écrite le " + (Carte.jour(ecrite, fuseau: fuseau).components(separatedBy: " à ").first ?? "")
            }
            // Un objectif sans indice ne se coche que par le conseiller ou à la main : autant le savoir avant.
            let muets = fiche.objectifs.filter(\.indices.isEmpty).count
            if muets > 0 { texte += muets == 1 ? " · 1 objectif sans indice" : " · \(muets) objectifs sans indice" }
            return texte
        }
    }

    /// Range la fiche dans le dossier de l'appel qui vient de démarrer avec elle.
    @discardableResult
    public static func ranger(_ url: URL, dans dossier: URL) -> Bool {
        let cible = dossier.appendingPathComponent(rangee)
        guard !FileManager.default.fileExists(atPath: cible.path) else { return false }
        return (try? FileManager.default.moveItem(at: url, to: cible)) != nil
    }
}
