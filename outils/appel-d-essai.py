#!/usr/bin/env python3
"""Un appel d'essai sans personne en face.

Le Mac dit les répliques de Claire, un personnage inventé, avec une voix de synthèse. Les tiennes s'affichent
ici : tu les lis à voix haute, puis tu appuies sur Entrée pour que Claire réponde. Bristol écoute comme
pendant un vrai appel : ton micro d'un côté, le son du Mac de l'autre. Personne n'est enregistré à part toi.

    ./lancer.sh direct --fiche scenarios/fiche-essai.json    (dans un terminal)
    python3 outils/appel-d-essai.py                          (dans un autre)

Option : le nom d'une voix du Mac (par défaut Amélie), par exemple `python3 outils/appel-d-essai.py Thomas`.
Ctrl-C arrête l'essai à tout moment.
"""
import json
import pathlib
import re
import subprocess
import sys

racine = pathlib.Path(__file__).resolve().parent.parent
scenario = json.loads((racine / "scenarios" / "appel-fictif.json").read_text(encoding="utf-8"))
voix = sys.argv[1] if len(sys.argv) > 1 else "Amélie"

# Chaque ligne de `say -v ?` : le nom de la voix, sa langue (fr_FR), puis une phrase d'exemple.
liste = subprocess.run(["say", "-v", "?"], capture_output=True, text=True).stdout
voix_du_mac = [m.groups() for m in (re.match(r"^(.*?)\s+([a-z]{2}_[A-Z]{2})\b", ligne) for ligne in liste.splitlines()) if m]
if voix not in {nom for nom, _ in voix_du_mac}:
    francaises = sorted(nom for nom, langue in voix_du_mac if langue.startswith("fr_"))
    sys.exit(f"La voix « {voix} » n'est pas installée sur ce Mac. Voix françaises disponibles : {', '.join(francaises)}")

print("Appel d'essai : tu parles à Claire, gérante d'un atelier de verre (personnage inventé).")
print("Lis chaque réplique à voix haute, puis appuie sur Entrée. Ctrl-C pour arrêter.\n")
try:
    for replique in scenario["repliques"]:
        if replique["voix"] == "toi":
            input(f"À toi  ▸ {replique['texte']}\n        (Entrée quand tu as fini) ")
        else:
            print(f"Claire ▸ {replique['texte']}")
            subprocess.run(["say", "-v", voix, replique["texte"]], check=False)
except (KeyboardInterrupt, EOFError):
    print("\nEssai arrêté.")
    sys.exit(0)
print("\nFin de l'essai. Termine l'appel dans Bristol : ⌃⌥F, ou la touche « Terminer » de la casquette.")
