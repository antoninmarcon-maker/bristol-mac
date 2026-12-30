import AppKit
import Carbon.HIToolbox

/// Les raccourcis clavier qui marchent pendant que l'app de visio est devant.
///
/// Ils passent par les raccourcis globaux du système (Carbon), qui ne demandent aucune autorisation :
/// l'app ne lit pas le clavier, elle reçoit seulement ces combinaisons-là.
final class Raccourcis {
    struct Touche {
        var code: Int
        var nom: String
    }

    private static var actions: [UInt32: () -> Void] = [:]
    private var references: [EventHotKeyRef?] = []
    private var gestionnaire: EventHandlerRef?
    /// Les combinaisons que le système a refusées (déjà prises par une autre app).
    private(set) var refusees: [String] = []

    /// Contrôle + Option : rarement pris, et faisable d'une main.
    static let modificateurs = UInt32(controlKey | optionKey)
    static let prefixe = "⌃⌥"

    func installer() {
        guard gestionnaire == nil else { return }
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, evenement, _ in
                var id = EventHotKeyID()
                let statut = GetEventParameter(
                    evenement, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                    MemoryLayout<EventHotKeyID>.size, nil, &id)
                if statut == noErr {
                    let numero = id.id
                    DispatchQueue.main.async { Raccourcis.actions[numero]?() }
                }
                return noErr
            }, 1, &type, nil, &gestionnaire)
    }

    func ajouter(_ touche: Touche, _ action: @escaping () -> Void) {
        let numero = UInt32(Self.actions.count + 1)
        var reference: EventHotKeyRef?
        // « APRT » : la signature de nos raccourcis.
        let id = EventHotKeyID(signature: OSType(0x4150_5254), id: numero)
        let statut = RegisterEventHotKey(UInt32(touche.code), Self.modificateurs, id, GetApplicationEventTarget(), 0, &reference)
        guard statut == noErr else {
            refusees.append(Self.prefixe + touche.nom)
            return
        }
        Self.actions[numero] = action
        references.append(reference)
    }

    func retirer() {
        for reference in references { if let reference { UnregisterEventHotKey(reference) } }
        references = []
        Self.actions = [:]
    }

    static let espace = Touche(code: kVK_Space, nom: "Espace")
    static let p = Touche(code: kVK_ANSI_P, nom: "P")
    static let n = Touche(code: kVK_ANSI_N, nom: "N")
    static let t = Touche(code: kVK_ANSI_T, nom: "T")
    static let f = Touche(code: kVK_ANSI_F, nom: "F")
    static let s = Touche(code: kVK_ANSI_S, nom: "S")
    static let c = Touche(code: kVK_ANSI_C, nom: "C")
    static let chiffres = [
        Touche(code: kVK_ANSI_1, nom: "1"), Touche(code: kVK_ANSI_2, nom: "2"), Touche(code: kVK_ANSI_3, nom: "3"),
    ]
}
