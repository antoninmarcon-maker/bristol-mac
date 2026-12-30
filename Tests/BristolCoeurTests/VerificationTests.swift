import Foundation
import Testing

@testable import BristolCoeur

/// Le contrôle d'avant appel, et ce que l'app dit d'elle-même au terminal. Chaque essai rejoue un défaut du 28/12/2026.
@Suite struct VerificationTests {
    private let toutBon = Verification.Constats(micro: .accordee, sonDuMac: .accordee, modele: .installe, dossier: .accessible)
    private let unMatin = Date(timeIntervalSince1970: 1_798_450_000)

    @Test func quandRienNeManqueLAppEstPrete() {
        let v = Verification(toutBon)
        #expect(v.pret)
        #expect(v.resume == "Prêt à suivre un appel.")
        #expect(v.rapport.last == "PRÊT : Bristol peut suivre un appel.")
        #expect(v.premierGeste == nil)
        #expect(!v.aDemander)
    }

    /// Le 28/12, le modèle français manquait et rien ne le disait à l'ouverture.
    @Test func leModeleAbsentEstDitAvecLeGesteAFaire() {
        var constats = toutBon
        constats.modele = .aInstaller
        let v = Verification(constats)
        #expect(!v.pret)
        #expect(v.resume == "Il manque : la transcription.")
        #expect(v.premierGeste?.contains("Installer la transcription en français") == true)
        #expect(v.rapport.contains { $0.hasPrefix("MANQUE Transcription") })
        #expect(v.rapport.last == "PAS PRÊT. Il manque : la transcription.")
    }

    /// Une autorisation que macOS n'a pas encore demandée n'est pas « prête » : la question tomberait en plein appel.
    @Test func uneAutorisationPasEncoreDemandeeCompteCommeUnManque() {
        var constats = toutBon
        constats.sonDuMac = .pasDemandee
        constats.micro = .refusee
        let v = Verification(constats)
        #expect(!v.pret)
        #expect(v.aDemander)
        #expect(v.resume == "Il manque : le micro, le son du Mac.")
        // Refusé : on dit où le rallumer. Pas demandé : on dit comment faire poser la question.
        #expect(v.manques[0].geste?.contains("Micro : allume Bristol") == true)
        #expect(v.manques[1].geste == Verification.gesteDemander)
    }

    @Test func ceQuOnNePeutPasSavoirDAvanceNeBloquePas() {
        var constats = toutBon
        constats.sonDuMac = .inconnue
        constats.dossier = .jamaisUtilise
        let v = Verification(constats)
        #expect(v.pret)
        #expect(v.rapport.filter { $0.hasPrefix("?") }.count == 2)
    }

    @Test func macOSQuiAttendUneReponseEstDit() {
        var constats = toutBon
        constats.dossier = .attente
        let v = Verification(constats)
        #expect(!v.pret)
        #expect(v.rapport.contains { $0.hasPrefix("ATTEND Dossier des appels") })
        #expect(v.premierGeste == "Réponds « Autoriser » à la fenêtre de macOS.")
    }

    @Test func leControleSEcritEtSeRelit() throws {
        var constats = toutBon
        constats.micro = .pasDemandee
        let dossier = try dossierTemporaire()
        defer { try? FileManager.default.removeItem(at: dossier) }
        let url = EtatApp.fichier(identifiant: "essai", bibliotheque: dossier)
        let etat = EtatApp(phase: .repos, verification: Verification(constats), jeton: "42", quand: unMatin, pid: 7)
        #expect(etat.ecrire(url))
        #expect(EtatApp.lire(url) == etat)
        #expect(EtatApp.lire(dossier.appendingPathComponent("absent.json")) == nil)
    }

    // MARK: `bristol etat` dit ce que l'app fait, pas ce qui traîne sur le disque

    private let ligneFiche = "Aucune fiche prête : appel sans objectifs"

    @Test func appFermeeRienNEstSuivi() {
        #expect(EtatApp.rapport(ouverte: false, etat: nil, repond: false, fiche: ligneFiche) == ["Bristol n'est pas ouvert.", "Aucun appel en cours.", ligneFiche])
        // Même si son dernier état écrit parlait d'un appel : l'app ne tourne plus.
        let vieux = EtatApp(phase: .appel, dossier: "/x/2026-12-28_1045")
        #expect(EtatApp.rapport(ouverte: false, etat: vieux, repond: false, fiche: ligneFiche)[1] == "Aucun appel en cours.")
    }

    @Test func auReposElleLeDitEtRedonneLaFiche() {
        let lignes = EtatApp.rapport(ouverte: true, etat: EtatApp(phase: .repos), repond: true, fiche: ligneFiche)
        #expect(lignes == ["Bristol est ouvert.", "Aucun appel en cours.", ligneFiche])
    }

    @Test func auReposElleDitAussiCeQuiManque() {
        var constats = toutBon
        constats.modele = .aInstaller
        let lignes = EtatApp.rapport(ouverte: true, etat: EtatApp(phase: .repos, verification: Verification(constats)), repond: true, fiche: ligneFiche)
        #expect(lignes.contains("Il manque : la transcription."))
    }

    @Test func unAppelSuiviDonneSonDossier() {
        let etat = EtatApp(phase: .appel, dossier: "/x/2026-12-28_1100")
        #expect(EtatApp.rapport(ouverte: true, etat: etat, repond: true, fiche: ligneFiche) == ["Bristol est ouvert.", "Un appel est suivi.", "DOSSIER=/x/2026-12-28_1100"])
        #expect(etat.enCours)
    }

    /// Le 28/12, la fenêtre de macOS « son du Mac » était cachée : l'app semblait suivre l'appel, elle attendait.
    @Test func pendantQueMacOSAttendRienNEstDitSuivi() {
        let etat = EtatApp(phase: .attente, detail: "l'autorisation d'écouter le son du Mac")
        let lignes = EtatApp.rapport(ouverte: true, etat: etat, repond: true, fiche: ligneFiche)
        #expect(lignes[1] == "Bristol attend ta réponse à une fenêtre de macOS : l'autorisation d'écouter le son du Mac. Rien n'est encore suivi.")
        #expect(!lignes.contains { $0.hasPrefix("DOSSIER=") })
        #expect(!etat.enCours)
    }

    @Test func uneAppFigeeEstDiteFigee() {
        let etat = EtatApp(phase: .attente, detail: "l'accès au dossier Documents")
        let lignes = EtatApp.rapport(ouverte: true, etat: etat, repond: false, fiche: ligneFiche)
        #expect(lignes[0] == "Bristol est ouvert mais ne répond pas.")
        #expect(lignes[1].contains("l'accès au dossier Documents"))
        #expect(!lignes.contains("Un appel est suivi."))
    }

    @Test func lAppelDEssaiNEstPasUnAppelSuivi() {
        let lignes = EtatApp.rapport(ouverte: true, etat: EtatApp(phase: .essai, dossier: "/tmp/e"), repond: true, fiche: ligneFiche)
        #expect(lignes[1] == "L'appel d'essai est rejoué : rien n'est écouté.")
        #expect(lignes[2] == "DOSSIER=/tmp/e")
    }

    // MARK: Un appel interrompu vide ne bloque rien

    /// Le 28/12 : l'app quittée en plein démarrage laissait un dossier sans une phrase, que tout prenait pour un appel suivi.
    @Test func unAppelSansUnePhraseNEstNiInterrompuNiSuivi() throws {
        let dossier = try dossierTemporaire()
        defer { try? FileManager.default.removeItem(at: dossier) }
        let magasin = Magasin(racine: dossier)
        let ecriture = try magasin.ouvrir(.libre(), date: unMatin)
        #expect(magasin.interrompue() == nil)
        // Le son a commencé d'arriver, l'app a battu, mais personne n'a rien dit.
        ecriture.consigner(Horodate(1, .activite(.toi, parle: true)))
        ecriture.consigner(Horodate(2, .piste(.eux, vivante: false)))
        ecriture.consigner(Horodate(3, .tic))
        #expect(magasin.interrompue() == nil)
        // Dès qu'une phrase est écrite, il y a quelque chose à reprendre.
        ecriture.consigner(Horodate(4, .parole(toi(3, 4, "Bonjour."))))
        #expect(magasin.interrompue()?.dossier.lastPathComponent == ecriture.dossier.lastPathComponent)
    }

    // MARK: Un appel suivi se voit, même sans objectifs

    /// Le 28/12 : un appel lancé sans fiche ne montrait qu'un point rouge, noir sur noir. Antonin ne l'a pas vu.
    @Test func unAppelSansFicheDitQuIlEstSuivi() {
        var s = Seance(.libre(), conseillerPresent: false)
        _ = s.recevoir(.tic, a: 1)
        let debut = Affiche(EtatSeance(s))
        #expect(debut.accueil == Affiche.Fin(titre: "Je suis l'appel", detail: "Sans fiche : pas d'objectifs à suivre"))
        #expect(debut.mot == "à l'écoute")
        #expect(debut.phrase.hasPrefix("Je suis l'appel."))
        // L'accueil se retire, le mot reste tout l'appel à côté de la lampe.
        _ = s.recevoir(.tic, a: Affiche.dureeAccueil + 1)
        let suite = Affiche(EtatSeance(s))
        #expect(suite.accueil == nil)
        #expect(suite.mot == "à l'écoute")
        // En pause, la lampe dit déjà « pause » : pas de mot en double.
        _ = s.recevoir(.commande(.pause), a: 20)
        #expect(Affiche(EtatSeance(s)).mot == nil)
    }

    @Test func avecUneFicheLAccueilDonneLesObjectifsEtLaDuree() {
        var s = Seance(fiche([budget], duree: 1800), conseillerPresent: false)
        _ = s.recevoir(.tic, a: 2)
        let a = Affiche(EtatSeance(s))
        #expect(a.accueil?.detail == "1 objectif · 30 min prévues")
        // Les objectifs sont déjà écrits à côté de la lampe : pas de mot en plus.
        #expect(a.mot == nil)
    }

    @Test func tantQueLeSonNEstPasOuvertLaCasquetteNeDitPasQuElleSuit() {
        let s = Seance(.libre(), conseillerPresent: false)
        #expect(Affiche(EtatSeance(s), demarrage: true).accueil?.titre == "Je démarre l'écoute")
    }

    @Test func uneAnnonceHorsAppelALaFormeDUneCarteDeFin() {
        let a = Affiche(annonce: "Bristol n'est pas prêt", detail: "Il manque : la transcription.")
        #expect(a.fin == Affiche.Fin(titre: "Bristol n'est pas prêt", detail: "Il manque : la transcription."))
        #expect(a.objectifs.isEmpty && a.note == nil && a.accueil == nil)
        #expect(a.phrase == "Bristol n'est pas prêt. Il manque : la transcription..")
    }
}

/// Le personnage de l'encoche : une posture par situation, décidée dans le cœur.
@Suite struct PostureTests {
    private func etat(_ regler: (inout EtatSeance) -> Void = { _ in }) -> EtatSeance {
        var e = EtatSeance(Seance(.libre(), conseillerPresent: false))
        e.t = 60
        regler(&e)
        return e
    }

    @Test func ilRegardeCeluiQuiParle() {
        #expect(Affiche(etat()).posture == .ecoute(.devant))
        #expect(Affiche(etat { $0.toiParle = true }).posture == .ecoute(.toi))
        #expect(Affiche(etat { $0.euxParle = true }).posture == .ecoute(.eux))
        #expect(Affiche(etat { $0.toiParle = true; $0.euxParle = true }).posture == .ecoute(.eux))
    }

    @Test func ilDortEnPauseEtSalueALaFin() {
        #expect(Affiche(etat { $0.enPause = true }).posture == .dort)
        #expect(Affiche(etat { $0.terminee = true }).posture == .salue)
    }

    @Test func ilArriveAuDebutDeLAppelEtPourUneAnnonce() {
        #expect(Affiche(etat { $0.t = 2 }).posture == .arrive)
        #expect(Affiche(annonce: "Bristol n'est pas prêt", detail: "Il manque : le micro.").posture == .arrive)
    }

    @Test func ilSInquieteQuandUneVoixManque() {
        #expect(Affiche(etat { $0.euxCoupe = true }).posture == .inquiet)
    }
}

/// Ce que la relecture du 28/12 a trouvé dans l'état publié par l'app.
@Suite struct EtatPublieTests {
    /// Deux commandes lancées en même temps retrouvent chacune leur réponse.
    @Test func chaqueQuestionRetrouveSaReponse() {
        var etat = EtatApp(phase: .repos, jeton: "b")
        etat.jetons = ["a", "b"]
        #expect(etat.repondA("a"))
        #expect(etat.repondA("b"))
        #expect(!etat.repondA("c"))
        #expect(EtatApp(phase: .repos, jeton: "seul").repondA("seul"))
    }

    /// Tant qu'un compte rendu s'écrit, l'app ne se dit pas libre : l'installeur ne la ferme pas.
    @Test func unCompteRenduEnCoursNEstPasUnReposLibre() {
        var etat = EtatApp(phase: .repos)
        etat.redaction = true
        let lignes = EtatApp.rapport(ouverte: true, etat: etat, repond: true, fiche: "Aucune fiche prête")
        #expect(!lignes.contains("Aucun appel en cours."))
        #expect(lignes.contains { $0.contains("compte rendu") })
        etat.redaction = false
        #expect(EtatApp.rapport(ouverte: true, etat: etat, repond: true, fiche: "").contains("Aucun appel en cours."))
    }

    /// Les champs ajoutés se relisent, et un fichier écrit par une version d'avant reste lisible.
    @Test func lEtatSeRelitAvecSesNouveauxChamps() throws {
        var etat = EtatApp(phase: .attente, detail: "le micro")
        etat.jetonVerifie = "q"
        etat.suiviDemande = true
        let relu = try Journal.decodeur.decode(EtatApp.self, from: Journal.encodeur.encode(etat))
        #expect(relu.jetonVerifie == "q")
        #expect(relu.suiviDemande == true)
        let ancien = #"{"phase":"repos","enPause":false,"quand":"2026-12-28T10:00:00Z","pid":1}"#
        #expect(try Journal.decodeur.decode(EtatApp.self, from: Data(ancien.utf8)).redaction == nil)
    }

    /// Un survol mort ne se voit pas sans souris : le contrôle le dit, et dit quoi faire.
    @Test func leControleDitSiLeSurvolRepond() {
        let vivant = Verification(.init(micro: .accordee, sonDuMac: .accordee, modele: .installe, dossier: .accessible, survol: true))
        #expect(vivant.lignes.contains { $0.constat == "Survol de l'encoche : actif." })
        #expect(vivant.pret)
        let mort = Verification(.init(micro: .accordee, sonDuMac: .accordee, modele: .installe, dossier: .accessible, survol: false))
        #expect(mort.lignes.contains { $0.constat == "Survol de l'encoche : il ne répond plus." })
        #expect(!mort.pret)
        let sansObjet = Verification(.init(micro: .accordee, sonDuMac: .accordee, modele: .installe, dossier: .accessible))
        #expect(!sansObjet.lignes.contains { $0.nom == "le survol de l'encoche" })
    }
}
