import AVFoundation
import CoreAudio
import CoreMedia
import Foundation
import BristolCoeur
import Speech

// L'écoute en direct : le micro (« Toi »), le son que joue le Mac (« Eux »), et la transcription d'Apple.
//
// Il lui faut deux autorisations de macOS (micro, son du Mac) et le modèle de transcription en français, qu'Antonin
// seul peut donner. Rien ici n'attend une fenêtre de macOS sur le fil principal : une question restée sans réponse
// (cachée derrière une app en plein écran, le 28/12/2026) ne doit jamais figer l'app.

/// Pourquoi l'écoute n'a pas pu démarrer, en clair.
public enum ErreurEcoute: Error, LocalizedError, Equatable {
    case microRefuse
    case sonDuMacRefuse
    case micro(String)
    case sonDuMac(String)
    case transcription(String)
    case modeleAbsent

    public var errorDescription: String? {
        switch self {
        case .microRefuse:
            return "le micro est refusé à Bristol (Réglages Système, Confidentialité et sécurité, Micro)"
        case .sonDuMacRefuse:
            return "le son du Mac est refusé à Bristol (Réglages Système, Confidentialité et sécurité, Enregistrement de l'écran et de l'audio système)"
        case .micro(let quoi):
            return "micro : \(quoi)"
        case .sonDuMac(let quoi):
            return "son du Mac : \(quoi)"
        case .transcription(let quoi):
            return "transcription : \(quoi)"
        case .modeleAbsent:
            return "le modèle de transcription en français n'est pas installé (menu de Bristol, « Installer la transcription en français »)"
        }
    }
}

/// Le service de macOS qui tient le compte des autorisations. Pour le son du Mac, Apple ne donne aucun moyen public
/// de savoir où en est l'autorisation sans ouvrir une prise de son, qui pose la question et bloque tant qu'on n'y a pas
/// répondu. Ces deux fonctions du système la lisent et la demandent sans rien bloquer. Si une version de macOS les
/// retire, l'app dit « inconnue » et s'en passe.
private enum ServiceTCC {
    typealias Lecture = @convention(c) (CFString, CFDictionary?) -> Int
    typealias Demande = @convention(c) (CFString, CFDictionary?, @escaping @convention(block) (Bool) -> Void) -> Void

    static let sonDuMac = "kTCCServiceAudioCapture" as CFString
    private static let poignee = dlopen("/System/Library/PrivateFrameworks/TCC.framework/Versions/A/TCC", RTLD_NOW)
    static let lire: Lecture? = poignee.flatMap { dlsym($0, "TCCAccessPreflight") }.map { unsafeBitCast($0, to: Lecture.self) }
    static let demander: Demande? = poignee.flatMap { dlsym($0, "TCCAccessRequest") }.map { unsafeBitCast($0, to: Demande.self) }
}

/// Les autorisations, lues sans rien demander.
public enum Autorisations {
    /// Le micro, tel que macOS le rapporte pour cette app.
    public static var etatMicro: Verification.Autorisation {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return .accordee
        case .denied: return .refusee
        case .restricted: return .bloquee
        case .notDetermined: return .pasDemandee
        @unknown default: return .inconnue
        }
    }

    /// Le son du Mac (la voix de l'autre), tel que macOS le rapporte pour cette app.
    public static var etatSonDuMac: Verification.Autorisation {
        guard let lire = ServiceTCC.lire else { return .inconnue }
        switch lire(ServiceTCC.sonDuMac, nil) {
        case 0: return .accordee
        case 1: return .refusee
        default: return .pasDemandee
        }
    }

    /// Fait poser par macOS la question du micro. Rend la main quand Antonin a répondu, sans rien figer en attendant.
    public static func demanderMicro() async -> Bool { await AVCaptureDevice.requestAccess(for: .audio) }

    /// Fait poser par macOS la question du son du Mac. Rend la main quand Antonin a répondu.
    public static func demanderSonDuMac() async {
        guard let demander = ServiceTCC.demander else { return }
        await withCheckedContinuation { (suite: CheckedContinuation<Void, Never>) in
            demander(ServiceTCC.sonDuMac, nil) { _ in suite.resume() }
        }
    }

}

/// Le micro, par le moteur audio du système. Rend du son en une voie, à la cadence du micro.
///
/// Quand le matériel change (casque branché ou débranché), le moteur s'arrête tout seul : on le relance
/// avec le nouveau format. Tout se fait depuis le fil principal.
///
/// Le moteur est recréé à chaque relance : un moteur déjà démarré garde le format de l'ancien micro, et poser une prise
/// avec un autre format arrête l'app net. La cadence se lit dans chaque tampon reçu, jamais avant. Un casque met parfois
/// une seconde ou deux à devenir utilisable : on réessaie quelques fois avant de laisser l'app signaler la perte.
final class Micro: @unchecked Sendable {
    private var moteur = AVAudioEngine()
    private var essai = 0
    private var branche = false
    private var surSon: (@Sendable ([Float], Double) -> Void)?
    private var observateur: NSObjectProtocol?

    deinit { arreter() }

    func demarrer(_ surSon: @escaping @Sendable ([Float], Double) -> Void) throws {
        self.surSon = surSon
        try brancher()
    }

    private func brancher() throws {
        guard let surSon else { return }
        let moteur = AVAudioEngine()
        let entree = moteur.inputNode
        let format = entree.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw ErreurEcoute.micro("aucun micro disponible") }
        // Sans format imposé, la prise prend celui du micro du moment.
        entree.installTap(onBus: 0, bufferSize: 4096, format: nil) { tampon, _ in
            guard let voies = tampon.floatChannelData else { return }
            let nombre = Int(tampon.frameLength)
            let hz = tampon.format.sampleRate
            guard nombre > 0, hz > 0 else { return }
            surSon(Array(UnsafeBufferPointer(start: voies[0], count: nombre)), hz)
        }
        moteur.prepare()
        do {
            try moteur.start()
        } catch {
            entree.removeTap(onBus: 0)
            throw ErreurEcoute.micro(error.localizedDescription)
        }
        self.moteur = moteur
        branche = true
        observateur = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: moteur, queue: nil
        ) { [weak self] _ in
            // Jamais depuis le fil de la notification : le moteur ne se relance pas de là.
            guard let micro = self else { return }
            DispatchQueue.main.async { micro.relancer() }
        }
    }

    private func debrancher() {
        if let observateur { NotificationCenter.default.removeObserver(observateur) }
        observateur = nil
        guard branche else { return }
        branche = false
        moteur.inputNode.removeTap(onBus: 0)
        moteur.stop()
    }

    /// Le matériel a changé. Si la relance échoue après cinq essais, plus aucun son n'arrive et l'app le signale.
    private func relancer() {
        guard surSon != nil, branche else { return }
        debrancher()
        essai = 0
        reessayer()
    }

    private func reessayer() {
        guard surSon != nil, !branche else { return }
        do {
            try brancher()
        } catch {
            essai += 1
            guard essai < 5 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.reessayer() }
        }
    }

    func arreter() {
        surSon = nil
        debrancher()
    }
}

/// Le son que joue le Mac (la voix de l'autre, quelle que soit l'app de visio), par une prise de son
/// du système. Rien n'est coupé ni modifié : on écoute en parallèle.
final class SonDuMac: @unchecked Sendable {
    private var prise: AudioHardwareTap?
    private var agregat: AudioHardwareAggregateDevice?
    private var procedure: AudioDeviceIOProcID?
    private let file = DispatchQueue(label: "bristol.son-du-mac", qos: .userInitiated)

    deinit { arreter() }

    func demarrer(_ surSon: @escaping @Sendable ([Float], Double) -> Void) throws {
        do {
            try brancher(surSon)
        } catch let erreur as ErreurEcoute {
            arreter()
            throw erreur
        } catch {
            arreter()
            throw ErreurEcoute.sonDuMac(error.localizedDescription)
        }
    }

    private func brancher(_ surSon: @escaping @Sendable ([Float], Double) -> Void) throws {
        let systeme = AudioHardwareSystem.shared
        // Tout ce que le Mac joue, en une voie. L'app ne joue aucun son : rien à exclure.
        let description = CATapDescription(monoGlobalTapButExcludeProcesses: [])
        description.name = "Bristol"
        guard let prise = try systeme.makeProcessTap(description: description) else {
            throw ErreurEcoute.sonDuMac("prise de son refusée")
        }
        self.prise = prise

        let format = try prise.format
        let flottant = format.mFormatID == kAudioFormatLinearPCM && format.mFormatFlags & kAudioFormatFlagIsFloat != 0
        guard flottant, format.mBitsPerChannel == 32, format.mSampleRate > 0 else {
            throw ErreurEcoute.sonDuMac("format de son inattendu")
        }
        guard let sortie = try systeme.defaultOutputDevice else { throw ErreurEcoute.sonDuMac("aucune sortie son") }
        let uidSortie = try sortie.uid
        let uidPrise = try prise.uid

        // La prise se lit à travers un périphérique agrégé privé, calé sur la sortie son.
        let sousSortie: [String: Any] = [kAudioSubDeviceUIDKey: uidSortie]
        let sousPrise: [String: Any] = [kAudioSubTapUIDKey: uidPrise, kAudioSubTapDriftCompensationKey: true]
        let composition: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Bristol (écoute)",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: uidSortie,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            // Pas de départ différé : les tampons arrivent tout de suite, même quand le Mac ne joue rien.
            // L'absence de tampon veut alors dire une vraie panne, pas un silence.
            kAudioAggregateDeviceTapAutoStartKey: false,
            kAudioAggregateDeviceSubDeviceListKey: [sousSortie],
            kAudioAggregateDeviceTapListKey: [sousPrise],
        ]
        guard let agregat = try systeme.makeAggregateDevice(description: composition) else {
            throw ErreurEcoute.sonDuMac("périphérique d'écoute impossible à créer")
        }
        self.agregat = agregat

        let hz = format.mSampleRate
        var procedure: AudioDeviceIOProcID?
        let creation = AudioDeviceCreateIOProcIDWithBlock(&procedure, agregat.id, file) { _, entree, _, _, _ in
            let liste = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: entree))
            // Si la sortie son a aussi des entrées (casque avec micro), leurs tampons viennent d'abord :
            // la prise de son est le dernier. À vérifier à la première écoute avec un casque USB.
            guard let tampon = liste.last, let donnees = tampon.mData else { return }
            let voies = max(1, Int(tampon.mNumberChannels))
            let total = Int(tampon.mDataByteSize) / MemoryLayout<Float32>.size
            guard total >= voies else { return }
            let brut = UnsafeBufferPointer(start: donnees.assumingMemoryBound(to: Float32.self), count: total)
            if voies > 1 {
                // Plusieurs voies entrelacées : on en fait la moyenne.
                var mono = [Float](repeating: 0, count: total / voies)
                for i in 0..<mono.count {
                    var somme: Float = 0
                    for v in 0..<voies { somme += brut[i * voies + v] }
                    mono[i] = somme / Float(voies)
                }
                surSon(mono, hz)
            } else {
                surSon(Array(brut), hz)
            }
        }
        guard creation == noErr, let lecteur = procedure else { throw ErreurEcoute.sonDuMac("lecture impossible (code \(creation))") }
        self.procedure = lecteur
        let depart = AudioDeviceStart(agregat.id, lecteur)
        guard depart == noErr else { throw ErreurEcoute.sonDuMac("démarrage impossible (code \(depart))") }
    }

    func arreter() {
        if let agregat {
            if let procedure {
                _ = AudioDeviceStop(agregat.id, procedure)
                _ = AudioDeviceDestroyIOProcID(agregat.id, procedure)
            }
            try? AudioHardwareSystem.shared.destroyAggregateDevice(agregat)
        }
        if let prise { try? AudioHardwareSystem.shared.destroyProcessTap(prise) }
        procedure = nil
        agregat = nil
        prise = nil
    }
}

/// Un drapeau partagé avec un bloc du système.
private final class Drapeau: @unchecked Sendable {
    var leve = false
}

/// Un verrou à usage unique : `lever()` ne rend vrai que la première fois.
private final class Unique: @unchecked Sendable {
    private let verrou = NSLock()
    private var fait = false

    func lever() -> Bool {
        verrou.lock()
        defer { verrou.unlock() }
        if fait { return false }
        fait = true
        return true
    }
}

/// Attend la fin d'une tâche, mais jamais plus de `secondes` : une transcription qui ne rend pas la main
/// ne doit pas empêcher de terminer l'appel.
/// Rend vrai si la tâche a fini à temps.
private func attendre(_ tache: Task<Void, Never>, auPlus secondes: Double) async -> Bool {
    let unique = Unique()
    return await withCheckedContinuation { (suite: CheckedContinuation<Bool, Never>) in
        Task {
            await tache.value
            if unique.lever() { suite.resume(returning: true) }
        }
        Task {
            try? await Task.sleep(nanoseconds: UInt64(secondes * 1_000_000_000))
            if unique.lever() { suite.resume(returning: false) }
        }
    }
}

/// Ce que les deux voix ont besoin de savoir l'une de l'autre : Antonin a-t-il déjà parlé, et depuis quand ?
final class Temoin: @unchecked Sendable {
    private let verrou = NSLock()
    private var instant: Date?

    /// L'instant de la première parole d'Antonin, ou `nil` s'il n'a encore rien dit.
    var premiereParole: Date? {
        verrou.lock()
        defer { verrou.unlock() }
        return instant
    }

    func noter() {
        verrou.lock()
        if instant == nil { instant = Date() }
        verrou.unlock()
    }
}

/// Une voix, du son brut aux événements : qui parle, ce qui est dit, et si la piste donne encore quelque chose.
final class ChaineVoix: @unchecked Sendable {
    let voix: Voix
    private let horloge: @Sendable () -> Double
    private let emettre: @Sendable (Evenement) -> Void
    private let rendre: @Sendable (Fragment) -> Void
    private let file: DispatchQueue

    // Tout ce qui suit n'est touché que depuis `file`.
    private var detecteur = DetecteurVoix()
    private var calage = Calage()
    /// De quoi mesurer la voix d'Antonin. Il ne garde que la piste `.toi` : sur la chaîne « Eux », il reste vide.
    private var sonDuMicro = SonDuMicro()
    private var suite: AsyncStream<AnalyzerInput>.Continuation?
    private var analyseur: SpeechAnalyzer?
    private var lecture: Task<Void, Never>?
    private var cible: AVAudioFormat?
    private var convertisseur: AVAudioConverter?
    private var debutEcoute = Date()
    private var dernierTampon = Date()
    private var aEntenduDuSon = false
    private var vivante = true
    private var fermee = false
    private var suspendue = false
    private var transcriptionFinie = false
    private let temoin: Temoin
    /// La piste où le son de cette voix est gardé. `nil` : rien n'est gardé (entretien, réglage éteint).
    private var piste: PisteAudio?

    /// Garde le son de cette voix dans ce fichier, à partir de maintenant.
    func garder(dans url: URL) { file.async { if self.piste == nil, !self.fermee { self.piste = PisteAudio(vers: url) } } }

    /// Arrête de garder le son. `effacer` : le fichier est supprimé (l'appel est un entretien).
    func cesserDeGarder(effacer: Bool) {
        file.sync {
            guard let piste = self.piste else { return }
            self.piste = nil
            piste.fermer()
            if effacer { try? FileManager.default.removeItem(at: piste.url) }
        }
    }

    init(
        voix: Voix, temoin: Temoin, horloge: @escaping @Sendable () -> Double,
        emettre: @escaping @Sendable (Evenement) -> Void, rendre: @escaping @Sendable (Fragment) -> Void
    ) {
        self.temoin = temoin
        self.voix = voix
        self.horloge = horloge
        self.emettre = emettre
        self.rendre = rendre
        file = DispatchQueue(label: "bristol.voix.\(voix.rawValue)", qos: .userInitiated)
    }

    /// Prépare la transcription. Échoue, sans rien télécharger, si le modèle français n'est pas installé.
    func preparer() async throws {
        let transcripteur = try await EcouteDirecte.nouveauTranscripteur()
        guard await EcouteDirecte.etatDuModele(transcripteur) == .installed else { throw ErreurEcoute.modeleAbsent }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcripteur]) else {
            throw ErreurEcoute.transcription("aucun format de son accepté")
        }
        let analyseur = SpeechAnalyzer(modules: [transcripteur])
        // Borné : si la transcription ne suit plus, le son en trop est refusé au lieu de s'entasser en mémoire. Il ne compte
        // alors pas dans le calage, qui resterait faux jusqu'à la fin de l'appel.
        let (flux, suite) = AsyncStream<AnalyzerInput>.makeStream(bufferingPolicy: .bufferingOldest(600))
        do {
            try await analyseur.start(inputSequence: flux)
        } catch {
            throw ErreurEcoute.transcription(error.localizedDescription)
        }

        let voix = self.voix
        let rendre = self.rendre
        let lecture = Task { [weak self] in
            do {
                for try await resultat in transcripteur.results where resultat.isFinal {
                    let texte = String(resultat.text.characters)
                    let debut = resultat.range.start.seconds
                    let fin = resultat.range.end.seconds
                    guard debut.isFinite, fin.isFinite, let instants = self?.instants(debut, fin) else { continue }
                    rendre(Fragment(voix: voix, debut: instants.debut, fin: instants.fin, texte: texte))
                }
            } catch {
                // Rien à faire de plus : la suite vaut pour une fin avec ou sans erreur.
            }
            // La transcription s'est arrêtée avant la fin de l'appel : la piste ne donnera plus de phrase,
            // même si le son continue d'arriver.
            self?.transcriptionArretee()
        }
        let dejaFermee: Bool = file.sync {
            if self.fermee { return true }
            self.cible = format
            self.suite = suite
            self.analyseur = analyseur
            self.lecture = lecture
            self.debutEcoute = Date()
            self.dernierTampon = Date()
            return false
        }
        if dejaFermee {
            // L'appel a été terminé pendant la préparation : on défait ce qui vient d'être monté.
            suite.finish()
            lecture.cancel()
            await analyseur.cancelAndFinishNow()
            throw CancellationError()
        }
    }

    private func transcriptionArretee() {
        file.async {
            guard !self.fermee, !self.transcriptionFinie else { return }
            self.transcriptionFinie = true
            guard self.vivante else { return }
            self.vivante = false
            self.emettre(.piste(self.voix, vivante: false))
        }
    }

    /// Pause : le son reçu est jeté avant toute analyse. Ce qui se dit alors n'est ni transcrit ni gardé.
    func suspendre(_ oui: Bool) {
        file.async {
            guard !self.fermee, oui != self.suspendue else { return }
            self.suspendue = oui
            if oui { self.sonDuMicro.oublier() }
            // Ce qui a été dit avant la pause est rendu tout de suite, sans attendre la reprise.
            if oui, let analyseur = self.analyseur { Task { try? await analyseur.finalize(through: nil) } }
            if oui, self.detecteur.terminer() != nil { self.emettre(.activite(self.voix, parle: false)) }
        }
    }

    /// L'autre commence ou s'arrête de parler. Aucun son ne passe ici : seulement l'instant, pour ne pas mesurer la
    /// voix d'Antonin pendant que le haut-parleur joue celle de l'autre dans son micro.
    func noterLAutre(parle: Bool, a t: Double) {
        file.async { self.sonDuMicro.noterLAutre(parle: parle, a: t) }
    }

    /// Mesure la voix d'Antonin sur une phrase qu'il vient de dire, et l'envoie au moteur. Le calcul se fait hors du
    /// fil du son. Rien ne se passe pour une phrase de l'autre.
    func mesurer(_ parole: Parole) {
        file.async {
            guard !self.fermee, !self.suspendue, let extrait = self.sonDuMicro.extrait(pour: parole) else { return }
            let emettre = self.emettre
            DispatchQueue.global(qos: .utility).async {
                if let fenetre = extrait.mesurer() { emettre(.mesureVoix(fenetre)) }
            }
        }
    }

    /// Reçoit du son, depuis le fil audio.
    func recevoir(_ echantillons: [Float], hz: Double) {
        file.async { self.traiter(echantillons, hz: hz) }
    }

    private func traiter(_ echantillons: [Float], hz: Double) {
        guard !fermee, hz > 0, !echantillons.isEmpty else { return }
        dernierTampon = Date()
        if !aEntenduDuSon, echantillons.contains(where: { $0 != 0 }) { aEntenduDuSon = true }
        guard !suspendue else { return }
        let fin = horloge()
        sonDuMicro.recevoir(echantillons, hz: hz, de: voix, fin: fin)
        // En pause on n'arrive pas jusqu'ici : ce qui se dit alors n'est pas gardé non plus.
        piste?.recevoir(echantillons, hz: hz, fin: fin)
        for evenement in detecteur.avancer(echantillons, hz: hz) {
            switch evenement {
            case .debut:
                if voix == .toi { temoin.noter() }
                emettre(.activite(voix, parle: true))
            case .fin:
                emettre(.activite(voix, parle: false))
            }
        }
        guard let suite, let tampon = convertir(echantillons, hz: hz) else { return }
        guard case .enqueued = suite.yield(AnalyzerInput(buffer: tampon)) else { return }
        calage.noter(duree: Double(echantillons.count) / hz, fin: fin)
    }

    /// Met le son au format que la transcription attend.
    private func convertir(_ echantillons: [Float], hz: Double) -> AVAudioPCMBuffer? {
        guard let cible,
            let source = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: hz, channels: 1, interleaved: false),
            let entree = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: AVAudioFrameCount(echantillons.count)),
            let voie = entree.floatChannelData
        else { return nil }
        entree.frameLength = AVAudioFrameCount(echantillons.count)
        echantillons.withUnsafeBufferPointer { p in
            if let base = p.baseAddress { voie[0].update(from: base, count: p.count) }
        }
        if convertisseur == nil || convertisseur?.inputFormat != source {
            convertisseur = AVAudioConverter(from: source, to: cible)
        }
        guard let convertisseur else { return nil }
        let capacite = AVAudioFrameCount(Double(echantillons.count) * cible.sampleRate / hz) + 64
        guard let sortie = AVAudioPCMBuffer(pcmFormat: cible, frameCapacity: capacite) else { return nil }
        let donne = Drapeau()
        let statut = convertisseur.convert(to: sortie, error: nil) { _, etat in
            if donne.leve {
                etat.pointee = .noDataNow
                return nil
            }
            donne.leve = true
            etat.pointee = .haveData
            return entree
        }
        guard statut != .error, sortie.frameLength > 0 else { return nil }
        return sortie
    }

    /// Les instants de l'appel qui correspondent à un passage de la transcription.
    private func instants(_ debut: Double, _ fin: Double) -> (debut: Double, fin: Double) {
        return file.sync {
            let instants: (debut: Double, fin: Double) = (self.calage.instant(debut), self.calage.instant(max(debut, fin)))
            return instants
        }
    }

    private func declarer(vivante nouvelle: Bool) {
        file.async {
            guard !self.fermee, nouvelle != self.vivante else { return }
            self.vivante = nouvelle
            self.emettre(.piste(self.voix, vivante: nouvelle))
        }
    }

    /// À appeler une fois par seconde : la piste donne-t-elle encore quelque chose ?
    ///
    /// Trois pannes : le son n'arrive plus du tout (périphérique changé, prise perdue), la transcription s'est
    /// arrêtée, ou le Mac donne du silence parfait depuis le début à la place du son (autorisation refusée).
    /// Pour le son du Mac, ce silence parfait n'est une panne qu'une fois qu'Antonin a parlé : avant d'entrer
    /// dans la réunion, le Mac ne joue rien et c'est normal.
    /// Un silence après du vrai son n'est pas une panne ici : c'est le moteur qui juge un silence trop long.
    func surveiller() {
        file.async {
            guard !self.fermee else { return }
            let maintenant = Date()
            let plusRien = maintenant.timeIntervalSince(self.dernierTampon) > 3
            var jamaisRien = false
            if !self.aEntenduDuSon {
                if self.voix == .toi {
                    jamaisRien = maintenant.timeIntervalSince(self.debutEcoute) > 6
                } else if let parole = self.temoin.premiereParole {
                    jamaisRien = maintenant.timeIntervalSince(max(parole, self.debutEcoute)) > 20
                }
            }
            let nouvelle = !(plusRien || jamaisRien || self.transcriptionFinie)
            guard nouvelle != self.vivante else { return }
            self.vivante = nouvelle
            self.emettre(.piste(self.voix, vivante: nouvelle))
        }
    }

    /// Ferme l'entrée du son : plus rien n'est émis après, sauf les derniers mots de la transcription.
    private func fermer() -> (analyseur: SpeechAnalyzer?, lecture: Task<Void, Never>?) {
        return file.sync {
            if !self.fermee {
                self.fermee = true
                self.sonDuMicro.oublier()
                self.piste?.fermer()
                self.piste = nil
                if self.detecteur.terminer() != nil { self.emettre(.activite(self.voix, parle: false)) }
            }
            self.suite?.finish()
            self.suite = nil
            let reste: (analyseur: SpeechAnalyzer?, lecture: Task<Void, Never>?) = (self.analyseur, self.lecture)
            self.analyseur = nil
            self.lecture = nil
            return reste
        }
    }

    /// Fin de l'appel : laisse à la transcription le temps de rendre les derniers mots (quatre secondes au plus).
    func terminer() async {
        let reste = fermer()
        let analyseur = reste.analyseur
        let lecture = reste.lecture
        let derniersMots = Task {
            try? await analyseur?.finalizeAndFinishThroughEndOfInput()
            if let lecture { await lecture.value }
        }
        let aTemps = await attendre(derniersMots, auPlus: 4)
        lecture?.cancel()
        if !aTemps {
            // La transcription traîne : on l'arrête pour de bon, elle ne doit pas calculer pendant l'appel suivant.
            derniersMots.cancel()
            if let analyseur {
                Task { await analyseur.cancelAndFinishNow() }
            }
        }
    }

    /// Arrêt sec : on n'attend pas les derniers mots.
    func annuler() {
        let reste = fermer()
        reste.lecture?.cancel()
        if let analyseur = reste.analyseur {
            Task { await analyseur.cancelAndFinishNow() }
        }
    }
}

/// L'écoute d'un appel : elle rend au moteur des événements prêts à l'emploi.
@MainActor
public final class EcouteDirecte {
    private enum Message: Sendable {
        case evenement(Evenement)
        case fragment(Fragment)
    }

    /// Appelé pour chaque événement, dans l'ordre : activité d'une voix, phrase transcrite, piste perdue ou revenue.
    public var surEvenement: (@MainActor (Evenement) -> Void)?

    private let debut: Date
    private var decoupeur = Decoupeur()
    private var chaines: [ChaineVoix] = []
    private let micro = Micro()
    private let sonDuMac = SonDuMac()
    private var garde: Task<Void, Never>?
    private var consommation: Task<Void, Never>?
    private var messages: AsyncStream<Message>.Continuation?
    private var active = false
    /// Vrai dès qu'on a demandé l'arrêt, même pendant le démarrage : une écoute ne sert qu'une fois.
    private var arretee = false

    /// En pause, le son n'est plus analysé ni transcrit : ce qui se dit alors ne laisse aucune trace.
    public var enPause = false {
        didSet {
            guard enPause != oldValue else { return }
            for chaine in chaines { chaine.suspendre(enPause) }
        }
    }

    /// Le dossier où garder le son de l'appel (`audio-toi.wav`, `audio-eux.wav`). `nil` : rien n'est gardé.
    /// À régler avant `demarrer()`.
    public var dossierAudio: URL?

    /// `debut` : le début de l'appel. Tous les instants rendus sont comptés depuis lui.
    public init(debut: Date) {
        self.debut = debut
    }

    /// Cesse de garder le son. `effacer` supprime ce qui a été gardé : l'appel est un entretien.
    public func cesserDeGarder(effacer: Bool) {
        let dossier = dossierAudio
        dossierAudio = nil
        for chaine in chaines { chaine.cesserDeGarder(effacer: effacer) }
        guard effacer, let dossier else { return }
        for nom in Enregistrement.pistes.values {
            for ext in Enregistrement.extensions { try? FileManager.default.removeItem(at: dossier.appendingPathComponent("\(nom).\(ext)")) }
        }
    }

    /// Ferme les pistes et les compresse (hors du fil principal). À appeler une fois l'écoute terminée.
    public static func compresserLesPistes(dans dossier: URL) {
        DispatchQueue.global(qos: .utility).async {
            for nom in Enregistrement.pistes.values {
                let wav = dossier.appendingPathComponent("\(nom).wav")
                if FileManager.default.fileExists(atPath: wav.path) { PisteAudio.compresser(wav) }
            }
        }
    }

    /// Transcrit un fichier audio déjà enregistré (un mémo du Dictaphone, par exemple), sur le Mac, avec le même
    /// modèle que pendant un appel. Rien ne part ailleurs. Renvoie les phrases avec leur instant dans le fichier.
    public static func transcrire(fichier url: URL) async throws -> [(debut: Double, fin: Double, texte: String)] {
        let transcripteur = try await nouveauTranscripteur()
        guard await etatDuModele(transcripteur) == .installed else { throw ErreurEcoute.modeleAbsent }
        let fichier: AVAudioFile
        do { fichier = try AVAudioFile(forReading: url) } catch { throw ErreurEcoute.transcription("fichier audio illisible : \(url.lastPathComponent)") }
        let analyseur = SpeechAnalyzer(modules: [transcripteur])
        let lecture = Task { () -> [(debut: Double, fin: Double, texte: String)] in
            var phrases: [(debut: Double, fin: Double, texte: String)] = []
            for try await resultat in transcripteur.results where resultat.isFinal {
                let texte = String(resultat.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !texte.isEmpty else { continue }
                phrases.append((resultat.range.start.seconds, resultat.range.end.seconds, texte))
            }
            return phrases
        }
        do {
            if let fin = try await analyseur.analyzeSequence(from: fichier) {
                try await analyseur.finalizeAndFinish(through: fin)
            } else {
                await analyseur.cancelAndFinishNow()
            }
        } catch {
            lecture.cancel()
            throw ErreurEcoute.transcription(error.localizedDescription)
        }
        return try await lecture.value
    }

    /// Le transcripteur d'Apple pour le français. Ne télécharge rien.
    static func nouveauTranscripteur() async throws -> SpeechTranscriber {
        guard SpeechTranscriber.isAvailable else { throw ErreurEcoute.transcription("indisponible sur ce Mac") }
        guard let langue = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "fr-FR")) else {
            throw ErreurEcoute.transcription("le français n'est pas pris en charge")
        }
        return SpeechTranscriber(locale: langue, transcriptionOptions: [], reportingOptions: [.fastResults], attributeOptions: [])
    }

    /// L'état du modèle français, sans rien télécharger.
    ///
    /// L'inventaire d'Apple a déjà répondu à tort « pas installé » dans une app ouverte depuis longtemps (appel du 28/12,
    /// 11 h 06 : sept minutes perdues, quitter et relancer avait suffi). On n'accepte donc un « non » qu'après avoir
    /// réservé la langue pour cette app, redemandé avec un transcripteur neuf, et pris un second avis : la langue est
    /// dans la liste des modèles installés et Apple n'a rien à installer pour elle.
    static func etatDuModele(_ premier: SpeechTranscriber? = nil) async -> AssetInventory.Status {
        var dernier = AssetInventory.Status.unsupported
        for essai in 0..<3 {
            let neuf = try? await nouveauTranscripteur()
            guard let transcripteur = essai == 0 ? (premier ?? neuf) : neuf else { return .unsupported }
            dernier = await AssetInventory.status(forModules: [transcripteur])
            if dernier == .installed || dernier == .unsupported { return dernier }
            if essai == 0, let langue = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "fr-FR")) {
                _ = try? await AssetInventory.reserve(locale: langue)
                let installees = await SpeechTranscriber.installedLocales.map { $0.identifier(.bcp47) }
                if installees.contains(langue.identifier(.bcp47)) {
                    do {
                        if try await AssetInventory.assetInstallationRequest(supporting: [transcripteur]) == nil { return .installed }
                    } catch {}
                }
            }
            try? await Task.sleep(nanoseconds: 600_000_000)
        }
        return dernier
    }

    /// L'état du modèle de transcription, lu sans rien demander ni télécharger.
    /// Le français est pris en charge mais son modèle n'est pas encore sur ce Mac.
    public static func transcriptionManque() async -> Bool {
        guard let transcripteur = try? await nouveauTranscripteur() else { return false }
        return await etatDuModele(transcripteur) == .supported
    }

    /// L'état du modèle français, pour le contrôle d'avant appel. Ne télécharge rien.
    public static func modele() async -> Verification.Modele {
        guard let transcripteur = try? await nouveauTranscripteur() else { return .indisponible }
        switch await etatDuModele(transcripteur) {
        case .installed: return .installe
        case .downloading: return .telechargement
        case .supported: return .aInstaller
        case .unsupported: return .indisponible
        @unknown default: return .indisponible
        }
    }

    public static func etatTranscription() async -> String {
        guard let transcripteur = try? await nouveauTranscripteur() else { return "indisponible sur ce Mac ou pour le français" }
        switch await etatDuModele(transcripteur) {
        case .installed: return "modèle français installé"
        case .downloading: return "modèle français en cours de téléchargement"
        case .supported: return "modèle français à installer (menu de l'app, « Installer la transcription en français »)"
        case .unsupported: return "non prise en charge"
        @unknown default: return "état inconnu"
        }
    }

    /// Télécharge et installe le modèle de transcription en français. À lancer par Antonin, une fois.
    public static func installerTranscription() async throws -> String {
        let transcripteur = try await nouveauTranscripteur()
        if await AssetInventory.status(forModules: [transcripteur]) == .installed { return "Le modèle français est déjà installé." }
        guard let demande = try await AssetInventory.assetInstallationRequest(supporting: [transcripteur]) else {
            return "Rien à installer."
        }
        try await demande.downloadAndInstall()
        return "Modèle français installé."
    }

    /// Démarre l'écoute. La première fois, macOS demande le micro, puis l'enregistrement du son du Mac.
    public func demarrer() async throws {
        guard !active else { return }
        guard !arretee else { throw CancellationError() }
        guard await AVCaptureDevice.requestAccess(for: .audio) else { throw ErreurEcoute.microRefuse }
        // L'appel a pu être terminé pendant la question de macOS : on ne démarre rien.
        guard !arretee else { throw CancellationError() }

        let (flux, messages) = AsyncStream<Message>.makeStream()
        self.messages = messages
        consommation = Task { @MainActor [weak self] in
            for await message in flux { self?.traiter(message) }
        }

        let debut = self.debut
        let horloge: @Sendable () -> Double = { Date().timeIntervalSince(debut) }
        let temoin = Temoin()
        let toi = ChaineVoix(
            voix: .toi, temoin: temoin, horloge: horloge, emettre: { messages.yield(.evenement($0)) },
            rendre: { messages.yield(.fragment($0)) })
        let eux = ChaineVoix(
            voix: .eux, temoin: temoin, horloge: horloge, emettre: { messages.yield(.evenement($0)) },
            rendre: { messages.yield(.fragment($0)) })
        chaines = [toi, eux]
        do {
            try await toi.preparer()
            guard !arretee else { throw CancellationError() }
            try await eux.preparer()
            guard !arretee else { throw CancellationError() }
            // Une pause demandée pendant la préparation vaut dès le premier son, pas une fois l'écoute lancée.
            if enPause { for chaine in chaines { chaine.suspendre(true) } }
            if let dossierAudio {
                for chaine in [toi, eux] {
                    if let nom = Enregistrement.pistes[chaine.voix] { chaine.garder(dans: dossierAudio.appendingPathComponent(nom + ".wav")) }
                }
            }
            try micro.demarrer { echantillons, hz in toi.recevoir(echantillons, hz: hz) }
            // Refusé : on le dit tout de suite, au lieu d'ouvrir une prise de son qui ne rendrait que du silence.
            if Autorisations.etatSonDuMac == .refusee { throw ErreurEcoute.sonDuMacRefuse }
            // Hors du fil principal : si macOS pose encore sa question ici, l'app continue de répondre pendant ce temps.
            let sonDuMac = self.sonDuMac
            try await Task.detached(priority: .userInitiated) {
                try sonDuMac.demarrer { echantillons, hz in eux.recevoir(echantillons, hz: hz) }
            }.value
            guard !arretee else { throw CancellationError() }
        } catch {
            // Les deux voix sont défaites ici aussi : un arrêt demandé pendant la préparation a déjà vidé `chaines`.
            toi.annuler()
            eux.annuler()
            arreter()
            throw error
        }
        active = true

        garde = Task { @MainActor [weak self] in
            var tour = 0
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard let self, self.active else { return }
                tour += 1
                if tour % 4 == 0 { for chaine in self.chaines { chaine.surveiller() } }
                self.vider()
            }
        }
    }

    private func traiter(_ message: Message) {
        switch message {
        case .evenement(let evenement):
            if case .activite(.eux, let parle) = evenement {
                let t = Date().timeIntervalSince(debut)
                voixDAntonin?.noterLAutre(parle: parle, a: t)
                decoupeur.noterLAutre(parle: parle, a: t)
            }
            surEvenement?(evenement)
        case .fragment(let fragment):
            for parole in decoupeur.recevoir(fragment) { rendre(parole) }
        }
    }

    /// La chaîne du micro : la seule dont le son sert à mesurer une voix.
    private var voixDAntonin: ChaineVoix? { chaines.first { $0.voix == .toi } }

    /// Donne une phrase au moteur ; si elle est d'Antonin, sa voix est mesurée ensuite.
    private func rendre(_ parole: Parole) {
        surEvenement?(.parole(parole))
        if parole.voix == .toi { voixDAntonin?.mesurer(parole) }
    }

    /// Rend les phrases restées ouvertes dès que leur voix s'est tue.
    private func vider() {
        for parole in decoupeur.vider(a: Date().timeIntervalSince(debut)) { rendre(parole) }
    }

    /// Fin de l'appel : coupe les prises de son, attend les derniers mots, puis rend tout ce qui reste.
    public func terminer() async {
        arretee = true
        guard active else {
            arreter()
            return
        }
        active = false
        garde?.cancel()
        micro.arreter()
        sonDuMac.arreter()
        let chaines = self.chaines
        self.chaines = []
        await withTaskGroup(of: Void.self) { groupe in
            for chaine in chaines { groupe.addTask { await chaine.terminer() } }
        }
        messages?.finish()
        if let consommation { await consommation.value }
        for parole in decoupeur.terminer() { surEvenement?(.parole(parole)) }
    }

    /// Arrêt sec, sans attendre la transcription.
    public func arreter() {
        arretee = true
        active = false
        garde?.cancel()
        micro.arreter()
        sonDuMac.arreter()
        for chaine in chaines { chaine.annuler() }
        chaines = []
        messages?.finish()
    }
}
