/// Dessin des pièces — portage de `draw_piece` (main.py), rendu géométrique.
///
/// Les thèmes à images (médiéval, fleurs, dragon, insectes) passent par
/// [LoadedThemeImages] ; le rendu géométrique sert pour tous les autres et
/// de repli universel.
///
/// **Épaisseurs de trait.** Kivy trace un `Line(width: w)` en décalant les
/// bords de ±w de part et d'autre de l'axe : le trait fait donc **2w** à
/// l'écran. Flutter, lui, prend l'épaisseur totale. Les valeurs de Kivy sont
/// donc doublées ici, sinon tous les signes des pièces paraissent deux fois
/// trop fins.
library;

import 'dart:math' as math;
import 'dart:ui';

import '../../engine/board.dart';
import '../../engine/piece.dart';
import '../../theme/themes.dart';
import '../metal.dart';
import '../scale.dart';
import 'picto_touche.dart';
import 'theme_image_cache.dart';

/// Dessine une pièce dans le carré [rect].
///
/// [outline] force la couleur du contour (sélection, groupe, immobilisation) ;
/// sinon on prend le contour par défaut du camp.
/// [pushHighlightDirs] grossit les points correspondant aux directions de
/// poussée disponibles, en couleur inversée, comme en Kivy.
/// La croix d'activation d'une pièce carrée : « + » pour le Soldat, « × »
/// pour le Garde.
///
/// C'est ce qui les distingue à l'œil dans le rendu géométrique. Le thème
/// insectes s'en sert aussi, POSÉE DERRIÈRE l'image : là-bas le Soldat et le
/// Garde partagent le même dessin d'insecte, et rien ne disait lequel on
/// regardait — ni même qu'il s'agissait d'une carrée.
void paintActivationCross(
  Canvas canvas,
  Rect box,
  PieceType type,
  Paint trait, {
  double insetFraction = 0.18,
}) {
  final inset = box.width * insetFraction;
  final centre = box.center;
  if (type == PieceType.soldat) {
    // « + » : le Soldat s'active en orthogonal.
    canvas.drawLine(
      Offset(box.left + inset, centre.dy),
      Offset(box.right - inset, centre.dy),
      trait,
    );
    canvas.drawLine(
      Offset(centre.dx, box.top + inset),
      Offset(centre.dx, box.bottom - inset),
      trait,
    );
    return;
  }
  // « × » : le Garde s'active en diagonal.
  canvas.drawLine(
    Offset(box.left + inset, box.top + inset),
    Offset(box.right - inset, box.bottom - inset),
    trait,
  );
  canvas.drawLine(
    Offset(box.left + inset, box.bottom - inset),
    Offset(box.right - inset, box.top + inset),
    trait,
  );
}

/// Thèmes dont les images ne distinguent pas le Soldat du Garde.
///
/// Les autres thèmes à images leur donnent chacun le sien : y ajouter une
/// croix ne ferait que surcharger le dessin.
const Set<String> kThemesSansFormeCarree = {'insectes'};

/// Pose la croix d'activation DERRIÈRE l'image d'une pièce carrée.
///
/// Elle déborde volontiers de l'insecte : ses branches doivent rester
/// visibles autour de lui, sinon elle ne servirait à rien. Un lisere de la
/// couleur opposée la détache du plateau, quel qu'il soit.
void _paintCrossBehind(Canvas canvas, Rect rect, Piece piece) {
  final clair = piece.camp == Camp.blanc;
  final epaisseur = rect.width * 0.12;
  final lisere = Paint()
    ..color = clair ? const Color(0xCC000000) : const Color(0xCCFFFFFF)
    ..strokeWidth = epaisseur * 1.7
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;
  final trait = Paint()
    ..color = clair ? const Color(0xFFFFFFFF) : const Color(0xFF000000)
    ..strokeWidth = epaisseur
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;
  paintActivationCross(canvas, rect, piece.type, lisere, insetFraction: 0.10);
  paintActivationCross(canvas, rect, piece.type, trait, insetFraction: 0.10);
}

void paintPiece(
  Canvas canvas,
  Rect rect,
  Piece piece,
  ThemePalette palette, {
  Color? outline,
  double outlineWidth = 2,
  List<(int, int)> pushHighlightDirs = const [],
  bool flipped = true,
  Color boardColor = const Color(0xFF8C8C8C),
  LoadedThemeImages? images,
  String? theme,
  double? rainbowFraction,
}) {
  // Thème à images : on dessine l'image de la pièce. Si elle manque, on
  // retombe sur le rendu géométrique plutôt que de laisser un trou.
  final themed = images?.pieceFor(piece);
  if (themed != null) {
    if (piece.isSquare && kThemesSansFormeCarree.contains(theme)) {
      _paintCrossBehind(canvas, rect, piece);
    }
    _paintPieceImage(
      canvas,
      rect,
      themed,
      cornerRadius: images!.cornerRadius,
      outline: outline,
      outlineWidth: outlineWidth,
    );
    // LES POINTS DE POUSSÉE DISPONIBLES, PAR-DESSUS L'IMAGE.
    //
    // Nino : « quand on utilise un thème spécial, il n'y a pas les points de
    // marquage de poussée quand une pièce a poussé. Il faut qu'ils y soient,
    // partout tout le temps. »
    //
    // Le dessin de la pièce porte déjà ses quatre points — ils font partie de
    // l'image — mais rien n'y dit LESQUELS restent jouables après une
    // poussée. Ce rendu-ci s'arrêtait à l'image, et l'information disparais-
    // sait dès qu'on quittait les thèmes géométriques.
    _pointsDisponiblesSurImage(
      canvas,
      rect,
      piece,
      pushHighlightDirs,
      flipped: flipped,
    );
    return;
  }

  final sz = rect.width;
  final pad = sz * 0.04;
  final inner = sz - 2 * pad;
  final box = Rect.fromLTWH(rect.left + pad, rect.top + pad, inner, inner);
  final centre = rect.center;

  // LA COULEUR D'UNE PIÈCE VIENT DE L'AXE « PIÈCES », pas du général.
  //
  // Nino : « les pièces affichées dans l'aperçu sont en fonction de la
  // couleur générale au lieu de pièces ». C'était vrai partout, pas
  // seulement dans l'aperçu : [palette] arrive des écrans, et tous prennent
  // la palette générale. Choisir « Pièces : Hémo » par-dessus un général
  // « Forêt » ne changeait alors RIEN sur un thème sans images — l'axe
  // n'agissait que sur les thèmes dessinés.
  //
  // On corrige ici, au seul endroit où une pièce prend sa couleur : le nom
  // de son thème y est déjà, à côté de ses images.
  final couleurs = theme == null ? palette : paletteOf(theme);

  // Thème deepgrey : corps gris pour tout le monde, détails en blanc (pièces
  // blanches) ou noir (pièces noires) — les camps restent lisibles.
  final isDeepGrey = theme == 'deepgrey';
  final detail = piece.camp == Camp.blanc
      ? const Color(0xFFFFFFFF)
      : const Color(0xFF000000);

  final bg = isDeepGrey
      ? kDeepGreyBody
      : (piece.camp == Camp.blanc
            ? FugaColors.whitePiece
            // LES PIÈCES NOIRES DU THÈME ÉTOILE SONT BLEU FONCÉ : son
            // plateau est un ciel de nuit (15, 15, 26) et le corps noir
            // ordinaire (18, 18, 33) s'y fondait — on les voyait à leur
            // signe, pas à leur forme.
            : (theme == 'etoile' ? kBleuDEtoile : FugaColors.blackPiece));
  final accent = isDeepGrey
      ? detail
      : (theme == 'arcenciel' && rainbowFraction != null
            ? rainbowColor(rainbowFraction)
            : (piece.camp == Camp.blanc ? couleurs.clair : couleurs.fonce));
  final stroke =
      outline ??
      (isDeepGrey
          ? detail
          : (piece.camp == Camp.blanc
                ? FugaColors.whiteOutline
                : FugaColors.blackOutline));

  final fill = Paint()..color = bg;
  final line = Paint()
    ..color = stroke
    ..style = PaintingStyle.stroke
    ..strokeWidth = outlineWidth;
  // LE SIGNE DE LA PIÈCE PORTE LE MÉTAL, quand la couleur du camp en est un.
  // Le dégradé court sur TOUTE la pièce et non sur chaque trait : les deux
  // branches d'une croix doivent appartenir au même morceau de métal, l'une
  // prise dans la lumière, l'autre dans l'ombre.
  final acc = peintureDe(accent, box)..strokeCap = StrokeCap.round;

  // Le joueur Noir voit le plateau tourné à 180° : les deux axes s'inversent.
  final axis = flipped ? 1 : -1;
  // Le cas courant, et de loin : aucune direction à grossir. On ne construit
  // alors rien du tout — quarante pièces à repeindre, c'était quarante
  // ensembles alloués pour rien à chaque image.
  final bigDirs = pushHighlightDirs.isEmpty
      ? const <(int, int)>{}
      : {for (final (dc, dr) in pushHighlightDirs) (dc * axis, dr * axis)};
  final bigColor = piece.camp == Camp.blanc
      ? const Color(0xFF000000)
      : const Color(0xFFFFFFFF);

  switch (piece.type) {
    case PieceType.soldat:
    case PieceType.garde:
      canvas.drawRect(box, fill);
      canvas.drawRect(box, line);
      acc.strokeWidth = kivyLine(math.max(2.0, inner * 0.10));
      paintActivationCross(canvas, box, piece.type, acc);
      final poussee = pousseeDe(piece.type)!;
      _paintDots(
        canvas,
        centre,
        inner,
        accent,
        bigColor,
        bigDirs,
        poussee.dirs,
        offset: poussee.offset,
      );

    case PieceType.nurse:
      canvas.drawCircle(centre, inner / 2, fill);
      canvas.drawCircle(centre, inner / 2, line);
      if (isDeepGrey) {
        // Nurse deepgrey : un point plein au centre, à la couleur du camp.
        canvas.drawCircle(centre, inner * 0.24, peintureDe(accent, box));
      }

    case PieceType.heritier:
      // Attention : le corps n'est PAS peint ici. L'Héritier ordinaire a un
      // trou au centre, et un disque plein posé d'avance le boucherait.
      if (isDeepGrey) {
        canvas.drawCircle(centre, inner / 2, fill);
        canvas.drawCircle(centre, inner / 2, line);
        // Héritier deepgrey : un gros cœur plein qui se fond vers le gris sur
        // le bord — douze cercles concentriques, comme en Kivy.
        const steps = 12;
        for (var i = 0; i < steps; i++) {
          final frac = i / (steps - 1);
          final r = (inner / 2) * (1 - frac * 0.90);
          final t = math.min(1.0, frac / 0.55);
          canvas.drawCircle(
            centre,
            r,
            Paint()..color = Color.lerp(kDeepGreyBody, detail, t)!,
          );
        }
        canvas.drawCircle(centre, inner / 2, line);
      } else {
        // Anneau d'accent, et un VRAI trou au centre : le plateau se voit au
        // travers. Kivy peignait ce disque à la couleur du plateau — une
        // illusion qui ne tient ni sur un plateau à image, ni sur une zone de
        // ralliement. Ici, le trou n'est tout simplement PAS peint : le corps
        // et l'anneau sont des tracés à trou (règle pair-impair), sans calque
        // ni effacement, ce qui marche sur tous les moteurs de rendu.
        final d = inner * 0.20;
        final holeRadius = inner * 0.14;
        final hole = Rect.fromCircle(center: centre, radius: holeRadius);

        Path ringAround(double radius) => Path()
          ..addOval(Rect.fromCircle(center: centre, radius: radius))
          ..addOval(hole)
          ..fillType = PathFillType.evenOdd;

        canvas.drawPath(ringAround(inner / 2), fill);
        canvas.drawPath(
          ringAround((inner - 2 * d) / 2),
          peintureDe(accent, box),
        );
        canvas.drawCircle(centre, inner / 2, line);
      }

    case PieceType.chevalier:
      final hOff = inner * 0.20;
      final path = Path();
      for (var i = 0; i < 6; i++) {
        final p = _knightPoint(i, box, centre, hOff);
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      path.close();
      // L'HEXAGONE DU CHEVALIER EST LE SEUL CORPS DE PIÈCE À LA COULEUR DU
      // CAMP : les autres ont un corps blanc ou noir et n'en portent que le
      // signe. Il lui faut donc la feuille comme aux signes, sans quoi il
      // reste le seul aplat du plateau.
      canvas.drawPath(
        path,
        isDeepGrey ? (Paint()..color = bg) : peintureDe(accent, box),
      );
      canvas.drawPath(path, line);
      if (isDeepGrey) {
        // Centre hexagonal réduit, à la couleur du camp.
        final small = Path();
        for (var i = 0; i < 6; i++) {
          final p = _knightPoint(i, box, centre, hOff);
          final scaled = Offset(
            centre.dx + (p.dx - centre.dx) * 0.45,
            centre.dy + (p.dy - centre.dy) * 0.45,
          );
          i == 0
              ? small.moveTo(scaled.dx, scaled.dy)
              : small.lineTo(scaled.dx, scaled.dy);
        }
        small.close();
        canvas.drawPath(small, peintureDe(accent, box));
      }
  }
}

/// Les quatre directions de poussée d'une pièce, et l'écartement de ses
/// points. `null` pour celles qui ne poussent pas.
///
/// Écrit une fois : le rendu géométrique et le rendu à images s'en servent
/// tous les deux, et deux listes séparées auraient fini par diverger.
///
/// Les directions elles-mêmes viennent du MOTEUR, et ne sont pas recopiées
/// ici : une règle du jeu n'a qu'un seul endroit où s'écrire. Seul l'écart
/// des points — affaire de dessin — appartient à ce fichier.
({List<(int, int)> dirs, double offset})? pousseeDe(PieceType type) =>
    switch (type) {
      // Le Soldat pousse en diagonale, et porte ses points en X, resserrés.
      PieceType.soldat => (dirs: kSoldatPushDirs, offset: 0.30),
      // Le Garde pousse en orthogonal : ses points sont en croix, écartés.
      PieceType.garde => (dirs: kGardePushDirs, offset: 0.36),
      _ => null,
    };

/// Points marquant les directions de poussée, grossis et inversés quand la
/// direction est effectivement poussable.
void _paintDots(
  Canvas canvas,
  Offset centre,
  double inner,
  Color accent,
  Color bigColor,
  Set<(int, int)> bigDirs,
  List<(int, int)> dirs, {
  required double offset,
}) {
  final r = inner * 0.06;
  final off = inner * offset;
  for (final (dc, dr) in dirs) {
    // Les points sont à une place FIXE sur la pièce ; seule la direction
    // mise en évidence dépend de l'orientation du plateau, et l'appelant l'a
    // déjà transformée. C'est ce que fait Kivy.
    final isBig = bigDirs.contains((dc, dr));
    final radius = isBig ? r * 2 : r;
    canvas.drawCircle(
      // dr positif = vers l'avant en coordonnées de jeu, donc vers le HAUT à
      // l'écran : d'où le signe inversé sur dy.
      Offset(centre.dx + dc * off, centre.dy - dr * off),
      radius,
      isBig
          ? (Paint()..color = bigColor)
          : peintureDe(
              accent,
              Rect.fromCircle(center: centre, radius: inner / 2),
            ),
    );
  }
}

/// Dessine l'image d'une pièce dans sa case.
///
/// [cornerRadius] arrondit les coins : certaines images portent un filigrane
/// dans un angle, et l'arrondi le fait disparaître sans que cela se voie.
void _paintPieceImage(
  Canvas canvas,
  Rect rect,
  Image image, {
  required double cornerRadius,
  Color? outline,
  double outlineWidth = 2,
}) {
  final pad = rect.width * 0.04;
  final box = rect.deflate(pad);

  canvas.save();
  if (cornerRadius > 0) {
    final radius = Radius.circular(box.width * cornerRadius);
    canvas.clipRRect(RRect.fromRectAndRadius(box, radius));
  }
  canvas.drawImageRect(
    image,
    Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
    box,
    Paint()..filterQuality = FilterQuality.medium,
  );
  canvas.restore();

  if (outline != null) {
    final paint = Paint()
      ..color = outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = outlineWidth;
    if (cornerRadius > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(box, Radius.circular(box.width * cornerRadius)),
        paint,
      );
    } else {
      canvas.drawRect(box, paint);
    }
  }
}

/// Le seul CONTOUR d'une pièce, sans son corps.
///
/// Sert à la pièce CHOISIE : elle s'enfonce — on la peint dans une couche
/// atténuée —, mais son contour, lui, garde sa pleine opacité, pour que sa
/// forme reste franche sous la pâleur. Nino : « j'aimerais que le trait noir
/// qui fait le tour de la pièce (ou blanc quand il s'agit des blancs) ne soit
/// pas concerné par la transparence. »
///
/// Les mesures sont celles de [paintPiece], à la ligne près : un contour qui
/// ne tomberait pas exactement sur le bord dessiné se verrait comme un
/// doublon.
///
/// Une pièce à IMAGE a elle aussi sa silhouette, et c'est elle qu'on trace :
/// ces images sont des formes sur fond transparent — le décor du plateau
/// transparaît autour —, exactement comme les dessins des touches.
void paintPieceContour(
  Canvas canvas,
  Rect rect,
  Piece piece, {
  Color? outline,
  double outlineWidth = 2,
  LoadedThemeImages? images,
  String? theme,
}) {
  // UNE PIÈCE À IMAGE : ON TRACE LE TOUR DE SA FORME.
  //
  // Nino : « un trait noir qui fait parfaitement le tour des images comme on
  // a fait avec les symboles des touches ingame. » C'est la même recette : la
  // silhouette noire posée [kCopiesDuBord] fois en couronne, dont la réunion
  // est la forme élargie d'un disque — donc à distance constante du bord,
  // partout.
  //
  // On lui RETIRE ensuite la forme d'origine : sans cela, la réunion
  // couvrirait aussi l'intérieur, et la pièce atténuée disparaîtrait sous une
  // silhouette noire. Ce qui reste est l'anneau, et lui seul.
  //
  // Treize dessins d'image par pièce, donc — mais seulement pour les pièces
  // CHOISIES, une à cinq, jamais quarante.
  final themee = images?.pieceFor(piece);
  if (themee != null) {
    final box = rect.deflate(rect.width * 0.04);
    final source = Rect.fromLTWH(
      0,
      0,
      themee.width.toDouble(),
      themee.height.toDouble(),
    );
    final noir = Paint()
      ..filterQuality = FilterQuality.medium
      ..colorFilter = const ColorFilter.mode(
        Color(0xFF000000),
        BlendMode.srcIn,
      );
    final rayon = S(kTraitPicto);
    canvas.saveLayer(box.inflate(rayon * 2), Paint());
    for (var i = 0; i < kCopiesDuBord; i++) {
      final angle = 2 * math.pi * i / kCopiesDuBord;
      canvas.drawImageRect(
        themee,
        source,
        box.shift(Offset(rayon * math.cos(angle), rayon * math.sin(angle))),
        noir,
      );
    }
    canvas
      ..drawImageRect(
        themee,
        source,
        box,
        Paint()..blendMode = BlendMode.dstOut,
      )
      ..restore();
    return;
  }

  final pad = rect.width * 0.04;
  final inner = rect.width - 2 * pad;
  final box = Rect.fromLTWH(rect.left + pad, rect.top + pad, inner, inner);
  final centre = rect.center;
  final detail = piece.camp == Camp.blanc
      ? const Color(0xFFFFFFFF)
      : const Color(0xFF000000);
  final trait = Paint()
    ..color =
        outline ??
        (theme == 'deepgrey'
            ? detail
            : (piece.camp == Camp.blanc
                  ? FugaColors.whiteOutline
                  : FugaColors.blackOutline))
    ..style = PaintingStyle.stroke
    ..strokeWidth = outlineWidth;

  switch (piece.type) {
    case PieceType.soldat:
    case PieceType.garde:
      canvas.drawRect(box, trait);
    case PieceType.nurse:
    case PieceType.heritier:
      canvas.drawCircle(centre, inner / 2, trait);
    case PieceType.chevalier:
      final hOff = inner * 0.20;
      final path = Path();
      for (var i = 0; i < 6; i++) {
        final p = _knightPoint(i, box, centre, hOff);
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      path.close();
      canvas.drawPath(path, trait);
  }
}

/// Corps gris des pièces du thème deepgrey.
const Color kDeepGreyBody = Color(0xFF808080);

/// Corps des pièces noires du thème étoile : un bleu de nuit, assez clair
/// pour se détacher de son plateau presque noir.
const Color kBleuDEtoile = Color.fromRGBO(31, 46, 115, 1);

/// Les huit couleurs du thème « arc-en-ciel » — portage de `RAINBOW_PALETTE`.
const List<Color> kRainbowPalette = [
  Color.fromRGBO(242, 66, 54, 1), // rouge
  Color.fromRGBO(242, 140, 38, 1), // orange
  Color.fromRGBO(250, 217, 51, 1), // jaune
  Color.fromRGBO(102, 204, 77, 1), // vert
  Color.fromRGBO(51, 179, 179, 1), // turquoise
  Color.fromRGBO(64, 140, 242, 1), // bleu
  Color.fromRGBO(140, 102, 230, 1), // violet
  Color.fromRGBO(242, 115, 191, 1), // rose
];

/// Couleur d'accent du thème arc-en-ciel pour une fraction 0→1.
///
/// Le fond et les contours ne changent pas : les camps restent distinguables.
Color rainbowColor(double fraction) {
  final index = (fraction * (kRainbowPalette.length - 1)).round();
  return kRainbowPalette[index.clamp(0, kRainbowPalette.length - 1)];
}

/// Fraction arc-en-ciel d'une case, fixe selon sa position.
double rainbowFractionOf(int col, int row) =>
    ((col * 3 + row * 5) % kRainbowPalette.length) /
    (kRainbowPalette.length - 1);

/// Un sommet de l'hexagone du Chevalier.
Offset _knightPoint(int i, Rect box, Offset centre, double hOff) => switch (i) {
  0 => Offset(centre.dx, box.top),
  1 => Offset(box.right, centre.dy - hOff),
  2 => Offset(box.right, centre.dy + hOff),
  3 => Offset(centre.dx, box.bottom),
  4 => Offset(box.left, centre.dy + hOff),
  _ => Offset(box.left, centre.dy - hOff),
};

/// Les points de poussée ENCORE DISPONIBLES, posés sur l'image d'une pièce.
///
/// L'image porte déjà les quatre points de la pièce : on ne les redessine
/// pas. On ne marque que ceux qui restent jouables, à la même place et à la
/// même taille que sur le rendu géométrique — c'est la même information, elle
/// doit avoir la même allure.
///
/// Un lisere de la couleur opposée, en revanche, n'existe que sur ce
/// rendu-ci : un point blanc sur un dessin clair ne se verrait pas, et une
/// image de thème peut être n'importe quoi. Sur le rendu géométrique le corps
/// de la pièce est uni, et le contraste est acquis.
void _pointsDisponiblesSurImage(
  Canvas canvas,
  Rect rect,
  Piece piece,
  List<(int, int)> pushHighlightDirs, {
  required bool flipped,
}) {
  if (pushHighlightDirs.isEmpty) return;
  final poussee = pousseeDe(piece.type);
  if (poussee == null) return;

  final inner = rect.width - 2 * (rect.width * 0.04);
  final r = inner * 0.06 * 2;
  final off = inner * poussee.offset;
  // Le joueur Noir voit le plateau tourné : les deux axes s'inversent.
  final axis = flipped ? 1 : -1;
  final plein = Paint()
    ..color = piece.camp == Camp.blanc
        ? const Color(0xFF000000)
        : const Color(0xFFFFFFFF);
  final lisere = Paint()
    ..color = piece.camp == Camp.blanc
        ? const Color(0xFFFFFFFF)
        : const Color(0xFF000000)
    ..style = PaintingStyle.stroke
    ..strokeWidth = r * 0.3;

  for (final (dc, dr) in pushHighlightDirs) {
    // dr positif = vers l'avant en coordonnées de jeu, donc vers le HAUT à
    // l'écran : d'où le signe inversé sur dy.
    final ou = Offset(
      rect.center.dx + dc * axis * off,
      rect.center.dy - dr * axis * off,
    );
    canvas.drawCircle(ou, r, plein);
    canvas.drawCircle(ou, r, lisere);
  }
}
