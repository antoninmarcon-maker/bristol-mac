import Foundation
import Testing

@testable import BristolCoeur

/// Des phrases réelles et ce que l'app doit en lire, écrit à la main avant de lancer l'essai.
///
/// Pour chacune : les signaux attendus (« − » une objection, « + » un signe d'intérêt, puis le sujet) et l'état affiché
/// si c'est la seule phrase de l'autre. Une phrase mal lue pendant un vrai appel s'ajoute ici d'abord.
@Suite struct LectureHumeurTests {
    typealias Ligne = (phrase: String, signaux: String, etat: PointHumeur.Etat)

    func verdict(_ lignes: [Ligne]) -> [String] {
        lignes.compactMap { ligne in
            var s = seance(fiche(type: .prospect))
            s.dire(eux(0, 4, ligne.phrase))
            let signaux = s.humeur.signaux.map { ($0.genre == .objection ? "−" : "+") + $0.sujet }.joined(separator: " ")
            let etat = s.humeur.actuelle?.etat
            guard signaux != ligne.signaux || etat != ligne.etat else { return nil }
            return "« \(ligne.phrase) » : attendu [\(ligne.signaux)] \(ligne.etat.mot), lu [\(signaux)] \(etat?.mot ?? "rien")"
        }
    }

    @Test func lesRefusFermentLEchange() {
        let faux = verdict([
            ("C'est intéressant, mais ça ne va pas être possible.", "−réserve", .froid),
            ("C'est super cher.", "−prix", .froid),
            ("C'est super compliqué pour nous.", "−réserve", .froid),
            ("Ça m'intéresse vraiment pas.", "−besoin", .froid),
            ("Ça m'intéresse absolument pas.", "−besoin", .froid),
            ("Ça ne m'intéresse pas du tout.", "−besoin", .froid),
            ("Ça ne m'intéresse plus.", "−besoin", .froid),
            ("Ça n'a pas l'air intéressant.", "−besoin", .froid),
            ("Je ne pense pas que ça m'intéresse.", "−besoin", .froid),
            ("Je crois pas que ça nous convienne, ça ne m'intéresse pas.", "−besoin", .froid),
            ("On pourrait trouver moins cher ailleurs.", "−prix", .froid),
            ("Je ne suis pas d'accord.", "−réserve", .froid),
            ("Pas d'accord.", "−réserve", .froid),
            ("Non, pas tout de suite.", "−temps", .froid),
            ("Ah non, pas maintenant.", "−temps", .froid),
            ("Comment vous dire, le devis ne passe pas.", "−réserve", .froid),
            ("Non merci.", "−besoin", .froid),
            ("Ça ne marchera pas chez nous.", "−réserve", .froid),
            ("C'est impossible avant l'été.", "−réserve", .froid),
            ("On n'a pas besoin de changer d'outil.", "−besoin", .froid),
            ("On a déjà un prestataire.", "−besoin", .froid),
        ])
        #expect(faux.isEmpty, "\(faux.joined(separator: "\n"))")
    }

    @Test func lesObjectionsDePrixDansTousLesAccords() {
        let faux = verdict([
            ("C'est trop cher.", "−prix", .froid),
            ("Vos tarifs sont trop chers.", "−prix", .froid),
            ("Vos tarifs sont trop élevés.", "−prix", .froid),
            ("La facture est trop élevée.", "−prix", .froid),
            ("Cette solution est trop coûteuse.", "−prix", .froid),
            ("C'est très cher.", "−prix", .froid),
            ("C'est un peu cher pour nous.", "−prix", .froid),
            ("C'est pas donné.", "−prix", .froid),
            ("C'est hors budget.", "−prix", .froid),
            ("On n'a pas le budget.", "−prix", .froid),
            ("C'est trop cher, votre tarif, non ?", "−prix", .froid),
            ("Vous ne trouvez pas ça trop cher ?", "−prix", .froid),
            // Les contraires.
            ("Ce n'est pas trop cher.", "", .tiede),
            ("Vos tarifs ne sont pas trop élevés.", "", .tiede),
            ("Je ne trouve pas ça trop cher.", "", .tiede),
            ("Je ne pense pas que ce soit trop cher.", "", .tiede),
            ("C'est pas si cher.", "", .tiede),
            ("Mon cher ami, bonjour.", "", .tiede),
        ])
        #expect(faux.isEmpty, "\(faux.joined(separator: "\n"))")
    }

    @Test func unSeulSigneDInteretNeSuffitPasAuChaud() {
        let faux = verdict([
            ("Ça m'intéresse.", "+ouverture", .tiede),
            ("C'est intéressant.", "+ouverture", .tiede),
            ("C'est bien plus intéressant comme ça.", "+ouverture", .tiede),
            ("Je suis de plus en plus intéressé.", "+ouverture", .tiede),
            ("Ça m'intéresse pas mal.", "+ouverture", .tiede),
            ("Oui, ça me va.", "+accord", .tiede),
            ("Je suis d'accord.", "+accord", .tiede),
            ("On signe.", "+accord", .tiede),
            ("Pas besoin de réfléchir, on signe.", "+accord", .tiede),
            ("Vous me faites un devis ?", "+demande", .tiede),
            ("C'est quoi, vos tarifs ?", "+demande", .tiede),
            ("Combien ça coûterait ?", "+demande", .tiede),
            ("Vous pourriez commencer quand ?", "+demande", .tiede),
            ("Ce serait en place pour quelle date ?", "+demande", .tiede),
            ("Et comment ça se passe ensuite ?", "+demande", .tiede),
        ])
        #expect(faux.isEmpty, "\(faux.joined(separator: "\n"))")
    }

    @Test func lesPhrasesNeutresNeDisentRien() {
        let faux = verdict([
            // Appel du 28/12 : des politesses, un trajet et un calendrier comptés à tort.
            ("Super, merci.", "", .tiede),
            ("Parfait.", "", .tiede),
            ("Super.", "", .tiede),
            ("Avec plaisir.", "", .tiede),
            ("Par là tu passes pas d'accord, il faut faire le tour.", "", .tiede),
            ("La bascule, c'est pas tout de suite.", "", .tiede),
            ("Ce sera pas maintenant, on a d'abord la migration.", "", .tiede),
            ("Allô ?", "", .tiede),
            ("Vous m'entendez ?", "", .tiede),
            ("C'est à quel sujet ?", "", .tiede),
            ("C'est quand même pas prêt, si ?", "", .tiede),
            ("Vous avez commencé quand, votre activité ?", "", .tiede),
            ("Rappelez-moi votre nom.", "", .tiede),
            ("Je vous rappelle que c'est urgent.", "", .tiede),
            ("On verra ça ensemble jeudi.", "", .tiede),
            ("Au plus tard en février.", "", .tiede),
            ("On n'est pas sur la même liste.", "", .tiede),
            ("C'est super long, votre formulaire.", "", .tiede),
            ("Ça m'intéresse plus.", "", .tiede),
            ("Je n'hésite pas.", "", .tiede),
            ("On a trois salariés et une boutique.", "", .tiede),
            ("Le prix du verre a doublé.", "", .tiede),
        ])
        #expect(faux.isEmpty, "\(faux.joined(separator: "\n"))")
    }

    @Test func lesReportsEtLesReserves() {
        let faux = verdict([
            ("Rappelez-moi.", "−report", .froid),
            ("Rappelez-moi la semaine prochaine.", "−report", .froid),
            ("On verra.", "−temps", .froid),
            ("On verra ça plus tard.", "−temps", .froid),
            ("Je vais réfléchir.", "−report", .froid),
            ("J'ai besoin de réfléchir.", "−report", .froid),
            ("J'hésite.", "−réserve", .froid),
            ("J'ai peur que ça prenne des mois.", "−réserve", .froid),
            ("Je ne suis pas sûr.", "−réserve", .froid),
            ("On a des doutes sur le calendrier.", "−réserve", .froid),
        ])
        #expect(faux.isEmpty, "\(faux.joined(separator: "\n"))")
    }

    @Test func deuxSignesDInteretFontLeChaudEtLesQuestionsSeulesJamais() {
        var s = seance(fiche(type: .prospect))
        s.dire(eux(0, 4, "Ça m'intéresse."))
        #expect(s.humeur.actuelle?.degre == 61)
        s.dire(eux(6, 10, "Vous pourriez commencer quand ?"))
        #expect(s.humeur.actuelle?.degre == 74)
        #expect(s.humeur.actuelle?.etat == .chaud)

        var q = seance(fiche(type: .prospect))
        q.dire(eux(0, 4, "Vous travaillez avec quels outils ?"))
        #expect(q.humeur.actuelle?.degre == 55)
        q.dire(eux(6, 10, "Vous êtes combien dans votre équipe ?"))
        q.dire(eux(12, 16, "Vous connaissez notre logiciel de caisse ?"))
        q.dire(eux(18, 22, "Vous avez déjà travaillé avec des artisans ?"))
        #expect(q.humeur.actuelle?.degre == 61)
        #expect(q.humeur.actuelle?.etat == .tiede)
        #expect(q.humeur.actuelle?.raison == "Personne pose 4 questions")
    }

    @Test func laccordSurLaTranscriptionNEstPasUnAccordSurLeProjet() {
        var s = Seance(fiche(type: .prospect), conseillerPresent: false)
        s.dire(toi(0, 5, "Je transcris notre appel pour mes notes, ça vous va ?"))
        #expect(s.annoncee)
        s.dire(eux(6, 8, "Oui, ça me va."))
        #expect(s.humeur.signaux.isEmpty)
        #expect(s.humeur.actuelle?.degre == 50)
        // Un autre signe dans la même réponse compte toujours.
        s.dire(eux(9, 12, "Et votre projet m'intéresse."))
        #expect(s.humeur.signaux.map(\.sujet) == ["ouverture"])
        // Le même accord, plus loin dans l'appel, porte sur le projet.
        s.dire(toi(20, 24, "On part là-dessus ?"))
        s.dire(eux(25, 27, "Oui, ça me va."))
        #expect(s.humeur.signaux.map(\.sujet) == ["ouverture", "accord"])
    }

    @Test func tropParlerNeRefroiditPasLEchange() {
        // L'humeur ne vient que des mots de l'autre : la part de parole est comptée ailleurs.
        var s = seance(fiche(type: .prospect))
        s.dire(toi(0, 170, phrase(400)))
        s.dire(eux(171, 174, "D'accord, je vous écoute."))
        #expect(s.humeur.actuelle?.degre == 50)
        #expect(s.humeur.actuelle?.raison == "rien de marquant")
    }

    @Test func aucuneRaisonNeNommeUnEtatDeLaPersonne() {
        let phrases = [
            "J'ai peur que ça prenne des mois.", "Je crains que ce soit long.", "Ça m'inquiète.", "J'hésite.", "J'ai un doute.",
            "On a des doutes.", "Je ne suis pas convaincue.", "Je ne suis pas sûr.", "Je suis pas certaine.",
        ]
        for p in phrases {
            let lus = SuiviHumeur(fiche(type: .prospect)).lire(eux(0, 3, p))
            #expect(lus.map(\.raison) == ["Personne émet une réserve"], "\(p) : \(lus.map(\.raison))")
        }
        let interdits = ["peur", "crain", "inquiet", "hesit", "doute", "convaincu", "envie", "sur ", "certain"]
        for e in SuiviHumeur.freins + SuiviHumeur.elans where e.citable {
            #expect(!interdits.contains { Texte.simple(e.dite).contains($0) }, "\(e.dite)")
        }
        for e in SuiviHumeur.freins + SuiviHumeur.elans { #expect(!["doute", "envie"].contains(e.sujet)) }
    }
}
