import Foundation

// Un tout petit lanceur d'essais, pour les Mac où `swift test` ne trouve pas le module Testing
// (outils en ligne de commande sans Xcode). Les tests eux-mêmes restent écrits pour Swift Testing,
// dans Tests/BristolCoeurTests : `outils/essais.py` les recopie ici en remplaçant les macros par ces fonctions.

final class Registre: @unchecked Sendable {
    private let verrou = NSLock()
    private var _echecs: [String] = []

    func echec(_ message: String, _ fichier: StaticString, _ ligne: UInt) {
        verrou.lock(); defer { verrou.unlock() }
        _echecs.append("    \(fichier):\(ligne)" + (message.isEmpty ? "" : " · \(message)"))
    }

    /// Un échec sans ligne précise : une erreur qui a traversé tout un essai.
    func echec(_ message: String, dans lieu: String) {
        verrou.lock(); defer { verrou.unlock() }
        _echecs.append("    \(lieu) · \(message)")
    }

    var echecs: [String] {
        verrou.lock(); defer { verrou.unlock() }
        return _echecs
    }
}

let registre = Registre()

struct EchecEssai: Error, CustomStringConvertible {
    var description: String
}

enum Issue {
    static func record(_ message: String, fichier: StaticString = #fileID, ligne: UInt = #line) {
        registre.echec(message, fichier, ligne)
    }
}

func verifier(
    _ condition: @autoclosure () throws -> Bool, _ message: @autoclosure () -> String = "",
    fichier: StaticString = #fileID, ligne: UInt = #line
) {
    do {
        if try !condition() { registre.echec(message(), fichier, ligne) }
    } catch {
        registre.echec("erreur inattendue : \(error)", fichier, ligne)
    }
}

func exiger<T>(_ valeur: T?, fichier: StaticString = #fileID, ligne: UInt = #line) throws -> T {
    guard let valeur else {
        registre.echec("valeur absente", fichier, ligne)
        throw EchecEssai(description: "valeur absente")
    }
    return valeur
}

func verifierErreur<E: Error>(_ type: E.Type, fichier: StaticString = #fileID, ligne: UInt = #line, _ corps: () throws -> Void) {
    do {
        try corps()
        registre.echec("aucune erreur, on attendait \(type)", fichier, ligne)
    } catch {
        if !(error is E) { registre.echec("erreur d'un autre type : \(error)", fichier, ligne) }
    }
}

func verifierErreur<E: Error & Equatable>(_ attendue: E, fichier: StaticString = #fileID, ligne: UInt = #line, _ corps: () throws -> Void) {
    do {
        try corps()
        registre.echec("aucune erreur, on attendait \(attendue)", fichier, ligne)
    } catch {
        if (error as? E) != attendue { registre.echec("autre erreur : \(error)", fichier, ligne) }
    }
}

func verifierErreurAsync<E: Error>(
    _ type: E.Type, fichier: StaticString = #fileID, ligne: UInt = #line, _ corps: () async throws -> Void
) async {
    do {
        try await corps()
        registre.echec("aucune erreur, on attendait \(type)", fichier, ligne)
    } catch {
        if !(error is E) { registre.echec("erreur d'un autre type : \(error)", fichier, ligne) }
    }
}

func verifierErreurAsync<E: Error & Equatable>(
    _ attendue: E, fichier: StaticString = #fileID, ligne: UInt = #line, _ corps: () async throws -> Void
) async {
    do {
        try await corps()
        registre.echec("aucune erreur, on attendait \(attendue)", fichier, ligne)
    } catch {
        if (error as? E) != attendue { registre.echec("autre erreur : \(error)", fichier, ligne) }
    }
}

@MainActor
enum Essais {
    static var total = 0
    static var rates: [String] = []
    static var filtre: String?

    static func essai(_ suite: String, _ nom: String, _ corps: @MainActor () async throws -> Void) async {
        let complet = "\(suite).\(nom)"
        if let filtre, !complet.contains(filtre) { return }
        total += 1
        let avant = registre.echecs.count
        do {
            try await corps()
        } catch {
            if !(error is EchecEssai) { registre.echec("erreur inattendue : \(error)", dans: suite) }
        }
        let nouveaux = registre.echecs.dropFirst(avant)
        if nouveaux.isEmpty {
            print("ok    \(complet)")
        } else {
            rates.append(complet)
            print("RATÉ  \(complet)")
            for ligne in nouveaux { print(ligne) }
        }
    }

    static func conclure() -> Int32 {
        print("")
        if total == 0 {
            print("Aucun essai ne porte ce nom : rien n'a été lancé.")
            return 1
        }
        if rates.isEmpty {
            print("\(total) essais, tous réussis.")
            return 0
        }
        print("\(total) essais, \(rates.count) raté(s) : \(rates.joined(separator: ", "))")
        return 1
    }
}
