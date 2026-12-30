import Foundation

/// Le survol de la casquette : quand elle se déplie, quand elle se replie.
///
/// Comme le reste du moteur, il ne lit ni la souris ni l'heure : on lui dit où est le pointeur et à quel
/// instant, il répond si la casquette est ouverte. C'est ce qui permet de l'essayer sans écran.
///
/// Trois règles :
/// - elle s'ouvre quand le pointeur s'est posé dessus un court instant, pas quand il ne fait que passer
///   vers la barre des menus ;
/// - elle se referme un peu après son départ, pour qu'un écart de la main ne la ferme pas ;
/// - « Garder ouvert » la tient ouverte sans la souris, « Refermer » la replie tout de suite, et elle
///   attend alors que le pointeur soit parti avant de se rouvrir.
public struct Survol: Sendable, Equatable {
    /// Temps que le pointeur doit rester sur la casquette avant qu'elle s'ouvre, en secondes.
    public var delaiOuverture: Double
    /// Temps après lequel elle se referme une fois le pointeur parti.
    public var delaiFermeture: Double

    public private(set) var ouverte = false
    public private(set) var epinglee = false

    /// Depuis quand le pointeur est dessus, depuis quand il en est parti.
    private var arrive: Double?
    private var parti: Double?
    /// Refermée à la main alors que le pointeur est encore dessus : on attend son départ.
    private var congediee = false

    public init(delaiOuverture: Double = 0.15, delaiFermeture: Double = 0.4) {
        self.delaiOuverture = delaiOuverture
        self.delaiFermeture = delaiFermeture
    }

    /// Le pointeur est, ou n'est pas, sur la casquette à l'instant `t`. Renvoie vrai si elle vient de s'ouvrir ou de se fermer.
    @discardableResult
    public mutating func pointeur(sur: Bool, a t: Double) -> Bool {
        let avant = ouverte
        if sur {
            parti = nil
            guard !congediee else { return false }
            let depuis = arrive ?? t
            arrive = depuis
            if !ouverte, t - depuis >= delaiOuverture { ouverte = true }
        } else {
            arrive = nil
            congediee = false
            if ouverte, !epinglee {
                let depuis = parti ?? t
                parti = depuis
                if t - depuis >= delaiFermeture {
                    ouverte = false
                    parti = nil
                }
            } else {
                parti = nil
            }
        }
        return ouverte != avant
    }

    /// « Garder ouvert » : elle reste dépliée même quand la souris s'en va.
    public mutating func garder() {
        epinglee = true
        ouverte = true
        congediee = false
        parti = nil
    }

    /// « Refermer » : elle se replie tout de suite et ne se rouvre pas tant que le pointeur n'est pas reparti.
    public mutating func refermer() {
        epinglee = false
        ouverte = false
        congediee = true
        arrive = nil
        parti = nil
    }

    /// La casquette quitte l'écran : tout repart de zéro.
    public mutating func ranger() {
        self = Survol(delaiOuverture: delaiOuverture, delaiFermeture: delaiFermeture)
    }
}

/// Écarte la seconde pression d'un double-clic sur une même touche.
///
/// Plusieurs touches changent de sens à la même place après la première pression (« Pause » devient
/// « Reprendre », « Terminer » devient « Confirmer », un objectif coché se décoche) : sans cette garde, un
/// double-clic par habitude, ou un bouton de souris qui rebondit, ferait les deux.
public struct GardeDePression: Sendable, Equatable {
    /// En dessous de cet écart, deux pressions au même endroit n'en font qu'une.
    public let ecart: Double
    private var place = ""
    private var instant = -Double.infinity

    public init(ecart: Double) { self.ecart = ecart }

    /// Vrai si la pression compte. `place` dit où elle tombe : deux touches différentes pressées coup sur coup
    /// comptent toutes les deux. Une pression écartée ne repousse pas la suivante.
    public mutating func accepte(_ place: String, a t: Double) -> Bool {
        if place == self.place, t - instant < ecart { return false }
        self.place = place
        instant = t
        return true
    }
}
