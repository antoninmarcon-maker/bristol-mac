# Recette de Bristol : dix minutes

Relue le 29/12/2026 (Bristol 84). Ici, ce qui demande ta main, ta voix ou ton matériel.

Ce que je n'ai pas pu vérifier sans toi tient en huit gestes. Tout se fait sans personne en face : le Mac joue
la voix de l'autre.

Pourquoi toi : l'écoute en direct a besoin de deux autorisations de macOS (le micro, le son du Mac) que toi
seul peux donner, et le survol demande une vraie souris.

## Les huit gestes

| # | Ce que tu fais | Ce que tu dois voir | Si ce n'est pas le cas |
|---|---|---|---|
| 1 | Ouvre Bristol (Spotlight), puis clique sur l'encoche : son menu s'ouvre, choisis « Rejouer l'appel d'essai » | L'appel d'essai se rejoue sous l'encoche : les yeux du personnage, les trois objectifs, des notes qui montent, « Appel terminé » au bout de quatre minutes | Dis-moi ce que le menu affiche |
| 2 | Pendant ce rejeu, pose la souris sur l'encoche et laisse-la une demi-seconde | Elle se déplie : le fil de l'appel à gauche, les objectifs à droite, les lignes « Humeur » et « Toi » dessous, les touches en bas. Elle se replie quand la souris s'en va | Dis-moi si elle ne s'ouvre pas, s'ouvre trop vite ou te gêne en passant vers la barre des menus |
| 3 | Clique un objectif déjà coché, attends une seconde, reclique-le. Puis clique « Garder ouvert », éloigne la souris, et reviens cliquer « Refermer » | L'objectif se décoche, puis retrouve la phrase qui le prouvait. L'encoche reste ouverte sans la souris, puis se replie | Dis-moi quelle touche ne répond pas, ou répond deux fois |
| 4 | Menu, « Installer la transcription en français… » (une seule fois, le temps d'un téléchargement) | En rouvrant le menu : « Modèle français installé. » | Si elle écrit « Installation impossible », copie-moi la raison : sans ce modèle, l'écoute ne transcrit rien |
| 5 | Menu, « Préparer le prochain appel » : la fiche d'essai s'ouvre, laisse-la telle quelle. Le menu l'annonce : « Fiche prête : Appel d'essai… ». Puis « Suivre un appel » | macOS demande l'accès aux Documents, au micro, puis au son du Mac, au nom de « Bristol ». Tu acceptes. L'encoche apparaît : « Je suis l'appel », puis les yeux du personnage | Si elle affiche « Écoute impossible », la raison est écrite dessous et dans le menu de Bristol |
| 6 | Dans le Terminal : `python3 ~/Documents/aparte/outils/appel-d-essai.py`. Lis tes répliques à voix haute, Entrée après chacune | Les phrases entrent au fil (souris sur l'encoche) : les tiennes sous « Toi », celles du Mac sous « Claire ». « Budget » se coche quand Claire dit « on a prévu autour de trois mille euros », « Date de démarrage » sur « début février » | Note ce qui manque : ta voix, celle du Mac, ou les deux |
| 7 | Au milieu de l'essai : ⌃⌥P, dis une phrase, ⌃⌥P | Le personnage ferme les yeux, à côté du mot « pause ». La phrase dite en pause n'est ni dans le fil ni dans `transcript.md` | C'est un défaut sérieux : dis-le-moi |
| 8 | À la fin : touche « Terminer » puis « Confirmer » (ou ⌃⌥F) | « Appel terminé · n objectifs sur 3 · bilan écrit ». Dans `Documents/Bristol`, un dossier `AAAA-MM-JJ_HHMM` avec `bilan.md`, `carte.png`, `transcript.md`, `agent-feed.md`. « Ouvrir le bilan du dernier appel », dans le menu, le rouvre | Envoie-moi le nom du dossier |

Le dossier de cet essai peut être supprimé ensuite : il ne contient que ta voix et une voix de synthèse.

## S'il te reste cinq minutes

Ces cas viennent de l'étude de tes 22 appels : ce sont ceux qui ont déjà fait perdre un appel.

- **Partage d'écran.** Lance un vrai appel avec toi-même (ton téléphone d'un côté), partage ton écran entier et
  regarde sur le téléphone si l'encoche se voit. Je ne promets pas qu'elle soit cachée : depuis macOS 15,
  le réglage qui cachait une fenêtre aux captures ne suffit sans doute plus. Tant que ce n'est pas vérifié,
  considère que l'autre peut la voir.
- **Conseils sur ta voix.** Pendant l'essai, parle trente secondes sans t'arrêter, puis tais-toi : « Laisse un
  blanc. » doit passer dans l'encoche. La ligne « Toi » de l'encoche dépliée doit donner ton débit.
- **Casque branché en cours d'appel.** Branche ou change de casque pendant l'essai. Le micro se relance seul.
  Si l'app dit « Eux coupé », menu de Bristol (un clic sur l'encoche), « Relancer l'écoute (casque branché, son perdu) ».
  L'app ne doit pas se fermer : c'est le point le plus à risque, corrigé sans avoir pu être essayé. Si elle se ferme,
  dis-moi quel casque, et branché ou débranché.
- **Casque USB avec micro.** Fais un essai avec, et ne dis rien pendant que le Mac parle : ses phrases doivent arriver sous
  « Claire ». Si ce sont les tiennes qui arrivent sous « Claire », l'app écoute le mauvais micro : dis-le-moi.
- **Sans casque.** Fais parler le Mac par ses haut-parleurs, tais-toi : aucune de ses phrases ne doit arriver sous « Toi »,
  et la ligne « Toi » ne doit donner aucun débit.
- **Pause au milieu d'une phrase.** Dis une longue phrase et mets en pause avant la fin. Le début doit être écrit,
  la fin non. Puis, en pause, choisis « Relancer l'écoute » : rien de ce que tu dis ne doit s'écrire.
- **« C'est un entretien ».** Pendant l'essai, après une objection de Claire, choisis cette ligne du menu : les trois petites barres de l'humeur
  disparaissent, et ni le bilan ni la carte ne parlent plus d'objection.
- **La fiche ne sert qu'une fois.** Après l'essai, ouvre le menu : il doit dire « Aucune fiche prête ».
- **Une voix qui disparaît.** Coupe le son du Mac une minute pendant que tu parles : un carton rouge doit dire
  « Je n'entends plus l'autre côté. » C'était la panne des 9 appels à trou.
- **Coupure de l'app.** Pendant l'essai, quitte Bristol de force (⌥⌘Échap), puis
  rouvre-le : le menu propose « Le reprendre ». Le fil et les objectifs doivent revenir.
- **Double-clic.** Double-clique « Pause » : elle ne doit compter qu'une fois (la touche passe à « Reprendre »
  et y reste). Même chose sur « Terminer » : un double-clic l'arme (« Confirmer ») sans terminer l'appel.
- **Raccourcis.** ⌃⌥Espace masque la note. S'il est déjà pris par une autre app, le menu de Bristol le dit.
- **Appel relayé par l'iPhone, partage d'un seul onglet de Chrome, second écran, changement de sortie audio** :
  à essayer au fil de tes prochains appels. Si une voix manque, le carton rouge doit le dire dans la minute.

## Ce que cette recette ne couvre pas

- Le conseiller (les notes écrites par Claude) et le compte rendu rédigé : il leur faut une clé d'API, voir le
  README. Sans clé, l'app tourne avec ses règles (annonce, monologue, temps, silence, objectifs par indices).
- Un vrai appel avec un tiers : à faire quand les huit gestes sont passés.
