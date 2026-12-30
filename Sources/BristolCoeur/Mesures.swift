import Foundation

/// Des faits comptés sur la transcription : qui a parlé combien, qui a posé des questions.
public struct Mesures: Sendable, Equatable {
    public var paroleToi = 0.0
    public var paroleEux = 0.0
    public var questionsToi = 0
    public var questionsEux = 0

    /// Compte sur la fenêtre `[de, a]`. Une phrase à cheval ne compte que pour sa part dans la fenêtre.
    public init(_ paroles: [Parole], de debut: Double = 0, a fin: Double = .infinity) {
        for p in paroles where p.debut < fin && p.fin > debut {
            let duree = max(0, min(p.fin, fin) - max(p.debut, debut))
            let question = Texte.estQuestion(p.texte) && p.fin <= fin
            switch p.voix {
            case .toi:
                paroleToi += duree
                if question { questionsToi += 1 }
            case .eux:
                paroleEux += duree
                if question { questionsEux += 1 }
            }
        }
    }

    /// Part du temps de parole prise par Antonin, de 0 à 1. `nil` tant que personne n'a parlé.
    public var partToi: Double? {
        let total = paroleToi + paroleEux
        return total > 0 ? paroleToi / total : nil
    }
}
