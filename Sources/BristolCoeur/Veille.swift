import Foundation

/// Une écoute oubliée ou lancée par erreur : personne en face, mais Bristol écoute et garde le son.
///
/// Le 28/12/2026, deux écoutes lancées par erreur sont restées ouvertes, dont une pendant une conversation
/// personnelle : Antonin parlait, personne ne répondait dans le Mac. C'est donc la voix d'en face qui compte. Sans
/// aucune phrase d'en face pendant cinq minutes, Bristol le dit dans l'encoche ; deux minutes plus tard il termine
/// l'appel lui-même. Une phrase d'en face remet tout à zéro ; un clic sur la question dit « je continue ».
public enum Veille {
    /// Secondes sans aucune phrase avant de poser la question.
    public static let avantLaQuestion = 300.0
    /// Secondes laissées pour répondre (en parlant) avant que l'appel soit terminé.
    public static let delaiDeReponse = 120.0
    public static let question = "Personne en face : j'arrête dans 2 min. Clic pour continuer."
    /// Après « je continue », Bristol ne redemande pas avant ce délai.
    public static let repit = 900.0

    public enum Avis: Equatable, Sendable {
        case rien
        /// Poser la question dans l'encoche.
        case demander
        /// Terminer l'appel.
        case arreter
    }

    /// - Parameters:
    ///   - silence: secondes écoulées depuis la dernière phrase d'en face (ou depuis le début de l'appel), pauses déduites.
    ///   - enPause: Antonin a mis l'écoute en pause : rien n'est écouté ni gardé, on ne compte pas.
    ///   - demande: la question a déjà été posée pour ce silence.
    public static func avis(silence: Double, enPause: Bool, demande: Bool) -> Avis {
        if enPause { return .rien }
        if silence >= avantLaQuestion + delaiDeReponse { return demande ? .arreter : .demander }
        if silence >= avantLaQuestion { return demande ? .rien : .demander }
        return .rien
    }
}
