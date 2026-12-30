#!/bin/bash
# Une passe complète : compile, teste, rejoue l'appel d'essai. À lancer par le verrou commun la nuit du 25/12 :
#   bash ~/Documents/ops-runner/logs/lourd.sh bash outils/passe.sh
# La passe compile le DERNIER COMMIT, recopié dans .passe/, et non le dossier de travail : on peut continuer
# d'écrire pendant qu'elle tourne, et ce qu'elle prouve porte sur un état nommé.
# Le journal complet va dans sorties/passe.log ; la fin du journal s'affiche.
cd "$(dirname "$0")/.." || exit 1
racine=$(pwd)
arbre="$racine/.passe"
mkdir -p sorties "$arbre"
[ -f sorties/passe.log ] && cp sorties/passe.log sorties/passe-precedente.log
code=0
{
  echo "=== passe $(date '+%F %T') ; batterie : $(pmset -g batt | tail -1 | awk '{print $3}') commit $(git rev-parse --short HEAD)"
  find "$arbre" -mindepth 1 -maxdepth 1 ! -name .build ! -name .build-test -exec rm -rf {} +
  git archive HEAD | tar -x -C "$arbre"
  # Le commit contient sorties/essai-voix.txt : ce dossier-là laisse la place au lien vers les vraies sorties.
  rm -rf "$arbre/sorties"
  ln -sfn "$racine/sorties" "$arbre/sorties"
  if [ -f "$arbre/outils/etapes.sh" ]; then ( cd "$arbre" && bash outils/etapes.sh ); code=$?; else echo "outils/etapes.sh absent : rien à faire"; code=1; fi
  echo "=== fin $(date '+%T') ; code $code"
} > sorties/passe.log 2>&1
tail -260 sorties/passe.log
# Le code de sortie dit si la passe est verte : une étape ratée ne passe plus inaperçue.
exit "$code"
