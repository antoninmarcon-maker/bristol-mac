import Foundation

/// Tous les seuils du moteur, au même endroit. Les valeurs par défaut viennent de l'étude des 22 appels
/// (rangée dans `docs/` d'ops-runner) : notes trop nombreuses, 38 % pendant qu'Antonin parlait.
public struct Reglages: Codable, Sendable, Equatable {
    // MARK: Notes

    /// Longueur maximale d'une note, en caractères. Au-delà, elle est coupée proprement.
    public var longueurNote = 60
    /// Une note du conseiller retenue plus longtemps que ça n'est plus à propos : elle est jetée.
    public var attenteMax = 8.0
    /// Une note reste au moins ce temps à l'écran avant qu'une autre note du conseiller la remplace.
    public var affichageMin = 5.0
    /// Une note disparaît d'elle-même au bout de ce temps.
    public var affichageMax = 14.0
    /// Une alerte laisse au moins ce temps à l'alerte précédente.
    public var affichageMinAlerte = 3.0
    /// Écart minimal entre deux notes du conseiller.
    public var ecartNotes = 5.0
    /// Silence qu'on laisse après une phrase d'Antonin avant de montrer une note.
    public var souffle = 0.8
    /// Deux notes qui partagent cette part de mots disent la même chose : la seconde est jetée.
    public var ressemblanceMax = 0.7

    /// Une objection, un signe d'intérêt ou un conseil de voix qui attend plus longtemps que ça n'est plus à propos.
    public var attenteReleve = 8.0
    /// Il reste au moins ce temps à l'écran avant de céder la place à une note.
    public var affichageMinReleve = 1.5

    // MARK: Règles locales (sans modèle)

    /// Antonin parle seul depuis plus longtemps que ça : « Rends-lui la parole. »
    public var monologueMax = 60.0
    /// Délai après le premier son pour rappeler d'annoncer la transcription.
    public var annonceAvant = 45.0
    /// Rien entendu d'en face depuis ce temps alors qu'Antonin a posé une question : alerte douce.
    public var silenceEuxMax = 45.0
    /// Une réponse plus courte que ça (« oui », « d'accord ») n'interrompt pas un monologue, sauf après une question.
    public var motsReponse = 4

    // MARK: Conseiller

    /// Attente après la fin d'une phrase d'en face avant d'interroger le conseiller (il continue peut-être).
    public var delaiApresParole = 0.6
    /// S'il reprend la parole avant la demande, on attend ce temps après sa nouvelle phrase, pour que la transcription suive.
    public var attenteTranscription = 1.5
    /// Écart minimal entre deux demandes.
    public var ecartDemandes = 4.0
    /// Une demande sans réponse au bout de ce temps est abandonnée : sa note arriverait trop tard.
    public var delaiConseilMax = 12.0
    /// Nombre de mots minimal d'une phrase d'en face pour déclencher une demande.
    public var motsMinPourDemander = 3

    // MARK: Humeur de l'échange, tics, voix

    /// « Humeur de l'échange » d'après les MOTS de l'autre (voir `SuiviHumeur`). Allumée pour un appel prospect,
    /// client ou expert ; `false` la coupe partout. Quoi qu'on écrive ici, elle reste coupée en entretien.
    public var humeur = true
    /// Garder le son de l'appel (deux pistes, dans son dossier) pour réécouter un passage depuis le bilan. `false`
    /// l'éteint partout. Quoi qu'on écrive ici, rien n'est gardé en entretien.
    public var audio = true
    /// Captures de la fenêtre de la visio aux moments importants (voir `Captures`). Jamais en entretien.
    public var captures = true
    /// Jours pendant lesquels le son d'un appel est gardé, avant d'être supprimé tout seul. 0 : jamais supprimé.
    public var conservationAudio = Enregistrement.joursParDefaut
    /// Les mots de remplissage comptés dans les phrases d'Antonin (voir `Tics`).
    public var tics = Tics.liste
    /// Conseils sur la voix d'Antonin (« Tu accélères. ») : voir `SuiviTrac`. Jamais sur la voix de l'autre.
    public var trac = true
    /// Temps de parole d'Antonin, au début de l'appel, qui sert de ligne de base à sa voix.
    public var tracBase = 20.0
    /// Écart avec la ligne de base à partir duquel un conseil se justifie : 0,2 pour 20 % plus vite.
    public var tracEcart = 0.2
    /// Délai minimal entre deux conseils sur la voix.
    public var tracDelai = 90.0
    /// Temps pendant lequel un conseil sur la voix, une objection ou un signe d'intérêt reste lisible.
    public var tracAffichage = 6.0
    /// Antonin parle d'une traite depuis plus longtemps que ça : « Laisse un blanc. »
    public var tracTirade = 30.0

    public init() {}

    /// Lecture tolérante : un fichier de réglages peut ne donner que les valeurs qu'il change.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Cles.self)
        func lire<T: Decodable>(_ cle: Cles, _ defaut: T) -> T { (try? c.decodeIfPresent(T.self, forKey: cle)) ?? defaut }
        let d = Reglages()
        longueurNote = max(20, lire(.longueurNote, d.longueurNote))
        attenteMax = lire(.attenteMax, d.attenteMax)
        affichageMin = lire(.affichageMin, d.affichageMin)
        affichageMax = max(lire(.affichageMax, d.affichageMax), affichageMin)
        affichageMinAlerte = lire(.affichageMinAlerte, d.affichageMinAlerte)
        ecartNotes = lire(.ecartNotes, d.ecartNotes)
        souffle = lire(.souffle, d.souffle)
        ressemblanceMax = lire(.ressemblanceMax, d.ressemblanceMax)
        attenteReleve = max(0, lire(.attenteReleve, d.attenteReleve))
        affichageMinReleve = max(0, lire(.affichageMinReleve, d.affichageMinReleve))
        monologueMax = lire(.monologueMax, d.monologueMax)
        annonceAvant = lire(.annonceAvant, d.annonceAvant)
        silenceEuxMax = lire(.silenceEuxMax, d.silenceEuxMax)
        motsReponse = lire(.motsReponse, d.motsReponse)
        delaiApresParole = lire(.delaiApresParole, d.delaiApresParole)
        attenteTranscription = lire(.attenteTranscription, d.attenteTranscription)
        ecartDemandes = lire(.ecartDemandes, d.ecartDemandes)
        delaiConseilMax = lire(.delaiConseilMax, d.delaiConseilMax)
        motsMinPourDemander = lire(.motsMinPourDemander, d.motsMinPourDemander)
        humeur = lire(.humeur, d.humeur)
        audio = lire(.audio, d.audio)
        captures = lire(.captures, d.captures)
        conservationAudio = max(0, lire(.conservationAudio, d.conservationAudio))
        tics = lire(.tics, d.tics).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        trac = lire(.trac, d.trac)
        tracBase = max(5, lire(.tracBase, d.tracBase))
        tracEcart = max(0.05, lire(.tracEcart, d.tracEcart))
        tracDelai = max(0, lire(.tracDelai, d.tracDelai))
        tracAffichage = max(1, lire(.tracAffichage, d.tracAffichage))
        tracTirade = max(5, lire(.tracTirade, d.tracTirade))
    }

    private enum Cles: String, CodingKey {
        case longueurNote, attenteMax, affichageMin, affichageMax, affichageMinAlerte, ecartNotes, souffle, ressemblanceMax
        case attenteReleve, affichageMinReleve
        case monologueMax, annonceAvant, silenceEuxMax, motsReponse
        case delaiApresParole, attenteTranscription, ecartDemandes, delaiConseilMax, motsMinPourDemander
        case humeur, tics
        case audio = "enregistrementAudio", conservationAudio
        case captures = "capturesEcran"
        // Les noms écrits dans `reglages.json` sont lus par Antonin : ils parlent de sa voix, pas d'un état (voir Trac.swift).
        case trac = "conseilsVoix", tracBase = "voixBase", tracEcart = "voixEcart", tracDelai = "voixDelai"
        case tracAffichage = "voixAffichage", tracTirade = "voixTirade"
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Cles.self)
        try c.encode(longueurNote, forKey: .longueurNote)
        try c.encode(attenteMax, forKey: .attenteMax)
        try c.encode(affichageMin, forKey: .affichageMin)
        try c.encode(affichageMax, forKey: .affichageMax)
        try c.encode(affichageMinAlerte, forKey: .affichageMinAlerte)
        try c.encode(ecartNotes, forKey: .ecartNotes)
        try c.encode(souffle, forKey: .souffle)
        try c.encode(ressemblanceMax, forKey: .ressemblanceMax)
        try c.encode(attenteReleve, forKey: .attenteReleve)
        try c.encode(affichageMinReleve, forKey: .affichageMinReleve)
        try c.encode(monologueMax, forKey: .monologueMax)
        try c.encode(annonceAvant, forKey: .annonceAvant)
        try c.encode(silenceEuxMax, forKey: .silenceEuxMax)
        try c.encode(motsReponse, forKey: .motsReponse)
        try c.encode(delaiApresParole, forKey: .delaiApresParole)
        try c.encode(attenteTranscription, forKey: .attenteTranscription)
        try c.encode(ecartDemandes, forKey: .ecartDemandes)
        try c.encode(delaiConseilMax, forKey: .delaiConseilMax)
        try c.encode(motsMinPourDemander, forKey: .motsMinPourDemander)
        try c.encode(humeur, forKey: .humeur)
        try c.encode(audio, forKey: .audio)
        try c.encode(captures, forKey: .captures)
        try c.encode(conservationAudio, forKey: .conservationAudio)
        try c.encode(tics, forKey: .tics)
        try c.encode(trac, forKey: .trac)
        try c.encode(tracBase, forKey: .tracBase)
        try c.encode(tracEcart, forKey: .tracEcart)
        try c.encode(tracDelai, forKey: .tracDelai)
        try c.encode(tracAffichage, forKey: .tracAffichage)
        try c.encode(tracTirade, forKey: .tracTirade)
    }
}
