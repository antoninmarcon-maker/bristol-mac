import Foundation
import BristolCoeur

/// Écrit une voix de l'appel dans un fichier WAV (16 bits, une voie), au fil du son, calée sur l'horloge de l'appel.
/// Le fichier reste lisible si l'app s'arrête net : son en-tête est remis à jour toutes les deux secondes.
public final class PisteAudio: @unchecked Sendable {
    public let url: URL
    private let fichier: FileHandle
    private var calage = CalagePiste()
    private var octets = 0
    private var dernierEnTete = 0
    private var fermee = false
    private let verrou = NSLock()

    public init?(vers url: URL) {
        self.url = url
        guard FileManager.default.createFile(atPath: url.path, contents: Self.enTete(octets: 0)),
            let fichier = try? FileHandle(forWritingTo: url)
        else { return nil }
        self.fichier = fichier
        _ = try? fichier.seekToEnd()
    }

    static func enTete(octets: Int) -> Data {
        var d = Data()
        func u32(_ v: Int) { var x = UInt32(truncatingIfNeeded: v).littleEndian; d.append(Data(bytes: &x, count: 4)) }
        func u16(_ v: Int) { var x = UInt16(truncatingIfNeeded: v).littleEndian; d.append(Data(bytes: &x, count: 2)) }
        let hz = Int(Enregistrement.hz)
        d.append(Data("RIFF".utf8)); u32(36 + octets); d.append(Data("WAVE".utf8))
        d.append(Data("fmt ".utf8)); u32(16); u16(1); u16(1); u32(hz); u32(hz * 2); u16(2); u16(16)
        d.append(Data("data".utf8)); u32(octets)
        return d
    }

    /// Reçoit un paquet de son qui finit à `fin` secondes d'appel.
    public func recevoir(_ echantillons: [Float], hz: Double, fin: Double) {
        let paquet = CalagePiste.ramener(echantillons, de: hz, a: Enregistrement.hz)
        verrou.lock()
        defer { verrou.unlock() }
        guard !fermee, !paquet.isEmpty else { return }
        let pose = calage.poser(paquet, fin: fin)
        var data = Data(count: pose.silence * 2)
        data.reserveCapacity((pose.silence + pose.son.count) * 2)
        for e in pose.son {
            var v = Int16(max(-1, min(1, e)) * 32767).littleEndian
            data.append(Data(bytes: &v, count: 2))
        }
        try? fichier.write(contentsOf: data)
        octets += data.count
        if octets - dernierEnTete > Int(Enregistrement.hz) * 4 { ecrireEnTete() }
    }

    private func ecrireEnTete() {
        dernierEnTete = octets
        try? fichier.seek(toOffset: 0)
        try? fichier.write(contentsOf: Self.enTete(octets: octets))
        _ = try? fichier.seekToEnd()
    }

    /// Ferme le fichier. Renvoie sa durée en secondes.
    @discardableResult public func fermer() -> Double {
        verrou.lock()
        defer { verrou.unlock() }
        guard !fermee else { return Double(octets) / 2 / Enregistrement.hz }
        fermee = true
        ecrireEnTete()
        try? fichier.close()
        return Double(octets) / 2 / Enregistrement.hz
    }

    /// Compresse un WAV fini en AAC (`.m4a`, environ 15 Mo par heure et par voix) avec l'outil du Mac, puis retire
    /// le WAV. En cas d'échec le WAV reste : rien n'est perdu.
    @discardableResult public static func compresser(_ wav: URL) -> URL? {
        let m4a = wav.deletingPathExtension().appendingPathExtension("m4a")
        let outil = Process()
        outil.executableURL = URL(fileURLWithPath: "/usr/bin/afconvert")
        outil.arguments = ["-f", "m4af", "-d", "aac", "-b", "32000", wav.path, m4a.path]
        outil.standardOutput = FileHandle.nullDevice
        outil.standardError = FileHandle.nullDevice
        do { try outil.run() } catch { return nil }
        outil.waitUntilExit()
        guard outil.terminationStatus == 0, FileManager.default.fileExists(atPath: m4a.path) else {
            try? FileManager.default.removeItem(at: m4a)
            return nil
        }
        try? FileManager.default.removeItem(at: wav)
        return m4a
    }
}
