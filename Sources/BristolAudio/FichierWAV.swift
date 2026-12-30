import Foundation
import BristolCoeur

/// Du son en mémoire : une seule voie, des échantillons entre -1 et 1.
public struct SonPCM: Sendable, Equatable {
    public var echantillons: [Float]
    public var hz: Double

    public init(echantillons: [Float], hz: Double) {
        self.echantillons = echantillons
        self.hz = hz
    }

    public var duree: Double { hz > 0 ? Double(echantillons.count) / hz : 0 }

    /// Le morceau entre deux instants, en secondes.
    public func extrait(de debut: Double, a fin: Double) -> [Float] {
        let i = max(0, min(echantillons.count, Int(debut * hz)))
        let j = max(i, min(echantillons.count, Int(fin * hz)))
        return Array(echantillons[i..<j])
    }
}

/// Lit un fichier WAV non compressé (16 bits), celui que produisent `say` et les outils de conversion du Mac.
/// Sert au banc d'essai : aucun micro, aucune autorisation.
public enum FichierWAV {
    public enum Erreur: Error, LocalizedError, Equatable {
        case illisible(String)
        case formatNonGere(String)

        public var errorDescription: String? {
            switch self {
            case .illisible(let quoi): return "Fichier son illisible : \(quoi)."
            case .formatNonGere(let quoi): return "Format de son non géré : \(quoi). Il faut du WAV 16 bits non compressé."
            }
        }
    }

    public static func lire(_ url: URL) throws -> SonPCM {
        guard let data = try? Data(contentsOf: url) else { throw Erreur.illisible(url.lastPathComponent) }
        return try lire(data)
    }

    public static func lire(_ data: Data) throws -> SonPCM {
        let octets = [UInt8](data)
        func u16(_ i: Int) -> Int { Int(octets[i]) | Int(octets[i + 1]) << 8 }
        func u32(_ i: Int) -> Int { u16(i) | u16(i + 2) << 16 }
        func nom(_ i: Int) -> String { String(decoding: octets[i..<i + 4], as: UTF8.self) }

        guard octets.count >= 12, nom(0) == "RIFF", nom(8) == "WAVE" else { throw Erreur.illisible("ce n'est pas un fichier WAV") }
        var voies = 0
        var hz = 0
        var bits = 0
        var codage = 0
        var i = 12
        // Un WAV est une suite de blocs : on saute ceux qu'on ne connaît pas (« say » en ajoute un de remplissage).
        while i + 8 <= octets.count {
            let bloc = nom(i)
            let taille = u32(i + 4)
            let debut = i + 8
            if bloc == "fmt ", debut + 16 <= octets.count {
                codage = u16(debut)
                voies = u16(debut + 2)
                hz = u32(debut + 4)
                bits = u16(debut + 14)
            } else if bloc == "data" {
                guard codage == 1, bits == 16, voies >= 1, hz > 0 else {
                    throw Erreur.formatNonGere("codage \(codage), \(bits) bits, \(voies) voie(s)")
                }
                let fin = min(octets.count, debut + taille)
                let trames = (fin - debut) / (2 * voies)
                var echantillons = [Float](repeating: 0, count: trames)
                for t in 0..<trames {
                    var somme = 0
                    for v in 0..<voies {
                        let o = debut + (t * voies + v) * 2
                        somme += Int(Int16(bitPattern: UInt16(octets[o]) | UInt16(octets[o + 1]) << 8))
                    }
                    echantillons[t] = Float(somme) / Float(voies) / 32768
                }
                return SonPCM(echantillons: echantillons, hz: Double(hz))
            }
            i = debut + taille + (taille % 2)
        }
        throw Erreur.illisible("aucun son dans le fichier")
    }
}
