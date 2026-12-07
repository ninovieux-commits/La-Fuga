# Publier La Fuga sur le Play Store

Ce qui suit est l'état réel du chantier : ce qui est prêt, ce qui manque, et
qui fait quoi. Il se met à jour au fur et à mesure.

## Ce qui est prêt

| | |
|---|---|
| Nom affiché | « La Fuga » (`android:label`) |
| Identifiant | `org.lafuga.lafuga` — celui de la version Kivy, donc une mise à jour et non une nouvelle application |
| Icône | la sienne, 192 px, déjà en place dans `mipmap-*` |
| Serveur | `https://fuga-online.fr`, déjà en HTTPS : rien à faire du côté du trafic en clair |
| Permissions | internet, réseau, notifications, et l'écriture en galerie plafonnée à Android 9 — aucune permission à justifier devant Google |
| Signature | `android/app/build.gradle.kts` signe avec la clé de `android/key.properties` quand ce fichier existe, et avec la clé de debug sinon |
| Bundle | l'atelier « Préparer la publication (AAB signé) », à lancer à la main |

## La clé de signature

Elle appartient à Nino, et à lui seul : le dépôt est public, et une clé
publiée ne se remplace pas — perdue, l'application ne peut plus jamais être
mise à jour.

    bash outils/cle_de_signature.sh

Le script demande un mot de passe sans l'afficher, fabrique la clé, et
imprime le pavé base64 à coller dans les secrets GitHub :

| Secret | Contenu |
|---|---|
| `CLE_SIGNATURE_BASE64` | le pavé imprimé par le script |
| `CLE_SIGNATURE_MDP` | le mot de passe, tapé directement dans GitHub |
| `CLE_SIGNATURE_ALIAS` | `upload` |

Le mot de passe ne passe ni par le dépôt ni par une conversation.

**Signature par Play.** Google garde la clé qui signe vraiment l'application
et ne nous laisse qu'une clé de dépôt. C'est obligatoire pour une nouvelle
application, et c'est une bonne nouvelle : une clé de dépôt perdue se
remplace, Google la réinitialise.

## Ce qui manque encore

### 1. La suppression de compte — FAITE

Google l'exige dès qu'une application permet de créer un compte, et il en
faut **deux** : un chemin dans l'application, et une page web accessible sans
installer quoi que ce soit. Les trois morceaux existent :

- **l'application** : écran Compte › *Supprimer mon compte*, en rouge, avec
  un avertissement puis le mot de passe. Livré ;
- **la route** `/supprimer_compte` et la **page web**
  `fuga-online.fr/suppression` : `serveur/patch_suppression_compte.py`, avec
  `serveur/tests/test_suppression_compte.py` (34 vérifications, vertes).
  **Déployé le 7 décembre 2026** : les deux pages répondent.

Ce que la suppression fait, et que la page dit aussi : le compte, les jetons,
les parties archivées, les messages des deux sens, les enveloppes (images du
disque comprises), les favoris et les blocages partent. Les parties par
correspondance, elles, **restent à l'adversaire** sous le nom « Joueur
supprimé » — Nino : « anonymiser, la partie doit toujours exister » — et
celles qui étaient en cours sont closes et perdues, pour ne pas laisser
quelqu'un attendre un coup qui ne viendra jamais.

### 2. La politique de confidentialité — EN LIGNE

`fuga-online.fr/confidentialite`, servie par le même patch. Elle dit ce qui
est collecté — pseudo, mot de passe haché, parties, messages, images
d'enveloppe, jeton de notification —, combien de temps c'est gardé, que
Firebase voit passer les notifications, et comment effacer son compte.
En ligne depuis le 7 décembre 2026. **L'adresse reste à déclarer dans la
fiche du Play Store** : c'est un champ du formulaire, pas du code.

### 3. La fiche — les textes sont ÉCRITS

`docs/FICHE.md` porte la description courte (75 signes, limite 80) et la
description complète (2 676 signes, limite 4000), prêtes à coller, avec des
variantes pour la courte. Ce sont des propositions : rien n'y est technique,
tout est à ton goût.

Les images aussi sont faites, dans `docs/play/` : l'icône 512×512, la
bannière 1024×500, et neuf captures — trois par format d'écran, là où Google
en demande deux. `flutter test tool/captures_play.dart` les réécrit toutes :
ce sont de vraies images de l'application, pas des maquettes.

### 4. Le questionnaire « Sécurité des données »

À remplir dans la console. Il doit dire la vérité sur les messages, les
photos et le jeton de notification.

## Le délai qu'on ne rattrape pas

Un compte développeur **personnel** créé après novembre 2023 doit faire
tourner un **test fermé de 14 jours avec au moins 12 testeurs** avant de
pouvoir demander la publication. L'horloge ne démarre qu'une fois les
testeurs inscrits : c'est la première chose à lancer, avant tout le reste.

Un compte **organisation** (entreprise, association) en est dispensé, mais
demande un numéro D-U-N-S et sa propre vérification.
