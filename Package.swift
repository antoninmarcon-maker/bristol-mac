// swift-tools-version: 6.0
import PackageDescription

// Du plus pur au plus dépendant du Mac :
//   BristolCoeur   : toute la logique, sans écran ni micro. C'est lui que les tests couvrent.
//   BristolAudio   : le son lu dans des fichiers (banc audio). Aucune autorisation nécessaire.
//   BristolDirect  : le son en direct (micro, son du Mac, transcription d'Apple). Dépend des autorisations de macOS.
//   bristol-banc   : le banc d'essai simulé.        bristol-audio : le banc sur du vrai son.
//   bristol   : l'application (encoche, régie) et ses commandes.
//
// Trois interrupteurs, par variable d'environnement :
//   BRISTOL_COEUR_SEUL=1   ne déclare que le cœur, ses tests et le banc simulé ;
//   BRISTOL_ESSAIS=1       ajoute bristol-essais, les mêmes tests lancés sans le module Testing (voir tester.sh) ;
//   BRISTOL_SANS_DIRECT=1  compile l'app sans l'écoute en direct.
let coeurSeul = Context.environment["BRISTOL_COEUR_SEUL"] == "1"
let avecEssais = Context.environment["BRISTOL_ESSAIS"] == "1"
let sansDirect = Context.environment["BRISTOL_SANS_DIRECT"] == "1"
let v5: [SwiftSetting] = [.swiftLanguageMode(.v5)]

var cibles: [Target] = [
    .target(name: "BristolCoeur", swiftSettings: v5),
    .executableTarget(name: "bristol-banc", dependencies: ["BristolCoeur"], path: "Sources/BristolBanc", swiftSettings: v5),
    .testTarget(name: "BristolCoeurTests", dependencies: ["BristolCoeur"], swiftSettings: v5),
]

if avecEssais {
    // Essais/genere est fabriqué par outils/essais.py à partir de Tests/BristolCoeurTests.
    cibles.append(.executableTarget(name: "bristol-essais", dependencies: ["BristolCoeur"], path: "Essais", swiftSettings: v5))
}

if !coeurSeul {
    cibles.append(.target(name: "BristolAudio", dependencies: ["BristolCoeur"], swiftSettings: v5))
    cibles.append(.executableTarget(name: "bristol-audio", dependencies: ["BristolCoeur", "BristolAudio"], path: "Sources/BristolBancAudio", swiftSettings: v5))

    var dependances: [Target.Dependency] = ["BristolCoeur", "BristolAudio"]
    var reglagesApp = v5
    if !sansDirect {
        cibles.append(.target(name: "BristolDirect", dependencies: ["BristolCoeur"], swiftSettings: v5))
        dependances.append("BristolDirect")
        reglagesApp.append(.define("AVEC_DIRECT"))
    }
    cibles.append(.executableTarget(name: "bristol", dependencies: dependances, path: "Sources/BristolApp", swiftSettings: reglagesApp))
}

let package = Package(name: "bristol", platforms: [.macOS("26.0")], targets: cibles)
