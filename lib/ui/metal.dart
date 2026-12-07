/// L'or et l'argent d'Impérial et de Royal.
///
/// Nino : « les couleurs système des thèmes royal et impérial sont jaune et
/// gris. Dans l'idée c'était censé être or et argent. »
///
/// ## Pourquoi un aplat ne suffit pas
///
/// On a essayé la teinte seule — un or plus profond, un argent plus froid.
/// Côte à côte avec l'ancien, la différence est mince, et pour une raison
/// qui n'a rien à voir avec le choix de la couleur : **ce qui fait un métal,
/// c'est le reflet, pas la teinte**. Une surface d'or rend la lumière
/// inégalement — clair en haut, sombre en bas, et une remontée au ras du
/// bord qui donne l'épaisseur. Posée à plat, la plus juste des teintes d'or
/// reste un jaune.
///
/// ## Le métal suit la COULEUR, et non le thème
///
/// Les quatre valeurs ci-dessous n'existent nulle part ailleurs dans
/// `kThemes` : les reconnaître suffit à savoir qu'on peint un métal. C'est
/// plus solide que de demander « quel thème est actif », parce que les
/// thèmes se composent — on prend la couleur 1 de Royal, le plateau de
/// Volcan, les pièces d'Original. Un thème composé à la main qui pioche
/// l'or de Royal aura de l'or, sans que personne ait eu à le prévoir.
library;

import 'package:flutter/widgets.dart';

/// Couleur 1 d'Impérial et de Royal.
const Color kOr = Color.fromRGBO(217, 178, 76, 1);

/// Couleur 2 des deux mêmes.
const Color kArgent = Color.fromRGBO(191, 191, 204, 1);

/// Leurs versions atténuées — un métal éteint reste un métal.
const Color kOrEteint = Color.fromRGBO(107, 89, 38, 1);
const Color kArgentEteint = Color.fromRGBO(94, 94, 102, 1);

/// Cette couleur est-elle un métal ?
///
/// Comparée sur la valeur, et non dans un ensemble constant : `Color`
/// redéfinit `==`, ce que Dart refuse dans un `const Set`.
bool estMetal(Color couleur) =>
    couleur == kOr ||
    couleur == kArgent ||
    couleur == kOrEteint ||
    couleur == kArgentEteint;

Color _eclaire(Color c, double t) => Color.lerp(c, const Color(0xFFFFFFFF), t)!;
Color _assombrit(Color c, double t) =>
    Color.lerp(c, const Color(0xFF000000), t)!;

/// Le dégradé qui fait le métal.
///
/// Quatre temps : un reflet franc en haut, le ton juste sous le milieu, une
/// ombre basse, et une remontée au ras du bord inférieur. C'est cette
/// dernière qui donne l'épaisseur — sans elle, la surface a l'air peinte
/// plutôt que taillée.
LinearGradient metal(Color base) => LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [
    _eclaire(base, 0.55),
    _eclaire(base, 0.18),
    base,
    _assombrit(base, 0.28),
    _assombrit(base, 0.10),
  ],
  stops: const [0.0, 0.30, 0.48, 0.80, 1.0],
);

/// Les reflets déjà fabriqués.
///
/// LA FLUIDITÉ PASSE AVANT LE DÉCOR. Un dégradé se recalcule à chaque image :
/// quarante pièces sur un plateau, soixante images par seconde, et ce sont
/// deux mille quatre cents reflets fabriqués par seconde pour redessiner
/// exactement la même chose. La couleur et la zone suffisent à les
/// reconnaître, et une zone ne bouge que lorsque l'écran change de taille.
final Map<(Color, Rect), Shader> _reflets = {};

/// Au-delà, on vide : une poignée de pièces, quelques bandeaux, et de quoi
/// encaisser une rotation d'écran sans garder la mémoire d'avant.
const int _refletsMax = 128;

Shader _refletDe(Color couleur, Rect zone) {
  final cle = (couleur, zone);
  final deja = _reflets[cle];
  if (deja != null) return deja;
  if (_reflets.length >= _refletsMax) _reflets.clear();
  return _reflets[cle] = metal(couleur).createShader(zone);
}

/// Une peinture pour [couleur] sur [zone] : le dégradé si c'est un métal,
/// l'aplat sinon.
///
/// C'est la forme qui sert aux dessins sur toile — pièces, rosace —, là où
/// il n'y a pas de widget à envelopper.
Paint peintureDe(Color couleur, Rect zone) {
  final p = Paint();
  if (estMetal(couleur) && !zone.isEmpty) {
    p.shader = _refletDe(couleur, zone);
  } else {
    p.color = couleur;
  }
  return p;
}

/// Le fond d'un bandeau ou d'une bande : un aplat, ou le métal.
///
/// Rendu en décoration plutôt qu'en couleur parce qu'un `Container`
/// n'accepte pas les deux à la fois — et qu'un appelant qui choisirait
/// l'une ou l'autre selon le cas écrirait la condition une fois de plus.
BoxDecoration fondDe(Color couleur, {BorderRadius? rayon}) => BoxDecoration(
  color: estMetal(couleur) ? null : couleur,
  gradient: estMetal(couleur) ? metal(couleur) : null,
  borderRadius: rayon,
);

/// Habille [child] du métal de [couleur], ou le laisse tel quel.
///
/// Le dessin est déjà peint de la couleur pleine : le masque ne fait que
/// remplacer ce qui est opaque par le dégradé, ce qui épargne de redessiner
/// quoi que ce soit — et laisse intacts les contours noirs, posés derrière.
class EnMetal extends StatelessWidget {
  const EnMetal({super.key, required this.couleur, required this.child});

  final Color couleur;
  final Widget child;

  @override
  Widget build(BuildContext context) => estMetal(couleur)
      ? ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: metal(couleur).createShader,
          child: child,
        )
      : child;
}
