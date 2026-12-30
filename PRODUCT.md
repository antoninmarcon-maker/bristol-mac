# Product

<!-- impeccable:product-schema 1 -->

> Écrit le 25/12/2026, de nuit, sans entretien avec Antonin (il dormait et la consigne interdisait toute question).
> Tout vient de sa demande et de l'étude d'usage de ses 22 appels, du 21/10 au 24/12 (`ops-runner/docs/`, fichier « …refonte-2026-12-25.md »).
> Ce qui est une déduction est marqué « (déduit) ». À confirmer avec lui.

## Platform

macos

App native du Mac (AppKit et SwiftUI, macOS 26), qui vit dans l'encoche de l'écran. La valeur n'est pas dans la liste du skill de design (web, ios, android) : ce sont les repères d'Apple pour le Mac qui s'appliquent.

## Stack

Délégué : Swift 6, Swift Package Manager, sans Xcode (seuls les outils en ligne de commande sont installés). Aucune dépendance externe.

## Users

Antonin, seul utilisateur. Développeur indépendant, il mène des appels en visio ou au téléphone : prospects, clients, experts, entretiens. Pendant l'appel il parle, écoute et regarde son interlocuteur ; il n'a qu'un coup d'œil d'une seconde à donner. L'encoche est collée à la caméra : y lire une note ressemble à regarder l'autre dans les yeux.

## Product Purpose

Suivre un appel en direct et l'aider à ne rien oublier d'important. Phrase produit de l'étude : « Un copilote qui garde tes 3 objectifs sous tes yeux, te parle peu et au bon moment, et te dit tout de suite quand il n'entend plus. »

Réussi si : il sort de l'appel avec ses trois objectifs obtenus, il n'a pas été dérangé pendant qu'il parlait, et aucun appel n'est perdu parce qu'une voix n'était plus captée.

## Positioning

Ce qu'un outil voisin ne peut pas dire : la note attend qu'il se taise, elle est jetée si elle arrive trop tard, et elle ne revient jamais deux fois. Avant Bristol, ses appels recevaient une note toutes les 50 secondes, dont 38 % pendant qu'il parlait.

## Operating Context

- Un MacBook avec encoche, un appel dans le navigateur ou une app de visio, parfois le téléphone en haut-parleur.
- Avant l'appel : une fiche (interlocuteur, type d'appel, durée prévue, trois objectifs, contexte).
- Pendant : l'encoche. Rien d'autre à l'écran.
- Après : un dossier de séance lu par le skill `/bristol` (compte rendu, fiche CRM, passage à l'agent Commercial).

## Capabilities and Constraints

- Notes de 60 caractères au plus, une seule à la fois.
- Trois objectifs au plus, qui se cochent avec la phrase qui les prouve.
- Alertes locales sans modèle : annonce de la transcription oubliée, monologue, silence d'en face, voix perdue, temps restant.
- Humeur de l'échange : d'après les mots de l'autre, jamais sa voix, toujours avec sa raison, coupée en entretien et effaçable en cours d'appel (« C'est un entretien ») (étude, partie juridique).
- Conseils sur la voix d'Antonin : des faits mesurés (débit, silences, hauteur), sans jamais nommer un état.
- Français partout. Pas de « HT » sur un prix.
- Nom : « Bristol » (25/12/2026).

## Brand Commitments

Aucun engagement visuel donné par Antonin. Sa demande : « quelque chose de vraiment quali, de fini, de professionnel ».

## Evidence on Hand

- L'étude d'usage et ses chiffres (22 appels, 900 notes).
- Un appel fictif écrit pour le banc d'essai : `scenarios/appel-fictif.json` (personnages inventés).
- Aucune capture d'un vrai appel, aucun témoignage : à ne pas inventer.

## Product Principles

1. Le silence est l'état normal. L'app ne montre quelque chose que si cela change ce qu'il va dire.
2. Jamais pendant qu'il parle, sauf si l'appel est en train d'être perdu.
3. Une chose à la fois, lisible en une seconde.
4. Ce que l'app affirme, elle peut le prouver (la phrase qui coche un objectif, la raison d'une mesure).
5. Une panne se dit tout de suite et en clair.

## Accessibility & Inclusion

Lisible d'un coup d'œil à 60 cm : contraste élevé, pas d'information portée par la couleur seule, mouvement réduit respecté (réglage du système). (déduit)
