#!/bin/bash
# Lance Bristol depuis ce dossier, pour travailler dessus. L'app de tous les jours s'installe avec ./installer.sh.
#
#   ./lancer.sh              l'app : elle se pose dans la barre des menus et attend que tu démarres un appel
#   ./lancer.sh demo         rejoue l'appel d'essai sous l'encoche (ajoute --vitesse 4 pour aller plus vite)
#   ./lancer.sh direct       suit tout de suite un vrai appel (macOS demande le micro et le son du Mac la première fois)
#   ./lancer.sh diagnostic   ce que l'app voit de ce Mac, sans rien demander
#   ./lancer.sh aide         toutes les commandes
#
# Le script compile si besoin, range l'app dans construit/Bristol (essai).app, puis la lance. Cette copie a son
# propre identifiant : macOS ne la confond pas avec l'app installée, ni pour les autorisations, ni dans Spotlight.
# Les fichiers et dossiers donnés en argument (une fiche, un scénario, une image) se comptent depuis le dossier
# où la commande est tapée : on en fait des chemins complets avant de changer de dossier, et avant de passer
# par « open », qui lance l'app ailleurs. Le premier mot est la commande ; --vitesse et --mots prennent un nombre.
depart="$PWD"
arguments=()
rang=0
precedent=""
for a in "$@"; do
  rang=$((rang + 1))
  case "$a" in
    /*|-*) ;;
    *) if [ "$rang" -gt 1 ] && [ "$precedent" != "--vitesse" ] && [ "$precedent" != "--mots" ]; then a="$depart/$a"; fi ;;
  esac
  arguments+=("$a")
  precedent="$a"
done
set -- "${arguments[@]}"

cd "$(dirname "$0")" || exit 1

resume() { grep -E "error|Build complete" | awk '!vu[$0]++' | tail -8; }

swift build 2>&1 | resume
if [ "${PIPESTATUS[0]}" != "0" ]; then
  echo "La compilation complète a échoué : j'essaie sans l'écoute en direct (la démonstration marche quand même)."
  BRISTOL_SANS_DIRECT=1 swift build --product bristol 2>&1 | resume
  [ "${PIPESTATUS[0]}" = "0" ] || { echo "La compilation a échoué."; exit 1; }
fi

app="construit/Bristol (essai).app"
bash outils/assembler.sh .build/debug/bristol "$app" com.antoninmarcon.bristol.essai "Bristol (essai)" || exit 1

binaire="$app/Contents/MacOS/Bristol"
commande="${1:-app}"
case "$commande" in
  aide|--aide|-h)
    "$binaire" --aide ;;
  app|direct)
    if pgrep -f "construit/Bristol .essai..app/Contents/MacOS/Bristol" >/dev/null; then
      echo "Bristol (essai) tourne déjà : son menu est dans la barre des menus, en haut à droite."
      exit 0
    fi
    [ "$commande" = "app" ] && shift
    # Une app lancée par « open » ne reçoit pas les variables du terminal : on lui passe les siennes.
    # La clé de l'API, elle, se range dans le trousseau du Mac (voir le README) : jamais sur une ligne de commande.
    variables=()
    for v in BRISTOL_SEANCES BRISTOL_MODELE_DIRECT BRISTOL_MODELE_COMPTE_RENDU; do
      [ -n "${!v:-}" ] && variables+=(--env "$v=${!v}")
    done
    # Lancée comme une vraie app, pour que les autorisations de macOS portent son nom.
    open "${variables[@]}" "$app" --args "$@"
    echo "Bristol (essai) est lancé : son menu est dans la barre des menus, en haut à droite." ;;
  *)
    # Les commandes qui écrivent dans le terminal (demo, etats, historique, voix, diagnostic…).
    exec "$binaire" "$@" ;;
esac
