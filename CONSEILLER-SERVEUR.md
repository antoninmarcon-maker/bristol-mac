# Le conseiller sur le serveur : proposition

Proposition du 28/12/2026, acceptée par Antonin le jour même (« Oui, lance l'étape 1 »), avec les trois choix
proposés plus bas. État au 28/12 : **l'étape 1 est fusionnée et installée sur le serveur, et le conseiller y répond
pour de vrai**. L'appel fictif rejoué par l'app installée (version 54) a reçu des questions du vrai serveur, et le
réglage est posé dans `reglages.json`. Il reste un vrai appel. Pour l'éteindre : retirer la ligne
`conseillerServeur` de `reglages.json` ; Bristol n'envoie alors plus rien au serveur.

## Ce que ça change pour toi

Aujourd'hui, pour avoir des notes pendant un appel, tu dois ouvrir Claude Code et taper `/bristol`. Demain, tu
cliques « Suivre cet appel ? » sous l'encoche et c'est tout : le conseiller tourne sur le serveur et te
souffle ses notes. Si le serveur ne répond pas, l'encoche le dit et `/bristol` sur le Mac marche comme avant.

## Comment ça marche

1. **Le Mac appelle le serveur, jamais l'inverse.** Quand le suivi démarre, l'app ouvre une connexion SSH vers le
   serveur par Tailscale (celle qui sert déjà au navigateur du serveur). Rien n'écoute sur le Mac.
2. **Par cette connexion, le Mac envoie du texte** : la fiche de l'appel, puis chaque phrase transcrite, au fil
   de l'eau. **Le son ne quitte jamais le Mac**, les captures d'écran non plus.
3. **Le serveur répond par des lignes de notes**, celles que l'app sait déjà lire : une question à poser, un fait
   vérifié, un chiffre, une alerte, un objectif coché avec la phrase qui le prouve.
4. **Sur le serveur, c'est Claude** qui lit la fiche et la transcription. Pendant l'appel il n'a que le web : ce que
   dit l'autre personne arrive dans sa consigne, et une phrase entendue ne doit pas pouvoir faire agir le serveur.
   Ce qu'il sait du client (CRM, mails) vient de la fiche, préparée avant l'appel.
5. **À la fin** (étape 4, pas encore écrite), le serveur renverra le compte rendu par la même connexion ; le Mac
   l'écrira dans le dossier de l'appel, comme aujourd'hui.

## Si le serveur ne répond pas

- **Au démarrage** : l'app essaie deux fois, une vingtaine de secondes au plus. Sans réponse, l'appel est suivi quand même (transcription,
  objectifs, chiffres, carte de fin) et l'encoche dit « Conseiller absent ». Tu peux lancer `/bristol` sur le Mac.
- **En cours d'appel** : même chose, et l'app réessaie toutes les trente secondes. Aucune phrase n'est perdue
  sur le Mac ; le serveur reprend avec ce qu'il a manqué.

## L'agenda, sans ouvrir Claude

Le serveur ne peut pas écrire sur le Mac. C'est donc l'app qui lui demande, à l'ouverture puis tous les quarts
d'heure : « quel est mon prochain appel ? ». Le serveur lit l'agenda, prépare la fiche (titre, heure, objectifs
tirés du CRM) et la renvoie. À l'heure dite, l'encoche propose « Suivre cet appel ? » (c'est déjà en place côté
app, il ne manque que cette fiche).

## Ce que le conseiller du serveur n'aura pas

Les fichiers du Mac : tes dossiers de `Documents`, ton coffre Obsidian. Pendant l'appel il a le web et ce que la
fiche contient ; le CRM et les mails servent avant, à préparer la fiche, et après, pour la suite. Si un appel demande un document du Mac, `/bristol` sur le Mac reste le bon outil.

## Ce que tu as décidé (28/12)

Les trois propositions ci-dessous sont acceptées telles quelles.

1. **Les mots de l'autre passent par le serveur, en texte.** C'est déjà le cas avec `/bristol` (le texte part chez
   Anthropic) ; la nouveauté est l'étape par ton serveur. Je propose que le serveur **ne garde rien** après
   l'appel : la transcription reste sur le Mac, seul le compte rendu va dans le CRM. D'accord, ou veux-tu une
   copie sur le serveur ?
2. **Après l'appel**, je propose : la note dans Twenty est écrite toute seule ; pour un prospect, le mail de
   suivi est préparé et confié à l'agent Commercial. Pour un client dont le projet est en cours, ou quand tu as dit
   qu'il n'y aurait pas de mail, rien ne part : la note s'écrit sans le marqueur « Suivi d'appel : », et le mail
   n'est confié qu'après ton oui sur son texte (ta décision du 28/12). D'accord ?
3. **Les entretiens** : rien n'est lu de l'autre, comme aujourd'hui. Je propose que le serveur ne reçoive alors
   que tes phrases à toi.

## Pour l'allumer

1. Sur le serveur : fait le 28/12 (`deploy/bristol/install.sh`, dépôt `ops-runner`, PR 137).
2. Sur le Mac, dans `~/Documents/Bristol/reglages.json` : `{"conseillerServeur": "moi@mon-serveur"}`
   (l'utilisateur `antonin` du serveur, celui des agents ; pas `root`). Posé le 28/12 après l'essai réussi.
3. Le menu de Bristol dit alors, pendant un appel : « Conseiller : sur le serveur », « sur le serveur, mais il ne
   répond pas » (un passage du modèle a échoué : quota, proxy) ou « serveur injoignable ».

## Ce qui a été vérifié sur le vrai serveur (28/12)

- Claude Code 2.1.317 : le modèle n'a que la recherche web ; un fichier cité par « @chemin » n'est joint à aucune
  requête (0 sur 3, contre 6 sur 6 sans la protection) ; aucune session ni mémoire n'apparaît sur le disque.
- Depuis le Mac : prêt en deux secondes, un objectif coché sur une phrase inventée deux secondes plus tard, et
  aucun processus ne reste après le raccrochage.
- Coût : deux minutes d'appel très dense ont consommé environ 36 000 tokens d'entrée et 150 de sortie sur le
  client `commercial`. Un appel de quarante minutes pèse donc de l'ordre d'un à deux millions de tokens d'entrée,
  quand ce client en consomme dix-sept millions par semaine hors cache : loin de mettre l'agent Commercial en pause.
- Avec l'app installée, sur l'appel fictif : des questions venues du serveur s'affichent sous l'encoche ; le
  conseiller du serveur coupé en plein appel, l'app s'est reliée de nouveau sans rien afficher d'inquiétant.
- Preuve après un appel : `relais.jsonl`, dans le dossier de l'appel, garde chaque état du relais (connexion,
  relié, muet, injoignable) et chaque note venue du serveur, avec l'heure. Une note de `notes.md` qui n'y est pas
  vient d'ailleurs : la session `/bristol` du Mac, `bristol note`, ou l'app elle-même (rappels de temps, chiffres).
- `bristol suivre --essai` ne passe pas par le serveur et le dit ; `bristol suivre --essai --serveur` y passe.
  Ces deux nouveautés sont sur `main` mais pas dans la version 54 installée : elles arriveront à la prochaine
  installation, qui redemandera les autorisations macOS.
- Pas vérifié : un vrai appel (voix réelles, quarante minutes), et ce que fait le `CLAUDE.md` de l'utilisateur
  du serveur (il n'en a pas aujourd'hui).

## Les étapes

| Étape | Ce qui est fait | Où |
|---|---|---|
| 1 | Le relais dans l'app (connexion, envoi du texte, lecture des notes, repli si pas de réponse) et le script du conseiller | dépôt `bristol`, et une PR sur `ops-runner` |
| 2 | Essai sur l'appel d'essai, puis sur un vrai appel avec toi | Mac et serveur |
| 3 | La fiche du prochain appel demandée au serveur | une seconde PR sur `ops-runner` |
| 4 | La suite d'après-appel : note Twenty, mail confié à l'agent Commercial | une troisième PR |

Chaque étape passe par une PR relue ; aucune automatisation arrêtée n'est relancée, et rien n'est changé en
direct sur le serveur.
