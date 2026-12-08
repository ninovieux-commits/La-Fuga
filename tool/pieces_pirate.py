# -*- coding: utf-8 -*-
"""Les pieces du theme Pirate, detourees de leur fond vert.

Les sources sont dessinees sur un vert franc qui n'existe nulle part dans le
dessin. Le detourage est donc une seule regle, sans seuil par piece, sans
exception, sans coordonnee a designer : ce qui est vert s'en va.

    verdeur = v - max(r, b)

Au-dela de HAUT la verdeur ne peut venir que du fond : le pixel disparait.
En deca de BAS elle appartient au dessin : le pixel reste entier. Entre les
deux on est sur le liseret d'antialiasing du contour, et l'opacite suit la
droite qui joint les deux bornes. Le vert restant y est ensuite ecrase sur
max(r, b), faute de quoi les bords garderaient un halo pomme.

Usage :   python3 tool/pieces_pirate.py
"""

import os

from PIL import Image

SOURCE = 'tool/pieces_pirate_source'
SORTIE = 'assets/themes/themepirate'

BAS = 16    # en deca : le dessin
HAUT = 56   # au dela : le fond

PIECES = [
    'soldatblanc', 'soldatnoir',        # voiles en croix  -> activation orthogonale
    'gardeblanc', 'gardenoir',          # voiles en sautoir -> activation diagonale
    'chevalierblanc', 'chevaliernoir',  # poulpes
    'heritierblanc', 'heritiernoir',    # capitaines
    'nurseblanc', 'nursenoir',          # equipage
]


def detoure(chemin):
    im = Image.open(chemin).convert('RGB')
    W, H = im.size
    px = im.load()
    out = Image.new('RGBA', (W, H))
    q = out.load()
    for y in range(H):
        for x in range(W):
            r, v, b = px[x, y]
            fort = r if r > b else b
            verdeur = v - fort
            if verdeur >= HAUT:
                q[x, y] = (0, 0, 0, 0)
            elif verdeur <= BAS:
                q[x, y] = (r, v, b, 255)
            else:
                a = round(255 * (HAUT - verdeur) / (HAUT - BAS))
                q[x, y] = (r, fort, b, a)
    return out.crop(out.split()[3].getbbox())


def carre(im, cote=1024, marge=0.04):
    utile = round(cote * (1 - 2 * marge))
    k = min(utile / im.width, utile / im.height)
    im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
    out = Image.new('RGBA', (cote, cote), (0, 0, 0, 0))
    out.paste(im, ((cote - im.width) // 2, (cote - im.height) // 2), im)
    return out


def main():
    os.makedirs(SORTIE, exist_ok=True)
    for nom in PIECES:
        im = carre(detoure(os.path.join(SOURCE, nom + '.jpg')))
        chemin = os.path.join(SORTIE, nom + '.webp')
        im.save(chemin, 'WEBP', quality=88, method=6)
        print('%-16s %d Ko' % (nom, round(os.path.getsize(chemin) / 1024)))


if __name__ == '__main__':
    main()
