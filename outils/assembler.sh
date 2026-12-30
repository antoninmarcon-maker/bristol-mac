#!/bin/bash
# Fabrique un .app complet à partir du programme compilé. Appelé par lancer.sh et installer.sh.
#   bash outils/assembler.sh <programme> <chemin de l'app> <identifiant> <nom affiché> [numéro de version interne]
set -euo pipefail
cd "$(dirname "$0")/.."
programme="$1"; app="$2"; identifiant="$3"; nom="$4"; numero="${5:-1}"
ressources="$app/Contents/Resources"
mkdir -p "$app/Contents/MacOS" "$ressources"
cp "$programme" "$app/Contents/MacOS/Bristol"
cp outils/Info.plist "$app/Contents/Info.plist"
for reglage in "CFBundleIdentifier $identifiant" "CFBundleName $nom" "CFBundleDisplayName $nom" "CFBundleVersion $numero"; do
  /usr/libexec/PlistBuddy -c "Set :$reglage" "$app/Contents/Info.plist"
done
cp scenarios/appel-fictif.json scenarios/fiche-essai.json "$ressources/"
# Le manuel en page web : il s'ouvre partout, sans app pour lire le Markdown.
python3 outils/manuel.py MANUEL.md "$ressources"
# L'icône est dessinée par le programme lui-même ; iconutil (fourni par macOS) la met en .icns.
images="$(mktemp -d)"; trap 'rm -rf "$images"' EXIT
"$programme" icone "$images/Bristol.iconset" >/dev/null
iconutil -c icns "$images/Bristol.iconset" -o "$ressources/Bristol.icns"
# Signature. Avec le certificat « Bristol (signature locale) » dans le trousseau d'Antonin, l'app garde la même
# identité d'une version à l'autre et macOS garde ses autorisations (micro, son du Mac, enregistrement de l'écran).
# Sans lui, signature anonyme : elle change à chaque compilation et macOS redemande tout. Ce script ne crée jamais
# le certificat : voir « Garder les autorisations » dans MANUEL.md.
identite="${BRISTOL_IDENTITE:-Bristol (signature locale)}"
if security find-identity -p codesigning 2>/dev/null | grep -qF "\"$identite\""; then
  codesign --force --sign "$identite" --identifier "$3" "$app" >/dev/null 2>&1 || { echo "Signature « $identite » impossible : $app"; exit 1; }
  echo "Signée « $identite » : macOS garde les autorisations d'une version à l'autre."
else
  codesign --force --sign - "$app" >/dev/null 2>&1 || { echo "Signature locale impossible : $app"; exit 1; }
  echo "Signature anonyme (pas de certificat « $identite ») : macOS redemandera le micro et le son du Mac."
fi
