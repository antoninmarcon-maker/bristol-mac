#!/bin/bash
# Les étapes d'une passe. Appelé par outils/passe.sh (lui-même lancé par le verrou commun la nuit du 25/12).
# Ordre : le cœur seul d'abord (logique, essais, banc), puis tout le paquet, puis `swift test`.
set -u
niveau=$(pmset -g batt | grep -o '[0-9]*%' | tr -d '%' | head -1)
if [ "${niveau:-100}" -lt 20 ]; then echo "Batterie à ${niveau} % : pas de compilation."; exit 0; fi

rates=0
rate() { rates=$((rates + 1)); echo "ÉCHEC : $1"; }

erreurs() { grep -E "error|warning: (unused|var|imm|unre)|Build complete|Compiling|fatal" | awk '!vu[$0]++' | head -"${1:-90}"; }

python3 outils/essais.py

echo "--- 1. cœur seul : swift build ($(date +%T))"
BRISTOL_COEUR_SEUL=1 swift build 2>&1 | erreurs
coeur=${PIPESTATUS[0]}
if [ "$coeur" = "0" ]; then
  echo "--- 2. essais ($(date +%T))"
  BRISTOL_ESSAIS=1 BRISTOL_COEUR_SEUL=1 swift build --product bristol-essais 2>&1 | erreurs 120
  if [ "${PIPESTATUS[0]}" = "0" ]; then
    .build/debug/bristol-essais > sorties/essais.txt 2>&1
    code=$?
    echo "essais : code $code ; $(grep -c '^ok ' sorties/essais.txt) réussis"
    [ "$code" = "0" ] || rate "essais"
    grep -v "^ok " sorties/essais.txt | tail -150
  else
    echo "ESSAIS : COMPILATION RATÉE"; rate "compilation des essais"
  fi
  echo "--- 3. banc d'essai ($(date +%T))"
  .build/debug/bristol-banc scenarios/appel-fictif.json > sorties/banc.txt 2>&1
  code=$?
  echo "banc : code $code"; tail -52 sorties/banc.txt
  [ "$code" = "0" ] || rate "banc d'essai"
  # L'entretien rejoué : l'humeur de l'échange doit y être coupée, et le banc le vérifie.
  .build/debug/bristol-banc scenarios/entretien-fictif.json > sorties/banc-entretien.txt 2>&1
  code=$?
  echo "banc de l'entretien : code $code"; tail -24 sorties/banc-entretien.txt
  [ "$code" = "0" ] || rate "banc de l'entretien"
else
  echo "CŒUR : COMPILATION RATÉE"; rate "compilation du cœur"
fi

if [ "$coeur" = "0" ]; then
  echo "--- 3 bis. banc audio ($(date +%T))"
  swift build --product bristol-audio 2>&1 | erreurs 60
  if [ "${PIPESTATUS[0]}" = "0" ] && [ -f sorties/voix/eux.json ]; then
    .build/debug/bristol-audio sorties/voix scenarios/appel-fictif.json > sorties/banc-audio.txt 2>&1
    code=$?
    echo "banc audio : code $code (détail dans sorties/banc-audio.txt)"; tail -75 sorties/banc-audio.txt
    [ "$code" = "0" ] || rate "banc audio"
    .build/debug/bristol-audio sorties/voix scenarios/appel-fictif.json --echo > sorties/banc-audio-echo.txt 2>&1
    code=$?
    echo "banc audio avec écho : code $code (détail dans sorties/banc-audio-echo.txt)"; tail -32 sorties/banc-audio-echo.txt
    [ "$code" = "0" ] || rate "banc audio avec écho"
  else
    echo "banc audio : pas lancé (compilation ratée ou transcriptions absentes)"; rate "banc audio pas lancé"
  fi
fi

echo "--- 4. tout le paquet : swift build ($(date +%T))"
swift build 2>&1 | erreurs 140
tout=${PIPESTATUS[0]}
app=non
if [ "$tout" = "0" ]; then
  echo "TOUT COMPILE"; app=oui
else
  rate "compilation du paquet complet"
  echo "PAQUET COMPLET : COMPILATION RATÉE. Essai de l'app sans l'écoute en direct ($(date +%T))"
  BRISTOL_SANS_DIRECT=1 swift build --product bristol 2>&1 | erreurs 100
  if [ "${PIPESTATUS[0]}" = "0" ]; then echo "L'APP COMPILE SANS L'ÉCOUTE EN DIRECT"; app=oui; else echo "L'APP NE COMPILE PAS"; fi
fi

# La carte de fin d'appel : une image que l'app dessine sans rien afficher. On la fait pour l'appel rejoué, pour
# l'entretien (humeur coupée), puis à partir d'un dossier d'appel déjà écrit, comme le ferait Antonin après coup.
if [ "$app" = "oui" ]; then
  echo "--- 4 bis. carte de fin d'appel ($(date +%T))"
  rm -rf sorties/carte-dossier; rm -f sorties/carte.png sorties/carte-entretien.png
  .build/debug/bristol carte scenarios/appel-fictif.json sorties/carte.png > sorties/carte.txt 2>&1; c1=$?
  .build/debug/bristol carte scenarios/entretien-fictif.json sorties/carte-entretien.png >> sorties/carte.txt 2>&1; c2=$?
  .build/debug/bristol-banc scenarios/appel-fictif.json --dossier sorties/carte-dossier > /dev/null 2>&1
  dossier=$(ls -d sorties/carte-dossier/20* 2>/dev/null | tail -1)
  c3=1; [ -n "$dossier" ] && { .build/debug/bristol carte "$dossier" >> sorties/carte.txt 2>&1; c3=$?; }
  .build/debug/bristol carte sorties/dossier-qui-n-existe-pas >> sorties/carte.txt 2>&1; c4=$?
  cat sorties/carte.txt
  taille() { sips -g pixelWidth -g pixelHeight "$1" 2>/dev/null | awk '/pixel/{printf "%s ", $2}'; }
  echo "codes : appel rejoué $c1, entretien $c2, dossier existant $c3, dossier absent $c4 (attendu : 0 0 0 2)"
  echo "images : carte.png $(taille sorties/carte.png); carte-entretien.png $(taille sorties/carte-entretien.png); ${dossier:-aucun dossier}/carte.png $(taille "${dossier:-rien}/carte.png")"
  if [ "$c1" = "0" ] && [ "$c2" = "0" ] && [ "$c3" = "0" ] && [ "$c4" = "2" ] \
    && [ "$(taille sorties/carte.png)" = "2400 3000 " ] && [ "$(taille sorties/carte-entretien.png)" = "2400 3000 " ] \
    && [ -n "$dossier" ] && [ "$(taille "$dossier/carte.png")" = "2400 3000 " ] \
    && grep -q "Coupée : en entretien" sorties/carte.txt && ! grep -q "Claire\|Hugo" sorties/carte.txt; then
    echo "CARTE : les trois images sont écrites, 2400 × 3000 pixels, sans nom de l'autre."
  else
    rate "carte de fin d'appel"
  fi
fi
# La place prise dans la barre des menus : repliée, la casquette ne doit cacher que ce qu'elle écrit.
if [ "$app" = "oui" ]; then
  echo "--- 4 ter. emprise sur la barre des menus ($(date +%T))"
  .build/debug/bristol emprise > sorties/emprise.txt 2>&1; code=$?
  cat sorties/emprise.txt
  [ "$code" = "0" ] || rate "emprise sur la barre des menus"
fi
if [ "$coeur" = "0" ]; then
  echo "--- 5. swift test, avec les chemins des outils en ligne de commande ($(date +%T))"
  bash tester.sh --swift-test > sorties/swift-test.txt 2>&1
  code=$?
  echo "swift test : code $code (détail dans sorties/swift-test.txt)"
  [ "$code" = "0" ] || rate "swift test"
  grep -v -E "^\[[0-9]+/[0-9]+\]|^◇|^✔|Compiling|Build complete|Building for" sorties/swift-test.txt | awk '!vu[$0]++' | tail -45
fi

# BRISTOL_SANS_APP=1 : rien ne s'affiche à l'écran (à utiliser quand quelqu'un d'autre regarde l'app en même temps).
if [ "${BRISTOL_SANS_APP:-}" = "1" ]; then
  echo "--- 6. après : sauté (BRISTOL_SANS_APP=1)"
elif [ "$app" = "oui" ] && [ -f outils/apres.sh ]; then
  echo "--- 6. après ($(date +%T))"
  bash outils/apres.sh; apres=$?
  # Code 3 : tout est bon, sauf le survol que l'écran verrouillé empêche de vérifier.
  if [ "$apres" = "3" ]; then incomplete=1; elif [ "$apres" != "0" ]; then rate "appel rejoué dans l'app"; fi
fi

# BRISTOL_LANCEMENT=1 : vérifie aussi les commandes que le README donne (./tester.sh, ./lancer.sh), sur la copie du commit.
if [ "${BRISTOL_LANCEMENT:-}" = "1" ] && [ "$app" = "oui" ] && [ -f outils/lancement.sh ]; then
  echo "--- 7. les commandes du README ($(date +%T))"
  bash outils/lancement.sh || rate "commandes du README"
fi

echo ""
if [ "$rates" != "0" ]; then echo "PASSE ROUGE : $rates étape(s) ratée(s)."; exit 1; fi
if [ "${incomplete:-0}" = "1" ]; then
  echo "PASSE INCOMPLÈTE : aucune étape ratée, mais le survol n'est pas vérifié (écran verrouillé). À relancer écran ouvert."; exit 3
fi
echo "PASSE VERTE : aucune étape ratée."
