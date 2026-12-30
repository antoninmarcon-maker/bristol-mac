import Foundation
import Testing

@testable import BristolCoeur

/// Aucun texte lu par Antonin ne nomme un état intérieur, même le sien. Voir l'en-tête de Trac.swift.
@Suite struct VocabulaireTests {
    /// Les mots interdits, sans accents. Un mot terminé par « * » accepte toutes ses fins.
    static let interdits = [
        "trac", "stress*", "nerveu*", "nervosite", "anxi*", "angoiss*", "panique*", "detendu*", "tendu", "tendue", "tension",
        "confiant*", "enerve*", "agace*",
    ]

    /// Le premier mot interdit d'un texte, s'il y en a un.
    static func interdit(_ texte: String, _ liste: [String] = interdits) -> String? {
        let mots = Set(Texte.simple(texte).components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty })
        return liste.first { i in i.hasSuffix("*") ? mots.contains { $0.hasPrefix(String(i.dropLast())) } : mots.contains(i) }
    }

    /// Les textes écrits entre guillemets dans un fichier Swift, sans les commentaires ni le code inséré par `\(…)`.
    static func textes(_ code: String) -> [String] {
        let c = Array(code)
        var sortie: [String] = []
        var i = 0
        func suit(_ s: String, _ k: Int) -> Bool { k + s.count <= c.count && String(c[k..<k + s.count]) == s }
        /// Lit une chaîne à partir de son guillemet ouvrant ; rend la place qui suit le guillemet fermant.
        func chaine(_ depart: Int) -> Int {
            let borne = suit("\"\"\"", depart) ? "\"\"\"" : "\""
            var k = depart + borne.count
            var texte = ""
            while k < c.count, !suit(borne, k) {
                if c[k] == "\\", k + 1 < c.count {
                    if c[k + 1] == "(" {
                        k += 2
                        var ouvertes = 1
                        while k < c.count, ouvertes > 0 {
                            if c[k] == "\"" { k = chaine(k); continue }
                            if c[k] == "(" { ouvertes += 1 } else if c[k] == ")" { ouvertes -= 1 }
                            k += 1
                        }
                        texte.append(" ")
                    } else {
                        k += 2
                    }
                    continue
                }
                texte.append(c[k])
                k += 1
            }
            sortie.append(texte)
            return k + borne.count
        }
        while i < c.count {
            if suit("//", i) {
                while i < c.count, c[i] != "\n" { i += 1 }
            } else if c[i] == "\"" {
                i = chaine(i)
            } else {
                i += 1
            }
        }
        return sortie
    }

    @Test func leLecteurDeTextesFaitSonTravail() {
        let code = #"let a = "Tu accélères." // trac"# + "\n" + #"print("ta voix : \(s.trac.nom("x")) ici")"#
        #expect(Self.textes(code) == ["Tu accélères.", "x", "ta voix :   ici"])
        #expect(Self.interdit("Ton trac monte") == "trac")
        #expect(Self.interdit("Tu es stressé") == "stress*")
        #expect(Self.interdit("Tu contractes, c'est attendu, entendu") == nil)
    }

    @Test func aucunTexteDuCodeNeNommeUnEtat() throws {
        let sources = racine.appendingPathComponent("Sources")
        let fichiers = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        #expect(fichiers.count > 20)
        for fichier in fichiers {
            // Les noms de cas servent au code : `case trac = "conseilsVoix"` est justement ce qu'Antonin lit.
            for texte in Self.textes(lire(fichier)) {
                #expect(Self.interdit(texte) == nil, "\(fichier.lastPathComponent) : « \(texte) »")
            }
        }
        for document in ["README.md", "MANUEL.md", "RECETTE.md"] {
            let texte = lire(racine.appendingPathComponent(document))
            #expect(!texte.isEmpty)
            #expect(Self.interdit(texte) == nil, "\(document) : \(Self.interdit(texte) ?? "")")
        }
    }

    @Test func aucunTexteProduitPendantUnAppelNeNommeUnEtat() throws {
        for nom in ["appel-fictif", "entretien-fictif"] {
            let scenario = try Scenario(fichier: racine.appendingPathComponent("scenarios/\(nom).json"))
            var vus: Set<String> = []
            let s = Rejeu.jouer(
                scenario, chronologie: scenario.chronologie, verite: scenario.paroles, duree: scenario.duree, pas: 1,
                observateur: { _, seance in
                    let d = Depliee(seance)
                    vus.formUnion([Affiche(EtatSeance(seance)).phrase, d.humeurTexte, d.toiTexte])
                }).seance
            let b = BilanChiffre(s)
            vus.formUnion(Carte(b, date: nil).lignes + b.lignes + s.journal.map(\.texte))
            vus.insert(Bilan.rediger(s, date: Date()))
            vus.insert(b.json().flatMap { String(data: $0, encoding: .utf8) } ?? "")
            for texte in vus { #expect(Self.interdit(texte, Self.interdits + ["emotion*"]) == nil, "\(nom) : « \(texte) »") }
        }
        let reglages = try #require(String(data: JSONEncoder().encode(Reglages()), encoding: .utf8))
        #expect(Self.interdit(reglages) == nil)
        #expect(!Texte.simple(reglages).contains("trac"))
    }

    @Test func lesConseilsDeVoixNeDisentQueDesFaits() {
        #expect(ConseilTrac.Genre.allCases.map(\.texte) == ["Tu accélères.", "Laisse un blanc.", "Ta voix monte."])
    }
}
