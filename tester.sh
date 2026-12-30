#!/bin/bash
# Lance les tests de Bristol.
#
#   ./tester.sh               les essais du cœur et le banc sur l'appel rejoué (marche sur un Mac sans Xcode)
#   ./tester.sh --swift-test  les mêmes tests par `swift test` (Swift Testing)
#
# Sur un Mac qui n'a que les outils en ligne de commande, `swift test` ne trouve pas seul le module Testing :
# on lui donne les chemins. Avec Xcode installé, il les trouve tout seul.
cd "$(dirname "$0")" || exit 1

if [ "${1:-}" = "--swift-test" ]; then
  outils=/Library/Developer/CommandLineTools
  if [ "$(xcode-select -p 2>/dev/null)" = "$outils" ] && [ -d "$outils/Library/Developer/Frameworks/Testing.framework" ]; then
    cadres="$outils/Library/Developer/Frameworks"
    BRISTOL_COEUR_SEUL=1 exec swift test --build-path .build-test --disable-xctest \
      -Xswiftc -F -Xswiftc "$cadres" \
      -Xswiftc -plugin-path -Xswiftc "$outils/usr/lib/swift/host/plugins/testing" \
      -Xlinker -F -Xlinker "$cadres" \
      -Xlinker -rpath -Xlinker "$cadres" \
      -Xlinker -rpath -Xlinker "$outils/Library/Developer/usr/lib"
  fi
  BRISTOL_COEUR_SEUL=1 exec swift test --build-path .build-test
fi

python3 outils/essais.py || exit 1
BRISTOL_ESSAIS=1 BRISTOL_COEUR_SEUL=1 swift build 2>&1 | grep -E "error|Build complete" | awk '!vu[$0]++'
[ "${PIPESTATUS[0]}" = "0" ] || { echo "La compilation a échoué."; exit 1; }
.build/debug/bristol-essais "$@" | grep -v "^ok " ; essais=${PIPESTATUS[0]}
echo ""
echo "Banc d'essai sur l'appel rejoué :"
.build/debug/bristol-banc scenarios/appel-fictif.json ; banc=$?
echo ""
echo "Banc d'essai sur l'entretien rejoué (l'humeur de l'échange doit y être coupée) :"
.build/debug/bristol-banc scenarios/entretien-fictif.json ; entretien=$?
[ "$essais" = "0" ] && [ "$banc" = "0" ] && [ "$entretien" = "0" ] && echo "" && echo "Tout est vert." && exit 0
echo "" ; echo "Il y a des échecs." ; exit 1
