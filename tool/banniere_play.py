# -*- coding: utf-8 -*-
"""La banniere 1024x500 du Play Store, composee des images du jeu.

    python3 tool/banniere_play.py      # depuis la racine du depot

Rien d'invente : le fond est celui de l'icone (240,240,240) pour que la
fiche soit d'un seul tenant, la roue est l'icone elle-meme, et le titre est
la calligraphie d'origine, rognee sur son encre.
"""
from PIL import Image

FOND = (240, 240, 240)
L, H = 1024, 500
MARGE_G, LARGEUR_TITRE, ECART, ROUE, MARGE_D = 60, 480, 56, 380, 48

banniere = Image.new("RGB", (L, H), FOND)

# -- la roue, a droite ----------------------------------------------------
roue = Image.open("docs/play/icone-512.png").convert("RGBA")
roue = roue.resize((ROUE, ROUE), Image.LANCZOS)
banniere.paste(roue, (L - MARGE_D - ROUE, (H - ROUE) // 2), roue)

# -- le titre, a gauche, rogne sur son encre ------------------------------
titre = Image.open("assets/images/titre.webp").convert("RGBA")
boite = titre.split()[3].getbbox()
if boite is None:                      # fond blanc opaque : on rogne au noir
    boite = titre.convert("L").point(lambda v: 255 if v < 128 else 0).getbbox()
titre = titre.crop(boite)

echelle = min(LARGEUR_TITRE / titre.width, 320 / titre.height)
titre = titre.resize((round(titre.width * echelle), round(titre.height * echelle)),
                     Image.LANCZOS)
banniere.paste(titre,
               (MARGE_G + (LARGEUR_TITRE - titre.width) // 2,
                (H - titre.height) // 2),
               titre)

banniere.save("docs/play/banniere-1024x500.png")
print("banniere :", banniere.size, banniere.mode,
      "| titre", titre.size, "| roue", ROUE)
