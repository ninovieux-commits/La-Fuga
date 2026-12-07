# -*- coding: utf-8 -*-
"""Le verdict rendu pendant l'absence attend-il vraiment celui qui revient ?

On fabrique un serveur minuscule qui porte les trois ancres du patch — pas
une transcription a la main : les motifs sont pris dans le patch lui-meme,
donc ils collent par construction. On applique le patch dessus avec le vrai
script, puis on execute le resultat avec des bouchons et une vraie base
SQLite, et on regarde ce qui s'est passe.

    python3 test_fin_en_attente.py
"""
import io
import json
import os
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import threading

ICI = os.path.dirname(os.path.abspath(__file__))
SERVEUR = os.path.dirname(ICI)
sys.path.insert(0, SERVEUR)

import patch_fin_en_attente as P  # noqa: E402

resultats = []


def verifie(nom, obtenu, attendu):
    ok = (obtenu == attendu)
    resultats.append((ok, nom, obtenu, attendu))
    print("%s %s" % ("ok  " if ok else "ECHEC", nom))
    if not ok:
        print("      obtenu  : %r" % (obtenu,))
        print("      attendu : %r" % (attendu,))


# --------------------------------------------------------------------------
# Le serveur de poche. Les trois ancres viennent du patch ; entre elles, le
# vrai code du serveur, recopie de `grep` — c'est lui qu'on veut eprouver.
# --------------------------------------------------------------------------
TETE = '''# -*- coding: utf-8 -*-
import json
import sqlite3
import threading
import time

LOCK = threading.RLock()
GAMES = {}
CONNECTED = {}
EMIS = []
DB = None


class _Sio(object):
    def emit(self, event, payload=None, to=None):
        EMIS.append((event, payload, to))


sio = _Sio()


def get_db():
    return DB


def _apply_melo(game, perdant, methode):
    # Le perdant perd : un bouchon qui ferait toujours gagner les Blancs
    # validerait un patch qui inverse les deux cotes.
    gagnant = "Noir" if perdant == "Blanc" else "Blanc"
    return {perdant: {"apres": 1488, "delta": -12},
            gagnant: {"apres": 1512, "delta": 12}}


def user_from_token(token):
    return UTILISATEURS.get(token)


UTILISATEURS = {}


'''

CORPS = '''
    melo_result = None
    winner_sid = None
    score_payload = None
    winner_color = None
    with LOCK:
        game = GAMES.get(game_id)
        if not game:
            return
        dc_key = "%s_disconnected_at" % color_dc.lower()
        if not game.get(dc_key):
            return
        if game.get("finished") or game.get("melo_applied"):
            return
        game["finished"] = True
        game["fin_traitee"] = True
        game["melo_applied"] = True
        game["match_over"] = True
        winner_color = "Noir" if color_dc == "Blanc" else "Blanc"
        bu = game.get("blanc_user_id"); nu = game.get("noir_user_id")
        winner_uid = bu if winner_color == "Blanc" else nu
        if "match_score" in game:
            game["match_score"][winner_uid] = game["match_score"].get(winner_uid, 0) + 2
        _melo_a_faire = game if game.get("is_ranked") else None
        winner_sid = game["%s_sid" % winner_color.lower()]
        sb = game.get("match_score", {}).get(bu, 0) if "match_score" in game else 0
        sn = game.get("match_score", {}).get(nu, 0) if "match_score" in game else 0
        score_payload = {"game_id": game_id, "score_blanc": sb, "score_noir": sn,
                         "objectif": game.get("objectif")}
    if _melo_a_faire is not None:
        try:
            melo_result = _apply_melo(_melo_a_faire, color_dc, "abandon")
        except Exception as e:
            print("[melo] erreur abandon :", e)
    if winner_sid:
        sio.emit("partie_terminee", {
            "game_id": game_id, "methode": "abandon", "loser_color": color_dc,
        }, to=winner_sid)
        if melo_result and winner_color:
            sio.emit("melo_maj", {
                "game_id": game_id,
                "mon_melo": melo_result[winner_color]["apres"],
                "delta": melo_result[winner_color]["delta"],
                "son_melo": melo_result[color_dc]["apres"],
                "son_delta": melo_result[color_dc]["delta"],
            }, to=winner_sid)
'''

QUEUE_TIMEOUT = '''
    with LOCK:
        GAMES.pop(game_id, None)


def on_auth(sid, data):
    token = (data or {}).get("token", "")
    user = user_from_token(token)
    if not user:
        sio.emit("auth_erreur", {"error": "Token invalide"}, to=sid)
        return
    reconnect_info = None
    with LOCK:
        CONNECTED[sid] = {"user_id": user["id"]}
        for gid, game in GAMES.items():
            if game.get("finished") or game.get("melo_applied"):
                continue
            for color in ("blanc", "noir"):
                if game["%s_user_id" % color] == user["id"]:
                    reconnect_info = {"game_id": gid}
                    break
            if reconnect_info:
                break
'''

QUEUE_AUTH = '''
    return reconnect_info
'''

POCHE = (TETE + P.HELPERS_MOTIF + CORPS + P.POSE_MOTIF + QUEUE_TIMEOUT
         + P.AUTH_MOTIF + QUEUE_AUTH)


# --------------------------------------------------------------------------
# On applique le patch avec le vrai script, puis on execute le resultat.
# --------------------------------------------------------------------------
dossier = tempfile.mkdtemp(prefix="fin-en-attente-")
chemin = os.path.join(dossier, "server.py")
with io.open(chemin, "w", encoding="utf-8") as f:
    f.write(POCHE)

sortie = subprocess.run(
    [sys.executable, os.path.join(SERVEUR, "patch_fin_en_attente.py"), chemin],
    stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
texte = sortie.stdout.decode("utf-8", "replace")
verifie("le patch s'applique", sortie.returncode, 0)
if sortie.returncode != 0:
    print(texte)
    sys.exit(1)
verifie("et annonce ses trois corrections",
        "3 corrections appliquees." in texte, True)

# Deux fois de suite : il doit refuser, sans rien ecrire.
avant = io.open(chemin, "rb").read()
rejoue = subprocess.run(
    [sys.executable, os.path.join(SERVEUR, "patch_fin_en_attente.py"), chemin],
    stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
verifie("rejoue, il refuse", rejoue.returncode, 1)
verifie("et n'a pas retouche au fichier", io.open(chemin, "rb").read(), avant)

source = io.open(chemin, encoding="utf-8").read()
module = {"__name__": "serveur_de_poche"}
exec(compile(source, chemin, "exec"), module)

base = sqlite3.connect(os.path.join(dossier, "poche.db"))
base.row_factory = sqlite3.Row
module["DB"] = base
module["LOCK"] = threading.RLock()


def partie(gid="g1", blanc=10, noir=20, sid_blanc="sb", sid_noir="sn",
           perdant="Blanc"):
    """Une partie dont `perdant` s'est deconnecte, et dont le decompte tranche."""
    module["GAMES"][gid] = {
        "blanc_user_id": blanc, "noir_user_id": noir,
        "blanc_sid": sid_blanc, "noir_sid": sid_noir,
        "blanc_pseudo": "nino", "noir_pseudo": "mesange",
        "objectif": "3", "cadence": "5+0", "is_ranked": True,
        "match_score": {}, "%s_disconnected_at" % perdant.lower(): 1.0,
    }
    return gid


def rangees():
    return [dict(r) for r in base.execute(
        "SELECT user_id, game_id, charge FROM fins_en_attente "
        "ORDER BY user_id")]


def connecte(uid, token="t", sid="neuf", pseudo="nino"):
    module["UTILISATEURS"][token] = {
        "id": uid, "pseudo": pseudo, "melo": 1500, "melo_random": 1500,
        "theme": "original"}
    del module["EMIS"][:]
    return module["on_auth"](sid, {"token": token})


# ---- 1. le perdant absent : son verdict est garde ------------------------
gid = partie(perdant="Blanc")
module["_check_disconnect_timeout"](gid, "Blanc")
lignes = rangees()
verifie("un seul verdict garde (le gagnant etait la)", len(lignes), 1)
verifie("et c'est celui du perdant", lignes[0]["user_id"], 10)
charge = json.loads(lignes[0]["charge"])
verifie("la methode est l'abandon", charge["methode"], "abandon")
verifie("le perdant est bien le Blanc", charge["loser_color"], "Blanc")
verifie("le melo est vu DE SON cote", charge["melo"],
        {"mon_melo": 1488, "delta": -12, "son_melo": 1512, "son_delta": 12})
verifie("et le score du match est joint",
        charge["score"]["score_noir"], 2)

# ---- 2. au retour, les trois annonces, dans l'ordre ---------------------
connecte(10)
annonces = [e for e in module["EMIS"] if e[0] != "auth_ok"]
verifie("trois annonces rejouees",
        [e[0] for e in annonces],
        ["partie_terminee", "melo_maj", "match_over"])
verifie("la fin porte le bon identifiant de partie",
        annonces[0][1]["game_id"], gid)
verifie("et le melo annonce est le sien",
        (annonces[1][1]["mon_melo"], annonces[1][1]["delta"]), (1488, -12))
verifie("tout part a la bonne socket",
        set(e[2] for e in annonces), {"neuf"})
verifie("la base ne garde plus rien", rangees(), [])

# ---- 3. jamais deux fois : servir la meme fin clorait la partie SUIVANTE -
connecte(10)
verifie("un second retour ne rejoue rien",
        [e[0] for e in module["EMIS"] if e[0] != "auth_ok"], [])

# ---- 4. les DEUX partis : personne n'apprenait rien ---------------------
gid2 = partie(gid="g2", blanc=11, noir=21, sid_noir=None, perdant="Blanc")
module["_check_disconnect_timeout"](gid2, "Blanc")
lignes = rangees()
verifie("deux verdicts gardes", sorted(l["user_id"] for l in lignes), [11, 21])
vu = dict((l["user_id"], json.loads(l["charge"])) for l in lignes)
verifie("le gagnant absent a SON melo",
        vu[21]["melo"]["mon_melo"], 1512)
verifie("et le perdant le sien", vu[11]["melo"]["mon_melo"], 1488)

# ---- 5. une partie VRAIMENT en cours passe devant -----------------------
module["GAMES"]["vivante"] = {
    "blanc_user_id": 11, "noir_user_id": 99,
    "blanc_sid": "x", "noir_sid": "y", "match_score": {},
}
reprise = connecte(11, token="t11", sid="sid11")
verifie("la reprise est proposee", reprise, {"game_id": "vivante"})
verifie("et le vieux verdict n'est pas servi",
        [e[0] for e in module["EMIS"] if e[0] != "auth_ok"], [])
verifie("il attend toujours en base",
        [l["user_id"] for l in rangees() if l["user_id"] == 11], [11])
module["GAMES"].pop("vivante")

# ---- 6. un verdict qu'on ne vient jamais chercher s'efface -------------
base.execute("UPDATE fins_en_attente SET cree_a = 0 WHERE user_id = 11")
base.commit()
connecte(21, token="t21", sid="sid21")
verifie("le verdict d'un mois a disparu",
        [l["user_id"] for l in rangees()], [])

# ---- 7. une charge illisible ne fait pas tomber le serveur -------------
base.execute("INSERT INTO fins_en_attente (user_id, game_id, charge, cree_a) "
             "VALUES (?, ?, ?, ?)", (42, "gX", "{pas du json", 10 ** 10))
base.commit()
connecte(42, token="t42", sid="sid42")
verifie("rien n'est rejoue, et rien ne casse",
        [e[0] for e in module["EMIS"] if e[0] != "auth_ok"], [])
verifie("la ligne illisible est tout de meme retiree", rangees(), [])

# ---- 8. le melo non classe : pas d'annonce de melo, mais la fin oui ----
gid3 = partie(gid="g3", blanc=12, noir=22, perdant="Noir")
module["GAMES"][gid3]["is_ranked"] = False
module["_check_disconnect_timeout"](gid3, "Noir")
charge = json.loads(rangees()[0]["charge"])
verifie("sans melo, la fin est quand meme gardee", charge["methode"], "abandon")
verifie("et aucun melo n'est annonce", "melo" in charge, False)
connecte(22, token="t22", sid="sid22")
verifie("le retour rejoue la fin et le score, sans melo",
        [e[0] for e in module["EMIS"] if e[0] != "auth_ok"],
        ["partie_terminee", "match_over"])

base.close()
shutil.rmtree(dossier)

echecs = [r for r in resultats if not r[0]]
print("")
if echecs:
    print("ECHEC : %d verification(s) sur %d" % (len(echecs), len(resultats)))
    sys.exit(1)
print("OK : %d verifications" % len(resultats))
