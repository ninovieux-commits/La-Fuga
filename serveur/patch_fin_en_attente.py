# -*- coding: utf-8 -*-
"""Le verdict rendu pendant l'absence attend le joueur qui revient.

Nino : « lorsque je me deconnecte durant une partie et que ca finit par me
faire perdre, si je me reconnecte je suis toujours oblige d'abandonner la
partie, alors qu'elle devrait etre deja terminee (ce qui est bien le cas du
point de vue de mon adversaire) ».

CE QUI SE PASSE AUJOURD'HUI

`_check_disconnect_timeout` fait tout ce qu'il faut : il clot la partie,
donne les deux points au gagnant, applique le melo... puis previent
`to=winner_sid` — le gagnant, et lui seul. Le perdant est deconnecte : le
verdict part dans le vide. La partie est ensuite retiree de GAMES, si bien
qu'au retour du perdant le serveur n'a plus aucune trace qu'elle a existe :
`on_auth` ne trouve rien a reprendre et ne dit rien.

Son application, elle, a toujours la partie a l'ecran, intacte, et le seul
bouton qui la fait disparaitre s'appelle « abandonner ». Il abandonne donc
une partie qu'il a deja perdue, et l'abandon ne compte pas deux fois : le
serveur ne connait plus la partie. C'est donc un ecran qui ment, pas un
score faux — mais un ecran qui ment sur une defaite, c'est deja trop.

CE QUE FAIT CE PATCH

Il garde le verdict sous le bras. Trois corrections :

1. UNE TABLE ET DEUX HELPERS. `fins_en_attente(user_id, game_id, charge,
   cree_a)`, creee a la demande comme celle des enveloppes. En BASE, et non
   en memoire : un verdict garde en RAM disparait au premier redemarrage du
   serveur, et le joueur se retrouve exactement dans le cas qu'on repare.
   La charge est le JSON des trois annonces a rejouer.

   Les verdicts se suppriment en etant servis. Ceux que personne ne vient
   chercher — un joueur qui ne revient jamais — s'effacent au bout d'un
   mois, a l'occasion d'une lecture : pas de greenlet de plus pour si peu.

2. LE DECOMPTE POSE LE VERDICT au lieu de le laisser tomber. Pour le
   perdant, toujours. Et pour le GAGNANT aussi quand il n'a pas de socket :
   si les deux joueurs sont partis, personne n'apprenait rien.

3. `on_auth` LE SERT, mais seulement si le joueur n'a pas de partie
   vraiment en cours — une partie vivante passe devant un vieux verdict.

Ce qui est rejoue est exactement ce que le gagnant recoit en direct :
`partie_terminee`, puis `melo_maj` vu du cote de celui qui revient, puis
`match_over`. L'application n'a donc rien de neuf a apprendre : elle sait
deja finir une partie sur ces trois annonces.

    python3 patch_fin_en_attente.py /home/ubuntu/lafuga/server.py

Il refuse d'ecrire si l'une de ses trois ancres ne se trouve pas exactement
une fois, et pose une sauvegarde horodatee avant de toucher au fichier.
"""
import datetime
import hashlib
import io
import os
import shutil
import sys


# --------------------------------------------------------- 1. la table
#
# Posee juste avant le decompte qui s'en sert. `json` est deja importe
# (patch_premove), `get_db` rend une connexion par requete.
HELPERS_MOTIF = '''def _check_disconnect_timeout(game_id, color_dc):
    """Appelé DISCONNECT_GRACE secondes après une déconnexion. Si le joueur
    n'est pas revenu, il perd par abandon et l'adversaire gagne. Le joueur étant
    parti, le MATCH se termine (on envoie match_over pour que le popup final
    s'affiche côté gagnant)."""'''

HELPERS_AJOUT = '''# Un verdict que personne ne vient chercher s'efface au bout d'un mois.
FIN_EN_ATTENTE_TTL = 30 * 24 * 3600


def _fins_table(conn):
    """La table des verdicts en attente, creee a la demande.

    Comme celle des enveloppes : pas de passage par `init_db`, donc rien a
    migrer a la main sur un serveur deja en service.
    """
    conn.execute("""CREATE TABLE IF NOT EXISTS fins_en_attente (
        user_id  INTEGER NOT NULL,
        game_id  TEXT    NOT NULL,
        charge   TEXT    NOT NULL,
        cree_a   REAL    NOT NULL,
        PRIMARY KEY (user_id, game_id)
    )""")


def _fin_en_attente_pose(uid, game_id, charge):
    """Garde pour `uid` le verdict d'une partie qu'il n'etait pas la pour voir.

    En base, et non en memoire : un verdict garde en RAM disparait au premier
    redemarrage, et le joueur se retrouve devant la partie fantome qu'on
    repare ici.
    """
    if not uid:
        return
    try:
        conn = get_db()
        _fins_table(conn)
        conn.execute(
            "INSERT OR REPLACE INTO fins_en_attente "
            "(user_id, game_id, charge, cree_a) VALUES (?, ?, ?, ?)",
            (uid, game_id, json.dumps(charge), time.time()))
        conn.commit()
        print("[fin] verdict de %s garde pour l'utilisateur %s"
              % (game_id, uid))
    except Exception as e:
        print("[fin] impossible de garder le verdict :", e)


def _fins_en_attente_prend(uid):
    """Les verdicts qui attendaient ce joueur — et qui n'attendront plus.

    Ils sont supprimes en etant rendus : servir deux fois la meme fin
    terminerait la partie SUIVANTE.
    """
    try:
        conn = get_db()
        _fins_table(conn)
        conn.execute("DELETE FROM fins_en_attente WHERE cree_a < ?",
                     (time.time() - FIN_EN_ATTENTE_TTL,))
        lignes = conn.execute(
            "SELECT game_id, charge FROM fins_en_attente WHERE user_id=? "
            "ORDER BY cree_a", (uid,)).fetchall()
        if lignes:
            conn.execute("DELETE FROM fins_en_attente WHERE user_id=?", (uid,))
        conn.commit()
    except Exception as e:
        print("[fin] lecture des verdicts impossible :", e)
        return []
    charges = []
    for ligne in lignes:
        try:
            charges.append(json.loads(ligne["charge"]))
        except Exception:
            pass
    return charges


def _sert_les_fins_en_attente(sid, uid):
    """Rejoue a `sid` les trois annonces d'une fin de partie.

    Exactement celles que le gagnant recoit en direct, dans le meme ordre :
    l'application sait deja finir une partie sur celles-la, il n'y a rien de
    neuf a lui apprendre.
    """
    for charge in _fins_en_attente_prend(uid):
        gid = charge.get("game_id")
        sio.emit("partie_terminee", {
            "game_id": gid,
            "methode": charge.get("methode", "abandon"),
            "loser_color": charge.get("loser_color"),
        }, to=sid)
        melo = charge.get("melo")
        if melo:
            annonce = dict(melo)
            annonce["game_id"] = gid
            sio.emit("melo_maj", annonce, to=sid)
        score = charge.get("score")
        if score:
            sio.emit("match_over", score, to=sid)
        print("[fin] verdict de %s servi a l'utilisateur %s au retour"
              % (gid, uid))


def _check_disconnect_timeout(game_id, color_dc):
    """Appelé DISCONNECT_GRACE secondes après une déconnexion. Si le joueur
    n'est pas revenu, il perd par abandon et l'adversaire gagne. Le joueur étant
    parti, le MATCH se termine (on envoie match_over pour que le popup final
    s'affiche côté gagnant)."""'''


# ------------------------------------------- 2. le decompte pose le verdict
#
# `bu`, `nu` et `winner_color` sont calcules dans le `with LOCK` et vivent
# encore ici : en Python, un bloc `with` ne fait pas de portee.
POSE_MOTIF = '''        # IMPORTANT : signaler la fin du MATCH pour que le popup final s'affiche
        # (le client attend match_continue/match_over pour montrer la fin).
        sio.emit("match_over", score_payload, to=winner_sid)
    # Retirer la partie de la mémoire (plus de reconnexion fantôme)'''

POSE_AJOUT = '''        # IMPORTANT : signaler la fin du MATCH pour que le popup final s'affiche
        # (le client attend match_continue/match_over pour montrer la fin).
        sio.emit("match_over", score_payload, to=winner_sid)
    # Le PERDANT n'etait pas la pour l'apprendre : son verdict l'attendra au
    # retour. Sans cela il retrouve une partie fantome a l'ecran et n'a, pour
    # s'en defaire, que la touche « abandonner » — d'une partie deja perdue.
    def _vu_par(couleur):
        if not melo_result:
            return None
        autre = winner_color if couleur == color_dc else color_dc
        return {
            "mon_melo": melo_result[couleur]["apres"],
            "delta": melo_result[couleur]["delta"],
            "son_melo": melo_result[autre]["apres"],
            "son_delta": melo_result[autre]["delta"],
        }

    for _couleur, _uid, _absent in (
            (color_dc, bu if color_dc == "Blanc" else nu, True),
            # Le gagnant aussi, quand il n'a plus de socket : les deux joueurs
            # partis, personne n'apprenait rien.
            (winner_color, winner_uid, not winner_sid)):
        if not _absent:
            continue
        _charge = {"game_id": game_id, "methode": "abandon",
                   "loser_color": color_dc}
        _melo = _vu_par(_couleur)
        if _melo:
            _charge["melo"] = _melo
        if score_payload:
            _charge["score"] = score_payload
        _fin_en_attente_pose(_uid, game_id, _charge)
    # Retirer la partie de la mémoire (plus de reconnexion fantôme)'''


# ----------------------------------------------- 3. le retour sert le verdict
AUTH_MOTIF = '''    sio.emit("auth_ok", {"pseudo": user["pseudo"], "melo": user["melo"], "melo_random": user.get("melo_random", 1500), "theme": user.get("theme") or "original"}, to=sid)
    print("[sio] auth ok :", user["pseudo"], sid)'''

AUTH_AJOUT = '''    sio.emit("auth_ok", {"pseudo": user["pseudo"], "melo": user["melo"], "melo_random": user.get("melo_random", 1500), "theme": user.get("theme") or "original"}, to=sid)
    print("[sio] auth ok :", user["pseudo"], sid)
    # Un verdict rendu pendant son absence l'attend peut-etre. Une partie
    # VRAIMENT en cours passe devant : on ne clot pas la partie du moment
    # avec la fin de la precedente.
    if not reconnect_info:
        _sert_les_fins_en_attente(sid, user["id"])'''


CORRECTIONS = [
    ("la table des verdicts et ses helpers", HELPERS_MOTIF, HELPERS_AJOUT),
    ("le decompte pose le verdict", POSE_MOTIF, POSE_AJOUT),
    ("le retour le sert", AUTH_MOTIF, AUTH_AJOUT),
]


def main():
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    chemin = sys.argv[1]
    if not os.path.isfile(chemin):
        print("Fichier introuvable : %s" % chemin)
        return 1
    with io.open(chemin, encoding="utf-8") as f:
        source = f.read()
    print("avant : %d lignes, sha256 %s"
          % (source.count("\n"), hashlib.sha256(
              source.encode("utf-8")).hexdigest()))

    courant = source
    for nom, motif, remplacement in CORRECTIONS:
        n = courant.count(motif)
        if n != 1:
            print("REFUS : « %s » trouve %d fois au lieu d'une." % (nom, n))
            print("        Le fichier n'est pas celui attendu, ou il est deja")
            print("        corrige. Rien n'a ete ecrit.")
            return 1
        courant = courant.replace(motif, remplacement)

    try:
        compile(courant, chemin, "exec")
    except SyntaxError as e:
        print("REFUS : le fichier corrige ne compile pas (%s)." % e)
        print("Le fichier n'a PAS ete modifie.")
        return 1

    horodatage = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    sauvegarde = "%s.avant-fin-en-attente-%s" % (chemin, horodatage)
    shutil.copy2(chemin, sauvegarde)
    with io.open(chemin, "w", encoding="utf-8") as f:
        f.write(courant)

    print("Sauvegarde : %s" % sauvegarde)
    print("%d corrections appliquees." % len(CORRECTIONS))
    print("sha256 du fichier corrige : %s"
          % hashlib.sha256(courant.encode("utf-8")).hexdigest())
    print("")
    print("Redemarrez le service :  sudo systemctl restart lafuga")
    return 0


if __name__ == "__main__":
    sys.exit(main())
