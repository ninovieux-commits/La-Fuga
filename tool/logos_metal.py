# -*- coding: utf-8 -*-
"""Les logos d'Imperial et de Royal, refaits dans la feuille d'or et d'argent.

Le metal a d'abord ete pose PARTOUT -- touches, pieces, bandeaux, bulles --
puis retire : « bon finalement j'aime pas. Laisse le uniquement pour le
logo. » Il ne reste donc que ce script, qui remplace dans le fichier du logo
les pixels d'or par la feuille d'or et ceux d'argent par celle d'argent.

Le logo du menu est une IMAGE, et non un dessin : c'est ce qui permet de lui
donner une matiere sans que rien, dans l'application, ait a la connaitre.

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

# Les feuilles vivent AVEC les sources des logos, et non dans les assets de
# l'application : elles ne servent qu'ici. Les y laisser aurait embarque
# 436 Ko dans chaque installation pour deux fichiers que personne n'ouvre.
FEUILLES = {
    "or": "tool/logos_source/feuille_or.webp",
    "argent": "tool/logos_source/feuille_argent.webp",
}


def _couvre(im, taille):
    """La feuille mise a la taille du logo SANS deformation.

    Les feuilles sont en paysage et le logo est carre : les etirer
    aplatirait le grain dans un sens. On prend donc le plus grand des deux
    rapports, puis on rogne au centre -- la meme regle que `BoxFit.cover`
    du cote de l'application, pour que le grain soit le meme partout.
    """
    k = max(taille[0] / im.width, taille[1] / im.height)
    im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
    g = ((im.width - taille[0]) // 2, (im.height - taille[1]) // 2)
    return im.crop((g[0], g[1], g[0] + taille[0], g[1] + taille[1]))


def proche(p, c):
    return (abs(p[0] - c[0]) <= TOLERANCE
            and abs(p[1] - c[1]) <= TOLERANCE
            and abs(p[2] - c[2]) <= TOLERANCE)


def refais(nom):
    source = "tool/logos_source/logo_%s.webp" % nom
    cible = "assets/logos/logo_%s.webp" % nom
    logo = Image.open(source).convert("RGBA")
    feuilles = {k: _couvre(Image.open(v).convert("RGB"), logo.size)
                for k, v in FEUILLES.items()}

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
