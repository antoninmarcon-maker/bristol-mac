#!/bin/bash
# Ce que la passe fait quand tout compile : l'app dessine ses états, rejoue l'appel fictif et se photographie.
cd "$(dirname "$0")/.." || exit 1
app=.build/debug/bristol
echo "--- diagnostic"; $app diagnostic 2>&1 | tail -12
echo "--- états de l'encoche"; $app etats sorties/etats.png scenarios/appel-fictif.json 2>&1 | tail -24
echo "--- appel rejoué dans l'app (vitesse 6, coupé d'office à 100 s)"
rm -rf sorties/demo-captures sorties/demo
rm -f sorties/ecran.png sorties/ecran-depliee.png
$app demo scenarios/appel-fictif.json --vitesse 6 --captures sorties/demo-captures --photo sorties/ecran.png --depliee sorties/ecran-depliee.png --quitter > sorties/demo.txt 2>&1 &
pid=$!
( sleep 100; kill $pid 2>/dev/null ) & garde=$!
wait $pid; code=$?
{ kill $garde && wait $garde; } 2>/dev/null
echo "code de sortie : $code"; tail -40 sorties/demo.txt
echo "--- images : $(ls sorties/demo-captures 2>/dev/null | wc -l | tr -d ' ') captures de l'encoche ; photo d'écran : $(ls sorties/ecran.png 2>/dev/null || echo aucune) ; dépliée : $(ls sorties/ecran-depliee.png 2>/dev/null || echo aucune)"
echo "--- survol : la casquette dépliée et ses touches"; grep -n "Casquette dépliée\|Clic sur" sorties/demo.txt
survol=0
grep -q "Clic sur « Garder ouvert » : pris" sorties/demo.txt && grep -q "Clic sur « Refermer » : pris" sorties/demo.txt || survol=1
# Écran verrouillé : macOS ne donne ni photo d'écran, ni clic aux fenêtres. On le dit, sans compter cela pour vert.
verrouille=0
if [ "$survol" = "1" ] && ioreg -n Root -d1 -a | plutil -extract IOConsoleUsers json -o - - | grep -q '"CGSSessionScreenIsLocked":true'; then
  verrouille=1; survol=0
  echo "SURVOL NON VÉRIFIÉ : l'écran du Mac est verrouillé, les clics et la photo d'écran sont impossibles."
fi
[ "$survol" = "0" ] || echo "SURVOL : la casquette ne s'est pas dépliée ou ses touches n'ont pas répondu."
dossier=$(ls -d sorties/demo/20* 2>/dev/null | tail -1)
if [ -n "$dossier" ]; then
  echo "--- dossier écrit : $dossier"; ls -la "$dossier" | tail -12; ls -la sorties/demo | tail -4
  echo "--- bilan.md"; cat "$dossier/bilan.md" | head -60
  echo "--- notes.md"; cat "$dossier/notes.md"
  echo "--- transcript.md (début)"; head -8 "$dossier/transcript.md"
fi
echo "--- historique"; $app historique --seances sorties/demo 2>&1 | tail -5
echo "--- voix (clip de synthèse)"; $app voix sorties/voix/clips/05-eux.wav --mots 17 2>&1 | tail -4
# L'appel rejoué doit s'être terminé seul (code 0), avoir écrit son dossier et sa carte, et la casquette doit
# s'être dépliée et avoir répondu à ses deux touches.
# La carte de fin d'appel doit être dans le dossier, et l'app doit l'avoir dit.
carte=0
grep -n "Carte de fin d'appel" sorties/demo.txt
[ -n "$dossier" ] && [ -s "$dossier/carte.png" ] && grep -q "Carte de l'appel : carte.png" sorties/demo.txt || carte=1
[ "$carte" = "0" ] || echo "CARTE : l'app n'a pas écrit carte.png dans le dossier de l'appel, ou la casquette ne l'a pas dit."
[ "$code" = "0" ] && [ -n "$dossier" ] && [ "$survol" = "0" ] && [ "$carte" = "0" ] || exit 1
[ "$verrouille" = "0" ] || exit 3
