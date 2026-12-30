import Foundation
import BristolCoeur

/// Rejoue un appel écrit d'avance dans la vraie app : mêmes événements, même moteur, vraie horloge.
/// C'est ce qui permet de voir l'encoche vivre sans micro ni autorisation.
@MainActor
final class Demo {
    let scenario: Scenario
    let vitesse: Double
    private var file: ArraySlice<Horodate>
    private let depart = Date()

    init(scenario: Scenario, vitesse: Double) {
        self.scenario = scenario
        self.vitesse = min(max(vitesse, 0.25), 20)
        file = scenario.chronologie[...]
    }

    /// L'heure de l'appel rejoué, en secondes depuis son début.
    var horloge: Double { Date().timeIntervalSince(depart) * vitesse }

    /// Donne au pilote ce qui est arrivé à échéance. Renvoie faux quand l'appel est fini.
    func avancer(_ pilote: Pilote) -> Bool {
        let t = horloge
        while let h = file.first, h.t <= t {
            file.removeFirst()
            pilote.recevoir(h.e, a: h.t)
        }
        guard t < scenario.duree else {
            pilote.recevoir(.commande(.fin), a: scenario.duree)
            return false
        }
        return true
    }
}
