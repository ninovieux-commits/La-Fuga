/// L'or et l'argent d'Impérial et de Royal.
///
/// Nino : « dans l'idée c'était censé être or et argent », puis, devant un
/// dégradé calculé : « c'est moche en fait avec cet effet d'ombre à la
/// noix ». Il avait raison — une rampe clair-en-haut sombre-en-bas se lit
/// comme une salissure, pas comme un volume.
///
/// Ce qui fait l'or, c'est le GRAIN : des milliers de micro-reflets qui ne
/// suivent aucune règle. Aucun dégradé ne l'invente. On part donc de deux
/// photographies de feuille, et les formes s'y habillent.
///
/// ## Chaque forme reçoit une feuille ENTIÈRE, mise à sa taille
///
/// L'autre façon a été essayée : une seule feuille tendue derrière l'écran,
/// et les formes découpées dedans. Les reflets s'y poursuivaient d'une pièce
/// à l'autre, ce qui faisait une belle matière — mais le hasard décidait
/// qu'une pièce tombe dans une zone sombre, et elle restait terne toute la
/// partie. Nino : « c'est plus joli et y a pas des pièces entièrement trop
/// dans l'ombre ».
///
/// Une feuille par forme, donc : chacune porte son reflet et son ombre, et
/// aucune n'est désavantagée. Le grain reste le même quelle que soit la
/// taille de l'écran, ce que la découpe ne savait pas faire non plus.
///
/// ## La forme SE DÉCOUPE dans la feuille, elle ne l'étire pas
///
/// La feuille couvre la forme — `BoxFit.cover` du côté des décorations, le
/// plus grand des deux rapports du côté des dessins — puis ce qui dépasse
/// est perdu. Jamais de déformation : un grain étiré dans un sens se voit
/// autant qu'une photo écrasée.
///
/// C'est aussi pour cela que les feuilles sont en **paysage et en pleine
/// résolution** (1376 × 768). Elles ont d'abord été recadrées en carré à
/// 640 ; une touche large y entrait alors avec un fort agrandissement, et
/// le grain enflait. Nino : « il faudrait que ça se découpe dans l'image
/// plutôt dans ce sens là. Ainsi plusieurs éléments comme les touches par
/// exemple auront un grain encore plus fin. » Une source plus large, c'est
/// moins d'agrandissement, donc un grain plus fin — et c'est tout.
///
/// ## Le métal suit la COULEUR, et non le thème
///
/// Les quatre valeurs ci-dessous n'existent nulle part ailleurs dans
/// `kThemes` — un test le vérifie. Un thème composé à la main qui pioche la
/// couleur 1 de Royal a donc de l'or sans que personne ait eu à le prévoir,
/// et les seize autres thèmes ne changent pas d'un pixel.
///
/// ## Tant que les feuilles ne sont pas décodées
///
/// On peint l'aplat. Un décodage prend quelques images au démarrage, et une
/// couleur pleine est exactement ce que le jeu montrait avant : il n'y a
/// rien à attendre et rien qui clignote.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';

/// Couleur 1 d'Impérial et de Royal.
const Color kOr = Color.fromRGBO(217, 178, 76, 1);

/// Couleur 2 des deux mêmes.
const Color kArgent = Color.fromRGBO(191, 191, 204, 1);

/// Leurs versions atténuées — un métal éteint reste un métal.
const Color kOrEteint = Color.fromRGBO(107, 89, 38, 1);
const Color kArgentEteint = Color.fromRGBO(94, 94, 102, 1);

/// Ce qui reste d'un métal ÉTEINT : la même feuille, dans l'ombre.
///
/// Les deux couleurs atténuées sont sensiblement plus sombres que les vives.
/// Plutôt que deux photographies de plus, on multiplie celle-ci par un gris.
const Color _ombreDesEteints = Color.fromRGBO(105, 105, 105, 1);

/// Cette couleur est-elle un métal ?
///
/// **La transparence ne compte pas.** Une touche éteinte est la même couleur
/// avec moins d'opacité (`fondEteint`) : la comparer telle quelle laissait
/// une touche d'or éteinte repasser en aplat, seule de son espèce. On
/// compare donc les trois canaux, et l'opacité se reporte sur la matière.
///
/// Comparée sur la valeur, et non dans un ensemble constant : `Color`
/// redéfinit `==`, ce que Dart refuse dans un `const Set`.
bool estMetal(Color couleur) =>
    _memeTeinte(couleur, kOr) ||
    _memeTeinte(couleur, kArgent) ||
    _memeTeinte(couleur, kOrEteint) ||
    _memeTeinte(couleur, kArgentEteint);

bool _memeTeinte(Color a, Color b) =>
    (a.toARGB32() | 0xFF000000) == (b.toARGB32() | 0xFF000000);

/// L'opacité d'une couleur, celle qu'une touche éteinte lui a retirée.
double _opacite(Color couleur) => ((couleur.toARGB32() >> 24) & 0xFF) / 255;

bool _estEteint(Color couleur) =>
    _memeTeinte(couleur, kOrEteint) || _memeTeinte(couleur, kArgentEteint);

/// Le fichier de la feuille, ou `null` si ce n'est pas un métal.
String? feuilleDe(Color couleur) {
  if (_memeTeinte(couleur, kOr) || _memeTeinte(couleur, kOrEteint)) {
    return 'assets/images/feuille_or.webp';
  }
  if (_memeTeinte(couleur, kArgent) || _memeTeinte(couleur, kArgentEteint)) {
    return 'assets/images/feuille_argent.webp';
  }
  return null;
}

ui.Image? _or;
ui.Image? _argent;

ui.Image? _imageDe(Color couleur) {
  if (_memeTeinte(couleur, kOr) || _memeTeinte(couleur, kOrEteint)) return _or;
  if (_memeTeinte(couleur, kArgent) || _memeTeinte(couleur, kArgentEteint)) {
    return _argent;
  }
  return null;
}

/// Décode les deux feuilles. À appeler une fois, au démarrage.
///
/// Tant qu'elle n'a pas rendu la main, tout se peint à plat : c'est l'état
/// d'avant, et non un trou.
Future<void> chargeLesFeuilles() async {
  _or ??= await _decode('assets/images/feuille_or.webp');
  _argent ??= await _decode('assets/images/feuille_argent.webp');
}

/// Vrai quand les deux feuilles sont prêtes.
bool get feuillesPretes => _or != null && _argent != null;

Future<ui.Image?> _decode(String asset) async {
  try {
    final data = await rootBundle.load(asset);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    return (await codec.getNextFrame()).image;
  } catch (_) {
    // Une feuille illisible ne doit pas empêcher le jeu de s'afficher.
    return null;
  }
}

/// Oublie les feuilles — pour les tests.
@visibleForTesting
void oublieLesFeuilles() {
  _or = null;
  _argent = null;
}

/// Le motif d'une feuille, ancré sur le repère du dessin.
///
/// Gardé d'une image à l'autre : fabriquer un `ImageShader` par pièce et par
/// image, ce seraient des milliers par seconde pour peindre exactement la
/// même chose, et la fluidité passe avant le décor.
final Map<(Color, Rect), ui.ImageShader> _motifs = {};

/// Au-delà, on vide : une poignée de formes suffit, et il ne faut pas garder
/// la mémoire d'un écran qu'on a quitté.
const int _motifsMax = 192;

/// Le motif de [couleur] mis à la taille de [zone], ou `null` si ce n'est
/// pas un métal — ou si la feuille n'est pas encore décodée.
ui.ImageShader? motifDe(Color couleur, Rect zone) {
  final image = _imageDe(couleur);
  if (image == null || zone.isEmpty) return null;

  final cle = (couleur, zone);
  final deja = _motifs[cle];
  if (deja != null) return deja;
  if (_motifs.length >= _motifsMax) _motifs.clear();

  // La feuille COUVRE la forme : on prend le plus grand des deux rapports,
  // sinon un bandeau très large montrerait du vide sur les côtés.
  final k = math.max(zone.width / image.width, zone.height / image.height);
  return _motifs[cle] = ui.ImageShader(
    image,
    TileMode.clamp,
    TileMode.clamp,
    (Matrix4.identity()
          ..translateByDouble(zone.left, zone.top, 0, 1)
          ..scaleByDouble(k, k, 1, 1))
        .storage,
  );
}

/// Les motifs tombent avec les feuilles.
@visibleForTesting
void oublieLesMotifs() => _motifs.clear();

/// La peinture de [couleur] : la feuille si c'est un métal et qu'elle est
/// décodée, l'aplat sinon.
///
/// [zone] ne sert plus à caler le motif — il est ancré sur le repère du
/// dessin, et c'est ce qui fait que deux formes voisines montrent deux
/// morceaux voisins de la même feuille. On la garde pour la signature, que
/// les appelants ont déjà, et pour ne rien peindre sur une zone vide.
Paint peintureDe(Color couleur, Rect zone) {
  final p = Paint();
  final motif = zone.isEmpty ? null : motifDe(couleur, zone);
  if (motif == null) {
    p.color = couleur;
    return p;
  }
  p.shader = motif;
  // `modulate` multiplie les quatre canaux : un gris assombrit la feuille,
  // et l'alpha lui rend l'exacte transparence que la couleur portait.
  final opacite = _opacite(couleur);
  final sombre = _estEteint(couleur);
  if (sombre || opacite < 1) {
    final base = sombre ? _ombreDesEteints : const Color(0xFFFFFFFF);
    p.colorFilter = ColorFilter.mode(
      base.withValues(alpha: opacite),
      BlendMode.modulate,
    );
  }
  return p;
}

/// Le fond d'un bandeau, d'une bande ou d'une touche.
///
/// Rendu en décoration plutôt qu'en couleur parce qu'un `Container`
/// n'accepte pas les deux à la fois.
BoxDecoration fondDe(
  Color couleur, {
  BorderRadius? rayon,
  BoxShape forme = BoxShape.rectangle,
  BoxBorder? bordure,
}) {
  final asset = estMetal(couleur) && feuillesPretes ? feuilleDe(couleur) : null;
  if (asset == null) {
    return BoxDecoration(
      color: couleur,
      borderRadius: rayon,
      shape: forme,
      border: bordure,
    );
  }
  return BoxDecoration(
    borderRadius: rayon,
    shape: forme,
    border: bordure,
    image: DecorationImage(
      image: AssetImage(asset),
      fit: BoxFit.cover,
      opacity: _opacite(couleur),
      colorFilter: _estEteint(couleur)
          ? const ColorFilter.mode(_ombreDesEteints, BlendMode.modulate)
          : null,
    ),
  );
}

/// Habille [child] de la feuille de [couleur], ou le laisse tel quel.
///
/// Le dessin est déjà peint de la couleur pleine : le masque remplace ce qui
/// est opaque par la matière, ce qui épargne de redessiner quoi que ce soit
/// — et laisse intacts les contours noirs, posés derrière.
class EnMetal extends StatelessWidget {
  const EnMetal({super.key, required this.couleur, required this.child});

  final Color couleur;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (_imageDe(couleur) == null) return child;
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (zone) => motifDe(couleur, zone)!,
      child: child,
    );
  }
}
