import Foundation

/// Les trois objectifs de l'appel et ce qui prouve qu'ils sont atteints.
///
/// Un rappel répété ne suffit pas (appel du 24 décembre : onze notes sur la suite du process, question jamais posée).
/// Ici l'objectif reste sous les yeux, se coche avec la phrase qui le prouve, et revient avant la fin s'il manque.
public struct SuiviObjectifs: Sendable {
    public enum Origine: String, Codable, Sendable { case indices, conseiller, main, relecture }
    /// Ce qui tient lieu de preuve quand un objectif est coché après l'appel sans phrase à l'appui.
    public static let apresCoup = "coché après l'appel"

    public struct Preuve: Codable, Sendable, Equatable {
        public var texte: String
        public var a: Double
        public var par: Origine
    }

    public let objectifs: [Objectif]
    public private(set) var preuves: [String: Preuve] = [:]
    /// Les objectifs qu'Antonin a décochés lui-même : ni les indices ni le conseiller ne les recochent à sa place.
    public private(set) var decoches: Set<String> = []
    /// Les preuves qu'Antonin a retirées en décochant, avec l'instant du retrait. Elles ne sont jamais jetées :
    /// le bilan les cite, et un clic de travers se rattrape.
    public private(set) var retraits: [String: Retrait] = [:]
    /// Recoché dans ce délai, un objectif retrouve la phrase qui le prouvait : c'était un clic de travers.
    /// Au-delà, c'est Antonin qui l'affirme, et la phrase qu'il avait écartée ne redevient pas une preuve.
    public static let repentir = 10.0

    public struct Retrait: Sendable, Equatable {
        public var preuve: Preuve
        public var a: Double
    }

    public init(_ objectifs: [Objectif]) { self.objectifs = objectifs }

    public var atteints: Set<String> { Set(preuves.keys) }
    public var manquants: [Objectif] { objectifs.filter { preuves[$0.id] == nil } }

    /// Cherche les indices de chaque objectif dans une phrase. Renvoie les objectifs qui viennent d'être atteints.
    public mutating func entendre(_ p: Parole) -> [Objectif] {
        var nouveaux: [Objectif] = []
        for o in objectifs where preuves[o.id] == nil && !decoches.contains(o.id) && (o.voix == nil || o.voix == p.voix) {
            guard Texte.contient(p.texte, o.indices) != nil else { continue }
            preuves[o.id] = Preuve(texte: p.texte, a: p.debut, par: .indices)
            nouveaux.append(o)
        }
        return nouveaux
    }

    /// Prend les constats du conseiller. Un constat sans preuve, ou sur un objectif inconnu, est ignoré.
    public mutating func constater(_ constats: [Constat], a t: Double) -> [Objectif] {
        var nouveaux: [Objectif] = []
        for c in constats {
            let preuve = c.preuve.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !preuve.isEmpty, preuves[c.id] == nil, !decoches.contains(c.id),
                let o = objectifs.first(where: { $0.id == c.id })
            else { continue }
            preuves[c.id] = Preuve(texte: Texte.couper(preuve, a: 200), a: t, par: .conseiller)
            nouveaux.append(o)
        }
        return nouveaux
    }

    /// Une correction faite après l'appel : la phrase retrouvée à la relecture, ou une coche sans phrase.
    /// Sans effet si l'objectif est déjà obtenu ou n'existe pas.
    @discardableResult
    public mutating func corriger(_ c: Correction, fin t: Double) -> Bool {
        guard objectifs.contains(where: { $0.id == c.id }), preuves[c.id] == nil else { return false }
        let phrase = c.preuve?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        decoches.remove(c.id)
        preuves[c.id] = Preuve(texte: phrase.isEmpty ? Self.apresCoup : Texte.couper(phrase, a: 200), a: c.a ?? t, par: .relecture)
        return true
    }

    /// Antonin coche ou décoche à la main. Renvoie le nouvel état, ou `nil` si l'objectif n'existe pas.
    public mutating func basculer(_ id: String, a t: Double) -> Bool? {
        guard objectifs.contains(where: { $0.id == id }) else { return nil }
        if let preuve = preuves[id] {
            // Une coche à la main n'apprend rien : on ne garde que ce qui a été entendu ou constaté.
            if preuve.par != .main { retraits[id] = Retrait(preuve: preuve, a: t) }
            preuves[id] = nil
            decoches.insert(id)
            return false
        }
        decoches.remove(id)
        if let retrait = retraits[id], t - retrait.a <= Self.repentir {
            retraits[id] = nil
            preuves[id] = retrait.preuve
        } else {
            preuves[id] = Preuve(texte: "coché à la main", a: t, par: .main)
        }
        return true
    }

    /// « budget, date de démarrage » : ce qu'il reste à demander, dans la limite d'une note.
    public func rappel(limite: Int) -> String {
        var texte = ""
        for o in manquants {
            let suite = texte.isEmpty ? o.rappel : texte + ", " + o.rappel
            if suite.count > limite { break }
            texte = suite
        }
        if texte.isEmpty, let premier = manquants.first { texte = Texte.couper(premier.rappel, a: limite) }
        return texte
    }
}
