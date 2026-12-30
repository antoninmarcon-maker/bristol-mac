# Design de Bristol : quelqu'un dans l'encoche

Ce document décrit ce qui est dessiné aujourd'hui dans `Sources/BristolApp/Casquette.swift`, `Avatar.swift` et
`CorpsDeplie.swift`, et pourquoi. La première direction (un prompteur de régie, une lampe rouge, des objectifs
barrés) a été remplacée le 28/12/2026 à la demande d'Antonin : « ça ressemble encore un peu trop à l'ancienne
application », « j'aimerais bien avoir quelque chose d'un peu plus dynamique, avec un avatar ». La planche de tous les
états : `manuel-images/etats.png` (refaite par `./lancer.sh etats manuel-images/etats.png`).

## L'idée

Un bristol, c'est la fiche qu'on garde sous les yeux pendant un oral : quelques mots, lus d'un coup d'œil, que
l'autre ne voit pas. C'est ce que fait l'app, et c'est ce qu'elle montre : le personnage de son icône vit dans l'encoche pendant
l'appel. Antonin regarde la caméra ; juste à côté, deux yeux lui disent d'un coup d'œil que l'appel est suivi, qui est
entendu, et quand il y a quelque chose à lire.

Trois conséquences :

1. **Il montre ce que l'app fait, jamais ce que quelqu'un ressent.** Ses postures : il arrive, il écoute, il se
   penche pour souffler, il alerte, il s'inquiète quand une voix manque, il dort en pause, ses yeux sourient à la fin. Aucune
   n'est une humeur. L'humeur de l'échange garde son propre repère, une jauge, avec sa raison écrite.
2. **Rien ne bouge pour rien.** Ses mouvements sont courts et rares : un regard qui tourne, la
   bulle qui descend. Rien ne tourne en boucle, rien ne danse, rien n'attire l'œil loin de la caméra. Le temps se lit
   en minutes entières. Avec « Réduire les animations », tout devient un changement sec ou un fondu.
3. **L'app ne prend la main que si on vient la chercher.** Repliée, la casquette laisse passer les clics et ne
   prend jamais le clavier. Elle ne répond à la souris que lorsqu'elle est dépliée.

## Le personnage

| Ce que fait l'app | Ce qu'on voit |
|---|---|
| L'appel commence (« Je suis l'appel »), ou l'app annonce quelque chose hors appel | Il descend sous l'encoche et regarde Antonin, huit secondes |
| Elle écoute | Ses yeux sont dans le bandeau, à gauche de la caméra. Ils se tournent vers la caméra quand l'autre parle, se baissent vers Antonin quand c'est lui, regardent devant quand personne ne parle |
| Une note attend qu'Antonin ait fini sa phrase | Ses yeux se lèvent, et un petit anneau jaune paraît dans le bandeau |
| Elle souffle une question | Il descend, les yeux vers la note |
| Elle montre un fait, un chiffre, un rappel ou un relevé | Il descend, les yeux vers la note |
| Une alerte : il faut agir | Les yeux ronds, la bouche ouverte, et il sursaute une fois |
| Un objectif vient d'être coché | Les yeux plissés, deux petits sauts, quatre secondes |
| Une voix n'arrive plus | Les yeux ronds, et l'étiquette jaune qui dit laquelle |
| Pause | Les yeux fermés : deux traits, et le mot « pause » |
| L'appel est terminé | Les yeux plissés, sans geste |

Sa bouche est le seul rouge de l'interface : elle dit que l'app écoute. Quand il est descendu sous l'encoche, un
point rouge reste à sa place dans le bandeau. La posture se décide dans le cœur (`Affiche.Posture`), elle est testée
sans écran.

## Ce qu'on lit dans le bandeau, de gauche à droite

- **Ses yeux**, ou ce qui les remplace : « pause », l'étiquette jaune « Eux coupé », « Micro coupé », « Son coupé ».
- **« à l'écoute »** quand l'appel n'a pas d'objectifs : sans fiche, on voit quand même qu'il est suivi.
- **Trois petites barres qui montent**, comme un niveau de réception : l'humeur de l'échange. Une allumée : l'échange se ferme ; deux : neutre ; trois : il s'ouvre (la capsule vide d'avant se lisait comme un pictogramme manquant, 29/12/2026). Pas de
  mot, pas de couleur, et rien du tout quand elle est coupée, en pause ou quand la voix de l'autre n'arrive plus.
  S'il manque de la place, elle s'efface avant qu'un objectif ne soit coupé.
- **Les objectifs**, trois au plus. Celui qui reste à obtenir est une pastille avec son nom. Obtenu, il se réduit à
  une coche verte qui arrive avec un rebond : la place va à ceux qui restent, et la différence se voit sans la
  couleur. Au même moment la bulle descend quatre secondes : « Objectif atteint · Budget ».
- **Un petit anneau jaune** quand une note attend qu'Antonin ait fini sa phrase (la main levée, à cette taille, se lisait comme un trombone collé à ses yeux : retirée le 29/12/2026).
- **Le temps** : « 8 min » avant la fin prévue (sans signe moins, qui se lisait comme un dépassement), « temps écoulé », puis « +3 min ». Sans durée prévue, le temps passé.

Le bandeau ne prend dans la barre des menus que la place de ce qu'il montre, et rétrécit à mesure que les objectifs
sont obtenus.

## La bulle

Une note ne pend plus d'un bloc carré : elle arrive dans une bulle aux coins ronds, le plus rond du côté du visage.
Le personnage est à gauche, ce qu'il dit à droite, sur deux lignes au plus, en 16 points. La colonne de lecture a
une largeur fixe (264 points, une trentaine de caractères) pour que les yeux ne balaient pas sous la caméra.

Une note se comprend avant d'être lue : chaque type a son signe, sa couleur et sa façon d'arriver. Le signe suffit
sans la couleur.

| Forme | Quand | Dessin | Arrivée |
|---|---|---|---|
| Question à poser | le conseiller propose la phrase suivante (`bristol note`) | « ? » sur pastille jaune, texte blanc chaud | le signe grandit |
| Fait vérifié | le conseiller a vérifié quelque chose (`--fait`) | coche sur pastille verte, texte vert pâle | la coche rebondit |
| Chiffre | un chiffre à avoir sous les yeux (`--chiffre`) | « # » sur carré bleu, texte bleu pâle | le signe bascule |
| Rappel | le temps qui reste, la transcription à annoncer (`--rappel`) | un petit carré jaune, encre jaune | le signe grandit |
| Alerte | il faut agir tout de suite : `--alerte`, rendre la parole, une voix perdue | carton rouge plein, « ! », texte blanc gras ; elle passe devant tout | trois secousses |
| Objection, signe d'intérêt | relevés dans les mots de l'autre, avec les mots cités | rond creux, rond plein (comme sur la carte), encre sourde |
| Conseil sur ta voix | un fait mesuré sur le micro : « Tu accélères. » | trois barres, encre sourde |

Les deux dernières passent après tout le reste : quand Antonin se tait, que l'écran est libre et qu'aucune note
n'attend ; six secondes ; une fois par sujet et par appel. Une vraie note prend leur place au bout d'une seconde
et demie. Elles ne nomment jamais un état de la personne, ni Antonin ni l'autre.

La même bulle sert au début (« Je suis l'appel · 3 objectifs · 30 min prévues », ou « Sans fiche : pas d'objectifs
à suivre »), à la fin (« Appel terminé · 3 objectifs sur 3 · bilan écrit », six secondes) et hors appel, quand
l'app a quelque chose à dire : « Bristol n'est pas prêt », « macOS te pose une question ».

## La casquette dépliée

Quand la souris se pose sur la casquette, elle se déplie sous le bandeau, sur toute sa largeur, en un seul bloc aux
coins ronds. Elle répond à
trois besoins du milieu d'un appel : relire ce qui vient d'être dit, voir où en sont les objectifs et ce qui les
prouve, agir sans chercher un raccourci.

| Zone, de haut en bas | Ce qu'on y lit |
|---|---|
| Sous la caméra | Le personnage et la note en cours, à la même place que repliée. S'il n'y en a pas : la dernière note partie, en demi-teinte, avec son heure (« Dernière note · 2:15 ») |
| Les objectifs, côte à côte | Un trait au-dessus de chacun, clair quand il est obtenu : la rangée se lit comme l'avancée de l'appel. Dessous, l'heure et le bout de phrase qui le prouve, centré sur le mot entendu, ou « à obtenir ». Un clic coche ou décoche |
| Le fil, sur toute la largeur | Les dernières phrases, « Toi » et le prénom de l'autre, avec l'heure ; les notes passées y sont à leur place. La plus récente est en bas |
| Deux lignes | « Humeur » : la jauge, l'état et sa raison, ou pourquoi elle est coupée. « Toi » : part de parole, débit, tics |
| Les touches, en pastilles | À gauche : « Pause » ou « Reprendre », « Une note » (si le conseiller est branché ; éteinte pendant une pause), « Garder ouvert » ou « Refermer », et « Annonce faite » tant que la transcription n'a pas été annoncée. Seule au bout, à droite : « Terminer » |

Les règles, et pourquoi :

- **Elle s'ouvre après 0,15 seconde sur la casquette, et se replie 0,4 seconde après le départ de la souris.**
  Un passage rapide vers la barre des menus ne l'ouvre pas ; un tremblement au bord ne la referme pas.
- **Rien ne bouge sous la souris.** La zone de note, les deux lignes « Humeur » et « Toi » et le corps ont une hauteur fixe : une note qui arrive ou se
  retire ne déplace ni les objectifs ni les touches. Chaque touche a la largeur de son mot le plus long : quand
  « Pause » devient « Reprendre », ses voisines ne glissent pas. La touche « Annonce faite » est la dernière du
  groupe de gauche : quand elle disparaît, aucune autre ne change de place.
- **Un double-clic compte pour une seule pression.** Plusieurs touches changent de sens à la même place
  (« Pause » puis « Reprendre », « Terminer » puis « Confirmer », un objectif coché puis décoché) : une seconde
  pression au même endroit dans la demi-seconde est ignorée.
- **Une pression se voit.** « Une note » affiche « Note demandée » deux secondes. En direct, après « Confirmer »,
  la rangée dit « Je termine : j'attends les derniers mots. » le temps que la transcription rende les siens.
- **« Garder ouvert »** la laisse dépliée sans la souris, pour un moment où on relit en parlant. « Refermer » la
  replie tout de suite, et elle ne se rouvre pas sous la souris restée là.
- **« Terminer » est à part, au bout de la rangée, et demande une seconde pression** (« Confirmer », quatre
  secondes) : c'est le seul geste qui ne se rattrape pas.
- **Un objectif décoché par erreur se rattrape.** Recoché dans les dix secondes, il retrouve la phrase qui le
  prouvait. Plus tard, c'est toi qui l'affirmes : il est noté « coché à la main », et le bilan cite quand même
  la phrase que tu avais écartée.
- **Le fil ne coupe jamais une ligne en deux.** S'il déborde, il lâche ses phrases les plus anciennes.
- **Une phrase tient en deux lignes au plus** (le fil a toute la largeur), une preuve en 58 caractères.

Comment c'est fait, pour qui reprend le code : la position de la souris est lue trente fois par seconde quand
elle est près de la casquette ou que celle-ci est ouverte (sans autorisation à demander, et rien d'autre n'est
écouté) ; le panneau ne prend les clics que lorsque la souris est sur la casquette dessinée dépliée, sans marge
autour ; tant qu'un bouton de la souris est enfoncé, rien ne s'ouvre ni ne se ferme (un glisser qui passe par
là ne la déplie pas). L'automate d'ouverture et la garde contre le double-clic sont dans
`Sources/BristolCoeur/Survol.swift`, ce qui s'affiche dans `Sources/BristolCoeur/Depliee.swift` : tout cela est testé
sans écran.

## La carte de fin d'appel

À la fin, l'app écrit une image dans le dossier de l'appel (`carte.png`, 1200 × 1500 points, dessinée à
l'échelle 2). C'est là que va ce qui est spectaculaire : pendant l'appel, rien de tout cela n'est à l'écran.
La casquette n'en dit rien (un nom de fichier n'apprend rien à qui vient de raccrocher) ; dépliée, elle propose
« Voir la carte ».

C'est la feuille de résultats de l'appel, pas une affiche :

- **Papier clair** (le fond de la planche des états), encre sombre, police du système.
- **L'encoche en haut, au milieu**, avec le personnage : la carte se reconnaît comme venant de Bristol. Il a les yeux
  plissés quand la note est de 7 ou plus.
- **La note dans un pavé de couleur** (vert à partir de 7, jaune à partir de 5, corail en dessous), et à côté ce
  qui l'a fait monter (pastille verte) ou descendre (pastille corail).
- **Le moment fort**, dans un bandeau noir : le signe d'intérêt entendu au plus haut de la courbe, sinon le dernier
  objectif obtenu. Le personnage est à gauche et regarde le texte ; aucun texte n'est posé sur lui. Sans moment à
  retenir, le bandeau n'est pas dessiné.
- **Les couleurs de l'encoche** : vert pour ce qui est obtenu, bleu pour la part de parole de l'autre, rouge
  d'antenne pour la courbe de l'humeur. Les barres des tics sont à l'encre.
- **Deux colonnes** : le nom de la rangée à gauche, ce qu'elle dit à droite, des filets entre les rangées. Tout
  s'aligne sur ces deux bords.
- **De vrais tracés** : la barre de la parole a la longueur de ta part, la courbe passe par les points lus
  pendant l'appel, entre deux seuils en pointillé (se ferme, neutre, s'ouvre). Une objection est un rond creux, un
  signe d'intérêt un rond plein : la forme fait la différence, pas la couleur.
- **Aucun nom** : l'autre s'appelle « l'autre », son entreprise « l'entreprise ». La carte peut être montrée.
- **Lisible sur un téléphone** : aucune lettre sous 22 points.
- En bas, toujours : « Humeur lue dans les mots, jamais dans la voix de l'autre. » En entretien, la courbe
  laisse sa place vide et la rangée dit pourquoi.
- **La note se refait en lisant** : toutes les raisons qui l'ont fait bouger sont écrites, six au plus. Au-delà de
  quatre, les rangées se serrent et la courbe se tasse un peu ; la feuille garde sa taille.

## Couleurs et lettres

Noir `#000000` (la casquette prolonge l'encoche), texte `#F5F2EA`, second `#B5B1A6`, éteint `#8A867C`, carton
`#FFCC33` (ce qu'Antonin doit dire ou faire), vert `#5CDB94` (ce qui est acquis), bleu `#78C2FF` (un chiffre),
rouge `#DB2921` (l'alerte), rouge d'antenne pour la bouche du personnage. Police du système : rangée en 11,5 points, note en 16 points
demi-gras, fil en 12 points.

## Mouvement

Tout mouvement dure moins d'une demi-seconde et ne se répète pas : la bulle descend de l'encoche, la note s'ouvre
depuis la bouche du personnage, sa main se lève, ses pupilles tournent vers celui qui parle, un objectif obtenu se
réduit à une coche verte qui rebondit, le personnage saute deux fois, une alerte secoue son carton, le corps déplié
apparaît en fondu. Le seul geste répété est le salut de la fin, trois fois.
Avec « Réduire les animations » de macOS, tout cela devient un changement sec ou un simple fondu.

## Ce qui n'est pas validé

- **Le survol avec une vraie souris.** L'ouverture et les touches ont été vérifiées dans l'app par des clics
  fabriqués par l'app elle-même, pendant l'appel rejoué, et photographiées. Le délai d'ouverture, la gêne en
  allant vers la barre des menus et le confort de lecture se jugent à la main : parcours de `RECETTE.md`.
- **Le partage d'écran.** L'app demande au système de ne pas montrer la casquette dans une capture, mais ce
  réglage ne suffit sans doute plus depuis macOS 15. Tant que ce n'est pas vérifié depuis un second appareil,
  il faut considérer que l'autre peut la voir.
- **Le bandeau prend de la place dans la barre des menus**, de part et d'autre de la caméra. Depuis le 27/12 il ne
  prend, replié, que la place de ce qu'il montre : 120 points de chaque côté pour un appel sans objectif, jusqu'à
  200 avec trois objectifs longs encore à obtenir, puis de moins en moins à mesure qu'ils sont obtenus. Les menus ou les icônes qui se trouvent dessous restent cachés pendant l'appel.
  Il ne reprend toute sa largeur que déplié, sous la souris. `bristol emprise` donne la mesure, état par état.
  Si cela gêne encore avec des objectifs, la suite possible est de ne les écrire que dépliée (choix d'Antonin).
- La lisibilité pendant un vrai appel, caméra allumée, n'a été jugée par personne d'autre qu'Antonin sur une
  image fixe.
- **Le personnage en vrai.** Ses yeux ont été jugés sur la planche et sur l'appel d'essai rejoué, pas pendant un
  vrai appel : s'ils attirent trop l'œil quand la parole change souvent de côté, la suite est de ne les tourner
  qu'après une seconde de parole.
- Aucune maquette alternative n'a été produite : c'est une direction, pas un choix entre plusieurs.

## L'icône

Le personnage : il se penche depuis l'encoche, les yeux de côté, la main en porte-voix, la bouche rouge, sur le
jaune du carton. Sous 64 pixels il ne reste que l'encoche, la tête et les deux yeux, plus gros. Elle est dessinée par
le code (`Sources/BristolApp/Icone.swift`) et refaite à chaque installation. Dans la barre des menus, c'est sa tête
vue de face, en une couleur comme macOS le demande : un contour et deux yeux au repos, pleine pendant un appel, un
point à côté quand il manque quelque chose pour suivre un appel.
