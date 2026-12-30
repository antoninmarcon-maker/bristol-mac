import Foundation
import BristolAudio
import BristolCoeur

// Le banc audio : l'appel fictif rejoué à partir de vrai son (voix de synthèse du Mac, transcription whisper).
//
//   bristol-audio sorties/voix scenarios/appel-fictif.json            appel au casque
//   bristol-audio sorties/voix scenarios/appel-fictif.json --echo     le micro entend aussi le haut-parleur
//   … --latence 1.5    temps de calcul de la transcription après chaque énoncé (1,2 s par défaut)
//   … --journal        ajoute le journal du moteur
//
// Les pistes viennent de outils/voix.py, les transcriptions de outils/whisper.sh.
// Code de sortie : 0 si tout tient, 1 sinon, 2 s'il manque un fichier.
let arguments = Array(CommandLine.arguments.dropFirst())
let chemins = arguments.filter { !$0.hasPrefix("--") && Double($0) == nil }
guard chemins.count >= 2 else {
    print("Usage : bristol-audio <dossier des pistes> <scenario.json> [--echo] [--latence 1.2] [--journal]")
    exit(2)
}
func valeur(_ nom: String, defaut: Double) -> Double {
    guard let i = arguments.firstIndex(of: nom), i + 1 < arguments.count, let v = Double(arguments[i + 1]) else { return defaut }
    return v
}
let dossier = URL(fileURLWithPath: chemins[0], isDirectory: true)
let echo = arguments.contains("--echo")
let latence = valeur("--latence", defaut: 1.2)
let pisteToi = echo ? "toi-echo" : "toi"

do {
    var scenario = try Scenario(fichier: URL(fileURLWithPath: chemins[1]))
    let verite = try BancAudio.Verite(fichier: dossier.appendingPathComponent("verite.json"))
    let toi = try FichierWAV.lire(dossier.appendingPathComponent("\(pisteToi).wav"))
    let eux = try FichierWAV.lire(dossier.appendingPathComponent("eux.wav"))
    let fragments = try SortieWhisper.lire(dossier.appendingPathComponent("\(pisteToi).json"), voix: .toi)
        + SortieWhisper.lire(dossier.appendingPathComponent("eux.json"), voix: .eux)

    // Les voix de synthèse parlent plus vite que l'appel écrit : la durée prévue suit la durée réelle du son.
    let finDesPhrases = verite.paroles.map(\.fin).max() ?? verite.duree
    scenario.preparation.dureePrevue = (finDesPhrases - 3).rounded(.down)

    let resultat = BancAudio.chronologie(toi: toi, eux: eux, fragments: fragments, latence: latence, gardeEcho: echo)
    let paroles = resultat.evenements.compactMap { h -> Parole? in if case .parole(let p) = h.e { return p } else { return nil } }
    let qualite = BancAudio.Qualite(verite: verite.paroles, enonces: resultat.enonces, paroles: paroles)

    print("Pistes : \(pisteToi).wav et eux.wav, \(Texte.duree(verite.duree)), \(verite.repliques.count) phrases. Transcription simulée à \(latence) s après chaque énoncé.")
    print("")
    print(qualite.texte)
    print("Morceaux inventés par la transcription et jetés : \(resultat.inventions). Échos du haut-parleur jetés : \(resultat.echos).")
    print("")

    // Les mesures de voix : la piste du micro seulement, et rien de celle de l'autre.
    let voix = BancAudio.VoixDAntonin(micro: toi, eux: eux, verite: verite.paroles, enonces: resultat.enonces)
    print(voix.texte)
    print("")

    let trace = Rejeu.jouer(scenario, chronologie: resultat.evenements, verite: verite.paroles, duree: verite.duree)
    let verdict = Verdict(trace, scenario, audio: true)
    print(verdict.texte)
    if arguments.contains("--journal") {
        print("\n--- journal")
        for ligne in trace.seance.journal { print("\(Texte.duree(ligne.t))  \(ligne.texte)") }
    }
    let detectionOK = qualite.manquees == 0
    print("")
    let tient = verdict.reussi && detectionOK && voix.reussi
    print(tient ? "Banc audio : tout tient." : "Banc audio : il y a des échecs.")
    exit(tient ? 0 : 1)
} catch {
    print("Banc audio impossible : \((error as? LocalizedError)?.errorDescription ?? "\(error)")")
    exit(2)
}
