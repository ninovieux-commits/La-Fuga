# -*- coding: utf-8 -*-
"""Le releve d'etat dit-il la verite sur un server.py qu'on fabrique ?

On ne peut pas tester contre le vrai serveur : il n'est pas dans le depot.
On fabrique donc des fichiers dont on CONNAIT l'etat — un fait de motifs
(rien n'est passe), un fait de remplacements (tout est passe), un mi-chemin —
et on regarde si le releve les classe comme il faut.

    python3 test_etat_des_patchs.py
"""
import io
import os
import sys
import tempfile

ICI = os.path.dirname(os.path.abspath(__file__))
SERVEUR = os.path.dirname(ICI)
sys.path.insert(0, SERVEUR)

import etat_des_patchs as E  # noqa: E402

resultats = []


def verifie(nom, obtenu, attendu):
    ok = (obtenu == attendu)
    resultats.append((ok, nom, obtenu, attendu))
    print("%s %s" % ("ok  " if ok else "ECHEC", nom))
    if not ok:
        print("      obtenu  : %r" % (obtenu,))
        print("      attendu : %r" % (attendu,))


def corrections(nom_fichier):
    module = E.charge(os.path.join(SERVEUR, nom_fichier))
    return E.corrections_du_module(module)


def fichier(texte):
    fd, chemin = tempfile.mkstemp(suffix=".py")
    os.close(fd)
    with io.open(chemin, "w", encoding="utf-8") as f:
        f.write(texte)
    return chemin


def etat(texte, nom_fichier):
    module = E.charge(os.path.join(SERVEUR, nom_fichier))
    return E.etat_dun_patch(texte, module)[0]


# ---- 1. chaque patch du dossier annonce bien ses corrections -------------
noms = sorted(n for n in os.listdir(SERVEUR)
              if n.startswith("patch_") and n.endswith(".py"))
muets = [n for n in noms if not corrections(n)]
verifie("tous les patchs annoncent leurs corrections", muets, [])
print("     %d patchs lus" % len(noms))

# ---- 2. un fichier fait de motifs : rien n'est passe ---------------------
TEMOIN = "patch_nulle.py"
c = corrections(TEMOIN)
avant = "\n\n".join(m for _, m, _ in c)
apres = "\n\n".join(r for _, _, r in c)
verifie("un fichier d'avant : a appliquer", etat(avant, TEMOIN), E.A_FAIRE)
verifie("un fichier d'apres : applique", etat(apres, TEMOIN), E.APPLIQUE)

# ---- 3. le mi-chemin, le seul cas qu'on ne verrait pas autrement ---------
if len(c) > 1:
    mixte = c[0][2] + "\n\n" + "\n\n".join(m for _, m, _ in c[1:])
    verifie("une moitie seulement : PARTIEL", etat(mixte, TEMOIN), E.PARTIEL)
else:
    print("ok   (ce patch n'a qu'une correction : pas de mi-chemin possible)")

# ---- 4. un fichier etranger ne declenche pas un faux « applique » --------
verifie("un fichier sans rapport : indecidable",
        etat("print('bonjour')\n", TEMOIN), E.INCONNU)

# ---- 5. la forme ancienne MOTIF/AJOUT est lue aussi ---------------------
ancien = "patch_classement.py"
verifie("la forme MOTIF/AJOUT est lue", len(corrections(ancien)), 1)
c2 = corrections(ancien)
verifie("et classee : avant", etat(c2[0][1], ancien), E.A_FAIRE)
verifie("et classee : apres", etat(c2[0][2], ancien), E.APPLIQUE)

# ---- 5bis. le piege qui m'avait eu : un patch qui INSERE ---------------
#
# Le texte d'avant survit a l'interieur du texte d'apres. Chercher le texte
# d'avant disait donc « a appliquer » sur une correction en place depuis un
# an. Et un patch passe APRES retouche la zone : le texte d'apres ne se
# retrouve plus mot pour mot, alors que la correction y est.
AVANT = """    DEFIS[defi_id] = {
        "defieur_pseudo": info["pseudo"],
        "cible_pseudo": cible_info["pseudo"],
    }"""
APRES = """    _dm = info.get("melo_random", 1500) if rnd else info["melo"]
    DEFIS[defi_id] = {
        "defieur_pseudo": info["pseudo"],
        "defieur_melo_du_mode": _dm,
        "cible_pseudo": cible_info["pseudo"],
    }"""

verifie("une insertion en place n'est pas « a appliquer »",
        E.etat_dune_correction(APRES, AVANT, APRES), E.APPLIQUE)
verifie("le texte d'avant seul : a appliquer",
        E.etat_dune_correction(AVANT, AVANT, APRES), E.A_FAIRE)

# Un patch ulterieur ALLONGE une des lignes ajoutees — exactement ce que
# `patch_ralliement` a fait au bloc du defi en y glissant `cible_sids`. La
# ligne d'origine est encore la, dans une plus longue : c'est en place.
ALLONGEE = APRES.replace(
    '        "defieur_melo_du_mode": _dm,',
    '        "defieur_melo_du_mode": _dm, "cible_sids": list(cibles),')
verifie("une ligne ajoutee puis allongee : en place",
        E.etat_dune_correction(ALLONGEE, AVANT, APRES), E.APPLIQUE)

# Une des lignes ajoutees a disparu, l'autre tient : en place, mais retouchee.
# On ne dit surtout pas « a appliquer » : reappliquer reecrirait le reste.
AMPUTEE = "\n".join(
    l for l in APRES.splitlines() if "melo_random" not in l)
verifie("une ligne ajoutee disparue : retouchee, pas a faire",
        E.etat_dune_correction(AMPUTEE, AVANT, APRES), E.RETOUCHE)

# Une ligne vraiment trop courte ne prouve rien : « try: » est partout.
verifie("les lignes trop courtes sont ignorees",
        E.lignes_ajoutees("a = 1", "a = 1\ntry:\n    pass"), [])

# Mais `import json` — onze caracteres — prouve tres bien son affaire, a
# condition de l'exiger en LIGNE ENTIERE. C'est le cas qui faisait passer
# patch_premove pour partiel.
IMPORTS_AVANT = "import os\nimport re\nimport sqlite3"
IMPORTS_APRES = "import json\nimport os\nimport re\nimport sqlite3"
verifie("une courte ligne ajoutee, presente : en place",
        E.etat_dune_correction(IMPORTS_APRES + "\n\ndef f():\n    pass",
                               IMPORTS_AVANT, IMPORTS_APRES), E.APPLIQUE)
verifie("la meme, absente : a appliquer",
        E.etat_dune_correction(IMPORTS_AVANT + "\n\ndef f():\n    pass",
                               IMPORTS_AVANT, IMPORTS_APRES), E.A_FAIRE)
verifie("et ailleurs dans le fichier, elle compte aussi",
        E.etat_dune_correction("import sys\nimport json\n" + IMPORTS_AVANT,
                               IMPORTS_AVANT, IMPORTS_APRES), E.APPLIQUE)
# En fragment, elle ne doit PAS compter : sinon un commentaire suffirait.
verifie("en fragment, elle ne compte pas",
        E.etat_dune_correction(
            "# on pourrait import json ici un jour\n" + IMPORTS_AVANT,
            IMPORTS_AVANT, IMPORTS_APRES), E.A_FAIRE)

# ---- 6. il ne modifie rien ----------------------------------------------
chemin = fichier(avant)
avant_octets = io.open(chemin, "rb").read()
sys.argv = ["etat_des_patchs.py", chemin, TEMOIN]
code = E.main()
verifie("le releve rend 0", code, 0)
verifie("et n'a pas touche au fichier",
        io.open(chemin, "rb").read(), avant_octets)
os.unlink(chemin)

echecs = [r for r in resultats if not r[0]]
print("")
if echecs:
    print("ECHEC : %d verification(s) sur %d" % (len(echecs), len(resultats)))
    sys.exit(1)
print("OK : %d verifications" % len(resultats))
