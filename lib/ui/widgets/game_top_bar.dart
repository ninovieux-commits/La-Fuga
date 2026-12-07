/// Bandeau du haut d'une partie — portage de `top_bar` (main.py).
///
/// Toujours les mêmes touches, dans le même ordre : retourner le plateau et
/// revenir au menu à gauche, puis, poussées à droite, celles que le mode en
/// cours autorise, et la pause tout au bout.
///
/// Comme en Kivy, « Retour au menu » reste caché tant que la partie n'est pas
/// finie : on quitte une partie en cours par la pause, pas par mégarde.
///
/// ## Deux moitiés, et un trou au milieu
///
/// Le centre du bandeau n'appartient à personne : l'appareil photo selfie des
/// téléphones récents y est percé, et passe devant tout ce qu'on y pose. Les
/// touches de gauche restent donc collées à gauche, celles de droite à
/// droite, et [kTrouCamera] les sépare.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../i18n/translations.dart';
import '../../theme/themes.dart';
import '../metal.dart';
import '../scale.dart';
import 'fuga_button.dart';
import 'boule_dialog.dart';
import 'picto_touche.dart';
import 'touche_chat.dart';
import 'unread_dot.dart';

/// Largeur laissée LIBRE au centre du bandeau.
///
/// L'appareil photo selfie des téléphones récents est percé là, dans la
/// barre d'état, et passe devant tout ce qu'on y pose. Nino : « il faudrait
/// éviter qu'il y ait de bouton au centre de ce bandeau. »
const double kTrouCamera = 96;

/// Fond des touches rondes du bandeau — le `(0.15, 0.15, 0.15)` de Kivy.
/// Le gris des touches de ce bandeau : celui de TOUTES les touches des
/// bandeaux, à mi-chemin du noir et du blanc (cf. [kGrisTouche]).
///
/// Le nom reste le sien, il est lu d'un bout à l'autre du portage ; c'est sa
/// valeur qui a changé.
const Color kBarButtonDark = kGrisTouche;

class GameTopBar extends StatelessWidget {
  const GameTopBar({
    super.key,
    required this.palette,
    required this.color,
    required this.onFlip,
    required this.onPause,
    this.pauseLabel = '| |',
    this.onMenu,
    this.onChat,
    this.unreadChat = 0,
    this.onCopyNmc,
    this.onCopyFug,
    this.onAnalyse,
    this.onPremove,
    this.raisonPremove,
    this.onAutoPlay,
    this.autoPlayOn = false,
    this.onPlus,
    this.onDeepGrey,
    this.aiDeepMode,
    this.onToggleAiMode,
  });

  final ThemePalette palette;

  /// Couleur du camp affiché EN HAUT, vive quand il a le trait : chez Kivy,
  /// ce bandeau et celui des coups sont les deux témoins du tour.
  final Color color;

  final VoidCallback onFlip;
  final VoidCallback onPause;

  /// En relecture et en analyse, Kivy remplace la pause par `<<`, qui ramène
  /// d'où l'on vient : il n'y a pas de partie à suspendre.
  final String pauseLabel;

  /// Non nul quand la partie est finie : la touche apparaît alors.
  final VoidCallback? onMenu;

  /// En ligne seulement.
  final VoidCallback? onChat;

  /// Messages non lus : Kivy écrit « Chat (2) ».
  /// Nombre de messages non lus de l'adversaire de cette partie : chat de la
  /// partie et messages privés reçus de lui. Seul le fait qu'il y en ait
  /// compte — la pastille ne montre pas de nombre.
  final int unreadChat;

  /// En relecture : copier le `.nmc` de la partie qu'on est en train de
  /// relire, sans avoir à ressortir jusqu'à l'historique pour le faire.
  final VoidCallback? onCopyNmc;

  /// Copier la POSITION affichée, au format `.fug`. En analyse, où il y a la
  /// place ; en relecture, la touche « Copier » propose les deux.
  final VoidCallback? onCopyFug;

  /// En relecture et en correspondance — derrière la boule.
  final VoidCallback? onAnalyse;

  /// Relecture : ouvrir (ou refermer) la lecture automatique. Une touche
  /// RONDE, à gauche : les larges du bandeau sont déjà au bord du débordement
  /// sur un petit écran, et le côté gauche est libre en relecture.
  final VoidCallback? onAutoPlay;

  /// Le « Plus » du lecteur : il réunit copier, Deep Grey et la lecture
  /// automatique derrière une seule touche, juste à droite du retournement.
  final VoidCallback? onPlus;

  /// Vraie quand la lecture automatique est ouverte : la touche s'allume.
  final bool autoPlayOn;

  /// Correspondance, et seulement quand c'est à l'adversaire de jouer :
  /// préparer ses pré-coups. Derrière la boule, qu'elle partage avec
  /// « Analyser » : la touche pâlit dans le popup plutôt que de s'en aller.
  final VoidCallback? onPremove;

  /// Pourquoi les pré-coups ne sont pas ouvrables, quand ils ne le sont pas.
  ///
  /// Écrite dans le popup de la boule, au-dessus de la touche pâlie : c'est
  /// à vous de jouer, ou vous ne faites que regarder.
  final String? raisonPremove;

  /// En analyse et en relecture : reprendre la position contre Deep Grey.
  final VoidCallback? onDeepGrey;

  /// Contre Deep Grey : `true` en mode profond.
  final bool? aiDeepMode;
  final VoidCallback? onToggleAiMode;

  @override
  Widget build(BuildContext context) => Container(
    // La hauteur vient de la pile (7 % de l'écran), comme le `size_hint` de
    // Kivy : on ne la fixe pas ici.
    decoration: fondDe(color),
    // Marge verticale réduite : les touches rondes suivent la hauteur du
    // bandeau, moins de marge veut dire des touches plus grosses.
    padding: EdgeInsets.symmetric(horizontal: S(12), vertical: S(2)),
    child: Row(
      children: [
        // DEUX MOITIÉS, ET UN TROU AU MILIEU. Nino : « il faudrait aussi
        // éviter qu'il y ait de bouton au centre de ce bandeau, car sinon
        // l'appareil photo selfie est devant le bouton. » Les touches de
        // gauche restent collées à gauche, celles de droite à droite, et le
        // centre n'appartient à personne.
        //
        // Deux moitiés plutôt qu'un simple écart : avec un `Spacer`, les
        // deux groupes se rejoignent au milieu dès qu'ils s'allongent, et le
        // trou disparaît au moment où l'on en a le plus besoin.
        Expanded(
          child: Row(
            children: [
              // LES DEUX FLÈCHES QUI TOURNENT, et non plus « < > ».
              //
              // LES DEUX COULEURS DU THÈME S'ALTERNENT d'une touche à
              // l'autre. Nino : « toutes les touches utilisent une seule des
              // deux couleurs système du thème. Je voudrais équilibrer. »
              // Dans ce bandeau : la pause et le retournement en clair, la
              // boule et le chat en foncé.
              _rondImage(
                'assets/images/flip.webp',
                onFlip,
                tooltip: T('Retourner le plateau'),
                secours: '< >',
              ),
              // LE « PLUS » DU LECTEUR, JUSTE À DROITE DU RETOURNEMENT.
              // Nino : « on met un bouton "plus" juste à droite du bouton
              // flip de plateau, qui ouvre un popup laissant 4 choix ».
              if (onPlus != null) ...[
                SizedBox(width: S(6)),
                // UN GROS « + », DANS L'AUTRE COULEUR DU THÈME. Nino : « le
                // bouton "plus" doit passer à l'autre couleur du thème et
                // plutôt être représenté par un gros "+" (changer ce bouton
                // "plus" également partout où il y a un plateau de jeu) ».
                // Le mot occupait 104 de large pour dire ce qu'un signe dit
                // mieux ; carrée, la touche rend cette largeur au bandeau.
                _rondMot(
                  '+',
                  onPlus!,
                  tooltip: T('Plus'),
                  couleur: palette.fonce,
                ),
              ],
              // DEEP GREY, JUSTE À DROITE DU RETOURNEMENT. Nino : « le
              // bouton deepgrey doit aller à gauche du bandeau (juste à
              // droite du bouton pour flipper le plateau) ». Il ne croise
              // jamais le chat : l'un vit en analyse et en relecture,
              // l'autre dans une partie contre quelqu'un.
              if (onDeepGrey != null) ...[
                SizedBox(width: S(6)),
                _flex(
                  _wide(
                    'Deep Grey',
                    onDeepGrey!,
                    width: S(130),
                    // La même couleur que ses voisines. Kivy lui donnait un
                    // gris à part — Nino : « le bouton deepgrey doit être de
                    // la même couleur que les trois autres boutons de la
                    // ligne ».
                    color: kBarButtonDark,
                  ),
                ),
              ],
              // LA TOUCHE CHAT, CARRÉE, JUSTE À DROITE DU RETOURNEMENT.
              // Nino : « le bouton chat peut revenir à sa taille carrée si tu
              // le mets à gauche (juste à droite du bouton pour flipper le
              // plateau) ». Large, elle mangeait 104 de la rangée de droite,
              // déjà la plus chargée ; carrée, elle en fait 53 — et le côté
              // gauche était vide en partie.
              if (onChat != null) ...[
                SizedBox(width: S(6)),
                // Pastille plutôt que compteur, et elle ne s'allume que pour
                // un message de l'adversaire de cette partie.
                UnreadDot(
                  show: unreadChat > 0,
                  // LA touche chat, celle que le volet des favoris emploie
                  // aussi : un seul widget pour les deux.
                  child: ToucheChat(palette: palette, onPressed: onChat!),
                ),
              ],
              if (onAutoPlay != null) ...[
                SizedBox(width: S(6)),
                _button(
                  '▶',
                  onAutoPlay!,
                  width: null,
                  color: autoPlayOn ? palette.clair : kBarButtonDark,
                  radius: S(20),
                  fontSize: SF(19),
                  tooltip: T('Lecture automatique'),
                ),
              ],
            ],
          ),
        ),
        SizedBox(width: S(kTrouCamera)),
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (onToggleAiMode != null) ...[
                _flex(
                  _wide(
                    aiDeepMode == true ? T('Profond') : T('Rapide'),
                    onToggleAiMode!,
                    width: S(128),
                    color: kBarButtonDark,
                    fontSize: SF(17),
                    tooltip: T('Deep Grey'),
                  ),
                ),
                SizedBox(width: S(6)),
              ],
              if (onCopyNmc != null) ...[
                _flex(
                  _wide(
                    T('Copier'),
                    onCopyNmc!,
                    width: S(104),
                    color: kBarButtonDark,
                    tooltip: T('Contenu .nmc'),
                  ),
                ),
                SizedBox(width: S(6)),
              ],
              // LA BOULE réunit « Analyser » et « Pré-coups ». Nino : « analyse et
              // pré-coups doivent être réunis sur ce bouton, et quand on clique
              // dessus ça fait apparaître un popup qui demande si on veut aller en
              // analyse ou en pré-coups. »
              //
              // Elle est TOUJOURS là dès que l'une des deux existe : une touche qui
              // va et vient déplace ses voisines, et c'était le défaut du
              // « Pré-coups » qui disparaissait dès qu'on avait le trait.
              if (onAnalyse != null || onPremove != null) ...[
                _rondImage(
                  'assets/images/boule.webp',
                  () => unawaited(
                    ouvrirBoule(
                      context,
                      palette: palette,
                      onAnalyse: onAnalyse,
                      onPremove: onPremove,
                      raisonPremove: raisonPremove,
                    ),
                  ),
                  // L'infobulle dit ce que la touche fait vraiment : dans un
                  // mode sans pré-coups, elle ouvre l'analyse tout droit.
                  tooltip:
                      bouleSansChoix(
                        onPremove: onPremove,
                        raisonPremove: raisonPremove,
                      )
                      ? T('Analyser')
                      : T('Analyser ou préparer ses coups ?'),
                  couleur: palette.fonce,
                ),
                SizedBox(width: S(6)),
              ],
              // « COPIER POSITION », SUR DEUX LIGNES, À LA PLACE QU'OCCUPAIT
              // DEEP GREY. Nino : « le bouton "position" doit devenir "copier
              // position" (superposés dans le bouton sinon ça va être écrit
              // trop petit) et prendre la place du bouton deepgrey. » Sur une
              // seule ligne, deux mots dans cette largeur partiraient réduits
              // de moitié.
              if (onCopyFug != null) ...[
                _flex(
                  _wide(
                    T('Copier position'),
                    onCopyFug!,
                    width: S(130),
                    color: kBarButtonDark,
                    fontSize: SF(13),
                    lignes: 2,
                    tooltip: T('Copier au format .fug'),
                  ),
                ),
                SizedBox(width: S(6)),
              ],
              // « RETOUR AU MENU » PREND LA PLACE DE LA PAUSE, et ne la
              // partage pas : il n'y a plus de partie à suspendre quand elle
              // est finie, et la place manque pour les deux.
              //
              // Le bandeau tient exactement DEUX touches carrées par moitié
              // sur un téléphone élancé — le trou de l'appareil photo coûte
              // la largeur d'une troisième. Avec « < > » et le chat à gauche,
              // la droite loge la boule et une seule touche de plus.
              if (onMenu != null)
                _flex(
                  _wide(
                    T('Retour au menu'),
                    onMenu!,
                    width: S(178),
                    color: palette.clair,
                    fontSize: SF(13),
                  ),
                )
              else if (pauseLabel == '| |')
                ToucheDePause(palette: palette, onPause: onPause)
              else
                // LA FLÈCHE QUI REVIENT, à la place du « << » écrit. Même
                // place et même couleur que la pause, dont elle prend le
                // relais sur les écrans qui ne se mettent pas en pause.
                _rondImage(
                  'assets/images/retour.webp',
                  onPause,
                  tooltip: T('Retour'),
                  secours: pauseLabel,
                ),
            ],
          ),
        ),
      ],
    ),
  );

  /// Touche carrée portant un DESSIN plutôt qu'un libellé.
  ///
  /// Le dessin suit le thème, comme les instruments des réglages : un fichier
  /// blanc sur fond transparent, teinté ici. Il n'occupe que la part d'une
  /// lettre — c'est ce qui laisse voir le carré de la touche (cf.
  /// [PictoTouche]). Sans dessin, le libellé de secours la garde utilisable.
  /// [couleur] équilibre les deux couleurs du thème d'une touche à l'autre.
  /// Nino : « toutes les touches utilisent une seule des deux couleurs
  /// système du thème. Je voudrais équilibrer. » Par défaut, la claire.
  Widget _rondImage(
    String asset,
    VoidCallback onPressed, {
    required String tooltip,
    String secours = '?',
    Color? couleur,
  }) => Tooltip(
    message: tooltip,
    child: AspectRatio(
      aspectRatio: 1,
      child: Material(
        color: kBarButtonDark,
        shape: formeDeTouche(BorderRadius.circular(S(20))),
        child: InkWell(
          borderRadius: BorderRadius.circular(S(20)),
          onTap: onPressed,
          child: Center(
            child: PictoTouche(
              asset: asset,
              couleur: couleur ?? palette.clair,
              secours: secours,
            ),
          ),
        ),
      ),
    ),
  );

  /// Touche carrée portant un SIGNE écrit — le « + » du lecteur.
  ///
  /// Comme [_rondImage], mais le dessin vient de la police plutôt que d'un
  /// fichier : un signe aussi simple n'a pas besoin d'image, et il garde le
  /// trait noir de tous les symboles de touches.
  Widget _rondMot(
    String signe,
    VoidCallback onPressed, {
    required String tooltip,
    required Color couleur,
  }) => Tooltip(
    message: tooltip,
    child: AspectRatio(
      aspectRatio: 1,
      child: Material(
        color: kBarButtonDark,
        shape: formeDeTouche(BorderRadius.circular(S(20))),
        child: InkWell(
          borderRadius: BorderRadius.circular(S(20)),
          onTap: onPressed,
          child: Center(
            // GROS : la part d'une touche que prend un dessin, et non la
            // taille d'un mot.
            child: LayoutBuilder(
              builder: (context, box) => MotTouche(
                texte: signe,
                couleur: couleur,
                style: TextStyle(
                  fontSize: box.maxHeight * kPartPicto,
                  fontWeight: FontWeight.bold,
                  height: 1,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _wide(
    String label,
    VoidCallback onPressed, {
    required double width,
    required Color color,
    double? fontSize,
    String? tooltip,
    int lignes = 1,
  }) => _button(
    label,
    onPressed,
    width: width,
    color: color,
    radius: S(14),
    fontSize: fontSize ?? SF(16),
    tooltip: tooltip,
    lignes: lignes,
  );

  /// [width] nul : la touche est carrée et suit la hauteur du bandeau.
  Widget _button(
    String label,
    VoidCallback onPressed, {
    required double? width,
    required Color color,
    required double radius,
    required double fontSize,
    String? tooltip,
    int lignes = 1,
  }) {
    final Widget inner = Material(
      color: estMetal(color) ? const Color(0x00000000) : color,
      shape: formeDeTouche(BorderRadius.circular(radius)),
      child: Ink(
        decoration: estMetal(color)
            ? BoxDecoration(
                gradient: metal(color),
                borderRadius: BorderRadius.circular(radius),
              )
            : null,
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: onPressed,
          child: Center(
            // Le texte RÉTRÉCIT plutôt que d'être coupé. Les touches ont une
            // largeur fixe, et un texte trop long n'y lève aucune erreur :
            // Flutter le tranche en silence. Une traduction plus longue que le
            // français — « Vorauszüge », « Premovidas » — partait donc amputée
            // sans que rien ne le dise. Elle se réduit maintenant du strict
            // nécessaire, et pas d'un point quand elle tient déjà.
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: S(6)),
              // La marge reste en dehors : seules les lettres se réduisent.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: _etiquette(label, fontSize, width, lignes),
              ),
            ),
          ),
        ),
      ),
    );
    if (width == null) {
      final rond = AspectRatio(aspectRatio: 1, child: inner);
      return tooltip == null ? rond : Tooltip(message: tooltip, child: rond);
    }
    final large = SizedBox(width: width, height: double.infinity, child: inner);
    return tooltip == null ? large : Tooltip(message: tooltip, child: large);
  }

  /// Le libellé d'une touche, sur une ou plusieurs lignes.
  ///
  /// SUR DEUX LIGNES, il faut lui donner une largeur : dans un `FittedBox`,
  /// le texte reçoit une place infinie et ne va donc jamais à la ligne tout
  /// seul. On lui impose la largeur utile de la touche, il s'y replie, et le
  /// `FittedBox` ne réduit plus que ce qui dépasse encore.
  /// Le libellé d'une touche à MOTS : BLANC, cerné de noir.
  ///
  /// Il prenait la couleur claire du thème, comme les symboles d'à côté.
  /// Nino : « absolument tous les textes doivent être blanc à contour noir ».
  /// Les dessins gardent la leur — un symbole n'est pas un mot.
  Widget _etiquette(String label, double fontSize, double? width, int lignes) {
    final texte = MotTouche(
      texte: label,
      couleur: Colors.white,
      maxLines: lignes,
      style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.bold),
    );
    if (lignes <= 1 || width == null) return texte;
    return SizedBox(width: width - S(12), child: texte);
  }

  /// Une touche large, rendue réductible.
  ///
  /// Les touches larges RÉTRÉCISSENT quand la rangée est pleine, au lieu de
  /// déborder. Leur largeur est fixe et la rangée aussi : il suffit d'un
  /// bouton de plus, ou d'un écran un peu étroit, pour que la somme passe
  /// devant — mesuré à 4,3 pixels de trop sur un 21:9 le jour où la lecture
  /// automatique a ajouté le sien. `Flexible` laisse chacune prendre sa
  /// largeur tant qu'elle y tient, et la réduit à sa part sinon ; le texte,
  /// lui, est déjà protégé du rognage.
  ///
  /// L'enveloppe est posée ICI, à l'endroit où la rangée reçoit la touche, et
  /// non dans [_button] : `Flexible` n'a de sens que comme fille directe d'un
  /// `Flex`. Caché sous la pile de la pastille des messages non lus, il
  /// faisait tomber tout le bandeau.
  Widget _flex(Widget touche) => Flexible(child: touche);
}

/// Les deux barres de la pause, centrées à coup sûr.
/// La touche de pause des écrans de jeu : un carré sombre où deux barres
/// sont DESSINÉES, à la couleur claire du thème.
///
/// Elle vit ici, avec le bandeau qui la porte, mais le tuto s'en sert aussi :
/// il avait une large touche grise portant le mot « Pause », qui ne
/// ressemblait à rien de ce qu'on trouve en partie. Nino : « dans le tuto,
/// la touche pause doit être la même qu'en partie. »
///
/// Elle est CARRÉE et prend la hauteur qu'on lui donne : c'est à la rangée
/// qui la contient de dire son épaisseur, comme pour toutes les touches des
/// bandeaux.
class ToucheDePause extends StatelessWidget {
  const ToucheDePause({super.key, required this.palette, this.onPause});

  final ThemePalette palette;
  final VoidCallback? onPause;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: T('Pause'),
    child: AspectRatio(
      aspectRatio: 1,
      child: Material(
        color: kBarButtonDark,
        shape: formeDeTouche(BorderRadius.circular(S(20))),
        child: InkWell(
          borderRadius: BorderRadius.circular(S(20)),
          onTap: onPause,
          // Deux barres dessinées plutôt que le texte « | | » : à cette
          // taille, le glyphe débordait de la touche et tombait de travers.
          child: Center(
            child: FractionallySizedBox(
              widthFactor: 0.30,
              heightFactor: 0.40,
              child: CustomPaint(painter: _PausePainter(palette.clair)),
            ),
          ),
        ),
      ),
    ),
  );
}

final class _PausePainter extends CustomPainter {
  const _PausePainter(this.couleur);

  /// Le clair du thème, comme la boule, le drapeau et l'avion. Nino : « le
  /// bouton pause (||) doit aussi s'accorder au thème. »
  final Color couleur;

  @override
  void paint(Canvas canvas, Size size) {
    final barWidth = size.width * 0.32;
    final paint = Paint()..color = couleur;
    // LE MÊME TRAIT NOIR QUE LES PICTOGRAMMES, pour que la pause se détache
    // comme ses voisines du fond de sa touche.
    //
    // LE DOUBLE, comme pour les mots : un tracé est centré sur la ligne qu'il
    // suit, donc la moitié part en dedans, sous la couleur. À épaisseur
    // égale, la pause n'en montrait que la moitié de ses voisines.
    final trait = Paint()
      ..color = contourDe(couleur)
      ..style = PaintingStyle.stroke
      ..strokeWidth = kTraitPicto * 2;
    final radius = Radius.circular(barWidth / 2);
    for (final left in [0.0, size.width - barWidth]) {
      final barre = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, 0, barWidth, size.height),
        radius,
      );
      canvas.drawRRect(barre, paint);
      canvas.drawRRect(barre, trait);
    }
  }

  @override
  bool shouldRepaint(_PausePainter old) => old.couleur != couleur;
}
