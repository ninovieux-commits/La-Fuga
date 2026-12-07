/// L'or et l'argent d'Impérial et de Royal.
///
/// Nino : « dans l'idée c'était censé être or et argent », puis, devant un
/// dégradé calculé : « c'est moche en fait avec cet effet d'ombre à la
/// noix ». Il avait raison — une rampe clair-en-haut sombre-en-bas se lit
/// comme une salissure, pas comme un volume.
///
/// Ce qui fait l'or, c'est le GRAIN : des milliers de micro-reflets qui ne
/// suivent aucune règle. Aucun dégradé ne l'invente. On part donc de deux
/// photographies de feuille, et les formes y sont découpées.
///
/// ## Une seule feuille, tendue derrière l'écran
///
/// Le motif n'est pas recalé sur chaque forme : il est ancré sur le repère
/// du dessin. Deux pièces voisines montrent donc deux morceaux VOISINS de la
/// même feuille, et le reflet se poursuit de l'une à l'autre. C'est ce qui
/// distingue une matière d'une texture collée : quarante pièces portant
/// chacune le même petit carré d'or, l'œil le voit tout de suite.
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

/// Ce que la feuille couvre, en pixels logiques.
///
/// Les photographies font 640 px de côté. Les étaler sur 420 donne un grain
/// serré : une pièce de 60 px y prend un septième de feuille, assez pour
/// porter plusieurs reflets, pas assez pour qu'on reconnaisse le motif d'une
/// pièce à l'autre.
const double kEtendueDeLaFeuille = 420;

/// Ce qui reste d'un métal ÉTEINT : la même feuille, dans l'ombre.
///
/// Les deux couleurs atténuées sont sensiblement plus sombres que les vives.
/// Plutôt que deux photographies de plus, on multiplie celle-ci par un gris.
const Color _ombreDesEteints = Color.fromRGBO(105, 105, 105, 1);

/// Cette couleur est-elle un métal ?
///
/// Comparée sur la valeur, et non dans un ensemble constant : `Color`
/// redéfinit `==`, ce que Dart refuse dans un `const Set`.
bool estMetal(Color couleur) =>
    couleur == kOr ||
    couleur == kArgent ||
    couleur == kOrEteint ||
    couleur == kArgentEteint;

bool _estEteint(Color couleur) =>
    couleur == kOrEteint || couleur == kArgentEteint;

/// Le fichier de la feuille, ou `null` si ce n'est pas un métal.
String? feuilleDe(Color couleur) {
  if (couleur == kOr || couleur == kOrEteint) {
    return 'assets/images/feuille_or.webp';
  }
  if (couleur == kArgent || couleur == kArgentEteint) {
    return 'assets/images/feuille_argent.webp';
  }
  return null;
}

ui.Image? _or;
ui.Image? _argent;

ui.Image? _imageDe(Color couleur) {
  if (couleur == kOr || couleur == kOrEteint) return _or;
  if (couleur == kArgent || couleur == kArgentEteint) return _argent;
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
final Map<Color, ui.ImageShader> _motifs = {};

ui.ImageShader? motifDe(Color couleur) {
  final image = _imageDe(couleur);
  if (image == null) return null;
  final deja = _motifs[couleur];
  if (deja != null) return deja;
  final k = kEtendueDeLaFeuille / image.width;
  return _motifs[couleur] = ui.ImageShader(
    image,
    TileMode.mirror, // En miroir : une photo n'est pas raccordable, et une
    TileMode.mirror, // reprise en miroir ne laisse aucune couture visible.
    (Matrix4.identity()..scaleByDouble(k, k, 1, 1)).storage,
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
  final motif = zone.isEmpty ? null : motifDe(couleur);
  if (motif == null) {
    p.color = couleur;
    return p;
  }
  p.shader = motif;
  if (_estEteint(couleur)) {
    p.colorFilter = const ColorFilter.mode(
      _ombreDesEteints,
      BlendMode.modulate,
    );
  }
  return p;
}

/// Le fond d'un bandeau ou d'une bande : un aplat, ou la feuille.
///
/// Rendu en décoration plutôt qu'en couleur parce qu'un `Container`
/// n'accepte pas les deux à la fois.
BoxDecoration fondDe(Color couleur, {BorderRadius? rayon}) {
  final asset = estMetal(couleur) && feuillesPretes ? feuilleDe(couleur) : null;
  return BoxDecoration(
    color: asset == null ? couleur : null,
    borderRadius: rayon,
    image: asset == null
        ? null
        : DecorationImage(
            image: AssetImage(asset),
            fit: BoxFit.cover,
            colorFilter: _estEteint(couleur)
                ? const ColorFilter.mode(_ombreDesEteints, BlendMode.modulate)
                : null,
          ),
  );
}

/// Découpe [child] dans la feuille de [couleur], ou le laisse tel quel.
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
    final motif = motifDe(couleur);
    if (motif == null) return child;
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (_) => motif,
      child: child,
    );
  }
}
