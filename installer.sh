#!/bin/bash
# Installe Bristol dans /Applications : compile, fabrique l'app, la signe sur place, la copie.
#   ./installer.sh
# Ensuite : Spotlight, « Bristol ». Rien n'est écouté tant que tu ne choisis pas « Suivre un appel ».
# Seule une version précédente de Bristol est remplacée. Aucune autre app n'est touchée.
# La commande /bristol de Claude Code (skill/SKILL.md et skill/screens.sh) est copiée dans ~/.claude/skills/bristol.
set -euo pipefail
cd "$(dirname "$0")"
identifiant=com.antoninmarcon.bristol
cible="/Applications/Bristol.app"

if [ -e "$cible" ]; then
  present="$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$cible/Contents/Info.plist" 2>/dev/null || echo inconnu)"
  [ "$present" = "$identifiant" ] || { echo "Il y a déjà une autre app à cet endroit ($cible, $present) : je n'y touche pas."; exit 1; }
fi
# L'app ouverte est remplacée sans rien demander, sauf si elle est occupée : on ne coupe jamais un appel.
# Le « é » du nom s'écrit de deux façons selon qui a créé le dossier : on ne le met pas dans le motif. Le motif ne
# prend que l'app elle-même (lancée seule, ou avec « direct » ou « demo »), pas une commande « bristol … » du terminal.
motif="^/Applications/Bristol\.app/Contents/MacOS/Bristol( (direct|demo)( .*)?)?$"
ouverte() { pgrep -f "$motif" >/dev/null; }
# Vrai si l'app ouverte ne suit rien : elle le dit elle-même (« bristol etat »).
libre() { "$cible/Contents/MacOS/Bristol" etat 2>/dev/null | grep -q "^Aucun appel en cours"; }
etait_ouverte=non
if ouverte; then
  etait_ouverte=oui
  if ! libre; then
    echo "Bristol est occupé : je n'y touche pas. Voici ce qu'il dit :"
    "$cible/Contents/MacOS/Bristol" etat 2>/dev/null | sed 's/^/  /'
    echo "Relance ./installer.sh quand l'appel est terminé."; exit 1
  fi
fi

# L'app s'appelait Aparté jusqu'au 28/12/2026. Si l'ancienne tourne encore, elle doit être libre, puis elle est
# fermée : deux apps ne se partagent pas l'encoche. Son dossier d'appels est déplacé, jamais recréé ni copié.
# Le « é » s'écrit de deux façons selon qui a créé le dossier : on ne le met pas dans les motifs.
ancienne="$(ls -d /Applications/Apart*.app 2>/dev/null | head -1 || true)"
motif_ancien="^/Applications/Apart.+\.app/Contents/MacOS/[Aa]parte( (direct|demo)( .*)?)?$"
if [ -n "$ancienne" ] && pgrep -f "$motif_ancien" >/dev/null; then
  if ! "$ancienne/Contents/MacOS/aparte" etat 2>/dev/null | grep -q "^Aucun appel en cours"; then
    echo "L'ancienne app (Aparté) est occupée : je n'y touche pas. Relance ./installer.sh quand l'appel est terminé."; exit 1
  fi
fi

echo "Compilation (une à trois minutes la première fois)…"
journal="$(mktemp)"
swift build -c release --product bristol >"$journal" 2>&1 || { grep -E "error" "$journal" | head -8; echo "La compilation a échoué : rien n'a été installé."; exit 1; }
rm -f "$journal"

atelier="$(mktemp -d)"; trap 'rm -rf "$atelier"' EXIT
bash outils/assembler.sh .build/release/bristol "$atelier/Bristol.app" "$identifiant" Bristol "$(git rev-list --count HEAD 2>/dev/null || echo 1)"
codesign --verify --strict "$atelier/Bristol.app"

# La compilation a pris du temps : un appel a pu commencer entre-temps. On revérifie avant de fermer l'app.
if ouverte; then
  etait_ouverte=oui
  libre || { echo "Un appel a commencé pendant la compilation : rien n'a été installé. Relance ./installer.sh ensuite."; exit 1; }
  "$cible/Contents/MacOS/Bristol" quitter >/dev/null 2>&1 || true
  # Une version d'avant le 28/12/2026 ne connaît pas « quitter » : elle ne suit rien (vérifié à l'instant), on l'arrête.
  if ouverte; then pkill -f "$motif" || true; fi
  for _ in 1 2 3 4 5 6 7 8 9 10; do ouverte || break; sleep 0.5; done
  ouverte && { echo "Bristol ne s'est pas fermé : rien n'a été installé."; exit 1; }
fi

if [ -n "$ancienne" ] && pgrep -f "$motif_ancien" >/dev/null; then
  "$ancienne/Contents/MacOS/aparte" etat 2>/dev/null | grep -q "^Aucun appel en cours" \
    || { echo "Un appel a commencé dans l'ancienne app pendant la compilation : rien n'a été installé."; exit 1; }
  "$ancienne/Contents/MacOS/aparte" quitter >/dev/null 2>&1 || true
  for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -f "$motif_ancien" >/dev/null || break; sleep 0.5; done
  pgrep -f "$motif_ancien" >/dev/null && { echo "L'ancienne app (Aparté) ne s'est pas fermée : rien n'a été installé."; exit 1; }
  etait_ouverte=oui
fi
anciens_appels="$(ls -d "$HOME"/Documents/Apart* 2>/dev/null | head -1 || true)"
if [ -n "$anciens_appels" ] && [ -d "$anciens_appels" ] && [ ! -e "$HOME/Documents/Bristol" ]; then
  mv "$anciens_appels" "$HOME/Documents/Bristol" && echo "Dossier des appels déplacé : $anciens_appels → $HOME/Documents/Bristol"
fi

# L'ancienne version ne part qu'une fois la nouvelle prête, et revient si la copie échoue.
[ -e "$cible" ] && mv "$cible" "$atelier/ancienne.app"
if ! ditto "$atelier/Bristol.app" "$cible"; then
  rm -rf "$cible"; [ -e "$atelier/ancienne.app" ] && mv "$atelier/ancienne.app" "$cible"
  echo "La copie dans /Applications a échoué."; exit 1
fi
echo "Bristol est installé : $cible"

# La commande /bristol de Claude Code (le skill qui suit l'appel depuis une session) suit la même version que l'app.
skill="$HOME/.claude/skills/bristol"
mkdir -p "$skill"
for f in SKILL.md screens.sh; do
  cmp -s "skill/$f" "$skill/$f" || { cp "skill/$f" "$skill/$f"; echo "Commande /bristol de Claude Code mise à jour : $skill/$f"; }
done
chmod +x "$skill/screens.sh"

# L'app qui tournait est rouverte, puis elle dit elle-même si elle est prête à suivre un appel. Après une mise à jour,
# macOS peut redemander le micro et le son du Mac (l'app est signée sur place) : le contrôle le dit tout de suite,
# pas au début du prochain appel.
# Rouverte sans la question « Suivre cet appel ? » : c'est l'installateur qui l'ouvre, pas le début d'un appel.
if [ "$etait_ouverte" = oui ]; then open -g --env BRISTOL_SANS_QUESTION=1 "$cible"; sleep 2; fi
echo ""
"$cible/Contents/MacOS/Bristol" verifier || true
echo ""
echo "Bristol attend sans icône : un clic sur l'encoche ouvre son menu. Pour refaire ce contrôle avant un rendez-vous :"
echo "  \"$cible/Contents/MacOS/Bristol\" verifier"
