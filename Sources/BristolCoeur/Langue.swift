import Foundation
import NaturalLanguage

/// Reconnaît une phrase qui n'est pas dans la langue de l'appel.
///
/// Appel du 28/12 : après la fin, une chanson en anglais a été transcrite comme une phrase d'Antonin. Le transcripteur
/// est réglé sur le français ; ce qu'il rend dans une autre langue vient d'une musique, d'une vidéo ou d'un bruit.
public enum Langue {
    /// Vrai si la phrase est nettement dans une autre langue que le français. Une phrase courte, ou qui mêle quelques
    /// mots anglais à du français (« on fait un call lundi »), ne l'est pas : dans le doute, on garde.
    public static func etrangere(_ texte: String) -> Bool {
        guard Lexique.mots(texte).count >= 4 else { return false }
        let lecteur = NLLanguageRecognizer()
        lecteur.processString(texte)
        let avis = lecteur.languageHypotheses(withMaximum: 3)
        guard let (langue, confiance) = avis.max(by: { $0.value < $1.value }), langue != .french else { return false }
        return confiance >= 0.85 && (avis[.french] ?? 0) < 0.05
    }
}
