import Foundation

/// Les deux interrupteurs du menu : l'humeur de l'échange et les conseils sur ta voix. Ils sont gardés avec les
/// préférences de l'app, pas dans le dossier des appels. Tant qu'on n'y a pas touché, `reglages.json` décide ;
/// dès qu'on en bascule un, c'est lui qui compte.
public struct Interrupteurs {
    public enum Cle: String, CaseIterable, Sendable {
        case humeur = "interrupteurHumeur"
        case conseilsVoix = "interrupteurConseilsVoix"

        /// Ce qu'écrit le menu.
        public var titre: String {
            switch self {
            case .humeur: return "Humeur de l'échange"
            case .conseilsVoix: return "Conseils sur ta voix"
            }
        }

        var reglage: WritableKeyPath<Reglages, Bool> {
            switch self {
            case .humeur: return \.humeur
            case .conseilsVoix: return \.trac
            }
        }
    }

    private let preferences: UserDefaults

    public init(_ preferences: UserDefaults = .standard) { self.preferences = preferences }

    /// Les réglages, une fois les interrupteurs pris en compte.
    public func appliquer(a reglages: Reglages) -> Reglages {
        var r = reglages
        for cle in Cle.allCases {
            if let choix = preferences.object(forKey: cle.rawValue) as? Bool { r[keyPath: cle.reglage] = choix }
        }
        return r
    }

    public func allume(_ cle: Cle, reglages: Reglages) -> Bool { appliquer(a: reglages)[keyPath: cle.reglage] }

    /// Bascule un interrupteur et rend son nouvel état.
    @discardableResult
    public func basculer(_ cle: Cle, reglages: Reglages) -> Bool {
        let nouveau = !allume(cle, reglages: reglages)
        preferences.set(nouveau, forKey: cle.rawValue)
        return nouveau
    }
}

extension Magasin {
    /// Où vont les appels : le dossier choisi (`--seances` ou BRISTOL_SEANCES) d'abord, puis celui du dépôt quand l'app
    /// tourne depuis lui, sinon `Documents/Bristol`, le dossier de l'app installée.
    public static func dossierDesAppels(choisi: String?, depot: URL?, maison: URL) -> URL {
        if let choisi, !choisi.isEmpty { return URL(fileURLWithPath: (choisi as NSString).expandingTildeInPath, isDirectory: true) }
        if let depot { return depot.appendingPathComponent("seances", isDirectory: true) }
        return maison.appendingPathComponent("Documents/Bristol", isDirectory: true)
    }
}
