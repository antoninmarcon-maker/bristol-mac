# Bristol : le manuel

Bristol suit ton appel depuis l'encoche du Mac : tes trois objectifs sous les yeux, une note courte quand tu as fini
ta phrase, le bilan à la fin. **L'écoute d'un vrai appel n'a jamais tourné** : fais le premier essai sans personne en
face, avec la recette (`~/Documents/bristol/RECETTE.md`, dix minutes).

## Ouvrir

Spotlight (⌘Espace), « Bristol », Entrée, ou depuis les Applications. Aucune fenêtre ne s'ouvre et aucune icône ne
s'ajoute à la barre des menus : tout passe par l'encoche. À l'ouverture, elle demande « Suivre cet appel ? » pendant
une minute : un clic dessus (ou ⌃⌥S) et l'appel est suivi. Il n'écoute rien tant que tu n'as pas dit oui.

Son menu s'ouvre d'un clic sur l'encoche (la zone noire de la caméra). Tu y trouves « Suivre un appel », « Rejouer
l'appel d'essai » pour le voir travailler sans rien écouter, les autorisations, le bilan du dernier appel et
« Quitter Bristol ». Si Bristol est déjà ouvert et que tu le relances depuis Spotlight, la question « Suivre cet
appel ? » revient ; relance-le une seconde fois et c'est le menu qui s'ouvre (utile sur un écran sans encoche). Pour
retrouver une icône dans la barre des menus : la ligne « Icône dans la barre des menus » de ce menu.

## Une seule fois, avant le premier vrai appel

1. **La transcription** : menu, « Installer la transcription en français… ». Sans elle, rien de ce qui est dit ne s'écrit.
   Elle travaille sur ton Mac, le son n'en sort pas.
2. **Trois demandes de macOS** : Documents pour ranger tes appels, le micro pour t'entendre, le son du Mac pour entendre
   l'autre. Accepte-les. Pour ne pas les découvrir au début d'un rendez-vous : menu, « Demander les autorisations à
   macOS ». Après une mise à jour de l'app, macOS peut les redemander.
3. **La clé d'API**, seulement si tu veux que Claude écrive des notes et le compte rendu : le texte de l'appel lui est alors
   envoyé. La commande ci-dessous, à taper dans le Terminal, la demande sans l'afficher et la range dans le trousseau, le
   coffre du Mac.

```bash
security add-generic-password -U -a "$USER" -s bristol-cle-api -w
```

## Avant un appel : est-il prêt ?

À l'ouverture, Bristol vérifie ce qu'il lui faut : le micro, le son du Mac, la transcription en français, le dossier des
appels. S'il manque quelque chose, il le dit sous l'encoche, un point apparaît sur son icône, et le haut de son menu
donne ce qui manque avec le geste à faire. Quand tout va bien, le menu dit « Prêt à suivre un appel ».

Si macOS ouvre une fenêtre pendant que tu démarres, Bristol l'écrit (« macOS te pose une question ») et attend ta
réponse sans se figer. L'appel n'est suivi qu'une fois la casquette affichée : « Je suis l'appel ».

## Un appel

1. **Préparer** : menu, « Préparer le prochain appel ». La fiche s'ouvre dans TextEdit : titre, interlocuteur, `type`
   (`prospect`, `client`, `expert` ou `entretien`), durée en secondes, trois objectifs au plus. Les `indices` sont les mots
   de l'autre qui cochent l'objectif : sans indice, un objectif ne se coche que par le conseiller ou à la main
   (⌃⌥1 à 3), le menu le signale (« 1 objectif sans indice ») et le bilan écrit « non suivi » au lieu de « pas
   obtenu ». Enregistre. Une fiche sert à un seul appel ; le menu dit laquelle est prête.
2. **Démarrer** : menu, « Suivre un appel ». Dis à l'autre que tu fais transcrire l'échange.
   Si la fiche porte l'heure du rendez-vous (`"debutPrevu": "2026-12-28T14:00:00+01:00"`), l'encoche te le propose
   elle-même deux minutes avant : « Suivre cet appel ? ». Un clic sur la bulle ou ⌃⌥S, et le suivi démarre.
   ⌃⌥Espace pour passer. Sans réponse de ta part, rien n'est écouté.
3. **Finir** : ⌃⌥F, ou « Terminer l'appel » dans le menu.

| Raccourci | Effet |
|---|---|
| ⌃⌥P | Pause, puis reprise. En pause, rien n'est transcrit ni écrit |
| ⌃⌥F | Terminer l'appel |
| ⌃⌥S | Suivre l'appel proposé |
| ⌃⌥Espace | Masquer la note, ou passer l'appel proposé |
| ⌃⌥N | Demander une note (avec une clé) |
| ⌃⌥T | « J'ai annoncé la transcription » |
| ⌃⌥1, 2, 3 | Cocher ou décocher un objectif |

## Avec Claude Code : `/bristol`

Dans une session Claude Code, tape `/bristol` (tu peux ajouter qui tu appelles et ce que tu veux obtenir). La session :

1. lit ton agenda pour trouver l'appel en cours ou qui commence. S'il n'y a rien, elle cherche dans tes mails récents
   et dans le CRM, et sinon elle démarre quand même et comprend de qui il s'agit aux premières phrases ;
2. écrit la fiche (titre, interlocuteur, type, objectifs) et démarre Bristol. Un entretien coupe l'humeur ;
3. lit la transcription au fil de l'appel et te souffle des notes dans l'encoche. « Claude, … » dans ta phrase lui
   pose une question ;
4. à la fin (⌃⌥F), écrit le résumé dans le dossier de l'appel et met le CRM à jour.

Pour l'essayer sans personne : `/bristol essai`. Il rejoue l'appel d'essai, rien n'est écouté.

**Depuis ton téléphone** : ouvre l'app Claude, onglet Code, une session de ton Mac, et tape `/bristol`. Le Mac doit être
allumé et ouvert. Pour un appel passé au téléphone, il faut que le Mac entende les deux voix : fais sonner l'appel
sur le Mac (réglages de l'iPhone, « Appels sur d'autres appareils ») et réponds-y. Téléphone en haut-parleur à côté
du Mac, tout s'écrit sous « Toi » : les notes restent utiles, les chiffres du bilan non.

## Ce que montre l'encoche

![L'encoche pendant un appel](manuel-images/encoche.png)

Quelqu'un se tient dans l'encoche pendant l'appel : le personnage de l'icône. Ses yeux, à gauche de la caméra, te
disent que l'appel est suivi. Ils se tournent vers la caméra quand l'autre parle, se baissent vers toi quand c'est
toi, se ferment en pause. À côté : la jauge de l'humeur (vide : l'échange se ferme, à moitié : neutre, pleine : il s'ouvre). À droite de
la caméra : les objectifs à obtenir, en pastilles, et le temps qui reste. Quand un objectif est obtenu, sa pastille
devient une coche verte et le personnage le fête quatre secondes sous l'encoche.
Il lève la main : une note attend la fin de ta phrase.

Quand il a quelque chose à dire, il descend sous l'encoche, une phrase à la fois. Le signe devant la phrase dit ce
qu'elle est : « ? » jaune pour une question à poser, coche verte pour un fait vérifié, « # »
bleu pour un chiffre, carré jaune pour un rappel, carton rouge pour une alerte (elle passe devant tout). En plus
discret : une objection (rond creux), un signe d'intérêt (rond plein) ou un conseil sur ta voix (trois barres).
À la fin de l'appel, il te salue.

Repliée, elle ne prend dans la barre des menus que la place de ce qu'elle écrit.
**Pose la souris dessus**, elle se déplie : les objectifs et ce qui les prouve (un clic coche ou décoche), les dernières
phrases, l'humeur, ta part de parole, et les touches pour mettre en pause ou, seule à droite, terminer.

## Humeur, voix, tics

- **Humeur de l'échange** : se ferme, neutre ou s'ouvre, d'après les mots de l'autre (« trop cher », « ça m'intéresse »), avec la
  raison. Jamais d'après sa voix. Elle peut mal comprendre une phrase : garde ton jugement.
- **En entretien, elle est coupée.** Si la fiche avait le mauvais type, menu, **« C'est un entretien »** : elle s'arrête, et ce
  qu'elle avait lu est effacé.
- **Conseils sur ta voix** (« Tu accélères. », « Laisse un blanc. », « Ta voix monte. ») : ta voix comparée à ton début d'appel.
- **Tics** : « du coup », « euh », « en fait »… comptés dans tes phrases seulement.

Pour couper l'humeur ou les conseils, décoche-les dans le menu, avant l'appel.

## Après l'appel

- « Ouvrir le bilan du dernier appel » : une fenêtre avec ta note sur 10 et ses raisons, ta part de parole, tes tics, la courbe
  de l'humeur. Le nom de l'autre en est retiré s'il est sur la fiche. Relis-la avant de la montrer.
- Dans le bilan, le petit bouton de lecture à côté d'un objectif obtenu ou d'un moment de la courbe fait réentendre
  ce passage (il démarre trois secondes avant). Un second clic arrête.
- « Ouvrir le dossier des appels » : `Documents/Bristol`, un dossier par appel, avec le bilan, la transcription, la
  carte et le son de l'appel (`audio-toi.m4a`, `audio-eux.m4a`, environ 15 Mo par heure et par voix).

### Les captures d'écran

- Pendant un appel, Bristol photographie la fenêtre de la visio seulement quand c'est utile : un partage d'écran
  démarre ou change nettement de contenu, tu dis « Claude, capture », ou tu fais ⌃⌥C. Rien ne s'affiche dans l'encoche.
- Jamais l'écran entier : seulement la fenêtre de Zoom, Teams, FaceTime, ou un onglet dont le titre dit que c'est une
  visio (Meet…). Jamais une boîte mail, une messagerie, ni une fenêtre dont le titre parle de patient ou de mot de passe.
- Les images restent dans le dossier de l'appel (`ecran-0214.png` pour 2 min 14 s), les doublons sont retirés à la fin,
  et le bilan les montre dans une bande « Écran » : un clic ouvre l'image, le bouton fait réentendre le moment.
- Il faut l'autorisation macOS « Enregistrement de l'écran et de l'audio système » pour Bristol : menu de Bristol,
  « Demander les autorisations à macOS ». Sans elle, Bristol ne prend aucune capture et ne demande rien.
- Rien en pause, rien en entretien. Pour ne rien capturer : `"capturesEcran": false` dans `reglages.json`.

### L'encoche au repos

- Pendant un appel, tant qu'il n'y a rien à lire, Bristol ne montre que deux témoins collés à l'encoche : à gauche le
  point rouge de l'écoute (deux barres grises en pause), à droite un anneau qui se remplit à mesure que tes objectifs
  sont obtenus, avec en son centre le point du conseiller : vert s'il répond, jaune s'il peine (connexion, muet,
  injoignable), gris s'il n'y en a pas. Dès que l'autre a parlé, une petite jauge debout se pose à côté du point : vide, l'échange se ferme ;
  à moitié, neutre ; pleine, il s'ouvre. Ce sur quoi elle repose se lit en posant la souris. Pas plus de 24 points de
  chaque côté, rien sous la barre des menus.
- Elle ne grandit que si tu poses la souris dessus (le temps, les objectifs en clair, l'humeur, les touches), quand une
  note ou une question arrive, ou quand une voix n'arrive plus.
- `bristol encoche` imprime ce que l'app dessine à l'instant, en points, comparé à l'encoche de l'écran.

### Une écoute oubliée ou lancée par erreur

- Si personne ne dit une phrase en face pendant cinq minutes (toi seul qui parles ne compte pas), Bristol l'écrit dans
  l'encoche : « Personne en face : j'arrête dans 2 min. Clic pour continuer. » Deux minutes plus tard il termine
  l'appel lui-même et écrit le bilan. Une phrase d'en face remet tout à zéro. Si tu cliques (tu testes seul, l'autre
  est en retard), il ne redemande pas avant un quart d'heure. En pause, rien n'est compté.
- Chaque dossier d'appel dit ce qui l'a lancé, dans `origine.txt` (menu, bouton de l'encoche, question acceptée,
  commande).
- Un objectif obtenu que Bristol n'a pas coché se corrige après l'appel : dans le bilan, un clic sur son rond vide
  (un clic sur la coche pour revenir dessus), ou `bristol corriger <dossier> <objectif> "la phrase qui le prouve" --a 12:34`.
  Le bilan est refait, le journal de l'appel n'est pas touché, et le bilan d'origine est gardé dans
  `bilan-avant-correction`.
- Pour effacer un appel enregistré par erreur : menu de Bristol, « Supprimer le dernier appel… », ou
  `bristol supprimer <dossier>`. Le dossier part à la corbeille avec son enregistrement.
- Après une réinstallation, Bristol se rouvre sans poser « Suivre cet appel ? » : cette question n'arrive que quand
  c'est toi qui ouvres l'app.

### Garder les autorisations d'une version à l'autre

macOS attache le micro, le son du Mac et l'enregistrement de l'écran à la signature de l'app. Sans certificat, la
signature est anonyme et change à chaque compilation : macOS redemande tout après chaque installation. Avec un
certificat de signature à toi, créé une fois, l'identité reste la même et les autorisations tiennent.

À faire une seule fois, par toi (Bristol et ses scripts ne le font jamais à ta place) :

1. Dans le Terminal, depuis le dossier du dépôt : `bash outils/creer-certificat.sh`, et réponds `oui`. Le script dit
   en tête ce qu'il ajoute : un certificat auto-signé et sa clé dans ton trousseau « session », rien d'autre.
2. (Ou à la main : « Trousseaux d'accès », Assistant de certification > Créer un certificat, nom
   `Bristol (signature locale)`, Racine auto-signée, Signature de code.)
3. Relance `./installer.sh`. Il doit dire « Signée « Bristol (signature locale) » ».
4. Redonne les autorisations une dernière fois (menu de Bristol, « Demander les autorisations à macOS »). Au premier
   usage, macOS peut demander le mot de passe du trousseau pour signer : réponds « Toujours autoriser ».

Le certificat ne sort pas de ton Mac et ne sert qu'à signer cette app. Il vaut pour ce Mac seulement.

### Hors appel

- L'encoche ne montre rien tant que tu n'y passes pas. Pose la souris dessus un instant : elle s'agrandit et propose
  « Suivre un appel », « Dernier bilan » et « Menu », avec ce qui manque s'il manque quelque chose. Elle se replie
  quand la souris sort.
- Dans le bilan, pose la souris sur la courbe de l'humeur : un repère la suit et s'accroche aux points. Un clic
  rejoue ce moment, un trait bleu marque le passage en cours, un second clic arrête.

### Le son de l'appel

- Il est gardé sur le Mac, dans le dossier de l'appel, et ne part nulle part. Il sert à réentendre un passage.
- Il est supprimé tout seul au bout de 30 jours ; le bilan et la transcription restent. Pour changer la durée, écris
  `"conservationAudio": 90` dans `Documents/Bristol/reglages.json` (0 : jamais supprimé). Pour ne rien garder :
  `"enregistrementAudio": false`.
- En pause, rien n'est gardé. En entretien non plus, et `bristol entretien` efface ce qui l'avait été.
- Comme le son est gardé, le rappel du début dit « Dis que l'appel est enregistré et transcrit. » Dis-le : c'est à
  toi de prévenir, Bristol ne le fait pas à ta place.

## Si ça n'entend plus

- « Je n'entends plus l'autre côté. » : menu, « Relancer l'écoute ». Cela arrive surtout après un casque branché en route.
- « Écoute impossible » : la raison est écrite dessous et en haut du menu, avec le geste à faire. Souvent une
  autorisation refusée : Réglages Système, Confidentialité et sécurité, « Micro » ou « Enregistrement de l'écran et de
  l'audio système ». Puis menu, « Vérifier à nouveau ».
- L'app s'est fermée : rouvre-la, le menu propose « Le reprendre ».

## Pas encore essayé en vrai

L'écoute d'un vrai appel et les conseils sur ta voix ; `/bristol` sur un vrai appel (essayé sur l'appel rejoué seulement) et
depuis le téléphone ; les notes et le compte rendu écrits par Bristol seul, avec une clé ; le menu et la casquette avec une
vraie souris ; le partage d'écran (considère que l'autre voit la casquette).
