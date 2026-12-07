# -*- coding: utf-8 -*-
"""Les logos d'Imperial et de Royal, refaits dans la feuille d'or et d'argent.

Le logo du menu est une IMAGE, et non un dessin : le metal pose a l'execution
ne l'atteint pas. On remplace donc, dans le fichier lui-meme, les pixels d'or
par la feuille d'or et les pixels d'argent par celle d'argent.

La source est `tool/logos_source/`, et non l'asset : un logo deja texture n'a
plus les couleurs plates qu'on cherche, et relancer le script sur son propre
resultat ne donnerait rien. On repart toujours de l'original.

    python3 tool/logos_metal.py      # depuis la racine du depot
"""
import os

from PIL import Image

OR = (217, 178, 76)
ARGENT = (191, 191, 204)
# Le webp a decale l'or d'une unite par canal : on ne compare pas a l'egalite.
TOLERANCE = 24

FEUILLES = {
    "or": "assets/images/feuille_or.webp",
    "argent": "assets/images/feuille_argent.webp",
}


def proche(p, c):
    return (abs(p[0] - c[0]) <= TOLERANCE
            and abs(p[1] - c[1]) <= TOLERANCE
            and abs(p[2] - c[2]) <= TOLERANCE)


def refais(nom):
    source = "tool/logos_source/logo_%s.webp" % nom
    cible = "assets/logos/logo_%s.webp" % nom
    logo = Image.open(source).convert("RGBA")
    feuilles = {
        k: Image.open(v).convert("RGB").resize(logo.size, Image.LANCZOS)
        for k, v in FEUILLES.items()
    }

    pixels = logo.load()
    tex = {k: v.load() for k, v in feuilles.items()}
    change = 0
    for y in range(logo.height):
        for x in range(logo.width):
            r, g, b, a = pixels[x, y]
            if a == 0:
                continue
            if proche((r, g, b), OR):
                nr, ng, nb = tex["or"][x, y]
            elif proche((r, g, b), ARGENT):
                nr, ng, nb = tex["argent"][x, y]
            else:
                continue
            pixels[x, y] = (nr, ng, nb, a)
            change += 1

    logo.save(cible, "WEBP", quality=92, method=6)
    print("%s : %d pixels habilles, %d Ko"
          % (cible, change, round(os.path.getsize(cible) / 1024)))


if __name__ == "__main__":
    for nom in ("imperial", "royal"):
        refais(nom)
