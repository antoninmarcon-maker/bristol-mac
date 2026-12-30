# Bristol

Bristol suit un appel depuis l'encoche du Mac : il écoute les deux voix, tient le compte de tes objectifs,
souffle une note courte au bon moment et écrit le bilan à la fin. Le nom : un bristol, la fiche qu'on garde sous
les yeux pendant un oral. L'app s'est appelée Aparté jusqu'au 28/12/2026.

> **Un outil personnel, publié tel quel.** Je l'ai fabriqué pour mes propres appels, avec Claude Code, et je m'en sers
> tous les jours. Les documents de ce dépôt sont mes notes de travail : ils me tutoient et décrivent mon Mac (un
> MacBook à encoche, macOS récent). Rien n'est empaqueté pour être installé ailleurs, et l'app n'est pas finie.
> Aucun appel, aucune transcription et aucun nom de personne réelle ne sont dans ce dépôt : les essais rejouent un
> appel fictif.

Le projet est dans `~/Documents/bristol` ; le programme en ligne de commande s'appelle `bristol`.

## L'installer

```bash
cd ~/Documents/bristol && ./installer.sh
```

Le script compile, dessine l'icône et range `Bristol.app` dans les Applications. Ensuite, l'app s'ouvre depuis
Spotlight et attend sans icône (un clic sur l'encoche ouvre son menu ; l'icône de la barre des menus est une option). Elle n'a plus besoin de ce dossier : l'appel d'essai et le manuel sont
dedans. Pour la mettre à jour, quitte-la et relance le script. Pour l'enlever, mets-la à la corbeille.

## Le voir tourner

Dans le menu de l'app, « Rejouer l'appel d'essai ». Ou depuis ce dossier, sans rien installer :

```bash
./lancer.sh demo
```

La première fois, le script compile (une à deux minutes). Un appel fictif de quatre minutes se rejoue
sous l'encoche : les yeux du personnage, trois objectifs qui se cochent, des notes soufflées, puis « Appel terminé ».
Ajoute `--vitesse 4` pour le voir en une minute.

Pendant le rejeu, **pose la souris sur la casquette** : elle se déplie et montre le fil de l'appel, les
objectifs avec la phrase qui les prouve, et des touches (pause, note, garder ouvert, terminer).

Cette démonstration n'écoute rien et ne demande aucune autorisation.

## Ce qui est vrai, et ce qui ne l'est pas encore

| | État au 25 décembre |
|---|---|
| Le moteur : quelle note, à quel moment, quels objectifs | **Vérifié.** Plus de deux cents tests automatiques, et l'appel fictif rejoué de bout en bout |
| L'écoute sur de vrais sons | **Vérifié sur des voix de synthèse** (`say`) transcrites par `whisper-cli` : 25 phrases sur 25 détectées, aucune note du conseiller pendant que tu parles, les 3 objectifs cochés |
| La casquette sous l'encoche | **Vérifiée à l'écran**, photo à l'appui, pendant l'appel rejoué |
| L'app installée dans les Applications | **Vérifiée** : elle s'ouvre par `open -a Bristol` et attend dans la barre des menus. Les lignes du menu n'ont jamais été cliquées |
| La casquette qui se déplie, ses touches | **Vérifiées dans l'app** par des clics que l'app fabrique elle-même. Jamais essayées avec une vraie souris |
| Les fichiers de l'appel, la reprise après une coupure | **Vérifiés** par les tests et par l'appel rejoué |
| L'écoute en direct : micro, son du Mac, transcription d'Apple | **Écrite et compilée, jamais lancée.** Elle demande des autorisations que toi seul peux donner |
| Le conseiller (les notes écrites par Claude) et le compte rendu rédigé | **Écrits, jamais appelés pour de vrai** : aucune clé d'API n'était disponible. Testés avec des réponses simulées |
| Cacher la casquette pendant un partage d'écran | **Non vérifié.** Considère que l'autre peut la voir |
| Les captures d'écran de l'appel | **Pas refaites.** Elles restent le travail du skill `/bristol` |

Les gestes qui valident le reste avec toi, en dix minutes : [RECETTE.md](RECETTE.md).

Le mode d'emploi court : [MANUEL.md](MANUEL.md).

## Les commandes

Pour travailler sur l'app. Au quotidien, le menu suffit. `lancer.sh` ouvre une copie à part, « Bristol (essai) »,
qui range ses appels dans `seances/`.

| Commande | Ce qu'elle fait |
|---|---|
| `./installer.sh` | Installe ou met à jour l'app dans les Applications. Si elle est ouverte et ne suit rien, il la ferme, la remplace, la rouvre et lance le contrôle ; pendant un appel, il ne touche à rien |
| `/Applications/Bristol.app/Contents/MacOS/Bristol verifier` | Le contrôle d'avant appel : ouvre l'app s'il le faut et répond « PRÊT », ou la liste de ce qui manque (micro, son du Mac, transcription en français, dossier des appels) avec le geste à faire. Ne demande rien à macOS |
| `./outils/bout-en-bout.sh` | L'essai complet sur l'app installée : un vrai suivi d'une minute où le Mac joue la voix de l'autre, une note soufflée, la fin, puis ce qui est écrit |
| `./lancer.sh` | La copie d'essai, en attente dans la barre des menus |
| `./lancer.sh demo` | Rejoue l'appel fictif sous l'encoche |
| `./lancer.sh direct --fiche ma-fiche.json` | Suit tout de suite un vrai appel, avec les objectifs de la fiche |
| `./lancer.sh diagnostic` | Dit ce que l'app voit de ce Mac (encoche, autorisations, clé, modèle de transcription), sans rien demander |
| `./lancer.sh installer-transcription` | Télécharge le modèle français d'Apple. À faire une fois avant le premier vrai appel |
| `./lancer.sh historique` | La liste des appels passés |
| `./lancer.sh carte seances/2026-12-25_1240` | Refait la carte de fin de cet appel (`carte.png` dans son dossier), sans rien afficher. Un second chemin écrit l'image ailleurs |
| `./lancer.sh etats image.png` | Dessine tous les états de la casquette dans une image |
| `./lancer.sh emprise` | Mesure ce que la casquette cache de la barre des menus, état par état |
| `/Applications/Bristol.app/Contents/MacOS/Bristol suivre` | Démarre le suivi d'un appel depuis le terminal (ouvre l'app s'il le faut) et dit où il s'écrit. `--essai` rejoue l'appel d'essai à la place |
| `… Bristol note --alerte "texte"` (ou `--fait`, `--chiffre`, `--rappel`), `… Bristol objectif <id> "phrase"` | Une note qui dit ce qu'elle est (l'alerte passe tout de suite) ; un objectif coché par le conseiller, avec la phrase qui le prouve. |
| `… Bristol echo <dossier>`, `… Bristol latence <dossier>` | Sur un appel passé : combien de phrases reprenaient l'écho de l'autre (appel sans casque), et le délai d'écriture du flux. Des nombres, jamais le texte. |
| `… Bristol note "texte"`, `… Bristol terminer`, `… Bristol entretien`, `… Bristol etat`, `… Bristol quitter` | Souffle une note, termine l'appel, coupe l'humeur, dit ce que l'app fait vraiment (c'est elle qui répond : au repos, en appel, ou en attente d'une réponse à une fenêtre de macOS), la ferme si elle ne suit rien. C'est ce qu'utilise la commande `/bristol` de Claude Code (`skill/SKILL.md`) |
| `./lancer.sh icone Bristol.iconset planche.png` | Dessine l'icône à toutes ses tailles, et une planche pour la regarder |
| `./tester.sh` | Lance les tests |

## Pendant un appel

Un personnage vit dans l'encoche pendant l'appel, celui de l'icône. À gauche de la caméra, ses yeux : ils se tournent
vers celui qui parle, se ferment en pause. À droite, les objectifs qui restent à obtenir, en pastilles (obtenu, un
objectif devient une coche verte, fêtée quatre secondes), et le temps qui reste. Pour une note il descend sous
l'encoche : elle tient en 60 caractères, son signe dit ce qu'elle est (« ? » jaune : une question, coche verte : un
fait vérifié, « # » bleu : un chiffre, carton rouge : une alerte), et elle attend que tu aies fini ta phrase (il lève
la main).
À côté de ses yeux, une petite jauge debout donne l'humeur de l'échange : vide (froid), à moitié (tiède), pleine (chaud).
Toutes ses postures : `DESIGN.md` et la planche `manuel-images/etats.png`.

Poser la souris sur la casquette la déplie : les objectifs côte à côte avec ce qui les prouve, le fil, une ligne
« Humeur » (l'état et sa raison), une ligne « Toi » (ta part de parole, ton débit, tes tics), les touches. Les raccourcis font la même chose sans la souris :

| Raccourci | Effet |
|---|---|
| ⌃⌥Espace | Masquer la note |
| ⌃⌥P | Pause, puis reprise. En pause, rien n'est transcrit ni écrit |
| ⌃⌥N | Demander une note tout de suite |
| ⌃⌥T | « J'ai annoncé la transcription » |
| ⌃⌥1, 2, 3 | Cocher ou décocher un objectif |
| ⌃⌥F | Terminer l'appel |
| ⌃⌥S | Suivre l'appel proposé (voir ci-dessous) |

**Suivi proposé à l'heure.** Si la fiche du prochain appel porte l'heure du rendez-vous (`debutPrevu`, que le skill
`/bristol` écrit depuis l'agenda), l'encoche demande « Suivre cet appel ? » deux minutes avant, et pendant un quart
d'heure. Un clic sur la bulle ou ⌃⌥S démarre le suivi ; ⌃⌥Espace passe. Sans réponse, rien n'est écouté : l'app ne
démarre jamais seule.

**Conseiller sur le serveur.** Avec `"conseillerServeur": "moi@mon-serveur"` dans `reglages.json`, l'app envoie le
texte de l'appel (jamais le son) au conseiller du serveur et affiche ses notes, sans ouvrir Claude Code. Sans cette
ligne, rien ne quitte le Mac. Détail : `CONSEILLER-SERVEUR.md`.

Si une voix n'arrive plus (casque changé, onglet partagé, appel relayé par l'iPhone), un carton rouge le dit et
le menu propose « Relancer l'écoute ».

## Préparer un vrai appel

1. **La fiche.** « Préparer le prochain appel », dans le menu, l'ouvre : c'est `prochain-appel.json`, dans le
   dossier des appels. Elle ne sert qu'à un appel : dès que l'écoute a démarré, elle est rangée dans le dossier de
   cet appel (`fiche.json`). Sans fiche, l'appel démarre sans objectifs, humeur coupée, et le menu le dit. Depuis
   le terminal, `--fiche` accepte n'importe quel fichier, et n'utilise que lui. Trois objectifs au plus ; `indices` liste les mots qui cochent l'objectif quand l'autre les
   dit. Un exemple complet : [scenarios/fiche-essai.json](scenarios/fiche-essai.json).

   ```json
   {
     "titre": "Premier échange · Pharmacie du Centre",
     "interlocuteur": "Claire, titulaire",
     "type": "prospect",
     "dureePrevue": 1800,
     "objectifs": [
       { "texte": "Budget", "rappel": "son budget", "indices": ["budget de", "prévu autour de"], "voix": "eux" },
       { "texte": "Qui décide" },
       { "texte": "Date de démarrage", "indices": ["en place pour le"], "voix": "eux" }
     ]
   }
   ```

   `type` vaut `prospect`, `client`, `expert` ou `entretien`. `dureePrevue` est en secondes. Un titre ou un
   interlocuteur qui parle de recrutement (« Hugo, recruteur ») fait un entretien, quoi que dise `type`.

2. **La clé d'API**, pour que Claude écrive les notes et le compte rendu. Sans clé, l'app tourne quand même :
   elle garde ses propres règles (annonce de la transcription, monologue, temps, silence, objectifs par
   indices) et écrit un bilan factuel. Pour la ranger dans le trousseau du Mac, tape cette commande : elle te
   demande la clé sans l'afficher.

   ```bash
   security add-generic-password -U -a "$USER" -s bristol-cle-api -w
   ```

3. **Les modèles.** `claude-sonnet-5-6` pour les notes en direct, `claude-opus-5-6` pour le compte rendu. Ils
   se changent sans recompiler, avec les variables `BRISTOL_MODELE_DIRECT` et `BRISTOL_MODELE_COMPTE_RENDU`. Je n'ai
   mesuré ni leur coût ni leur vitesse sur un vrai appel.

4. **Les réglages**, si tu veux les changer : un fichier `reglages.json` dans le dossier des appels, avec
   seulement ce qui change. Par exemple `{"monologueMax": 90}` pour que le carton « Rends-lui la parole »
   attende 90 secondes au lieu de 60. L'humeur et les conseils sur ta voix ont leur interrupteur dans le menu :
   dès que tu y as touché, il passe devant ce fichier.

Après chaque réinstallation, macOS peut redemander le micro et le son du Mac : l'app est signée sur place, sans
compte développeur.

## Où vont les fichiers

Chaque appel a son dossier dans `~/Documents/Bristol/`, nommé `AAAA-MM-JJ_HHMM` (dans `seances/` pour la copie
lancée d'ici). L'endroit se change avec `--seances` ou la variable `BRISTOL_SEANCES`, qui passe avant tout.

| Fichier | Contenu |
|---|---|
| `transcript.md` | Ce qui a été dit, ligne par ligne, avec l'heure |
| `agent-feed.md` | Le même fil, au format que lit le skill `/bristol` |
| `notes.md` | Les notes montrées |
| `bilan.md` | Le bilan factuel : objectifs, preuves, temps de parole, note de l'appel, humeur de l'échange, tics, voix. Écrit sans modèle |
| `bilan.json` | Les mêmes chiffres, pour la carte |
| `carte.png` | La carte de fin d'appel : une image de 1200 × 1500 points que l'app dessine à la fin (voir plus bas) |
| `summary.md` | Le compte rendu rédigé par Claude, avec sa section « Suites ». Seulement avec une clé |
| `seance.json`, `journal.jsonl` | L'état de l'appel et son journal : c'est ce qui permet de le reprendre après une coupure |

Les noms et le format sont ceux que le skill `/bristol` et `suivis.py` attendent.

## Les tests

```bash
./tester.sh
```

Les tests du moteur (plus de deux cents), puis l'appel fictif rejoué et mesuré. Compte une minute. `./tester.sh --swift-test`
lance les mêmes tests par `swift test`.

La vérification complète (compilation de tout, tests, banc audio, appel rejoué à l'écran avec photo, lancement
de l'app) tient en une commande, plus lourde : `bash outils/passe.sh`. Elle teste le dernier commit, pas le
dossier en cours.

## La carte de fin d'appel

À la fin d'un appel, réel ou rejoué, le bilan s'ouvre dans une fenêtre de l'app, « Bilan de l'appel » : une fenêtre
macOS ordinaire, sans décor (retour d'Antonin du 28/12 : la carte dessinée « fait trop IA »). Le menu la rouvre
(« Ouvrir le bilan du dernier appel »), et `bristol bilan <dossier>` aussi. L'image `carte.png` reste écrite dans
le dossier de l'appel, pour l'archive : ce n'est plus elle qu'on montre. La touche « Voir la carte » l'ouvre quand la souris est sur la casquette. Dans la fenêtre du bilan, on lit le type d'appel, la date et la durée, la
note sur 10 avec toutes les raisons qui l'ont fait bouger, les objectifs obtenus et à quelle minute, la part de parole, ton plus
long monologue, tes trois premiers tics et leur total, ton débit, et la courbe de l'humeur de l'échange avec
ses objections et ses signes d'intérêt.

Elle est faite pour être montrée : le prénom, le nom et l'entreprise écrits à « interlocuteur » deviennent
« l'autre » et « l'entreprise », objectifs compris, et le titre de l'appel n'y est pas. Un nom qui n'est pas dans
« interlocuteur » reste : relis la carte avant de publier. En entretien, la courbe est remplacée par « Coupée : en
entretien, l'app ne calcule ni humeur, ni objection, ni signe d'intérêt. »

La note part de 10 moins les points que cet appel pouvait rapporter : tout réussi donne donc 10, avec ou sans
objectifs, avec ou sans humeur. Pas de note sous une minute de parole, ni si une seule voix a été transcrite.

Tout ce qu'elle montre vient de `bilan.json` (`Sources/BristolCoeur/Carte.swift`, testé sans écran) ; le dessin est
dans `Sources/BristolApp/FeuilleCarte.swift`.

## Humeur, voix et tics : ce qui existe, et la limite

- **L'humeur de l'échange** : « froid », « tiède » ou « chaud », calculée sur les **mots** de l'autre (« trop
  cher », « ça m'intéresse ») et sur rien d'autre. Il faut deux signes d'intérêt en trois minutes pour « chaud ».
  La raison est toujours écrite. Elle est
  allumée pour un appel de type prospect, client ou expert (un interrupteur du menu la coupe), et coupée d'office en
  entretien ou quand la fiche ne dit pas le type d'appel : l'app l'écrit alors en clair dans la casquette
  dépliée, le menu, le bilan et la carte. Une objection ou un signe d'intérêt passe aussi six secondes dans
  l'encoche (« Objection : Claire dit « trop cher » »), quand tu te tais et que l'écran est libre, une seule fois
  par sujet. « C'est un entretien », dans le menu pendant l'appel, coupe l'humeur et efface ce qui en a été lu.
  Les phrases réelles sur lesquelles elle est vérifiée sont dans `Tests/BristolCoeurTests/LectureHumeurTests.swift`.
- **Conseils sur ta voix** : pendant l'appel, ton débit, tes silences et ta hauteur, comparés à ton début
  d'appel. Trois conseils possibles, chacun une fois par appel et jamais pendant que tu parles : « Tu
  accélères. », « Laisse un blanc. », « Ta voix monte. » Seul le son de ton micro est mesuré, gardé 45 secondes
  en mémoire et jamais écrit ; rien n'est mesuré quand l'autre parle en même temps que toi, ni quand sa voix n'arrive plus. Sur un fichier :
  `./lancer.sh voix son.wav`, pour **ta** voix ou une voix de synthèse. Ce sont des mots par minute, des
  secondes et des hertz, rien de plus. L'essai sur une voix de synthèse est gardé dans
  [sorties/essai-voix.txt](sorties/essai-voix.txt) ; `bash outils/essai-voix.sh` le refait.
- **Tes tics de langage** : « du coup », « euh », « en fait »… comptés dans tes phrases seulement.

Ce que l'app ne fait pas : déduire une émotion d'une **voix**, celle de l'autre ou la tienne. Pour
l'autre, ce serait de la reconnaissance d'émotions au sens du règlement européen sur l'IA, interdite en recrutement
et au travail, et une donnée sensible au sens du RGPD.

## Pour reprendre le code

- [DESIGN.md](DESIGN.md) : ce qui est dessiné et pourquoi.
- [PRODUCT.md](PRODUCT.md) : à qui l'app sert et ce qu'elle doit réussir.

Quatre modules, du plus pur au plus proche du Mac : `BristolCoeur` (les règles, sans écran ni son, entièrement
testé), `BristolAudio` (lecture de sons pour le banc d'essai), `BristolDirect` (micro, son du Mac, transcription),
`BristolApp` (la casquette et le menu). Rien d'autre que l'app n'est installé sur le Mac ; il faut seulement les outils en ligne
de commande d'Apple.
