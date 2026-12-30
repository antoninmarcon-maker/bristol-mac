import Foundation

/// Le bilan écrit à la fin de l'appel, sans modèle : uniquement des faits vérifiables dans la séance.
/// Les chiffres eux-mêmes sont dans `BilanChiffre` (fichier `bilan.json`) ; ce texte les met en phrases.
///
/// Le compte rendu rédigé (résumé, décisions, suites) est le travail du modèle : voir `Redaction`.
/// Ce bilan-ci existe toujours, même sans réseau ni clé, une seconde après la fin de l'appel.
public enum Bilan {
    public static func rediger(_ s: Seance, date: Date) -> String {
        let p = s.preparation
        let mesures = Mesures(s.paroles)
        var l: [String] = []
        l.append("# Bilan · \(p.titre)")
        l.append("")
        var tete = "\(Dates.jourLong(date)), durée \(Texte.duree(s.t))"
        if !p.interlocuteur.isEmpty { tete += ", avec \(p.interlocuteur)" }
        l.append(tete + ".")
        l.append("")
        l.append("Ce bilan ne contient que des faits comptés par l'app. Il ne résume pas l'appel.")
        l.append("")

        l.append("## Objectifs")
        if p.objectifs.isEmpty {
            l.append("Aucun objectif n'était fixé.")
        }
        for o in p.objectifs {
            // Une phrase retenue puis décochée à la main n'est plus une preuve, mais elle reste bonne à relire.
            var ecartee = ""
            if let retrait = s.objectifs.retraits[o.id] {
                ecartee = " Une phrase avait été retenue à \(Texte.duree(retrait.preuve.a)), puis décochée à la main : « \(retrait.preuve.texte) »"
            }
            if let preuve = s.objectifs.preuves[o.id] {
                let comment: String
                switch preuve.par {
                case .indices: comment = "« \(preuve.texte) »"
                case .conseiller: comment = "« \(preuve.texte) » (constat du conseiller)"
                case .relecture:
                    comment = preuve.texte == SuiviObjectifs.apresCoup ? "coché après l'appel" : "« \(preuve.texte) » (retrouvé à la relecture)"
                case .main: comment = ecartee.isEmpty ? "coché à la main" : "coché à la main." + ecartee
                }
                // Coché après l'appel sans phrase : il n'y a pas d'instant à donner.
                let quand = preuve.texte == SuiviObjectifs.apresCoup ? "" : ", à \(Texte.duree(preuve.a))"
                l.append("- [x] \(o.texte)\(quand) : \(comment)")
            } else if !BilanChiffre.suivable(o, conseillerPresent: s.conseillerPresent) {
                l.append("- [ ] \(o.texte) : non suivi (aucun indice sur la fiche, pas de conseiller). À relire dans la transcription, sinon à demander dans le mail de suivi : \(o.rappel)." + ecartee)
            } else {
                l.append("- [ ] \(o.texte) : pas obtenu. À demander dans le mail de suivi : \(o.rappel)." + ecartee)
            }
        }
        l.append("")

        l.append("## Ta façon de mener l'appel")
        if mesures.partToi != nil, mesures.paroleEux < 1 || mesures.paroleToi < 1 {
            l.append("- Part de parole : une seule voix entendue, \(mesures.paroleEux < 1 ? "la tienne" : "celle d'en face"). Pas de partage à juger.")
        } else if let part = mesures.partToi {
            l.append("- Part de parole : \(Int((part * 100).rounded())) % pour toi, \(100 - Int((part * 100).rounded())) % en face.")
        } else {
            l.append("- Part de parole : rien de transcrit.")
        }
        l.append("- Plus long passage sans lui rendre la parole : \(Texte.dureePrecise(s.plusLongMonologue)).")
        l.append("- Questions posées : \(mesures.questionsToi) par toi, \(mesures.questionsEux) en face.")
        let annonce = s.annoncee ? "oui"
            : s.preparation.annonceVerifiable ? "non, aucune trace dans tes phrases"
            : "non vérifiable, le suivi a démarré \(Texte.dureeParlee(s.preparation.retard)) après le début de l'appel"
        l.append("- Transcription annoncée : \(annonce).")
        l.append("")

        // La note, l'humeur de l'échange, les tics, la voix, les moments marquants : les mêmes chiffres que `bilan.json`.
        l += BilanChiffre(s).lignes

        l.append("## Écoute")
        if s.incidents.isEmpty {
            l.append("Aucune coupure de son détectée.")
        }
        for i in s.incidents {
            let piste = i.voix == .eux ? "l'autre côté" : "ton micro"
            let fin = i.a.map { "à \(Texte.duree($0)) (\(Texte.dureeParlee($0 - i.de)))" } ?? "à la fin de l'appel"
            l.append("- Plus de son pour \(piste) de \(Texte.duree(i.de)) \(fin). Ce passage manque dans la transcription.")
        }
        l.append("")

        let montrees = s.notes.historique
        l.append("## Notes montrées (\(montrees.count))")
        if montrees.isEmpty { l.append("Aucune.") }
        for n in montrees {
            let origine = n.source == .regle ? "alerte" : n.genre.rawValue
            let attente = n.retenue >= 1 ? ", retenue \(Int(n.retenue.rounded())) s" : ""
            l.append("- \(Texte.duree(n.depuis)) · \(origine)\(attente) · \(n.texte)")
        }
        let ecartees = s.journal.filter { $0.texte.hasPrefix("note écartée") }
        if !ecartees.isEmpty {
            l.append("")
            l.append("## Notes écartées (\(ecartees.count))")
            for e in ecartees { l.append("- \(Texte.duree(e.t)) · \(e.texte.dropFirst("note écartée ".count))") }
        }
        l.append("")
        return l.joined(separator: "\n")
    }
}

/// La demande de compte rendu faite au modèle à la fin de l'appel, et ce qu'on en fait.
///
/// Le texte produit suit ce que le skill `/bristol` attend dans `summary.md` : résumé, décisions, suites,
/// puis le bloc « Pour le mail de suivi » que l'agent Commercial lit dans la note du CRM.
public enum Redaction {
    public static let consignes = """
        Tu rédiges le compte rendu d'un appel professionnel d'Antonin à partir de sa transcription. \
        Antonin relira ce texte seul, puis un autre agent s'en servira pour écrire le mail de suivi : \
        il doit donc être exact et complet sans la transcription.

        Écris en français simple, à la deuxième personne (« tu »), sans tiret long ni point-virgule. \
        Tu ne dis rien de l'humeur, du ton, de l'émotion ni de l'état d'esprit de l'interlocuteur, et tu n'en déduis rien. \
        Tu t'en tiens à ce qui est dit, avec les mots employés. \
        N'invente rien : si une information manque ou si la transcription est coupée, dis-le. \
        Les lignes « Toi » sont Antonin, les lignes « Eux » sont son ou ses interlocuteurs. \
        La transcription vient d'une reconnaissance vocale : les noms propres peuvent être déformés, signale ceux dont tu doutes.

        Rends exactement ces sections, en Markdown, sans rien avant ni après :

        ## Résumé
        Cinq phrases au plus : qui, pourquoi, ce qui s'est dit d'important.

        ## Décisions
        Une ligne par décision prise pendant l'appel. « Aucune » s'il n'y en a pas.

        ## Suites
        Une ligne par action, avec qui la fait et pour quand si c'est dit.

        ## Objectifs
        Pour chaque objectif de la fiche : obtenu ou non, avec la phrase de la transcription qui le montre.

        ## Pour le mail de suivi
        - Ce qu'Antonin a promis d'envoyer.
        - Les questions auxquelles il attend une réponse.
        - Tutoiement ou vouvoiement.
        - L'adresse mail du contact si elle est dite, sinon « non donnée ».
        - Les faits sur lesquels le mail peut s'appuyer.
        - Ce qui manque dans la transcription (coupure, réponse non transcrite), en clair.
        """

    /// Le message envoyé au modèle : la fiche, les incidents d'écoute, puis la transcription.
    public static func demande(_ s: Seance, date: Date) -> String {
        let p = s.preparation
        var l: [String] = []
        l.append("Appel : \(p.titre)")
        l.append("Date : \(Dates.jourLong(date)), durée \(Texte.duree(s.t))")
        if !p.interlocuteur.isEmpty { l.append("Interlocuteur : \(p.interlocuteur)") }
        l.append("Type d'appel : \(p.type.rawValue)")
        if !p.objectifs.isEmpty {
            l.append("Objectifs de la fiche :")
            for o in p.objectifs { l.append("- \(o.texte) (\(o.rappel))") }
        }
        if !p.contexte.isEmpty {
            l.append("Ce qu'Antonin savait avant l'appel :")
            l.append(p.contexte)
        }
        for i in s.incidents {
            let piste = i.voix == .eux ? "de l'interlocuteur" : "d'Antonin"
            let fin = i.a.map { Texte.duree($0) } ?? "la fin"
            l.append("Coupure : la voix \(piste) n'a pas été captée de \(Texte.duree(i.de)) à \(fin).")
        }
        l.append("")
        l.append("Transcription :")
        for parole in s.paroles { l.append("[\(Texte.duree(parole.debut))] \(parole.voix.etiquette): \(parole.texte)") }
        return l.joined(separator: "\n")
    }

    /// Vrai si la réponse du modèle a bien la forme demandée. Sinon on ne l'écrit pas dans `summary.md`.
    public static func estValide(_ texte: String) -> Bool {
        ["## Résumé", "## Décisions", "## Suites", "## Pour le mail de suivi"].allSatisfy { texte.contains($0) }
    }

    /// Le fichier `summary.md` : le titre, le texte du modèle, puis où trouver le reste.
    public static func assembler(titre: String, date: Date, redige: String) -> String {
        """
        # \(titre) · \(Dates.jourLong(date))

        \(redige.trimmingCharacters(in: .whitespacesAndNewlines))

        ---
        Faits comptés par l'app (objectifs, part de parole, coupures, notes montrées) : `bilan.md`. Transcription : `transcript.md`.

        """
    }
}

/// Les dates telles qu'on les écrit dans les fichiers de séance.
public enum Dates {
    static let francais = Locale(identifier: "fr_FR")

    static func format(_ modele: String, fuseau: TimeZone = .current) -> DateFormatter {
        let f = DateFormatter()
        f.locale = francais
        f.timeZone = fuseau
        f.dateFormat = modele
        return f
    }

    /// « 25 décembre 2026 à 14:03 »
    public static func jourLong(_ d: Date, fuseau: TimeZone = .current) -> String {
        format("d MMMM yyyy 'à' HH:mm", fuseau: fuseau).string(from: d)
    }

    /// « 25 déc. 2026 à 14:03 », l'en-tête des fichiers d'un appel.
    public static func jourCourt(_ d: Date, fuseau: TimeZone = .current) -> String {
        format("d MMM yyyy 'à' HH:mm", fuseau: fuseau).string(from: d)
    }

    /// « 14:03:27 »
    public static func heure(_ d: Date, fuseau: TimeZone = .current) -> String {
        format("HH:mm:ss", fuseau: fuseau).string(from: d)
    }

    /// « 14:03 »
    public static func heureCourte(_ d: Date, fuseau: TimeZone = .current) -> String {
        format("HH:mm", fuseau: fuseau).string(from: d)
    }

    /// « 2026-12-25_1403 », le nom du dossier de séance.
    public static func dossier(_ d: Date, fuseau: TimeZone = .current) -> String {
        format("yyyy-MM-dd_HHmm", fuseau: fuseau).string(from: d)
    }
}
