#!/usr/bin/env python3
"""Fabrique les pistes audio de l'appel fictif avec les voix de synthèse du Mac (commande `say`).

Aucune voix réelle : « Toi » est la voix Thomas, « Eux » la voix Amélie. Sorties dans sorties/voix :
  toi.wav, eux.wav   les deux pistes, 16 kHz mono, avec un léger souffle (comme un micro et un son d'appel)
  toi-echo.wav       la piste « Toi » quand le micro capte aussi le haut-parleur (appel sans casque)
  verite.json        les vrais instants de chaque phrase : c'est contre eux que le banc mesure
"""
import array
import json
import pathlib
import random
import subprocess
import sys
import wave

HZ = 16000
VOIX = {"toi": "Thomas", "eux": "Amélie"}
racine = pathlib.Path(__file__).resolve().parent.parent
scenario = json.loads(pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else racine / "scenarios/appel-fictif.json").read_text(encoding="utf-8"))
sortie = racine / "sorties" / "voix"
clips = sortie / "clips"
clips.mkdir(parents=True, exist_ok=True)


def lire(fichier):
    with wave.open(str(fichier)) as w:
        assert (w.getframerate(), w.getnchannels(), w.getsampwidth()) == (HZ, 1, 2), fichier
        x = array.array("h")
        x.frombytes(w.readframes(w.getnframes()))
    # `say` laisse un blanc au début et à la fin : on le retire pour que les instants soient exacts.
    debut = next((i for i, v in enumerate(x) if abs(v) > 300), 0)
    fin = len(x) - next((i for i, v in enumerate(reversed(x)) if abs(v) > 300), 0)
    return x[debut:fin]


def ecrire(fichier, x):
    with wave.open(str(fichier), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(HZ)
        w.writeframes(x.tobytes())


pistes = {"toi": array.array("h"), "eux": array.array("h")}
verite = []
t = 1.0
for i, r in enumerate(scenario["repliques"]):
    fichier = clips / f"{i:02d}-{r['voix']}.wav"
    if not fichier.exists():
        subprocess.run(["say", "-v", VOIX[r["voix"]], "-o", str(fichier), "--data-format=LEI16@16000", r["texte"]], check=True)
    x = lire(fichier)
    debut = max(0.0, t + r.get("avant", 0.6))
    piste = pistes[r["voix"]]
    depart = round(debut * HZ)
    if depart > len(piste):
        piste.extend([0] * (depart - len(piste)))
    piste.extend(x)
    fin = len(piste) / HZ
    verite.append({"index": i, "voix": r["voix"], "debut": round(depart / HZ, 3), "fin": round(fin, 3), "texte": r["texte"]})
    t = fin

longueur = max(len(p) for p in pistes.values()) + 4 * HZ
for p in pistes.values():
    p.extend([0] * (longueur - len(p)))


def souffle(x, ecart, graine):
    hasard = random.Random(graine)
    return array.array("h", (max(-32768, min(32767, v + round(hasard.gauss(0, ecart)))) for v in x))


# Un micro de bureau souffle vers -55 dB, le son d'un appel est plus propre.
toi = souffle(pistes["toi"], 58, 1)
eux = souffle(pistes["eux"], 18, 2)
retard = round(0.08 * HZ)
melange = array.array("h", pistes["toi"])
for i in range(retard, longueur):
    melange[i] = max(-32768, min(32767, melange[i] + round(0.15 * pistes["eux"][i - retard])))
echo = souffle(melange, 58, 1)

ecrire(sortie / "toi.wav", toi)
ecrire(sortie / "eux.wav", eux)
ecrire(sortie / "toi-echo.wav", echo)
(sortie / "verite.json").write_text(
    json.dumps({"hz": HZ, "duree": round(longueur / HZ, 3), "voix": VOIX, "repliques": verite}, ensure_ascii=False, indent=1), encoding="utf-8"
)
print(f"{len(verite)} phrases, {longueur / HZ:.1f} s, dans {sortie.relative_to(racine)}")
