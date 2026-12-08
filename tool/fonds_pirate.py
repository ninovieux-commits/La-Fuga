# -*- coding: utf-8 -*-
"""Les deux fonds du theme Pirate : le plateau et le fond du menu.

Les dessins d'origine sont saturés : posés tels quels, le plateau mange les
pieces et le menu mange les touches. Les deux passent donc sous le meme
voile blanc, a la meme force, pour que le jeu se lise par-dessus sans que
le decor disparaisse.

    sortie = dessin * (1 - VOILE) + blanc * VOILE

Un quart de blanc : au-dela, l'eau vire au gris et la carte au papier
delave ; en deca, les pieces et les touches se noient.

Idempotent : les sources sont dans `tool/fonds_pirate_source/`, jamais les
fichiers produits, donc rejouer le script ne voile pas deux fois.

Usage :   python3 tool/fonds_pirate.py
"""

import os

from PIL import Image

SOURCE = 'tool/fonds_pirate_source'
SORTIE = 'assets/themes/themepirate'

VOILE = 0.25

FONDS = [
    # (source, sortie, largeur, hauteur)
    ('eau.jpg', 'plateau.webp', 1024, 1170),
    ('carte.webp', 'fond.webp', 841, 1870),
]


def voile(im, part=VOILE):
    blanc = Image.new('RGB', im.size, (255, 255, 255))
    return Image.blend(im, blanc, part)


def main():
    os.makedirs(SORTIE, exist_ok=True)
    for source, nom, W, H in FONDS:
        im = Image.open(os.path.join(SOURCE, source)).convert('RGB')
        if im.size != (W, H):
            im = im.resize((W, H), Image.LANCZOS)
        chemin = os.path.join(SORTIE, nom)
        voile(im).save(chemin, 'WEBP', quality=86, method=6)
        print('%-14s %d x %d  %d Ko'
              % (nom, W, H, round(os.path.getsize(chemin) / 1024)))


if __name__ == '__main__':
    main()
