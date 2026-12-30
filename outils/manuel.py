#!/usr/bin/env python3
"""Met MANUEL.md en page web, à embarquer dans l'app avec ses images.

  python3 outils/manuel.py MANUEL.md <dossier de sortie>   écrit manuel.html et recopie les images citées

Ne connaît que ce que le manuel utilise : titres, paragraphes, listes, tableaux, code, images, gras, liens.
"""
import html
import pathlib
import re
import shutil
import sys

STYLE = """
body{max-width:44rem;margin:3rem auto;padding:0 1.5rem;font:17px/1.55 -apple-system,system-ui,sans-serif;color:#17171a;background:#f4f2ee}
h1{font-size:2rem;line-height:1.15}h2{font-size:1.3rem;margin-top:2.4rem}
img{max-width:100%;border-radius:10px}table{border-collapse:collapse;width:100%}
th,td{text-align:left;vertical-align:top;padding:.55rem .8rem .55rem 0;border-bottom:1px solid #17171a2b}
code{font:.88em ui-monospace,monospace;background:#17171a12;padding:.1em .3em;border-radius:4px}
pre{background:#17171a;color:#f5f2ea;padding:1rem;border-radius:10px;overflow-x:auto}pre code{background:none;padding:0}
@media(prefers-color-scheme:dark){body{color:#f5f2ea;background:#17171a}th,td{border-color:#f5f2ea33}code{background:#f5f2ea1f}pre{background:#000}a{color:#ffcc33}}
@media print{@page{margin:14mm}body{font-size:12px;line-height:1.4;max-width:none;margin:0;padding:0}h2{margin-top:1.2rem}img{max-height:5cm;width:auto}}
"""


def ligne(texte):
    morceaux = re.split(r"(`[^`]+`)", texte)
    for i, m in enumerate(morceaux):
        if m.startswith("`") and len(m) > 1:
            morceaux[i] = f"<code>{html.escape(m[1:-1])}</code>"
            continue
        # Espaces insécables, comme en typographie française : un guillemet ou un « : » ne part pas seul à la ligne.
        m = re.sub(r"« ", "«\u00a0", re.sub(r" ([»:;?!])", "\u00a0\\1", m))
        m = html.escape(m, quote=False)
        m = re.sub(r"!\[([^\]]*)\]\(([^)]+)\)", r'<img src="\2" alt="\1">', m)
        m = re.sub(r"\[([^\]]+)\]\(([^)]+)\)", r'<a href="\2">\1</a>', m)
        morceaux[i] = m
    return re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", "".join(morceaux))


def page(texte):
    sortie, lignes, i = [], texte.split("\n"), 0
    while i < len(lignes):
        l = lignes[i]
        if not l.strip():
            i += 1
        elif l.lstrip().startswith("```"):
            code, i = [], i + 1
            while not lignes[i].lstrip().startswith("```"):
                code.append(lignes[i])
                i += 1
            marge = min((len(c) - len(c.lstrip()) for c in code if c.strip()), default=0)
            sortie.append("<pre><code>" + html.escape("\n".join(c[marge:] for c in code)) + "</code></pre>")
            i += 1
        elif m := re.match(r"(#+) (.*)", l):
            n = len(m[1])
            sortie.append(f"<h{n}>{ligne(m[2])}</h{n}>")
            i += 1
        elif l.startswith("|"):
            rangs = []
            while i < len(lignes) and lignes[i].startswith("|"):
                rangs.append([c.strip() for c in lignes[i].strip().strip("|").split("|")])
                i += 1
            corps = ["<tr>" + "".join(f"<th>{ligne(c)}</th>" for c in rangs[0]) + "</tr>"]
            corps += ["<tr>" + "".join(f"<td>{ligne(c)}</td>" for c in r) + "</tr>" for r in rangs[2:]]
            sortie.append("<table>" + "".join(corps) + "</table>")
        elif re.match(r"(- |\d+\. )", l):
            genre = "ul" if l.startswith("-") else "ol"
            points = []
            while i < len(lignes) and (re.match(r"(- |\d+\. )", lignes[i]) or re.match(r"\s+\S", lignes[i])):
                if m := re.match(r"(?:- |\d+\. )(.*)", lignes[i]):
                    points.append(m[1])
                else:
                    points[-1] += " " + lignes[i].strip()
                i += 1
            sortie.append(f"<{genre}>" + "".join(f"<li>{ligne(p)}</li>" for p in points) + f"</{genre}>")
        else:
            bloc = []
            while i < len(lignes) and lignes[i].strip() and not re.match(r"(#+ |\||- |\d+\. |```)", lignes[i]):
                bloc.append(lignes[i].strip())
                i += 1
            sortie.append(f"<p>{ligne(' '.join(bloc))}</p>")
    titre = re.search(r"^# (.*)", texte, re.M)
    return (
        '<!doctype html><html lang="fr"><meta charset="utf-8"><meta name="viewport" content="width=device-width">'
        f"<title>{html.escape(titre[1] if titre else 'Manuel')}</title><style>{STYLE}</style>" + "\n".join(sortie) + "</html>\n"
    )


source, sortie = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
texte = source.read_text(encoding="utf-8")
sortie.mkdir(parents=True, exist_ok=True)
for image in re.findall(r"!\[[^\]]*\]\(([^)]+)\)", texte):
    (sortie / image).parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source.parent / image, sortie / image)
(sortie / "manuel.html").write_text(page(texte), encoding="utf-8")
