import Foundation

/// À l'heure d'un rendez-vous préparé, l'app propose de le suivre : « Suivre cet appel ? ».
/// Elle ne démarre jamais seule : sans un clic ou un raccourci d'Antonin, rien n'est écouté.
public struct Proposition: Sendable, Equatable {
    /// L'heure prévue telle que la fiche l'écrit : un même rendez-vous n'est proposé qu'une fois.
    public var cle: String
    public var titre: String
    public var detail: String

    public static let question = "Suivre cet appel ?"
    /// La proposition arrive deux minutes avant l'heure, et reste un quart d'heure après.
    public static let avance = 120.0
    public static let retard = 900.0

    /// Antonin vient d'ouvrir l'app (Spotlight, au début de son appel) : la même question, sans attendre une heure
    /// de rendez-vous. Elle se retire seule au bout d'une minute.
    public static let dureeAuLancement = 60.0
    public static func auLancement(rang: Int) -> Proposition {
        Proposition(cle: "lancement-\(rang)", titre: question, detail: "Tu viens d'ouvrir Bristol · clic ou ⌃⌥S")
    }

    /// La proposition à montrer à cet instant, s'il y en a une.
    /// - Parameter ecartees: les rendez-vous déjà acceptés ou passés par Antonin.
    public static func pour(
        _ fiche: Preparation, maintenant: Date, ecartees: Set<String> = [], fuseau: TimeZone = .current
    ) -> Proposition? {
        guard let cle = fiche.debutPrevu, !ecartees.contains(cle), let prevu = ISO8601DateFormatter().date(from: cle) else {
            return nil
        }
        let ecart = maintenant.timeIntervalSince(prevu)
        guard ecart >= -avance, ecart <= retard else { return nil }
        var calendrier = Calendar(identifier: .gregorian)
        calendrier.timeZone = fuseau
        let h = calendrier.dateComponents([.hour, .minute], from: prevu)
        let heure = String(format: "%d h %02d", h.hour ?? 0, h.minute ?? 0)
        let titre = fiche.titre.trimmingCharacters(in: .whitespacesAndNewlines)
        let nom = titre.isEmpty || titre == "Appel" ? "Rendez-vous" : Texte.couper(titre, a: 44)
        return Proposition(cle: cle, titre: question, detail: "\(nom), \(heure) · clic ou ⌃⌥S")
    }
}
