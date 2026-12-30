# La lecture des visages pendant un appel

Écrit le 28/12/2026. Décision d'Antonin du même jour : lire les expressions pendant ses réunions, les siennes et
celles des autres, parce qu'il demande toujours l'accord des personnes avant de lancer l'enregistrement
(« je le demande systématiquement avant l'appel ou avant de lancer l'enregistrement, laisse-le activé par défaut »).

## Où on en est

| Partie | État |
|---|---|
| Les règles ci-dessous, en code (`Sources/BristolCoeur/Visages.swift`) | **Écrites et testées** : 12 essais dans `VisagesTests` |
| La synthèse en direct, mots et visage réunis (`Sources/BristolCoeur/Synthese.swift`) | **Écrite et testée** : 7 essais dans `SyntheseTests` |
| Le signal dans l'encoche : une jauge à trois niveaux à côté du point d'écoute, détail au survol | **En place**, nourri par les mots seulement |
| Le lecteur Vision (`Sources/BristolApp/LecteurDeVisages.swift`) et `bristol visages-essai <image ou vidéo>` | **Écrit, pas réglé** : il tourne, mais ses seuils (sourire, froncement) n'ont été regardés sur aucun vrai visage |
| La lecture en direct (caméra, fenêtre de la visio) | **Pas branchée** tant que le lecteur n'est pas réglé |
| Le réglage, le geste qui coupe, la marque « visage » sur la courbe du bilan | **Pas construits** : ils n'ont de sens qu'avec la lecture |

La lecture n'est pas construite parce qu'elle ne peut pas être vérifiée sans deux choses qui reviennent à Antonin :
l'autorisation macOS « Enregistrement de l'écran » pour Bristol, et un vrai appel avec des visages. Une lecture de
visages livrée sans avoir été regardée sur de vrais visages dirait n'importe quoi avec assurance.

Tant qu'elle n'est pas installée, Bristol ne lit aucun visage, et la phrase du bilan reste vraie : « Humeur lue dans
les mots, jamais dans la voix de l'autre. »

## Ce qui sera lu, et d'où

- **Ton visage** : par ta caméra, que Bristol ouvrirait en même temps que l'app de visio. Regard vers la caméra,
  sourire, moments où tu regardes ailleurs. Allumé d'office.
- **Les visages des autres** : dans la fenêtre de la visio, que Bristol regarderait à l'écran. Cela demande
  l'autorisation macOS « Enregistrement de l'écran », que toi seul peux donner. Bristol ne regarderait que cette
  fenêtre, pas le reste de l'écran.
- **Avec quoi** : Vision, la bibliothèque d'Apple, sur le Mac. Aucun service extérieur.

## Les règles

1. **Allumée d'office, coupable d'un geste.** Pour un appel prospect, client, expert ou sans type, les visages des
   autres sont lus sans question au démarrage. Un témoin dans l'encoche le montre ; un clic dessus ou un raccourci
   coupe la lecture pour l'appel en cours ; un réglage l'éteint pour de bon. Le dossier de l'appel dit si elle était
   allumée (`visages.json`).
2. **La phrase d'annonce nomme les deux choses.** Celle que Bristol propose au début : « Je prends des notes avec
   un outil qui transcrit l'appel et regarde les expressions des visages. Ça vous va ? » C'est toi qui la dis :
   l'app ne vérifie rien.
3. **Jamais en entretien, en réunion interne ou en formation.** Recrutement, RH, jury, point d'équipe, formation :
   le visage des autres n'est pas lu, quel que soit le réglage. `bristol entretien` coupe la lecture et efface ce
   qui avait été lu des autres. La raison : dans ces situations, lire les expressions de quelqu'un pèse sur une
   décision qui le concerne, et le règlement européen sur l'IA interdit la reconnaissance des émotions au travail et
   dans l'enseignement.
4. **Tout reste sur le Mac.** Aucune image ni aucun point du visage ne part au serveur ni ailleurs. Aucune image
   n'est gardée. Ce qui est écrit : un instant, un rang (« Visage 2 »), un fait. Le seul signal qui peut rejoindre
   le texte envoyé au conseiller est une ligne comme « Visage 1 : sourit à 12:04 ».
5. **Des faits, pas des suppositions.** La liste est fermée : sourit, fronce les sourcils, regarde l'écran, regarde
   ailleurs, hoche la tête, n'est plus à l'image, visage illisible. Aucune étiquette sur ce que la personne ressent
   (« stressé », « agacé », « ment »). Sur la courbe d'humeur, chaque point dit sur quoi il repose. Ni note, ni
   compte rendu, ni ligne du CRM ne nomme l'état intérieur de quelqu'un.
6. **Honnête sur la fiabilité.** Vignette petite, image compressée, visage de profil : sous un seuil de qualité,
   Bristol écrit « visage illisible » et ne trace rien.
7. **Personne n'est identifié.** Une ligne par visage, numérotée dans l'ordre d'apparition. Pas de reconnaissance
   faciale, pas de nom déduit de l'image.

## En direct : un seul signal (précision d'Antonin du 28/12/2026)

« Analyse en direct des émotions… pas trop surcharger non plus. »

- **Dans l'encoche repliée, un seul signal, sans texte** : la jauge à côté du point d'écoute. Trois niveaux : se
  ferme, neutre, s'ouvre. Elle réunit les mots de l'autre et ce que son visage montre. Un niveau ne change que s'il
  tient quatre secondes ; ce qu'un visage montre compte pendant vingt secondes.
- **Au survol, ce sur quoi elle repose**, deux lignes au plus : « dit « trop cher » », « fronce les sourcils ».
- **Une note seulement sur un basculement net** : « L'échange se ferme : demande ce qui bloque. », ou sa réouverture
  après s'être fermé. Pas plus d'une toutes les deux minutes.
- **Pour toi, rien en direct**, sauf « Regarde la caméra. » après une minute à regarder ailleurs, au plus toutes les
  cinq minutes. Le reste va au bilan.
- **Sans mots et sans visage lisible, pas de niveau.** Un visage seul nuance les mots ; il faut deux faits dans le
  même sens pour déplacer le niveau.

## Ce que les essais prouvent aujourd'hui

- Règle 1 : allumée d'office pour les quatre types permis ; le réglage et le geste la coupent ; le fichier du
  dossier garde la portée et la raison de la coupure.
- Règle 2 : la phrase d'annonce contient « transcrit » et « visages ».
- Règle 3 : un entretien n'est jamais lu, même réglage allumé ; « Réunion interne », « Formation… », « Point
  d'équipe », « Jury… », « Entretien RH », « Recrutement » non plus ; passer en entretien efface les observations
  des autres et n'en accepte plus.
- Règle 4 : une observation écrite n'a que trois champs (instant, rang, fait) ; le signal pour le conseiller est du
  texte ; l'en-tête envoyée au serveur ne parle ni de visage ni d'image.
- Règle 5 : aucun des faits ne contient un mot d'état intérieur.
- Règle 6 : sous le seuil, une seule ligne « visage illisible ».

Ce que les essais ne prouvent pas : que Vision voit juste sur une vignette de visio. Cela ne se saura que sur un
vrai appel.

## Ce qu'il reste à faire, dans l'ordre

1. Tu donnes à Bristol l'autorisation « Enregistrement de l'écran » (Réglages Système, Confidentialité et sécurité).
2. La lecture de ton propre visage, sur un appel d'essai avec ta caméra : c'est le plus simple à regarder ensemble.
3. La lecture de la fenêtre de visio, sur un vrai appel où tu as prévenu.
4. Le témoin dans l'encoche, le réglage, puis la place dans le bilan.

## À corriger ailleurs quand ce sera installé

La page Bristol du portfolio et le post LinkedIn disent que l'app ne lit « jamais la voix ni le visage ». Ils
resteront vrais jusqu'à l'étape 2. C'est la session qui tient ces textes qui les corrigera.
