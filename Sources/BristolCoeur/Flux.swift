import Foundation

/// Un morceau de transcription tel que le transcripteur le rend : brut, parfois faux, parfois en double.
public struct Fragment: Sendable, Equatable {
    public var voix: Voix
    public var debut: Double
    public var fin: Double
    public var texte: String

    public init(voix: Voix, debut: Double, fin: Double, texte: String) {
        self.voix = voix; self.debut = debut; self.fin = fin; self.texte = texte
    }
}

/// Transforme le flux brut de la transcription en phrases propres pour le moteur.
///
/// Trois problèmes vus sur les vrais appels, traités ici :
/// 1. la transcription invente du texte sur un silence ou un bruit (« Sous-titres réalisés par… ») ;
/// 2. sans casque, le micro capte la voix de l'autre : la même phrase arrive sous « Toi » et sous « Eux » ;
/// 3. une phrase arrive en plusieurs morceaux rapprochés.
public struct Decoupeur: Sendable {
    public struct Reglages: Sendable {
        /// Deux morceaux de la même voix séparés par moins que ça forment une seule phrase.
        public var pauseMax = 0.9
        /// Une phrase recollée ne dépasse pas cette durée, pour ne pas retarder le moteur.
        public var dureeMax = 20.0
        /// Écart toléré entre les horloges des deux pistes quand on cherche un écho.
        public var fenetreEcho = 0.5
        /// Part de mots communs à partir de laquelle une phrase de « Toi » est l'écho d'une phrase de « Eux ».
        public var seuilEcho = 0.75
        /// Combien de temps une phrase de « Toi » dite pendant que l'autre parlait attend le texte de l'autre, au cas où
        /// elle en serait l'écho. Le texte de l'autre arrive deux à quatre secondes après sa voix.
        public var retenue = 2.5
        /// Une suite d'au moins autant de mots, identique dans une phrase de « Toi » et dans une phrase de « Eux » dite
        /// au même instant, est un morceau d'écho au milieu de ce qu'Antonin disait : elle est retirée de sa phrase.
        public var suiteEcho = 5
        /// Écart toléré entre les instants estimés de cette suite dans les deux phrases.
        public var ecartSuite = 3.0
        public init() {}
    }

    /// Ce que la reconnaissance vocale écrit quand il n'y a rien à entendre, et que personne ne dit dans un appel.
    static let inventions = ["sous-titres realises par", "amara.org", "♪"]
    /// Ce qu'elle invente aussi, mais qu'une vraie phrase peut contenir : jeté seulement si c'est presque toute la phrase.
    static let inventionsSeules = ["sous-titrage", "merci d'avoir regarde", "abonnez-vous"]

    public var reglages: Reglages
    private var enCours: [Voix: Parole] = [:]
    private var recentesEux: [Parole] = []
    /// Quand la voix de l'autre a été entendue, texte ou pas encore. Le dernier passage est ouvert s'il parle encore.
    private var activitesEux: [(de: Double, a: Double?)] = []
    /// Des phrases de « Toi » finies, qui recouvrent la voix de l'autre : gardées le temps de savoir si c'est un écho.
    private var retenues: [Parole] = []
    /// Nombre de phrases de « Toi » jetées parce qu'elles répétaient « Eux ». Élevé : le micro entend le haut-parleur.
    public private(set) var echos = 0
    /// Nombre de morceaux jetés parce qu'ils n'étaient pas en français (musique, vidéo).
    public private(set) var etrangeres = 0

    public init(reglages: Reglages = Reglages()) { self.reglages = reglages }

    /// Nettoie un texte brut. Renvoie `nil` s'il ne reste rien d'utile.
    public static func nettoyer(_ brut: String) -> String? {
        var texte = brut.split { $0.isWhitespace }.joined(separator: " ")
        // Les annotations entre crochets ou parenthèses ne sont jamais des paroles.
        for (ouvre, ferme) in [("[", "]"), ("(", ")")] {
            while let a = texte.range(of: ouvre), let b = texte.range(of: ferme, range: a.upperBound..<texte.endIndex) {
                texte.removeSubrange(a.lowerBound..<b.upperBound)
            }
        }
        texte = texte.split { $0.isWhitespace }.joined(separator: " ")
        let simple = Texte.simple(texte)
        if inventions.contains(where: { simple.contains($0) }) { return nil }
        for invention in inventionsSeules where simple.contains(invention) {
            // « Merci d'avoir regardé cette vidéo ! » part ; « Merci d'avoir regardé notre dossier, on a prévu… » reste.
            if Texte.mots(simple.replacingOccurrences(of: invention, with: " ")).count <= 2 { return nil }
        }
        guard texte.contains(where: { $0.isLetter || $0.isNumber }) else { return nil }
        return texte
    }

    /// L'autre commence ou s'arrête de parler, d'après la détection de voix.
    public mutating func noterLAutre(parle: Bool, a t: Double) {
        if parle {
            if activitesEux.last?.a != nil || activitesEux.isEmpty { activitesEux.append((t - SonDuMicro.retardDebut, nil)) }
        } else if let i = activitesEux.indices.last, activitesEux[i].a == nil {
            activitesEux[i].a = max(activitesEux[i].de, t - SonDuMicro.retardFin)
        }
        activitesEux.removeAll { $0.a.map { t - $0 > 60 } ?? false }
    }

    /// Vrai si l'autre parlait pendant au moins la moitié de cette phrase : elle peut être son écho.
    private func surLaVoixDeLAutre(_ p: Parole) -> Bool {
        let commun = activitesEux.reduce(0.0) { $0 + max(0, min(p.fin, $1.a ?? .infinity) - max(p.debut, $1.de)) }
        return commun > 0.2 && commun >= (p.fin - p.debut) / 2
    }

    /// Rend les phrases finies, sauf celles de « Toi » qui doivent attendre le texte de l'autre.
    private mutating func livrer(_ finies: [Parole], a t: Double?) -> [Parole] {
        finies.compactMap { p in
            guard p.voix == .toi else { return p }
            if surLaVoixDeLAutre(p), t.map({ $0 - p.fin <= reglages.pauseMax + reglages.retenue }) ?? true {
                retenues.append(p)
                return nil
            }
            return raboter(p)
        }
    }

    /// Retire d'une phrase de « Toi » les morceaux d'écho qu'elle contient. `nil` s'il n'en reste rien.
    private mutating func raboter(_ p: Parole) -> Parole? {
        let voisines = recentesEux + (enCours[.eux].map { [$0] } ?? [])
        let (reste, retires) = Self.sansEcho(p, eux: voisines, reglages: reglages)
        if retires > 0 { echos += 1 }
        return reste
    }

    /// Appel du 28/12, sans casque : 17 phrases de « Toi » sur 93 contenaient cinq à quatorze mots de suite de la phrase
    /// que l'autre disait au même moment. Ni tout à fait un écho (Antonin parlait aussi), ni tout à fait sa phrase.
    /// On retire ces suites ; s'il ne reste presque rien, la phrase entière était un écho.
    public static func sansEcho(_ toi: Parole, eux: [Parole], reglages r: Reglages = Reglages()) -> (reste: Parole?, retires: Int) {
        var p = toi
        var retires = 0
        let duree = max(0.1, toi.fin - toi.debut)
        let total = max(1, Lexique.mots(toi.texte).count)
        // Les rangs d'origine des mots encore là, pour estimer l'instant où chacun a été dit.
        var rangs = Array(0..<total)
        boucle: while true {
            let mots = Lexique.mots(p.texte)
            guard mots.count >= r.suiteEcho else { break }
            // Un écho est dit en même temps que l'original : les deux phrases se chevauchent. Antonin qui reprend les
            // mots de l'autre juste après lui (« Donc trois cents commandes par mois ? ») ne le chevauche pas.
            for e in eux where e.debut < toi.fin + r.fenetreEcho && toi.debut < e.fin + r.fenetreEcho {
                let autres = Lexique.mots(e.texte).map(\.simple)
                guard autres.count >= r.suiteEcho else { continue }
                // La plus longue suite commune, mot à mot.
                var meilleure = (longueur: 0, finToi: 0, finEux: 0)
                var avant = [Int](repeating: 0, count: autres.count + 1)
                for i in 1...mots.count {
                    var ligne = [Int](repeating: 0, count: autres.count + 1)
                    for j in 1...autres.count where mots[i - 1].simple == autres[j - 1] {
                        ligne[j] = avant[j - 1] + 1
                        if ligne[j] > meilleure.longueur { meilleure = (ligne[j], i, j) }
                    }
                    avant = ligne
                }
                guard meilleure.longueur >= r.suiteEcho else { continue }
                let de = meilleure.finToi - meilleure.longueur
                let milieuToi = Double(rangs[de] + rangs[meilleure.finToi - 1]) / 2 / Double(total)
                let milieuEux = (Double(meilleure.finEux) - Double(meilleure.longueur) / 2) / Double(autres.count)
                let quandToi = toi.debut + milieuToi * duree
                let quandEux = e.debut + milieuEux * (e.fin - e.debut)
                // Un écho est simultané. Antonin qui répète les mots de l'autre le fait après lui.
                guard abs(quandToi - quandEux) <= r.ecartSuite else { continue }
                var fin = mots[meilleure.finToi - 1].plage.upperBound
                while fin < p.texte.endIndex, !p.texte[fin].isLetter, !p.texte[fin].isNumber { fin = p.texte.index(after: fin) }
                p.texte.removeSubrange(mots[de].plage.lowerBound..<fin)
                rangs.removeSubrange(de..<meilleure.finToi)
                retires += meilleure.longueur
                continue boucle
            }
            break
        }
        guard retires > 0 else { return (toi, 0) }
        p.texte = p.texte.split { $0.isWhitespace }.joined(separator: " ")
        // Deux ou trois mots épars autour d'un écho ne font pas une phrase d'Antonin.
        let restants = Lexique.mots(p.texte).count
        if restants < 3 || Double(restants) < Double(total) * 0.15 { return (nil, retires) }
        return (p, retires)
    }

    /// Reçoit un morceau. Renvoie les phrases terminées (souvent aucune, parfois la précédente).
    public mutating func recevoir(_ f: Fragment) -> [Parole] {
        guard let texte = Self.nettoyer(f.texte), f.debut.isFinite, f.fin.isFinite else { return [] }
        // Une chanson, une vidéo : ce qui n'est pas en français n'est pas une phrase de l'appel.
        if Langue.etrangere(texte) {
            etrangeres += 1
            return []
        }
        let p = Parole(voix: f.voix, debut: min(f.debut, f.fin), fin: max(f.debut, f.fin), texte: texte)

        if p.voix == .toi, estUnEcho(p) {
            echos += 1
            return []
        }
        if p.voix == .eux {
            recentesEux.append(p)
            recentesEux.removeAll { p.fin - $0.fin > 30 }
            // L'écho peut être transcrit avant l'original : on le rattrape tant qu'il n'est pas parti.
            if let ouverteToi = enCours[.toi], seRepondent(ouverteToi, p) {
                enCours[.toi] = nil
                echos += 1
            }
            let gardees = retenues.filter { !seRepondent($0, p) }
            echos += retenues.count - gardees.count
            retenues = gardees
        }

        guard var ouverte = enCours[p.voix] else {
            enCours[p.voix] = p
            return []
        }
        let seSuivent = p.debut - ouverte.fin <= reglages.pauseMax && p.fin - ouverte.debut <= reglages.dureeMax
        let finie = ouverte.texte.last.map { ".?!…".contains($0) } ?? false
        if seSuivent, !finie {
            ouverte.texte += " " + p.texte
            ouverte.fin = max(ouverte.fin, p.fin)
            enCours[p.voix] = ouverte
            return []
        }
        enCours[p.voix] = p
        return livrer([ouverte], a: nil)
    }

    /// Rend les phrases restées ouvertes dont la fin date de plus de `pauseMax`. À appeler régulièrement.
    public mutating func vider(a t: Double) -> [Parole] {
        var finies: [Parole] = []
        for voix in Voix.allCases {
            guard let p = enCours[voix], t - p.fin > reglages.pauseMax else { continue }
            finies.append(p)
            enCours[voix] = nil
        }
        finies = livrer(finies, a: t)
        // Le texte de l'autre n'est pas venu, ou ne lui ressemble pas : c'était bien Antonin.
        let mures = retenues.filter { t - $0.fin > reglages.pauseMax + reglages.retenue }
        retenues.removeAll { t - $0.fin > reglages.pauseMax + reglages.retenue }
        var liberees: [Parole] = []
        for p in mures { if let reste = raboter(p) { liberees.append(reste) } }
        finies += liberees
        return finies.sorted { $0.debut < $1.debut }
    }

    /// Rend tout ce qui reste, à la fin de l'appel.
    public mutating func terminer() -> [Parole] { vider(a: .infinity) }

    /// Une phrase de « Toi » est un écho si « Eux » a dit presque les mêmes mots au même moment.
    private func estUnEcho(_ p: Parole) -> Bool {
        let candidates = recentesEux + (enCours[.eux].map { [$0] } ?? [])
        return candidates.contains { seRepondent(p, $0) }
    }

    private func seRepondent(_ toi: Parole, _ eux: Parole) -> Bool {
        // Un morceau d'écho trop court pour se comparer (« par mois ») : tous ses mots sont dans la phrase de l'autre,
        // et il est dit pendant elle, pas après. Un mot seul (« oui ») ne suffit pas : Antonin acquiesce aussi.
        if Texte.motsCles(toi.texte).count < 3 {
            let mots = Lexique.mots(toi.texte).map(\.simple)
            let recouvre = min(toi.fin, eux.fin) - max(toi.debut, eux.debut)
            guard mots.count >= 2, recouvre >= (toi.fin - toi.debut) * 0.8 else { return false }
            return Set(mots).isSubset(of: Set(Lexique.mots(eux.texte).map(\.simple)))
        }
        // Un écho est simultané : les deux phrases se recouvrent sur au moins la moitié de la plus courte.
        // Antonin qui reformule (« Donc trois cents commandes par mois ? ») parle après, sans recouvrement.
        let commun = min(toi.fin, eux.fin) - max(toi.debut, eux.debut) + reglages.fenetreEcho
        let courte = min(toi.fin - toi.debut, eux.fin - eux.debut)
        guard commun >= max(0.2, courte / 2) else { return false }
        return Texte.ressemblance(toi.texte, eux.texte) >= reglages.seuilEcho
    }
}

/// Détecte quand une voix parle, à partir du niveau sonore, sans rien transcrire.
///
/// Sert à trois choses : savoir en direct si Antonin parle (pour retenir une note), découper le son
/// en énoncés pour la transcription, et voir qu'une piste ne reçoit plus rien.
public struct DetecteurVoix: Sendable {
    public struct Reglages: Sendable {
        /// Durée d'une trame, en secondes.
        public var trame = 0.02
        /// La voix doit dépasser le bruit de fond d'autant de décibels.
        public var marge = 12.0
        /// Niveau en dessous duquel rien n'est jamais une voix, même dans le silence complet.
        public var plancher = -50.0
        /// Durée de voix nécessaire pour ouvrir un énoncé.
        public var attaque = 0.12
        /// Silence nécessaire pour fermer un énoncé.
        public var relache = 0.6
        /// Un énoncé est coupé d'office à cette durée, pour que la transcription ne prenne pas de retard.
        public var dureeMax = 15.0
        public init() {}
    }

    public enum Evenement: Sendable, Equatable {
        case debut(Double)
        /// Fin d'un énoncé : il va de `debut` à `fin`.
        case fin(debut: Double, fin: Double)
    }

    public var reglages: Reglages
    public private(set) var parle = false
    /// Le bruit de fond estimé, en décibels.
    public private(set) var fond = -60.0
    private var t = 0.0
    private var debutVoix: Double?
    private var debutEnonce = 0.0
    private var dernierSon = 0.0
    // Le niveau le plus bas de chacune des dernières secondes : la parole a des creux entre les mots, un bruit constant non.
    private var creux: [Double] = []
    private var creuxCourant = Double.infinity
    private var tramesDuCreux = 0
    // Les échantillons qui n'ont pas rempli une trame, gardés pour le tampon suivant.
    private var reste: [Float] = []
    private var hzDuReste = 0.0

    public init(reglages: Reglages = Reglages()) { self.reglages = reglages }

    /// Le niveau d'une trame, en décibels (0 dB : pleine échelle).
    public static func niveau(_ trame: ArraySlice<Float>) -> Double {
        guard !trame.isEmpty else { return -120 }
        var somme = 0.0
        for x in trame { somme += Double(x) * Double(x) }
        return 10 * log10(max(somme / Double(trame.count), 1e-12))
    }

    /// Avance d'une trame de niveau `db`. Renvoie un événement quand un énoncé s'ouvre ou se ferme.
    public mutating func avancer(db: Double) -> Evenement? {
        defer { t += reglages.trame }
        let seuil = max(fond + reglages.marge, reglages.plancher)
        let voix = db > seuil
        // Le bruit de fond suit lentement les trames calmes, jamais la voix.
        if !voix { fond += (db - fond) * 0.05 } else if !parle { fond += (db - fond) * 0.002 }
        // Filet contre un bruit constant (ventilateur, café) pris pour une voix : si la trame la plus calme
        // des quatre dernières secondes dépasse le fond estimé, c'est le fond qui était trop bas.
        creuxCourant = min(creuxCourant, db)
        tramesDuCreux += 1
        if Double(tramesDuCreux) * reglages.trame >= 1 {
            creux.append(creuxCourant)
            if creux.count > 4 { creux.removeFirst(creux.count - 4) }
            creuxCourant = .infinity
            tramesDuCreux = 0
            if creux.count == 4, let bas = creux.min(), bas > fond { fond = bas }
        }
        fond = min(max(fond, -90), -20)

        if voix {
            dernierSon = t + reglages.trame
            if debutVoix == nil { debutVoix = t }
        } else if !parle {
            debutVoix = nil
        }

        if !parle {
            if let d = debutVoix, t + reglages.trame - d >= reglages.attaque {
                parle = true
                debutEnonce = d
                return .debut(d)
            }
            return nil
        }
        let silence = t + reglages.trame - dernierSon
        if silence >= reglages.relache || t + reglages.trame - debutEnonce >= reglages.dureeMax {
            parle = false
            debutVoix = nil
            return .fin(debut: debutEnonce, fin: max(dernierSon, debutEnonce))
        }
        return nil
    }

    /// Avance sur un tampon d'échantillons à `hz` hertz. Les échantillons qui ne remplissent pas une trame attendent
    /// le tampon suivant : les petits tampons du son du Mac (512 échantillons) ne perdent rien.
    public mutating func avancer(_ echantillons: [Float], hz: Double) -> [Evenement] {
        let taille = max(1, Int(hz * reglages.trame))
        if hz != hzDuReste {
            reste.removeAll(keepingCapacity: true)
            hzDuReste = hz
        }
        let son = reste.isEmpty ? echantillons : reste + echantillons
        var sortie: [Evenement] = []
        var i = 0
        while i + taille <= son.count {
            if let e = avancer(db: Self.niveau(son[i..<i + taille])) { sortie.append(e) }
            i += taille
        }
        reste = i < son.count ? Array(son[i...]) : []
        return sortie
    }

    /// Ferme l'énoncé en cours, à la fin du son.
    public mutating func terminer() -> Evenement? {
        reste = []
        guard parle else { return nil }
        parle = false
        return .fin(debut: debutEnonce, fin: max(dernierSon, debutEnonce))
    }
}

/// Cale l'horloge de la transcription sur celle de l'appel.
///
/// La transcription compte le temps en secondes de son reçu ; l'appel, en secondes depuis son début.
/// Les deux se décalent quand le son s'interrompt (casque branché en cours d'appel, micro repris).
/// On note le décalage à chaque tampon, et on retrouve celui qui valait pour un instant donné du son.
public struct Calage: Sendable {
    /// En dessous de cet écart, le décalage est tenu pour inchangé : c'est la gigue normale entre deux tampons.
    public var tolerance = 0.25
    private var reperes: [(son: Double, decalage: Double)] = []
    /// Secondes de son déjà fournies à la transcription.
    public private(set) var fourni = 0.0

    public init() {}

    /// Un tampon de `duree` secondes vient d'être fourni ; il s'est terminé à l'instant `fin` de l'appel.
    public mutating func noter(duree: Double, fin: Double) {
        guard duree > 0 else { return }
        let decalage = max(0, fin - duree) - fourni
        if let dernier = reperes.last {
            if abs(decalage - dernier.decalage) > tolerance { reperes.append((fourni, decalage)) }
        } else {
            reperes.append((fourni, decalage))
        }
        if reperes.count > 400 { reperes.removeFirst(200) }
        fourni += duree
    }

    /// L'instant de l'appel qui correspond à l'instant `son` de la transcription.
    public func instant(_ son: Double) -> Double {
        var decalage = reperes.first?.decalage ?? 0
        for repere in reperes where repere.son <= son { decalage = repere.decalage }
        return son + decalage
    }
}
