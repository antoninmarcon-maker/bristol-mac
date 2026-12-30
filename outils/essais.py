#!/usr/bin/env python3
"""Recopie les tests de Tests/BristolCoeurTests dans Essais/genere, sans le module Testing.

Les macros de Swift Testing deviennent des appels au petit harnais de Essais/Harnais.swift, et un
main.swift est écrit pour lancer chaque test. Rien n'est à modifier à la main dans Essais/genere.
"""
import pathlib
import re
import shutil

racine = pathlib.Path(__file__).resolve().parent.parent
source = racine / "Tests" / "BristolCoeurTests"
sortie = racine / "Essais" / "genere"
shutil.rmtree(sortie, ignore_errors=True)
sortie.mkdir(parents=True)

remplacements = [
    (r"^import Testing\n", ""),
    (r"await #expect\(throws: ", "await verifierErreurAsync("),
    (r"#expect\(throws: ", "verifierErreur("),
    (r"#expect\(", "verifier("),
    (r"#require\(", "exiger("),
    (r"@Suite ", ""),
    (r"@Test ", ""),
]

suites = []  # (nom, init_lance, [(test, asynchrone, lance)])
for fichier in sorted(source.glob("*.swift")):
    texte = fichier.read_text(encoding="utf-8")
    courante = None
    for ligne in texte.splitlines():
        m = re.search(r"@Suite struct (\w+)", ligne)
        if m:
            courante = [m.group(1), False, []]
            suites.append(courante)
            continue
        if courante is None:
            continue
        if re.match(r"\s+init\(\) throws", ligne):
            courante[1] = True
        m = re.search(r"@Test func (\w+)\(\)([^{]*)\{", ligne)
        if m:
            courante[2].append((m.group(1), "async" in m.group(2), "throws" in m.group(2)))
    for motif, par in remplacements:
        texte = re.sub(motif, par, texte, flags=re.M)
    (sortie / fichier.name).write_text("// Fichier généré par outils/essais.py : ne pas modifier.\n" + texte, encoding="utf-8")

lignes = [
    "// Fichier généré par outils/essais.py : ne pas modifier.",
    "import Foundation",
    "",
    "@MainActor func lancerLesEssais() async -> Int32 {",
    "    Essais.filtre = CommandLine.arguments.dropFirst().first",
]
total = 0
for nom, init_lance, tests in suites:
    for test, asynchrone, lance in tests:
        total += 1
        creation = ("try " if init_lance else "") + nom + "()"
        appel = ("try " if lance else "") + ("await " if asynchrone else "") + "suite." + test + "()"
        lignes.append(f'    await Essais.essai("{nom}", "{test}") {{ let suite = {creation}; {appel} }}')
lignes += ["    return Essais.conclure()", "}", "", "exit(await lancerLesEssais())", ""]
(sortie / "main.swift").write_text("\n".join(lignes), encoding="utf-8")
print(f"{total} essais recopiés dans {sortie.relative_to(racine)}")
