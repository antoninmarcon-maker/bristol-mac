#!/bin/bash
# L'essai de bout en bout, sur l'app installée : un vrai suivi d'une minute, sans personne en face.
#   ./outils/bout-en-bout.sh
# Le Mac dit une phrase (voix « Thomas ») : c'est la piste « Eux ». Une note est soufflée, l'appel est terminé, puis
# on regarde ce qui est écrit. Rien n'est accordé à ta place : s'il manque une autorisation, le script s'arrête et dit
# laquelle. Il ne démarre jamais pendant un appel, et ne prend pas une fiche que tu as préparée.
set -u
app=$(ls -d /Applications/Bristol*.app 2>/dev/null | head -1)
[ -n "$app" ] || { echo "Bristol n'est pas installé : ./installer.sh d'abord."; exit 1; }
bristol="$app/Contents/MacOS/Bristol"
phrase="Bonjour, ici l'essai de bout en bout. Notre budget est de trois mille euros, pour un démarrage début février."
rates=0
bon() { echo "ok     $1"; }
rate() { echo "RATÉ   $1"; rates=$((rates + 1)); }

echo "--- 1. L'app est libre et prête"
etat=$("$bristol" etat 2>&1)
if echo "$etat" | grep -q "^Bristol n'est pas ouvert"; then open -g "$app"; sleep 3; etat=$("$bristol" etat 2>&1); fi
echo "$etat" | sed 's/^/       /'
echo "$etat" | grep -q "^Aucun appel en cours" || { echo "Bristol est occupé : l'essai ne démarre pas."; exit 1; }
if echo "$etat" | grep -q "^Fiche prête"; then echo "Une fiche est prête pour ton prochain appel : l'essai la consommerait. Il ne démarre pas."; exit 1; fi
"$bristol" verifier; code=$?
[ "$code" = "0" ] || { echo "L'app n'est pas prête : l'essai s'arrête là. Fais le geste indiqué, puis relance."; exit 2; }
bon "« bristol verifier » répond prêt"

echo "--- 2. Suivre un appel, sans fiche"
sortie=$("$bristol" suivre 2>&1); code=$?
echo "$sortie" | sed 's/^/       /'
dossier=$(echo "$sortie" | sed -n 's/^DOSSIER=//p' | tail -1)
if [ "$code" != "0" ] || [ -z "$dossier" ]; then
  echo "Le suivi n'a pas démarré (code $code)."; "$bristol" etat | sed 's/^/       /'; exit 3
fi
debut=$(date +%s)
bon "suivi démarré : $dossier"
"$bristol" etat | grep -q "^Un appel est suivi" && bon "« bristol etat » le dit" || rate "« bristol etat » ne dit pas qu'un appel est suivi"
# La casquette d'un vrai appel est exclue des captures d'écran : on la cherche dans la liste des fenêtres.
if swift -e 'import CoreGraphics; import Foundation
let l = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
let n = l.filter { ($0[kCGWindowOwnerName as String] as? String ?? "").hasPrefix("Bristol") && ($0[kCGWindowLayer as String] as? Int ?? 0) > 0 }
for f in n { print("       fenêtre :", f[kCGWindowBounds as String] ?? "", "niveau", f[kCGWindowLayer as String] ?? "") }
exit(n.isEmpty ? 1 : 0)' 2>/dev/null; then bon "la casquette est à l'écran"; else rate "aucune fenêtre de Bristol à l'écran"; fi

echo "--- 3. Le Mac parle (piste « Eux »), puis une note est soufflée"
sleep 6
say -v Thomas "$phrase"
sleep 4
"$bristol" note "Essai : demande la date de démarrage" | sed 's/^/       /'
say -v Thomas "Et vous, quand pouvez-vous commencer ?"
reste=$((60 - ($(date +%s) - debut))); [ "$reste" -gt 0 ] && sleep "$reste"

echo "--- 4. Terminer"
"$bristol" terminer | sed 's/^/       /'
sleep 3
"$bristol" etat | grep -q "^Aucun appel en cours" && bon "l'app est revenue au repos" || rate "l'app ne dit pas « Aucun appel en cours »"

echo "--- 5. Ce qui est écrit"
for f in transcript.md agent-feed.md bilan.md carte.png; do
  [ -s "$dossier/$f" ] && bon "$f" || rate "$f manque ou est vide"
done
# On compte, on ne recopie pas : ce qui se dit dans un appel reste dans son dossier.
eux=$(grep -c "Eux" "$dossier/transcript.md" 2>/dev/null); eux=${eux:-0}
[ "$eux" -gt 0 ] && bon "la voix du Mac est transcrite ($eux ligne(s) « Eux »)" || rate "aucune ligne « Eux » : le son du Mac n'est pas entendu"
grep -qi "budget\|février\|euros" "$dossier/transcript.md" 2>/dev/null && bon "les mots de la phrase y sont" || rate "les mots de la phrase n'y sont pas"
grep -q "Essai : demande" "$dossier/notes.md" 2>/dev/null && bon "la note soufflée est dans notes.md" || rate "la note soufflée manque"

echo ""
echo "DOSSIER=$dossier (il ne contient que cet essai : tu peux le supprimer)"
if [ "$rates" = "0" ]; then echo "BOUT EN BOUT VERT"; else echo "BOUT EN BOUT ROUGE : $rates point(s) raté(s)"; fi
[ "$rates" = "0" ]
