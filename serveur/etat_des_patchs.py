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
PARTIEL = "PARTIEL"
INCONNU = "indecidable"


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


def etat_dune_correction(source, motif, remplacement):
    """Vu du fichier : cette correction est-elle passee ?

    Le remplacement contient souvent le motif (on ajoute une ligne au milieu
    d'un bloc qu'on garde) : compter le motif seul dirait alors « pas
    applique » sur un fichier deja corrige. On regarde donc le remplacement
    d'abord, et le motif ne tranche qu'a defaut.
    """
    if remplacement and remplacement in source:
        return APPLIQUE
    if motif and motif in source:
        return A_FAIRE
    return INCONNU


def etat_dun_patch(source, module):
    corrections = corrections_du_module(module)
    if not corrections:
        return INCONNU, []
    etats = [(nom, etat_dune_correction(source, m, r))
             for nom, m, r in corrections]
    valeurs = set(e for _, e in etats)
    if valeurs == {APPLIQUE}:
        return APPLIQUE, etats
    if valeurs == {A_FAIRE}:
        return A_FAIRE, etats
    if valeurs == {INCONNU}:
        return INCONNU, etats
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
            print("  %s" % nom)
            if etat in (PARTIEL, INCONNU):
                for sous_nom, sous_etat in details[nom]:
                    print("      %-12s %s" % (sous_etat, sous_nom))
        print("")
    if par_etat[PARTIEL]:
        print("Un patch PARTIEL est le cas a regarder : une partie de ses")
        print("corrections est passee, l'autre non, et aucun patch ne")
        print("voudra finir le travail tant que c'est le cas.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
