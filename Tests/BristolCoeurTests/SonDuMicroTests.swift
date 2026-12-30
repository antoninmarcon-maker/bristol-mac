import Foundation
import Testing

@testable import BristolCoeur

/// Une « voix » de synthèse : un son tenu à cette hauteur, coupé par un blanc si on en demande un.
private func note(_ hauteur: Double, secondes: Double, hz: Double, blanc: Range<Double> = 0..<0) -> [Float] {
    (0..<Int(secondes * hz)).map { k in
        let t = Double(k) / hz
        return blanc.contains(t) ? 0 : Float(0.4 * sin(2 * .pi * hauteur * t))
    }
}

/// Ce que l'app mesure de la voix d'Antonin, et surtout ce qui n'y entre jamais.
@Suite struct SonDuMicroTests {
    let hz = 48000.0

    /// Donne un son par petits tampons, comme le fait la capture.
    private func donner(_ m: inout SonDuMicro, _ son: [Float], de voix: Voix, depuis debut: Double) {
        let taille = 4800
        for i in stride(from: 0, to: son.count, by: taille) {
            let bout = Array(son[i..<min(i + taille, son.count)])
            m.recevoir(bout, hz: hz, de: voix, fin: debut + Double(i + bout.count) / hz)
        }
    }

    @Test func laPhraseDAntoninDonneDebitSilencesEtHauteur() throws {
        var m = SonDuMicro()
        donner(&m, note(120, secondes: 10, hz: hz, blanc: 4..<6), de: .toi, depuis: 5)
        let f = try #require(m.extrait(pour: toi(5, 15, phraseDe(30)))?.mesurer())
        #expect(f.debut == 5 && f.fin == 15)
        #expect(abs((f.hauteur ?? 0) - 120) < 3, "\(f)")
        #expect(abs((f.partSilence ?? 0) - 0.2) < 0.02, "\(f)")
        #expect(abs((f.debit ?? 0) - 180) < 6, "\(f)")
    }

    @Test func rienDeLaPisteDeLAutreNYEntre() throws {
        // Seule la piste de l'autre donne du son : il n'y a rien, ni en mémoire ni à mesurer.
        var m = SonDuMicro()
        donner(&m, note(230, secondes: 10, hz: hz), de: .eux, depuis: 0)
        #expect(m.secondes == 0)
        #expect(m.extrait(pour: eux(0, 10, phraseDe(30))) == nil)
        #expect(m.extrait(pour: toi(0, 10, phraseDe(30))) == nil)

        // Les deux pistes arrivent mêlées, tampon par tampon : la mesure est, au chiffre près, celle du micro seul.
        let micro = note(120, secondes: 10, hz: hz, blanc: 3..<4)
        var seul = SonDuMicro()
        donner(&seul, micro, de: .toi, depuis: 0)
        var deux = SonDuMicro()
        let autre = note(230, secondes: 10, hz: hz)
        for i in stride(from: 0, to: micro.count, by: 4800) {
            let fin = Double(i + 4800) / hz
            deux.recevoir(Array(autre[i..<i + 4800]), hz: hz, de: .eux, fin: fin)
            deux.recevoir(Array(micro[i..<i + 4800]), hz: hz, de: .toi, fin: fin)
        }
        let a = try #require(seul.extrait(pour: toi(0, 10, phraseDe(30)))?.mesurer())
        let b = try #require(deux.extrait(pour: toi(0, 10, phraseDe(30)))?.mesurer())
        #expect(a == b)
        #expect(deux.secondes == seul.secondes)
        // Une phrase de l'autre ne donne rien, même quand le micro d'Antonin a du son au même moment.
        #expect(deux.extrait(pour: eux(0, 10, phraseDe(30))) == nil)
    }

    @Test func siLAutreParleEnMemeTempsLaPhraseNEstPasMesuree() {
        var m = SonDuMicro()
        donner(&m, note(120, secondes: 20, hz: hz), de: .toi, depuis: 0)
        m.noterLAutre(parle: true, a: 12)
        // Il parle encore : tout ce qui suit est écarté.
        #expect(m.extrait(pour: toi(10, 15, phraseDe(14))) == nil)
        m.noterLAutre(parle: false, a: 14)
        #expect(m.extrait(pour: toi(10, 15, phraseDe(14))) == nil)
        #expect(m.extrait(pour: toi(2, 9, phraseDe(14))) != nil)
        #expect(m.extrait(pour: toi(14, 19, phraseDe(14))) != nil)
    }

    @Test func unTrouOuUnePauseNeSeMesurentPas() {
        var m = SonDuMicro()
        donner(&m, note(120, secondes: 4, hz: hz), de: .toi, depuis: 0)
        donner(&m, note(120, secondes: 4, hz: hz), de: .toi, depuis: 7)
        #expect(m.extrait(pour: toi(2, 9, phraseDe(14))) == nil)
        #expect(m.extrait(pour: toi(7, 11, phraseDe(14))) != nil)
        // Une phrase trop courte n'apprend rien.
        #expect(m.extrait(pour: toi(7, 8, "Oui, voilà.")) == nil)
        m.oublier()
        #expect(m.secondes == 0)
        #expect(m.extrait(pour: toi(7, 11, phraseDe(14))) == nil)
    }

    @Test func laMemoireResteCourte() {
        var m = SonDuMicro()
        for k in 0..<120 { m.recevoir([Float](repeating: 0.1, count: 16000), hz: 16000, de: .toi, fin: Double(k + 1)) }
        #expect(m.secondes <= SonDuMicro.garde + 6)
        #expect(m.secondes >= SonDuMicro.garde)
        // Une autre cadence (casque branché) ouvre un passage neuf, sans rien mélanger.
        m.recevoir([Float](repeating: 0.1, count: 44100), hz: 44100, de: .toi, fin: 121)
        #expect(m.secondes >= SonDuMicro.garde)
    }

    private func phraseDe(_ mots: Int) -> String { Array(repeating: "mot", count: mots).joined(separator: " ") }
}
