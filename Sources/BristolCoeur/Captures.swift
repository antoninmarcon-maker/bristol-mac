import Foundation

/// Les captures d'écran d'un appel : quand en prendre une, de quelle fenêtre, et lesquelles garder.
///
/// Décision d'Antonin du 28/12/2026 (« tu dois enregistrer l'écran quand c'est important »). L'app capture
/// elle-même, sur le Mac ; rien ne part au serveur. Elle ne photographie jamais l'écran entier : seulement la
/// fenêtre de la visio, pour ne jamais prendre une boîte mail, une conversation privée ou un dossier de patient.
public enum Captures {
    public static let fichier = "captures.json"
    /// Secondes au moins entre deux captures automatiques : une diapo qui s'anime n'en donne pas dix.
    public static let ecartMin = 20.0
    /// Part de l'image qui doit avoir changé pour parler d'un « changement net » (nouvelle diapo, partage d'écran).
    public static let seuilDeChangement = 0.18
    /// En dessous, deux captures sont la même image : la seconde est retirée au tri.
    public static let seuilDeDoublon = 0.03

    /// Pourquoi une capture a été prise.
    public enum Raison: String, Codable, Sendable, Equatable {
        /// Ce qui est affiché dans la fenêtre de la visio a nettement changé.
        case changement
        /// Une phrase désigne l'écran : « comme vous voyez », « je vous partage mon écran ».
        case phrase
        /// Un chiffre ou un objectif vient d'être relevé.
        case releve
        /// Antonin l'a demandée (« Claude, capture », raccourci, touche).
        case demande

        public var texte: String {
            switch self {
            case .changement: return "l'écran a changé"
            case .phrase: return "une phrase désigne l'écran"
            case .releve: return "un chiffre ou un objectif relevé"
            case .demande: return "demandée"
            }
        }
    }

    /// Une capture gardée : l'instant, la raison, le fichier. Rien d'autre.
    public struct Capture: Codable, Sendable, Equatable, Identifiable {
        public var t: Double
        public var raison: Raison
        public var fichier: String
        public var id: String { fichier }

        public init(t: Double, raison: Raison, fichier: String) {
            self.t = t
            self.raison = raison
            self.fichier = fichier
        }
    }

    /// Vrai si les captures sont permises pour cet appel : jamais en entretien, jamais réglage éteint.
    public static func permises(type: TypeAppel, reglage: Bool = true) -> Bool { reglage && type != .entretien }

    /// Le nom du fichier d'une capture prise à `t` : « ecran-0214.png » pour 2 min 14 s.
    public static func nom(a t: Double) -> String {
        let s = max(0, Int(t.rounded()))
        return s >= 3600 ? String(format: "ecran-%d%02d%02d.png", s / 3600, s % 3600 / 60, s % 60) : String(format: "ecran-%02d%02d.png", s / 60, s % 60)
    }

    static func plie(_ texte: String) -> String {
        " " + texte.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr"))
            .replacingOccurrences(of: "'", with: " ").replacingOccurrences(of: "’", with: " ")
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ") + " "
    }

    static let designe = [
        "comme vous voyez", "comme tu vois", "comme vous pouvez le voir", "comme tu peux le voir", "vous voyez ici", "tu vois ici",
        "je vous partage", "je te partage", "je partage mon ecran", "je vous montre", "je te montre", "regardez", "regarde ici",
        "a l ecran", "sur l ecran", "sur cette diapo", "sur ce slide", "sur ce tableau", "voici le tableau", "voici la grille",
    ]
    static let demandes = ["claude capture", "claude une capture", "claude prends une capture", "bristol capture", "capture d ecran"]

    /// Ce qu'une phrase déclenche : une demande d'Antonin, ou rien.
    /// La demande ne compte que dans la bouche d'Antonin.
    public static func declencheur(_ phrase: String, voix: Voix) -> Raison? {
        let p = plie(phrase)
        // Décision d'Antonin du 28/12/2026 (« capture si utile ») : une phrase qui désigne l'écran ne déclenche plus
        // rien. Restent le partage d'écran qui démarre ou change nettement, et la demande explicite.
        if voix == .toi, demandes.contains(where: { p.contains(" " + $0 + " ") }) { return .demande }
        return nil
    }

    /// Vrai s'il faut prendre cette capture maintenant. Une demande passe toujours ; les autres respectent l'écart.
    public static func aPrendre(_ raison: Raison, a t: Double, derniere: Double?) -> Bool {
        if raison == .demande { return true }
        guard let derniere else { return true }
        return t - derniere >= ecartMin
    }

    /// La part de deux vignettes qui diffère, de 0 à 1 (niveaux de gris, même taille). Tailles différentes : 1.
    public static func difference(_ a: [UInt8], _ b: [UInt8]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return 1 }
        var change = 0
        for i in a.indices where abs(Int(a[i]) - Int(b[i])) > 24 { change += 1 }
        return Double(change) / Double(a.count)
    }

    // MARK: Quelle fenêtre

    /// Les apps de visio : leur fenêtre se photographie telle quelle.
    static let visios = ["zoom.us", "us.zoom.xos", "com.microsoft.teams", "com.microsoft.teams2", "com.apple.FaceTime", "com.cisco.webexmeetingsapp", "Cisco-Systems.Spark", "com.tinyspeck.slackmacgap", "com.hnc.Discord", "app.whereby.Whereby"]
    /// Les navigateurs : seule une fenêtre dont le titre dit que c'est une visio est photographiée.
    static let navigateurs = ["com.apple.Safari", "com.google.Chrome", "company.thebrowser.Browser", "org.mozilla.firefox", "com.microsoft.edgemac", "com.brave.Browser", "com.aside.browser"]
    static let titresDeVisio = ["meet", "google meet", "zoom", "teams", "whereby", "jitsi", "visio", "livestorm", "webex", "doctolib"]
    /// Jamais photographiées, quel que soit le titre : messageries, mails, mots de passe.
    static let interdites = ["com.apple.mail", "com.apple.MobileSMS", "com.apple.iChat", "net.whatsapp.WhatsApp", "ru.keepcoder.Telegram", "org.whispersystems.signal-desktop", "com.1password.1password", "com.apple.keychainaccess", "com.apple.Passwords", "com.readdle.smartemail-Mac", "com.microsoft.Outlook"]
    static let titresInterdits = ["gmail", "boite de reception", "inbox", "outlook", "messagerie", "whatsapp", "messenger", "mot de passe", "password", "patient", "ordonnance", "dossier medical"]

    /// Une fenêtre à l'écran, telle que macOS la décrit.
    public struct Fenetre: Sendable, Equatable {
        public var id: UInt32
        public var app: String
        public var titre: String
        public var surface: Double

        public init(id: UInt32, app: String, titre: String, surface: Double) {
            self.id = id
            self.app = app
            self.titre = titre
            self.surface = surface
        }
    }

    /// Vrai si cette fenêtre peut être photographiée : une app de visio, ou un navigateur dont le titre dit que c'est
    /// une visio ; jamais une messagerie, un mail, ni un titre qui parle de patient ou de mot de passe.
    public static func photographiable(_ f: Fenetre) -> Bool {
        if interdites.contains(where: { $0.caseInsensitiveCompare(f.app) == .orderedSame }) { return false }
        let titre = plie(f.titre)
        if titresInterdits.contains(where: { titre.contains(" " + $0 + " ") }) { return false }
        if visios.contains(where: { $0.caseInsensitiveCompare(f.app) == .orderedSame }) { return true }
        guard navigateurs.contains(where: { $0.caseInsensitiveCompare(f.app) == .orderedSame }) else { return false }
        return titresDeVisio.contains { titre.contains(" " + $0 + " ") }
    }

    /// La fenêtre à photographier : la plus grande de celles qui le peuvent. `nil` : on ne photographie rien.
    public static func fenetreDeVisio(_ fenetres: [Fenetre]) -> Fenetre? {
        fenetres.filter { photographiable($0) && $0.surface >= 200 * 150 }.max { $0.surface < $1.surface }
    }

    // MARK: Le tri de fin

    /// Retire les doublons : une capture identique à celle gardée juste avant (d'après leurs vignettes) part, sauf
    /// si Antonin l'avait demandée. Renvoie ce qui reste et les fichiers à supprimer.
    public static func trier(_ captures: [Capture], vignettes: [String: [UInt8]]) -> (gardees: [Capture], retirees: [String]) {
        var gardees: [Capture] = []
        var retirees: [String] = []
        for capture in captures.sorted(by: { $0.t < $1.t }) {
            if capture.raison != .demande, let avant = gardees.last, let a = vignettes[avant.fichier], let b = vignettes[capture.fichier],
               difference(a, b) < seuilDeDoublon {
                retirees.append(capture.fichier)
            } else {
                gardees.append(capture)
            }
        }
        return (gardees, retirees)
    }
}
