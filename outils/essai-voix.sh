#!/bin/bash
# L'essai de voix : la même phrase, la même voix de synthèse du Mac, trois façons de la dire. Personne ne ressent
# rien, et pourtant les mesures changent : elles disent comment une phrase est dite, pas dans quel état est quelqu'un.
#   bash outils/essai-voix.sh          après une compilation (./tester.sh ne suffit pas : swift build)
# La sortie est gardée dans sorties/essai-voix.txt, qui est dans git : c'est la preuve des chiffres cités.
set -euo pipefail
cd "$(dirname "$0")/.."
app=.build/debug/bristol
[ -x "$app" ] || { echo "Compile d'abord : swift build"; exit 1; }
d="$(mktemp -d)"; trap 'rm -rf "$d"' EXIT
voix=Thomas
phrase="Je vais y réfléchir et je reviens vers vous la semaine prochaine."
pauses="Je vais [[slnc 600]] y réfléchir [[slnc 900]] et je reviens vers vous [[slnc 500]] la semaine prochaine."
mots=$(echo "$phrase" | wc -w | tr -d ' ')
dire() { say -v "$voix" -r "$2" -o "$d/$1.wav" --data-format=LEI16@22050 "$3"; }
dire normal 175 "$phrase"
dire presse 260 "$phrase"
dire pauses 130 "$pauses"
{
  echo "Essai de voix du $(date '+%d/%m/%Y à %H h %M'), macOS $(sw_vers -productVersion), voix de synthèse « $voix »."
  echo "Phrase ($mots mots) : « $phrase »"
  echo "Commande : bash outils/essai-voix.sh (elle appelle « bristol voix <son> --mots $mots »)"
  echo ""
  for f in normal presse pauses; do
    case $f in normal) nom="normalement (say -r 175)";; presse) nom="plus vite (say -r 260)";; pauses) nom="avec trois pauses (say -r 130, blancs de 0,6, 0,9 et 0,5 s)";; esac
    echo "$nom"
    echo "    $("$app" voix "$d/$f.wav" --mots "$mots" | grep "^$f.wav" | sed 's/^[^:]*: //')"
  done
  echo ""
  echo "Ce sont des mesures physiques sur une voix de synthèse : des mots, des secondes, des hertz. Rien d'autre n'en est déduit."
} | tee sorties/essai-voix.txt
