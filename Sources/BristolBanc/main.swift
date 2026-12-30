import Foundation
import BristolCoeur

// Le banc d'essai : rejoue un appel écrit à l'avance avec une horloge simulée et dit ce qui tient.
//
//   bristol-banc scenarios/appel-fictif.json            le verdict
//   bristol-banc scenarios/appel-fictif.json --bilan    le verdict, puis le bilan que l'app écrirait
//   bristol-banc scenarios/appel-fictif.json --journal  le verdict, puis le journal minute par minute
//   bristol-banc scenarios/appel-fictif.json --chiffre  le verdict, puis le bilan chiffré complet (bilan.json)
//   bristol-banc scenarios/appel-fictif.json --dossier <racine>   écrit aussi le dossier de l'appel, comme l'app le ferait
//
// Dans tous les cas, quelques lignes résument ce que l'app a compté : note de l'appel, humeur, tics, voix.
//
// Code de sortie : 0 si tout tient, 1 sinon, 2 si le scénario est illisible.
let arguments = Array(CommandLine.arguments.dropFirst())
guard let chemin = arguments.first(where: { !$0.hasPrefix("--") }) else {
    print("Usage : bristol-banc <scenario.json> [--bilan] [--journal] [--chiffre] [--dossier <racine>] [--sans-conseiller]")
    exit(2)
}
do {
    let scenario = try Scenario(fichier: URL(fileURLWithPath: chemin))
    let trace = Rejeu.jouer(scenario, conseiller: !arguments.contains("--sans-conseiller"))
    let verdict = Verdict(trace, scenario)
    print(verdict.texte)
    let chiffre = BilanChiffre(trace.seance)
    print("\n--- ce que l'app a compté")
    print("Note de l'appel : " + (chiffre.note.sur10.map { "\($0) sur 10" } ?? "pas de note"))
    for r in chiffre.note.raisons { print("  \(r.points > 0 ? "+" : r.points < 0 ? "−" : " ")\(abs(r.points)) \(r.texte)") }
    for r in chiffre.note.reserves { print("  · \(r)") }
    if let coupure = chiffre.humeur.coupure {
        print(coupure)
    } else {
        var dernier: PointHumeur.Etat?
        let etapes = chiffre.humeur.courbe.filter { point in defer { dernier = point.etat }; return point.etat != dernier }
        print("Humeur de l'échange : " + (etapes.isEmpty ? "rien de lu" : etapes.map { "\(Texte.duree($0.t)) \($0.etat.mot)" }.joined(separator: " → ")))
        for s in chiffre.humeur.signaux { print("  \(Texte.duree(s.t)) \(s.genre == .objection ? "objection" : "signe d'intérêt") · \(s.raison)") }
    }
    print("Tics d'Antonin : \(chiffre.tics.total)" + (chiffre.tics.parMinute.map { " (\(String(format: "%.1f", $0).replacingOccurrences(of: ".", with: ",")) par minute de parole)" } ?? "")
        + (chiffre.tics.detail.isEmpty ? "" : " · " + chiffre.tics.detail.map { "\($0.mot) × \($0.nombre)" }.joined(separator: ", ")))
    let part = chiffre.parole.partToi.map { "\(Int(($0 * 100).rounded())) % pour toi" } ?? "rien de transcrit"
    print("Part de parole : \(part) · plus long monologue : \(Texte.dureePrecise(chiffre.monologue.duree))")
    print("Voix d'Antonin : " + (chiffre.voix.conseils.isEmpty ? "aucun conseil" : chiffre.voix.conseils.map { "\(Texte.duree($0.depuis)) \($0.texte) (\($0.raison))" }.joined(separator: " ; ")))
    print("\n--- ce que la carte de fin d'appel dit")
    for ligne in Carte(chiffre, date: nil).lignes { print(ligne) }
    // Le dossier de l'appel, écrit sans l'app : c'est lui qu'`bristol carte <dossier>` relit.
    if let rang = arguments.firstIndex(of: "--dossier"), rang + 1 < arguments.count {
        let ecriture = try Magasin(racine: URL(fileURLWithPath: arguments[rang + 1], isDirectory: true)).ouvrir(scenario.preparation, date: Date())
        ecriture.terminer(trace.seance, redige: nil)
        print("\nDossier de l'appel écrit : \(ecriture.dossier.path)")
    }
    if arguments.contains("--chiffre") {
        print("\n--- bilan chiffré")
        print(chiffre.json().flatMap { String(data: $0, encoding: .utf8) } ?? "{}")
    }
    if arguments.contains("--journal") {
        print("\n--- journal")
        for ligne in trace.seance.journal { print("\(Texte.duree(ligne.t))  \(ligne.texte)") }
    }
    if arguments.contains("--bilan") {
        print("\n--- bilan")
        print(Bilan.rediger(trace.seance, date: Date()))
    }
    exit(verdict.reussi ? 0 : 1)
} catch {
    print("Scénario illisible : \(error.localizedDescription)")
    exit(2)
}
