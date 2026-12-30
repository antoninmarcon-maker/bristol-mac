import Foundation
import Testing

@testable import BristolCoeur

func fiche(_ objectifs: [Objectif] = [], duree: Double = 0, type: TypeAppel = .prospect) -> Preparation {
    Preparation(titre: "Essai", interlocuteur: "Personne", type: type, dureePrevue: duree, objectifs: objectifs)
}

func toi(_ debut: Double, _ fin: Double, _ texte: String) -> Parole { Parole(voix: .toi, debut: debut, fin: fin, texte: texte) }
func eux(_ debut: Double, _ fin: Double, _ texte: String) -> Parole { Parole(voix: .eux, debut: debut, fin: fin, texte: texte) }

let budget = Objectif(id: "budget", texte: "Budget", rappel: "son budget", indices: ["prévu autour de"], voix: .eux)

/// Une séance où l'annonce de la transcription est déjà faite, pour tester une règle à la fois.
func seance(_ preparation: Preparation = fiche(), conseiller: Bool = false, reglages: Reglages = Reglages()) -> Seance {
    var s = Seance(preparation, reglages: reglages, conseillerPresent: conseiller)
    _ = s.recevoir(.commande(.annonceFaite), a: 0)
    return s
}

func demandes(_ effets: [Effet]) -> [DemandeConseil] {
    effets.compactMap { if case .demanderConseil(let d) = $0 { return d } else { return nil } }
}

func montrees(_ effets: [Effet]) -> [NoteAffichee] {
    effets.compactMap { if case .montrer(let n) = $0 { return n } else { return nil } }
}

func journal(_ effets: [Effet]) -> [String] {
    effets.compactMap { if case .journal(let t) = $0 { return t } else { return nil } }
}

extension Seance {
    /// Avance par tics d'un dixième de seconde jusqu'à `fin`.
    @discardableResult
    mutating func avancer(jusqua fin: Double) -> [Effet] {
        var effets: [Effet] = []
        var x = t
        while x < fin - 1e-9 {
            x = min(fin, ((x + 0.1) * 10).rounded() / 10)
            effets += recevoir(.tic, a: x)
        }
        return effets
    }

    /// Une phrase comme les capteurs la livrent : la voix démarre, s'arrête, puis le texte arrive.
    @discardableResult
    mutating func dire(_ p: Parole) -> [Effet] {
        var effets = avancer(jusqua: p.debut)
        effets += recevoir(.activite(p.voix, parle: true), a: p.debut)
        effets += avancer(jusqua: p.fin)
        effets += recevoir(.activite(p.voix, parle: false), a: p.fin)
        effets += recevoir(.parole(p), a: p.fin)
        return effets
    }

    var textes: [String] { notes.historique.map(\.texte) }

    func montree(_ morceau: String) -> NoteAffichee? { notes.historique.first { $0.texte.contains(morceau) } }
}

/// La racine du projet, pour lire les scénarios.
let racine = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

func dossierTemporaire() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("bristol-tests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

func lire(_ url: URL) -> String { (try? String(contentsOf: url, encoding: .utf8)) ?? "" }
