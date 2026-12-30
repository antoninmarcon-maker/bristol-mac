#!/bin/bash
# Vérifie les deux commandes que le README donne : ./tester.sh et ./lancer.sh (diagnostic, demo, app).
# Sur la copie du dernier commit (recommandé) :  BRISTOL_SANS_APP=1 BRISTOL_LANCEMENT=1 bash outils/passe.sh
# Sur le dossier de travail tel qu'il est :       bash outils/lancement.sh
# (la nuit du 25/12, toujours par le verrou commun : bash ~/Documents/ops-runner/logs/lourd.sh …)
cd "$(dirname "$0")/.." || exit 1
mkdir -p sorties
rates=0
if [ -L sorties ]; then ou="copie du dernier commit"; else ou="dossier de travail$(git diff --quiet || echo ', avec des modifications non commitées')"; fi
echo "=== lancement $(date '+%F %T') ; batterie : $(pmset -g batt | tail -1 | awk '{print $3}') commit $(git rev-parse --short HEAD) ; $ou"

echo "--- ./tester.sh"
./tester.sh > sorties/tester.txt 2>&1; code=$?
echo "code $code"; tail -6 sorties/tester.txt
[ "$code" = "0" ] || rates=$((rates + 1))

echo "--- ./tester.sh NomQuiNExistePas (doit échouer : aucun essai lancé)"
./tester.sh NomQuiNExistePas > sorties/tester-vide.txt 2>&1; code=$?
echo "code $code"; grep -i "aucun essai" sorties/tester-vide.txt | head -2
[ "$code" != "0" ] || rates=$((rates + 1))

echo "--- ./lancer.sh diagnostic"
./lancer.sh diagnostic > sorties/lancer-diagnostic.txt 2>&1; code=$?
echo "code $code"; tail -12 sorties/lancer-diagnostic.txt
[ "$code" = "0" ] || rates=$((rates + 1))

echo "--- ./lancer.sh demo --vitesse 12 --quitter (coupé d'office à 90 s)"
if pgrep -f "(bristol|MacOS/Bristol) demo" >/dev/null; then
  # Deux casquettes à l'écran en même temps fausseraient les essais visuels de l'autre.
  echo "sauté : une autre démonstration tourne en ce moment"
else
  ./lancer.sh demo --vitesse 12 --quitter > sorties/lancer-demo.txt 2>&1 &
  pid=$!
  ( sleep 90; kill $pid 2>/dev/null ) & garde=$!
  wait $pid; code=$?
  { kill $garde && wait $garde; } 2>/dev/null
  echo "code $code"; tail -4 sorties/lancer-demo.txt
  [ "$code" = "0" ] || rates=$((rates + 1))
fi

echo "--- ./lancer.sh (l'app dans la barre des menus), puis arrêt"
./lancer.sh > sorties/lancer-app.txt 2>&1; code=$?
echo "code $code"; tail -3 sorties/lancer-app.txt
sleep 5
pid=$(pgrep -f "construit/Bristol.+essai.+app/Contents/MacOS/Bristol" | head -1)
if [ -n "$pid" ]; then
  echo "l'app tourne (processus $pid) ; je l'arrête"
  kill "$pid"
else
  echo "l'app ne tourne pas"; rates=$((rates + 1))
fi
codesign --verify "construit/Bristol (essai).app" 2>&1 | head -2; echo "signature : code $?"
echo ""
if [ "$rates" = "0" ]; then echo "LANCEMENT VERT"; else echo "LANCEMENT ROUGE : $rates étape(s) ratée(s)"; fi
[ "$rates" = "0" ]
