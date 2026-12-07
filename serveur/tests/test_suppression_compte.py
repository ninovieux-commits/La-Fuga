# -*- coding: utf-8 -*-
"""Effacer un compte : ce qui part, ce qui reste, et ce qui ferme.

CE TEST NE TOUCHE RIEN. Il n'a besoin ni du serveur de production ni meme
d'un `server.py` : il fabrique un serveur de poche qui porte le motif du
patch, lui applique `patch_suppression_compte.py`, puis execute le resultat
sur une base SQLite temporaire remplie a la main. C'est donc le VRAI code
livre qui est mesure, et non une copie de sa logique.

    python3 tests/test_suppression_compte.py
"""
import os
import sqlite3
import subprocess
import sys
import tempfile
import time

ICI = os.path.dirname(os.path.abspath(__file__))
SERVEUR = os.path.dirname(ICI)

# Le serveur de poche : le motif du patch, et rien d'autre.
POCHE = u'''# -*- coding: utf-8 -*-


@flask_app.route("/set_instrument", methods=["POST"])
def set_instrument():
    return None
'''

SCHEMA = """
CREATE TABLE users (id INTEGER PRIMARY KEY AUTOINCREMENT, pseudo TEXT,
  pseudo_lower TEXT, password_hash TEXT, salt TEXT, email TEXT,
  melo INTEGER DEFAULT 1500, created_at INTEGER);
CREATE TABLE tokens (token TEXT PRIMARY KEY, user_id INTEGER,
  created_at INTEGER);
CREATE TABLE games (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id INTEGER,
  game_uid TEXT, nmc_text TEXT, played_at INTEGER);
CREATE TABLE favorites (id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER, fav_user_id INTEGER, created_at INTEGER);
CREATE TABLE corr_games (id INTEGER PRIMARY KEY AUTOINCREMENT,
  blanc_user_id INTEGER, noir_user_id INTEGER, blanc_pseudo TEXT,
  noir_pseudo TEXT, defieur_user_id INTEGER, statut TEXT, turn TEXT,
  resultat TEXT DEFAULT '', methode TEXT DEFAULT '', created_at INTEGER,
  updated_at INTEGER);
CREATE TABLE corr_scores (user_a INTEGER, user_b INTEGER, score_a INTEGER,
  score_b INTEGER, PRIMARY KEY (user_a, user_b));
CREATE TABLE corr_chat (id INTEGER PRIMARY KEY AUTOINCREMENT,
  game_id INTEGER, auteur TEXT, texte TEXT, created_at INTEGER);
CREATE TABLE blocked (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id INTEGER,
  blocked_user_id INTEGER, created_at INTEGER);
CREATE TABLE messages (id INTEGER PRIMARY KEY AUTOINCREMENT,
  from_user_id INTEGER, to_user_id INTEGER, text TEXT, created_at INTEGER,
  read INTEGER DEFAULT 0);
CREATE TABLE direct_scores (user_a INTEGER, user_b INTEGER, score_a INTEGER,
  score_b INTEGER, PRIMARY KEY (user_a, user_b));
CREATE TABLE corr_premoves (game_id INTEGER, user_id INTEGER, base INTEGER,
  plan TEXT, updated_at INTEGER, PRIMARY KEY (game_id, user_id));
CREATE TABLE enveloppes (id INTEGER PRIMARY KEY AUTOINCREMENT,
  expediteur_id INTEGER, destinataire_id INTEGER, fichier TEXT,
  taille INTEGER, cree_a INTEGER, expire_a INTEGER);
"""

resultats = []


def verifie(nom, obtenu, attendu):
    ok = (obtenu == attendu)
    resultats.append((ok, nom, obtenu, attendu))
    print(("  OK   " if ok else "  ECHEC") + " " + nom)
    if not ok:
        print("         obtenu  : %r" % (obtenu,))
        print("         attendu : %r" % (attendu,))


def main():
    dossier = tempfile.mkdtemp(prefix="lafuga-suppression-")
    chemin = os.path.join(dossier, "server.py")
    base = os.path.join(dossier, "lafuga.db")
    images = os.path.join(dossier, "enveloppes")
    os.makedirs(images)
    with open(chemin, "w") as f:
        f.write(POCHE)

    r = subprocess.call(
        [sys.executable,
         os.path.join(SERVEUR, "patch_suppression_compte.py"), chemin])
    if r != 0:
        print("ECHEC : le patch n'a pas pu s'appliquer.")
        return 1

    # ── Le decor : deux joueurs, et tout ce qui les relie ────────────────
    conn = sqlite3.connect(base)
    conn.executescript(SCHEMA)
    maintenant = int(time.time())
    conn.execute("INSERT INTO users (id, pseudo, pseudo_lower, password_hash,"
                 " salt, created_at) VALUES (1,'nino','nino','h','s',?)",
                 (maintenant,))
    conn.execute("INSERT INTO users (id, pseudo, pseudo_lower, password_hash,"
                 " salt, created_at) VALUES (2,'celia','celia','h','s',?)",
                 (maintenant,))
    conn.execute("INSERT INTO tokens VALUES ('jeton', 1, ?)", (maintenant,))
    conn.execute("INSERT INTO games (user_id, game_uid, nmc_text, played_at)"
                 " VALUES (1,'g1','...',?)", (maintenant,))
    conn.execute("INSERT INTO games (user_id, game_uid, nmc_text, played_at)"
                 " VALUES (2,'g1','...',?)", (maintenant,))
    conn.execute("INSERT INTO messages (from_user_id, to_user_id, text,"
                 " created_at) VALUES (1,2,'coucou',?)", (maintenant,))
    conn.execute("INSERT INTO messages (from_user_id, to_user_id, text,"
                 " created_at) VALUES (2,1,'salut',?)", (maintenant,))
    conn.execute("INSERT INTO favorites (user_id, fav_user_id, created_at)"
                 " VALUES (2,1,?)", (maintenant,))
    conn.execute("INSERT INTO blocked (user_id, blocked_user_id, created_at)"
                 " VALUES (1,2,?)", (maintenant,))
    conn.execute("INSERT INTO corr_scores VALUES (1,2,3,4)")
    conn.execute("INSERT INTO direct_scores VALUES (1,2,5,6)")
    # Trois parties : une terminee, une en cours, un defi.
    for gid, statut in ((10, "termine"), (11, "en_cours"), (12, "defi")):
        conn.execute(
            "INSERT INTO corr_games (id, blanc_user_id, noir_user_id,"
            " blanc_pseudo, noir_pseudo, defieur_user_id, statut, turn,"
            " created_at, updated_at) VALUES (?,1,2,'nino','celia',1,?,"
            "'Blanc',?,?)", (gid, statut, maintenant, maintenant))
    conn.execute("INSERT INTO corr_chat (game_id, auteur, texte, created_at)"
                 " VALUES (11,'nino','bien joue',?)", (maintenant,))
    conn.execute("INSERT INTO corr_premoves VALUES (11,1,2,'plan',?)",
                 (maintenant,))
    # Une partie entre DEUX AUTRES joueurs : elle ne doit pas bouger.
    conn.execute(
        "INSERT INTO corr_games (id, blanc_user_id, noir_user_id,"
        " blanc_pseudo, noir_pseudo, defieur_user_id, statut, turn,"
        " created_at, updated_at) VALUES (20,2,3,'celia','ana',2,'en_cours',"
        "'Blanc',?,?)", (maintenant, maintenant))
    # Deux enveloppes, avec leurs images sur le disque.
    for i, (de, a) in enumerate(((1, 2), (2, 1)), start=1):
        nom = "env%d.webp" % i
        open(os.path.join(images, nom), "wb").write(b"image")
        conn.execute("INSERT INTO enveloppes (expediteur_id, destinataire_id,"
                     " fichier, taille, cree_a, expire_a) VALUES (?,?,?,5,?,?)",
                     (de, a, nom, maintenant, maintenant + 1))
    conn.commit()
    conn.close()

    # ── Le serveur de poche, avec ce qu'il faut autour ───────────────────
    def get_db():
        c = sqlite3.connect(base)
        c.row_factory = sqlite3.Row
        return c

    ns = {
        "os": os,
        "time": time,
        "get_db": get_db,
        "jsonify": lambda x: x,
        "hash_password": lambda p, s: "h" if p == "mdp" else "faux",
        "user_from_token": lambda t: None,
        "_env_chemin": lambda nom: os.path.join(images,
                                                os.path.basename(nom)),
        "flask_app": type("F", (), {
            "route": lambda self, *a, **k: (lambda f: f)})(),
        "request": type("R", (), {"method": "GET", "form": {},
                                  "get_json": lambda self, **k: {}})(),
    }
    exec(compile(open(chemin).read(), chemin, "exec"), ns)

    print("\nL'effacement d'un compte")
    compte = ns["_efface_le_compte"](1, "nino")

    conn = sqlite3.connect(base)
    conn.row_factory = sqlite3.Row

    def un(sql, *args):
        return conn.execute(sql, args).fetchone()[0]

    verifie("le compte est parti", un("SELECT COUNT(*) FROM users"), 1)
    verifie("ses jetons aussi", un("SELECT COUNT(*) FROM tokens"), 0)
    verifie("ses parties archivees, et SEULEMENT les siennes",
            un("SELECT COUNT(*) FROM games"), 1)
    verifie("les messages des deux sens",
            un("SELECT COUNT(*) FROM messages"), 0)
    verifie("le favori que CELIA avait sur lui",
            un("SELECT COUNT(*) FROM favorites"), 0)
    verifie("ses blocages", un("SELECT COUNT(*) FROM blocked"), 0)
    verifie("les scores de correspondance",
            un("SELECT COUNT(*) FROM corr_scores"), 0)
    verifie("ceux des parties en direct",
            un("SELECT COUNT(*) FROM direct_scores"), 0)
    verifie("le chat de ses parties",
            un("SELECT COUNT(*) FROM corr_chat"), 0)
    verifie("les plans de ses parties",
            un("SELECT COUNT(*) FROM corr_premoves"), 0)

    print("\nLes enveloppes, lignes et images")
    verifie("plus une ligne", un("SELECT COUNT(*) FROM enveloppes"), 0)
    verifie("plus une image sur le disque", os.listdir(images), [])

    print("\nLes parties : elles existent toujours, sans son nom")
    verifie("le defi a disparu",
            un("SELECT COUNT(*) FROM corr_games WHERE id = 12"), 0)
    verifie("la partie terminee est toujours la",
            un("SELECT COUNT(*) FROM corr_games WHERE id = 10"), 1)
    verifie("la partie en cours aussi",
            un("SELECT COUNT(*) FROM corr_games WHERE id = 11"), 1)
    ligne = conn.execute("SELECT * FROM corr_games WHERE id = 11").fetchone()
    verifie("elle est close", ligne["statut"], "termine")
    verifie("et il l a perdue", ligne["resultat"], "0-1")
    verifie("par abandon", ligne["methode"], "abandon")
    verifie("son nom n y est plus", ligne["blanc_pseudo"], "Joueur supprime")
    verifie("ni son identifiant", ligne["blanc_user_id"], 0)
    verifie("celui de l adversaire, si", ligne["noir_user_id"], 2)
    autre = conn.execute("SELECT * FROM corr_games WHERE id = 20").fetchone()
    verifie("la partie des AUTRES n a pas bouge", autre["statut"], "en_cours")
    verifie("et garde ses deux noms", autre["blanc_pseudo"], "celia")
    conn.close()

    print("\nCe que le serveur a compte")
    verifie("les lignes d utilisateur effacees", compte["users"], 1)
    verifie("les parties anonymisees", compte["corr_games_anonymes"], 2)
    verifie("les parties closes", compte["corr_closes"], 1)
    verifie("les defis retires", compte["corr_defis"], 1)

    # ── La route, et les deux pages ──────────────────────────────────────
    print("\nLa route de l application")
    conn = sqlite3.connect(base)
    conn.execute("INSERT INTO users (id, pseudo, pseudo_lower,"
                 " password_hash, salt, created_at) VALUES (3,'ana','ana',"
                 "'h','s',?)", (maintenant,))
    conn.commit()
    conn.close()
    ana = {"id": 3, "pseudo": "ana", "salt": "s", "password_hash": "h"}

    ns["user_from_token"] = lambda t: ana if t == "jeton-ana" else None
    ns["request"].get_json = lambda self=None, **k: {
        "token": "jeton-ana", "password": "faux"}
    verifie("un mauvais mot de passe n efface rien",
            ns["supprimer_compte"](), ({"ok": False,
                                        "error": "Mot de passe incorrect"},
                                       401))
    conn = sqlite3.connect(base)
    verifie("le compte est toujours la",
            conn.execute("SELECT COUNT(*) FROM users WHERE id=3")
            .fetchone()[0], 1)
    conn.close()

    ns["request"].get_json = lambda self=None, **k: {
        "token": "jeton-ana", "password": "mdp"}
    verifie("le bon, oui", ns["supprimer_compte"](), {"ok": True})
    conn = sqlite3.connect(base)
    verifie("et le compte est parti",
            conn.execute("SELECT COUNT(*) FROM users WHERE id=3")
            .fetchone()[0], 0)
    conn.close()

    ns["request"].get_json = lambda self=None, **k: {"token": "rien"}
    verifie("sans jeton valable, rien non plus",
            ns["supprimer_compte"](), ({"ok": False,
                                        "error": "Token invalide"}, 401))

    print("\nLes deux pages web, que Google exige")
    page = ns["page_suppression"]()
    verifie("la page de suppression porte son formulaire",
            all(m in page for m in ('name="pseudo"', 'name="password"',
                                    "method=\"post\"")), True)
    vie = ns["page_confidentialite"]()
    verifie("la politique dit ce qui est collecte",
            all(m in vie for m in ("Firebase", "enveloppe", "/suppression",
                                   "ninovieux@gmail.com")), True)

    rates = [r for r in resultats if not r[0]]
    print("\n%d / %d" % (len(resultats) - len(rates), len(resultats)))
    if rates:
        print("ECHECS :")
        for _, nom, obtenu, attendu in rates:
            print("  - %s : %r au lieu de %r" % (nom, obtenu, attendu))
        return 1
    print("Tout est vert. Le dossier d essai : %s" % dossier)
    return 0


if __name__ == "__main__":
    sys.exit(main())
