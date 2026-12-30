#!/bin/bash
# Crée, une seule fois, le certificat « Bristol (signature locale) » qui garde les autorisations de macOS d'une
# version de Bristol à l'autre. À LANCER PAR ANTONIN LUI-MÊME : ni l'installateur ni un agent ne le lancent.
#
# Ce que ça ajoute au trousseau « session » (login) de ce Mac, et rien d'autre :
#   - un certificat auto-signé nommé « Bristol (signature locale) », valable dix ans, limité à la signature de code ;
#   - sa clé privée, que seul /usr/bin/codesign peut utiliser sans redemander.
# Rien n'est ajouté au trousseau Système, aucun réglage de confiance n'est changé, rien ne sort du Mac.
# Pour l'enlever : Trousseaux d'accès > session > Mes certificats > « Bristol (signature locale) » > Supprimer.
set -euo pipefail
nom="Bristol (signature locale)"
if security find-identity -p codesigning 2>/dev/null | grep -qF "\"$nom\""; then
  echo "Le certificat « $nom » existe déjà : rien à faire."; exit 0
fi
[ "${1:-}" = "--essai" ] || { read -r -p "Créer le certificat « $nom » dans ton trousseau session ? (oui/non) " reponse; [ "$reponse" = oui ] || { echo "Rien n'a été créé."; exit 1; }; }
atelier="$(mktemp -d)"; trap 'rm -rf "$atelier"' EXIT
cat > "$atelier/reglages.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $nom
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -keyout "$atelier/cle.pem" -out "$atelier/certificat.pem" -config "$atelier/reglages.cnf" 2>/dev/null
passe="$(/usr/bin/openssl rand -hex 16)"
/usr/bin/openssl pkcs12 -export -inkey "$atelier/cle.pem" -in "$atelier/certificat.pem" -name "$nom" -out "$atelier/bristol.p12" -passout "pass:$passe"
if [ "${1:-}" = "--essai" ]; then
  /usr/bin/openssl x509 -in "$atelier/certificat.pem" -noout -subject -enddate
  echo "Essai : le certificat se fabrique, rien n'a été mis dans le trousseau."; exit 0
fi
security import "$atelier/bristol.p12" -k "$HOME/Library/Keychains/login.keychain-db" -P "$passe" -T /usr/bin/codesign
echo "Certificat créé. Relance ./installer.sh : il doit dire « Signée « $nom » », puis redonne les autorisations une dernière fois."
