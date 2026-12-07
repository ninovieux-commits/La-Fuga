# La fiche du Play Store — textes à copier

Les deux descriptions sont à coller dans la console, onglet *Fiche Play Store
principale*. Ce sont des **propositions** : rien ici n'est technique, tout est
à ton goût. Les longueurs sont comptées, elles tiennent dans les limites de
Google (80 et 4000 caractères).

---

## Description courte — 80 caractères maximum

> Faites fuguer votre Héritier. Un jeu de plateau original, seul ou en ligne.

*(75 signes. La limite de Google est 80, et elle est stricte.)*

**Variantes, si tu préfères autre chose :**

| Texte | Signes |
|---|---|
| Poussez, sautez, fuguez. Le jeu de plateau de Nino Vieux, seul ou en ligne. | 75 |
| Un jeu de plateau à soi : pousser, sauter, et faire fuguer son Héritier. | 72 |
| Stratégie pure, sans hasard : faites fuguer votre Héritier. Seul ou en ligne. | 77 |

---

## Description complète — 4000 caractères maximum

```
La Fuga est un jeu de plateau de stratégie pure. Pas de dés, pas de cartes,
aucune part de hasard : tout est sur le plateau, sous vos yeux, dès le premier
coup.

VOTRE BUT

Faire sortir votre Héritier par la zone de ralliement adverse. C'est la fugue,
et c'est la victoire. Vous pouvez aussi gagner en éjectant l'Héritier adverse
hors du plateau, ou en acculant votre adversaire à n'avoir plus un seul coup
légal — la papatte.

CINQ PIÈCES, ET UNE SEULE GRANDE RÈGLE

Les Nurses et l'Héritier sont rondes : elles sautent par-dessus les autres
rondes, en chaîne s'il le faut. Les Soldats et les Gardes sont carrés : ils
poussent, et une poussée déplace toute une file de pièces à la fois — les
vôtres comme celles d'en face. Le Chevalier, lui, n'est ni l'un ni l'autre :
il est immortel, il ne pousse pas, et il bloque toute poussée qui le traverse.

La grande règle est celle de l'immobilisation : une ronde ne bouge que si elle
touche une autre ronde, une carrée que si elle touche une autre carrée. Peu
importe le camp. Chacun de vos coups déplace donc aussi ce que votre
adversaire pourra faire — et réciproquement. Une pièce immobilisée est
entourée de rouge : vous voyez l'étau se refermer.

JOUER SEUL

Six niveaux d'intelligence artificielle, du débutant à l'adversaire qui ne
pardonne rien. Un livre d'ouvertures, et un mode Random Fuga où la position de
départ est tirée au sort : personne n'a de préparation, tout se joue sur le
plateau.

JOUER CONTRE DES GENS

En direct, à la pendule, avec cadences au choix et classement Elo séparé pour
chaque mode. Ou par correspondance, un coup quand vous voulez, plusieurs
parties en parallèle : vous recevez une notification quand c'est à vous. Avec
pré-coup, pour répondre d'avance au coup que vous attendez.

Défiez qui vous voulez, retrouvez vos adversaires dans vos favoris, discutez
en cours de partie, envoyez une image. Un système de messages, un profil, un
historique de toutes vos parties, et un classement général.

CE QUE L'APPLICATION NE FAIT PAS

Pas de publicité. Pas d'achat intégré. Pas de compte obligatoire pour jouer
seul : les parties contre l'ordinateur ne demandent rien du tout. Et le compte
en ligne se supprime depuis l'application, en deux touches, à tout moment.

LE JEU, LES RÈGLES, L'HISTOIRE

La Fuga est née d'une idée simple : un plateau où aucune pièce ne vaut plus
qu'une autre, où tout se joue sur le contact et la poussée. Les règles
complètes sont dans l'application, avec un plateau d'entraînement pour
essayer chaque pièce avant de jouer sérieusement.

Thèmes graphiques, instruments, décors : l'application s'habille comme vous
l'entendez — et votre adversaire voit le vôtre.

Bon jeu.
```

*(2 676 signes, large sous la limite de 4000 : il reste de la place si tu
veux ajouter quelque chose.)*

---

## Les images — FAITES

Toutes dans `docs/play/`.

| | Format | Fichier |
|---|---|---|
| Icône | 512 × 512 | `icone-512.png` — la tienne, telle quelle |
| Bannière | 1024 × 500 | `banniere-1024x500.png` |
| Captures téléphone | 1080 × 1920 | `captures/telephone_{1,2,3}_*.png` |
| Captures tablette 7" | 1200 × 1920 | `captures/tablette7_{1,2,3}_*.png` |
| Captures tablette 10" | 1600 × 2560 | `captures/tablette10_{1,2,3}_*.png` |

Trois captures par format : le menu, le plateau en lecture avec ses pièces
mangées, et le plateau en grand. Google en demande deux au minimum ; la
troisième ne coûte rien et montre ce que le pincement fait.

Ce ne sont **pas des maquettes**. `flutter test tool/captures_play.dart`
dessine la vraie application, aux vraies dimensions, avec ses vraies polices
et ses vraies images, et réécrit les neuf fichiers. Si tu changes quelque
chose à l'écran, relance-le et les captures suivent.

La bannière est composée des images du jeu : le fond exact de l'icône
(240, 240, 240) pour que la fiche soit d'un seul tenant, la roue, et la
calligraphie d'origine rognée sur son encre. Le script est
`tool/banniere_play.py`.

## Le champ qui bloque tout le reste

*Politique de confidentialité* : `https://fuga-online.fr/confidentialite`
(en ligne depuis le 7 décembre 2026).
