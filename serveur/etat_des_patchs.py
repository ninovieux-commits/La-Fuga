# -*- coding: utf-8 -*-
"""Quels patchs sont deja dans le serveur, et lesquels attendent encore ?

Deux fois de suite, on a cru qu'un patch dormait alors qu'il tournait depuis
des semaines : le fichier `server.py` ne vit pas dans le depot — il est le
seul a savoir ce qu'il porte. Ce script le lui demande.

Chaque patch du dossier annonce ses corrections sous la forme (nom, motif,
remplacement). Un motif present veut dire que le patch n'est pas passe ; un
remplacement present, qu'il l'est. Compter les deux distingue le cas qui
compte vraiment : la correction a MOITIE appliquee, qu'un patch refuserait
d'achever et qu'on ne verrait nulle part ailleurs.

    python3 etat_des_patchs.py /home/ubuntu/lafuga/server.py
    python3 etat_des_patchs.py /home/ubuntu/lafuga/server.py patch_nulle.py

Il ne modifie rien. Il lit.
"""
import io
import os
import sys

DOSSIER = os.path.dirname(os.path.abspath(__file__))

A_FAIRE = "a appliquer"
APPLIQUE = "applique"
RETOUCHE = "applique+"
PARTIEL = "PARTIEL"
INCONNU = "indecidable"

# Deux seuils, parce que deux facons de chercher. Une ligne longue, on la
# cherche n'importe ou dans le fichier : un patch ulterieur a pu l'allonger,
# elle survit dans la plus longue. Une ligne courte — `import json` — ne se
# cherche qu'en LIGNE ENTIERE : en fragment elle se retrouverait partout.
# Et en dessous de huit caracteres, une accolade ou un `try:`, on renonce :
# la voir ne prouverait rien.
MINIMUM = 8
ASSEZ_LONGUE = 16


def corrections_du_module(module):
    """Les triplets (nom, motif, remplacement) que le patch annonce.

    Les patchs ne s'accordent pas sur le nom de leur liste — CORRECTIONS,
    EDITS, CHANGEMENTS — et les plus anciens n'en ont pas du tout : ils
    posent un MOTIF et un AJOUT a la racine. On prend les deux formes plutot
    que d'aller renommer vingt fichiers deja deployes.
    """
    trouves = []
    for nom in dir(module):
        if nom.startswith("__"):
            continue
        valeur = getattr(module, nom)
        if not isinstance(valeur, (list, tuple)):
            continue
        for item in valeur:
            if (isinstance(item, (list, tuple)) and len(item) == 3
                    and all(isinstance(x, str) for x in item)):
                trouves.append(tuple(item))
    if trouves:
        return trouves
    motif = getattr(module, "MOTIF", None)
    ajout = getattr(module, "AJOUT", None)
    if isinstance(motif, str) and isinstance(ajout, str):
        return [("la correction", motif, ajout)]
    return []


def lignes_ajoutees(motif, remplacement):
    """Ce que la correction AJOUTE, ligne a ligne.

    Chercher le bloc d'apres mot pour mot ne marche pas : un patch passe
    apres celui-la retouche la meme zone, et le bloc ne se retrouve plus,
    alors que la correction est bien en place. Les lignes ajoutees, elles,
    survivent une par une.
    """
    deja = set(l.strip() for l in motif.splitlines())
    vues = set()
    ajoutees = []
    for ligne in remplacement.splitlines():
        texte = ligne.strip()
        if (len(texte) >= MINIMUM and texte not in deja
                and texte not in vues):
            vues.add(texte)
            ajoutees.append(texte)
    return ajoutees


def index_des_lignes(source):
    """Les lignes du serveur, nues, pour y chercher une ligne courte."""
    return frozenset(l.strip() for l in source.splitlines())


def ligne_presente(ligne, source, lignes):
    if len(ligne) >= ASSEZ_LONGUE:
        return ligne in source
    return ligne in lignes


def etat_dune_correction(source, motif, remplacement, lignes=None):
    """Vu du fichier : cette correction est-elle passee ?

    On compte les lignes ajoutees presentes dans le serveur. Toutes : c'est
    passe. Aucune, et le texte d'avant est encore la : c'est a faire. Entre
    les deux : c'est passe, puis quelqu'un y a retouche — ce qui est l'etat
    normal d'un serveur ou quinze patchs se sont succede.
    """
    ajoutees = lignes_ajoutees(motif, remplacement)
    if not ajoutees:
        # Une correction qui n'ajoute rien ne RETIRE que du texte : le bloc
        # d'avant encore present est alors la preuve qu'elle n'est pas passee.
        if motif and motif in source:
            return A_FAIRE
        return APPLIQUE if remplacement in source else INCONNU

    if lignes is None:
        lignes = index_des_lignes(source)
    presentes = sum(1 for l in ajoutees
                    if ligne_presente(l, source, lignes))
    if presentes == len(ajoutees):
        return APPLIQUE
    if presentes == 0:
        return A_FAIRE if (motif and motif in source) else INCONNU
    return RETOUCHE


def etat_dun_patch(source, module):
    corrections = corrections_du_module(module)
    if not corrections:
        return INCONNU, []
    lignes = index_des_lignes(source)
    etats = [(nom, etat_dune_correction(source, m, r, lignes))
             for nom, m, r in corrections]
    valeurs = set(e for _, e in etats)
    # Une correction retouchee est une correction en place : ce qui distingue
    # un patch partiel, c'est qu'il reste du texte d'AVANT, intact.
    if A_FAIRE not in valeurs:
        if valeurs == {INCONNU}:
            return INCONNU, etats
        return APPLIQUE, etats
    if valeurs <= {A_FAIRE, INCONNU}:
        return A_FAIRE, etats
    return PARTIEL, etats


def charge(fichier):
    """Importe un patch sans l'executer : leur `main()` est sous __main__."""
    nom = os.path.basename(fichier)[:-3]
    if sys.version_info[0] >= 3:
        import importlib.util
        spec = importlib.util.spec_from_file_location(nom, fichier)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        return module
    import imp
    return imp.load_source(nom, fichier)


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    chemin = sys.argv[1]
    if not os.path.isfile(chemin):
        print("Fichier introuvable : %s" % chemin)
        return 1
    with io.open(chemin, encoding="utf-8") as f:
        source = f.read()

    if len(sys.argv) > 2:
        patchs = [os.path.join(DOSSIER, os.path.basename(a))
                  for a in sys.argv[2:]]
    else:
        patchs = sorted(os.path.join(DOSSIER, n) for n in os.listdir(DOSSIER)
                        if n.startswith("patch_") and n.endswith(".py"))

    par_etat = {A_FAIRE: [], APPLIQUE: [], PARTIEL: [], INCONNU: []}
    details = {}
    for fichier in patchs:
        nom = os.path.basename(fichier)
        if not os.path.isfile(fichier):
            print("Patch introuvable : %s" % nom)
            return 1
        try:
            module = charge(fichier)
        except Exception as e:
            par_etat[INCONNU].append(nom)
            details[nom] = [("illisible : %s" % e, INCONNU)]
            continue
        etat, etats = etat_dun_patch(source, module)
        par_etat[etat].append(nom)
        details[nom] = etats

    print("server.py : %d lignes" % source.count("\n"))
    print("")
    for etat, titre in ((A_FAIRE, "A APPLIQUER"), (PARTIEL, "PARTIELS"),
                        (INCONNU, "INDECIDABLES"), (APPLIQUE, "DEJA EN PLACE")):
        noms = par_etat[etat]
        if not noms:
            continue
        print("%s (%d)" % (titre, len(noms)))
        for nom in noms:
            sous = details[nom]
            if etat == APPLIQUE:
                # Deja en place : on ne deroule rien, on signale seulement les
                # corrections qu'un patch ulterieur a retouchees.
                bouge = [n for n, e in sous if e != APPLIQUE]
                suffixe = ("  (%d correction(s) retouchee(s) depuis)"
                           % len(bouge)) if bouge else ""
                print("  %s%s" % (nom, suffixe))
                continue
            print("  %s" % nom)
            for sous_nom, sous_etat in sous:
                print("      %-12s %s" % (sous_etat, sous_nom))
        print("")
    if par_etat[PARTIEL]:
        print("Un patch PARTIEL est le cas a regarder : une partie de ses")
        print("corrections est passee, l'autre non, et aucun patch ne")
        print("voudra finir le travail tant que c'est le cas.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
