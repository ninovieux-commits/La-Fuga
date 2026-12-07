# -*- coding: utf-8 -*-
"""La suppression de compte : la route, et les deux pages web obligatoires.

Google l'exige de toute application qui permet de creer un compte, et par
DEUX chemins : un dans l'application, et une page web accessible sans rien
installer. Il faut en outre une politique de confidentialite publique, a
declarer dans la fiche du Play Store. C'est le dernier obstacle avant le test
ferme — et l'horloge des quatorze jours ne demarre qu'une fois les testeurs
inscrits.

CE QUE LA SUPPRESSION EFFACE

  users          sa ligne
  tokens         toutes ses connexions
  games          ses parties archivees (sa copie ; l'adversaire a la sienne)
  messages       ceux qu'il a ecrits ET ceux qu'il a recus
  enveloppes     les deux sens, fichiers du disque compris
  favorites      les deux sens
  blocked        les deux sens
  corr_chat      tout ce qu'il a ecrit dans ses parties
  corr_premoves  ses plans, et ceux poses dans ses parties en cours
  corr_games     AUCUNE n'est effacee : son nom y devient « Joueur
                 supprime ». Les parties EN COURS sont closes — il les perd,
                 comme s'il abandonnait — et les defis qu'il avait lances
                 sont retires
  corr_scores    les lignes ou il figure
  direct_scores  les lignes ou il figure

POURQUOI LES PARTIES RESTENT. Nino : « anonymiser. La partie doit toujours
exister. » Une partie par correspondance appartient a DEUX joueurs : l'effacer
ampute l'historique de quelqu'un qui n'a rien demande, et Google demande
d'effacer les donnees de CELUI QUI PART, pas celles des autres. Son
identifiant devient 0 et son pseudo « Joueur supprime » : la ligne ne designe
plus personne.

Les parties EN COURS sont closes au passage, et il les perd : les laisser
ouvertes, c'est laisser l'adversaire attendre un coup qui ne viendra jamais.
Un defi qu'il avait lance, lui, n'a jamais ete une partie — il disparait.

LES DISCUSSIONS, ELLES, S'EFFACENT. Nino : « les discussions, par contre,
s'effacent. » Messages prives et chat de partie partent des deux cotes : un
message appartient aux deux, et c'est le sens d'une suppression de compte.

LE MOT DE PASSE EST REDEMANDE, dans l'application comme sur la page web. Un
telephone laisse deverrouille ne doit pas suffire a effacer un compte.

USAGE
    python3 patch_suppression_compte.py /chemin/vers/server.py

Le script REFUSE d'ecrire si le motif n'est pas trouve exactement une fois, y
compris sur un fichier deja corrige. Une sauvegarde horodatee est posee a cote
avant toute ecriture.
"""
import datetime
import hashlib
import io
import os
import shutil
import sys


# Le point d'insertion : une route qui existe depuis patch_instrument.py, et
# que personne ne reecrit.
MOTIF = '''@flask_app.route("/set_instrument", methods=["POST"])'''

AJOUT = '''PSEUDO_SUPPRIME = "Joueur supprime"


def _efface_le_compte(uid, pseudo):
    """Efface un compte et tout ce qui lui appartient.

    Rend le nombre de lignes effacees, par table — de quoi lire ce qui s'est
    passe dans le journal, et de quoi ecrire un essai qui le verifie.

    Les fichiers d'enveloppes partent AVANT les lignes : une ligne effacee
    sans son fichier laisserait l'image sur le disque pour toujours.
    """
    compte = {}
    conn = get_db()
    try:
        # 1. Les enveloppes : d'abord les fichiers, ensuite les lignes.
        lignes = conn.execute(
            "SELECT id, fichier FROM enveloppes "
            "WHERE expediteur_id = ? OR destinataire_id = ?",
            (uid, uid)).fetchall()
        for ligne in lignes:
            try:
                chemin = _env_chemin(dict(ligne)["fichier"])
                if os.path.isfile(chemin):
                    os.remove(chemin)
            except Exception as e:
                print("[suppression] fichier non efface :", e)
        compte["enveloppes"] = conn.execute(
            "DELETE FROM enveloppes "
            "WHERE expediteur_id = ? OR destinataire_id = ?",
            (uid, uid)).rowcount

        # 2. Ses parties par correspondance : les siennes d'abord, pour
        #    pouvoir effacer leur chat et leurs plans par leur identifiant.
        parties = [dict(r)["id"] for r in conn.execute(
            "SELECT id FROM corr_games "
            "WHERE blanc_user_id = ? OR noir_user_id = ?",
            (uid, uid)).fetchall()]
        if parties:
            trous = ",".join("?" for _ in parties)
            compte["corr_chat"] = conn.execute(
                "DELETE FROM corr_chat WHERE game_id IN (%s)" % trous,
                parties).rowcount
            compte["corr_premoves"] = conn.execute(
                "DELETE FROM corr_premoves WHERE game_id IN (%s)" % trous,
                parties).rowcount
        else:
            compte["corr_chat"] = 0
            compte["corr_premoves"] = 0
        conn.execute(
            "DELETE FROM corr_premoves WHERE user_id = ?", (uid,))

        # UN DEFI N'EST PAS UNE PARTIE : il n'a pas commence, il n'a rien a
        # laisser dans l'historique de personne.
        compte["corr_defis"] = conn.execute(
            "DELETE FROM corr_games "
            "WHERE (blanc_user_id = ? OR noir_user_id = ?) AND statut = 'defi'",
            (uid, uid)).rowcount

        # LES PARTIES EN COURS SE FERMENT, ET IL LES PERD. L'adversaire ne
        # peut plus les finir — autant les lui donner, comme un abandon.
        compte["corr_closes"] = conn.execute(
            "UPDATE corr_games SET statut = 'termine', "
            "resultat = CASE WHEN blanc_user_id = ? THEN '0-1' ELSE '1-0' END, "
            "methode = 'abandon', updated_at = ? "
            "WHERE (blanc_user_id = ? OR noir_user_id = ?) "
            "AND statut = 'en_cours'",
            (uid, int(time.time()), uid, uid)).rowcount

        # ET SON NOM S'EN VA DE TOUTES. La partie reste a l'adversaire ; elle
        # ne designe plus personne.
        compte["corr_games_anonymes"] = conn.execute(
            "UPDATE corr_games SET blanc_user_id = 0, blanc_pseudo = ? "
            "WHERE blanc_user_id = ?", (PSEUDO_SUPPRIME, uid)).rowcount
        compte["corr_games_anonymes"] += conn.execute(
            "UPDATE corr_games SET noir_user_id = 0, noir_pseudo = ? "
            "WHERE noir_user_id = ?", (PSEUDO_SUPPRIME, uid)).rowcount

        # 3. Tout le reste, ou il figure d'un cote ou de l'autre.
        compte["messages"] = conn.execute(
            "DELETE FROM messages WHERE from_user_id = ? OR to_user_id = ?",
            (uid, uid)).rowcount
        compte["favorites"] = conn.execute(
            "DELETE FROM favorites WHERE user_id = ? OR fav_user_id = ?",
            (uid, uid)).rowcount
        compte["blocked"] = conn.execute(
            "DELETE FROM blocked WHERE user_id = ? OR blocked_user_id = ?",
            (uid, uid)).rowcount
        compte["corr_scores"] = conn.execute(
            "DELETE FROM corr_scores WHERE user_a = ? OR user_b = ?",
            (uid, uid)).rowcount
        compte["direct_scores"] = conn.execute(
            "DELETE FROM direct_scores WHERE user_a = ? OR user_b = ?",
            (uid, uid)).rowcount
        compte["games"] = conn.execute(
            "DELETE FROM games WHERE user_id = ?", (uid,)).rowcount
        compte["tokens"] = conn.execute(
            "DELETE FROM tokens WHERE user_id = ?", (uid,)).rowcount
        compte["users"] = conn.execute(
            "DELETE FROM users WHERE id = ?", (uid,)).rowcount
        conn.commit()
    finally:
        conn.close()
    print("[suppression] %s (%d) : %s" % (pseudo, uid, compte))
    return compte


def _compte_a_effacer(pseudo, password):
    """Le compte que ce pseudo et ce mot de passe designent, ou None.

    La meme verification que `/login`, et pour la meme raison : c'est le mot
    de passe, et lui seul, qui autorise a effacer un compte.
    """
    if not pseudo or not password:
        return None
    conn = get_db()
    row = conn.execute(
        "SELECT * FROM users WHERE pseudo_lower = ?",
        (pseudo.strip().lower(),)).fetchone()
    conn.close()
    if not row:
        return None
    user = dict(row)
    if hash_password(password, user["salt"]) != user["password_hash"]:
        return None
    return user


@flask_app.route("/supprimer_compte", methods=["POST"])
def supprimer_compte():
    """Efface le compte de celui qui le demande, depuis l'application.

    Le jeton dit QUI demande, le mot de passe dit que c'est bien lui.
    """
    data = request.get_json(silent=True) or {}
    me = user_from_token(data.get("token", ""))
    if not me:
        return jsonify({"ok": False, "error": "Token invalide"}), 401
    if hash_password(data.get("password", ""), me["salt"]) \\
            != me["password_hash"]:
        return jsonify({"ok": False, "error": "Mot de passe incorrect"}), 401
    _efface_le_compte(me["id"], me["pseudo"])
    return jsonify({"ok": True})


# ── Les deux pages web ──────────────────────────────────────────────────────
#
# Elles ne dependent d'aucun fichier ni d'aucune bibliotheque : tout est dans
# cette chaine. Une page qui vit dans le serveur ne peut pas disparaitre d'un
# deploiement a l'autre.
_PAGE = """<!doctype html>
<html lang="fr"><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>%(titre)s — La Fuga</title>
<style>
 body{background:#595959;color:#fff;font-family:system-ui,sans-serif;
      margin:0;padding:24px;line-height:1.5}
 main{max-width:40rem;margin:0 auto}
 h1,h2{line-height:1.2}
 a{color:#fff}
 input{width:100%%;box-sizing:border-box;padding:10px;margin:6px 0 14px;
       border:2px solid #000;border-radius:8px;background:#6e6e6e;color:#fff;
       font-size:16px}
 button{padding:12px 18px;border:2px solid #000;border-radius:8px;
        background:#b84343;color:#fff;font-size:16px;font-weight:bold}
 .avis{border:2px solid #000;border-radius:8px;padding:12px;margin:14px 0}
 .ok{background:#2f7a2f}.non{background:#b84343}
</style></head><body><main>
%(corps)s
</main></body></html>"""


def _page(titre, corps):
    return _PAGE % {"titre": titre, "corps": corps}


@flask_app.route("/suppression", methods=["GET", "POST"])
def page_suppression():
    """La suppression de compte SANS l'application — Google l'exige.

    Le meme geste que dans l'application, par la meme porte : pseudo et mot
    de passe, puis tout part.
    """
    avis = ""
    if request.method == "POST":
        pseudo = (request.form.get("pseudo") or "").strip()
        password = request.form.get("password") or ""
        user = _compte_a_effacer(pseudo, password)
        if user:
            _efface_le_compte(user["id"], user["pseudo"])
            avis = ('<p class="avis ok">Le compte <b>%s</b> a ete efface, '
                    'ainsi que ses parties, ses messages, ses enveloppes et '
                    'ses favoris.</p>' % user["pseudo"])
        else:
            avis = ('<p class="avis non">Pseudo ou mot de passe incorrect. '
                    'Rien n\\'a ete efface.</p>')
    return _page("Supprimer mon compte", """
<h1>Supprimer mon compte La Fuga</h1>
%s
<p>Cette page efface definitivement un compte La Fuga. Le meme geste existe
dans l'application : <b>Compte</b> &rsaquo; <b>Supprimer mon compte</b>.</p>
<p>Sont effaces : le compte, les parties archivees, les messages envoyes et
recus, les enveloppes (images comprises), les favoris et les blocages. Les
parties par correspondance restent a l'adversaire, mais sous le nom
&laquo;&nbsp;Joueur supprime&nbsp;&raquo; ; celles qui etaient en cours sont
closes et perdues.</p>
<p>C'est definitif : il n'y a pas de retour en arriere.</p>
<form method="post">
 <label for="pseudo">Pseudo</label>
 <input id="pseudo" name="pseudo" autocomplete="username" required>
 <label for="password">Mot de passe</label>
 <input id="password" name="password" type="password"
        autocomplete="current-password" required>
 <button type="submit">Supprimer definitivement mon compte</button>
</form>
<p><a href="/confidentialite">Politique de confidentialite</a></p>
""" % avis)


@flask_app.route("/confidentialite", methods=["GET"])
def page_confidentialite():
    """La politique de confidentialite — l'autre page que Google exige."""
    return _page("Politique de confidentialite", """
<h1>Politique de confidentialite</h1>
<p>La Fuga est un jeu de plateau. Le serveur ne garde que ce qu'il faut pour
jouer, et rien n'est vendu, loue ni transmis a un tiers a des fins
publicitaires.</p>

<h2>Ce qui est collecte</h2>
<ul>
 <li><b>Le compte</b> : pseudo, mot de passe (jamais en clair : seule son
     empreinte est gardee), adresse mail si elle est renseignee, date de
     creation.</li>
 <li><b>Le jeu</b> : les parties jouees, leur resultat et leur classement.</li>
 <li><b>Les echanges</b> : messages prives, messages de partie, et les images
     envoyees en enveloppe.</li>
 <li><b>Les reglages</b> : theme, instrument, vitesse d'animation, photo de
     profil, devise, favoris et blocages.</li>
 <li><b>Les notifications</b> : un jeton fourni par Firebase Cloud Messaging
     (Google), qui sert uniquement a prevenir l'appareil.</li>
</ul>

<h2>Combien de temps</h2>
<p>Tant que le compte existe. Les <b>enveloppes</b> font exception : leur
image est effacee du serveur des qu'elle est ouverte, et au plus tard apres
sept jours.</p>

<h2>Qui y a acces</h2>
<p>Les autres joueurs voient ce que le jeu montre : pseudo, classement,
photo, devise, parties jouees, et les messages qu'on leur ecrit. Personne
d'autre. Le serveur est heberge en France (OVH) et les echanges passent par
HTTPS.</p>

<h2>Firebase Cloud Messaging</h2>
<p>Les notifications passent par Google. Le jeton d'appareil et le texte de
la notification transitent par leurs serveurs. Couper les notifications dans
l'application suffit a ne plus rien leur envoyer.</p>

<h2>Supprimer son compte</h2>
<p>Dans l'application : <b>Compte</b> &rsaquo; <b>Supprimer mon compte</b>.
Sans l'application : <a href="/suppression">fuga-online.fr/suppression</a>.
Tout part en une fois, et c'est definitif.</p>

<h2>Les enfants</h2>
<p>Le jeu ne s'adresse pas particulierement aux enfants et ne leur demande
rien de plus qu'aux autres.</p>

<h2>Contact</h2>
<p>Pour toute question : ninovieux@gmail.com</p>
""")


@flask_app.route("/set_instrument", methods=["POST"])'''


CORRECTIONS = [("la suppression de compte et ses deux pages", MOTIF, AJOUT)]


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

    courant = source
    for nom, motif, remplacement in CORRECTIONS:
        n = courant.count(motif)
        if n != 1:
            print("REFUS : le motif « %s » apparait %d fois (attendu : 1)."
                  % (nom, n))
            print("Le fichier n'a PAS ete modifie.")
            print("Un fichier deja corrige donne 2 : il n'y a rien a refaire.")
            return 1
        courant = courant.replace(motif, remplacement)

    try:
        compile(courant, chemin, "exec")
    except SyntaxError as e:
        print("REFUS : le fichier corrige ne compile pas (%s)." % e)
        print("Le fichier n'a PAS ete modifie.")
        return 1

    horodatage = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    sauvegarde = "%s.avant-suppression-%s" % (chemin, horodatage)
    shutil.copy2(chemin, sauvegarde)
    with io.open(chemin, "w", encoding="utf-8") as f:
        f.write(courant)

    print("Sauvegarde : %s" % sauvegarde)
    print("%d correction appliquee." % len(CORRECTIONS))
    print("sha256 du fichier corrige : %s"
          % hashlib.sha256(courant.encode("utf-8")).hexdigest())
    print("")
    print("Redemarrez le service :  sudo systemctl restart lafuga")
    return 0


if __name__ == "__main__":
    sys.exit(main())
