/// L'or et l'argent d'Impérial et de Royal.
///
/// Nino : « dans l'idée c'était censé être or et argent », puis, devant un
/// dégradé calculé : « c'est moche en fait avec cet effet d'ombre à la
/// noix », et enfin, deux photographies de feuille en main : « ça serait
/// possible que les choses se découpent là-dedans ? »
///
/// Ce qui se vérifie ici : que la matière se pose là où il faut, qu'elle ne
/// se pose nulle part ailleurs, qu'elle n'abîme rien au passage — et que le
/// jeu s'affiche normalement tant qu'elle n'est pas décodée.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lafuga/theme/themes.dart';
import 'package:lafuga/ui/metal.dart';
import 'package:lafuga/ui/widgets/fuga_button.dart';
import 'package:lafuga/ui/widgets/picto_touche.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Reconnaître un métal', () {
    test('les quatre couleurs des deux thèmes en sont', () {
      for (final palette in [kThemes['imperial']!, kThemes['royal']!]) {
        expect(estMetal(palette.clair), isTrue, reason: 'couleur 1');
        expect(estMetal(palette.fonce), isTrue, reason: 'couleur 2');
        expect(estMetal(palette.clairDim), isTrue, reason: 'couleur 1 éteinte');
        expect(estMetal(palette.fonceDim), isTrue, reason: 'couleur 2 éteinte');
      }
    });

    test('et aucune autre couleur du jeu', () {
      // LE MÉTAL SUIT LA COULEUR, ET NON LE THÈME : c'est ce qui le fait
      // marcher dans un thème composé à la main. Encore faut-il qu'aucun
      // autre thème ne porte ces valeurs, sans quoi il se mettrait à briller
      // là où personne ne l'a demandé.
      final coupables = <String>[];
      kThemes.forEach((nom, p) {
        if (nom == 'imperial' || nom == 'royal') return;
        for (final (quoi, c) in [
          ('couleur 1', p.clair),
          ('couleur 2', p.fonce),
          ('couleur 1 éteinte', p.clairDim),
          ('couleur 2 éteinte', p.fonceDim),
          ('plateau', p.board),
          ('menu', p.menu),
          ('grille', p.grid),
        ]) {
          if (estMetal(c)) coupables.add('$nom / $quoi');
        }
      });
      expect(coupables, isEmpty);
    });

    test('le gris des touches n’en est pas un', () {
      expect(estMetal(kGrisTouche), isFalse);
      expect(estMetal(kFugaGrey), isFalse);
      expect(estMetal(const Color(0xFFFFFFFF)), isFalse);
    });

    test('la transparence ne change pas la matière', () {
      // Une touche éteinte, c'est la même couleur avec moins d'opacité
      // (`fondEteint`). Comparée telle quelle, une touche d'or éteinte
      // repassait en aplat — seule de son espèce sur tout l'écran.
      expect(estMetal(kOr.withValues(alpha: 0.4)), isTrue);
      expect(estMetal(kArgentEteint.withValues(alpha: 0.4)), isTrue);
      expect(estMetal(kGrisTouche.withValues(alpha: 0.4)), isFalse);
    });

    test('chaque métal sait de quelle feuille il vient', () {
      expect(feuilleDe(kOr), contains('feuille_or'));
      expect(feuilleDe(kOrEteint), contains('feuille_or'));
      expect(feuilleDe(kArgent), contains('feuille_argent'));
      expect(feuilleDe(kArgentEteint), contains('feuille_argent'));
      expect(feuilleDe(kGrisTouche), isNull);
      expect(feuilleDe(kOr.withValues(alpha: 0.4)), contains('feuille_or'));
    });
  });

  group('Tant que les feuilles ne sont pas décodées', () {
    setUp(() {
      oublieLesMotifs();
      oublieLesFeuilles();
    });

    test('tout se peint à plat, comme avant', () {
      const zone = Rect.fromLTWH(0, 0, 40, 40);
      final p = peintureDe(kOr, zone);
      expect(p.shader, isNull);
      expect(p.color.toARGB32(), kOr.toARGB32());
    });

    test('et un fond garde sa couleur', () {
      final fond = fondDe(kArgent);
      expect(fond.image, isNull);
      expect(fond.color?.toARGB32(), kArgent.toARGB32());
    });

    testWidgets('un dessin passe sans masque', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: EnMetal(couleur: kOr, child: SizedBox(width: 10, height: 10)),
        ),
      );
      expect(find.byType(ShaderMask), findsNothing);
    });
  });

  group('Une fois les feuilles décodées', () {
    setUpAll(() async {
      oublieLesMotifs();
      oublieLesFeuilles();
      await chargeLesFeuilles();
    });

    test('les deux sont prêtes', () => expect(feuillesPretes, isTrue));

    test('la peinture porte le motif, non la couleur', () {
      const zone = Rect.fromLTWH(0, 0, 40, 40);
      expect(peintureDe(kOr, zone).shader, isNotNull);
      expect(peintureDe(kGrisTouche, zone).shader, isNull);
    });

    test('un métal éteint est la même feuille, dans l’ombre', () {
      const zone = Rect.fromLTWH(0, 0, 40, 40);
      expect(peintureDe(kOrEteint, zone).colorFilter, isNotNull);
      expect(peintureDe(kOr, zone).colorFilter, isNull);
    });

    test('le même motif n’est fabriqué qu’une fois', () {
      // LA FLUIDITÉ PASSE AVANT LE DÉCOR : quarante pièces à soixante images
      // par seconde, ce seraient des milliers de motifs fabriqués par seconde
      // pour peindre exactement la même chose.
      const zone = Rect.fromLTWH(0, 0, 60, 60);
      expect(identical(motifDe(kOr, zone), motifDe(kOr, zone)), isTrue);
      expect(identical(motifDe(kOr, zone), motifDe(kArgent, zone)), isFalse);
      // Une autre taille, un autre motif : la feuille est mise à la forme.
      expect(
        identical(
          motifDe(kOr, zone),
          motifDe(kOr, const Rect.fromLTWH(0, 0, 61, 60)),
        ),
        isFalse,
      );
      expect(motifDe(kOrEteint, zone), isNotNull);
    });

    test('une zone vide ne peint rien de spécial', () {
      expect(peintureDe(kOr, Rect.zero).shader, isNull);
    });

    test('une touche éteinte garde la feuille, en plus transparent', () {
      final fond = fondDe(kOr.withValues(alpha: 0.4));
      expect(fond.image, isNotNull);
      expect(fond.image!.opacity, closeTo(0.4, 0.01));
    });

    test('la forme et la bordure traversent', () {
      final rond = fondDe(
        kArgent,
        forme: BoxShape.circle,
        bordure: Border.all(color: const Color(0xFFFFFFFF)),
      );
      expect(rond.shape, BoxShape.circle);
      expect(rond.border, isNotNull);
      expect(rond.image, isNotNull);
      // Et sans métal, la couleur plate les garde aussi.
      final plat = fondDe(kGrisTouche, forme: BoxShape.circle);
      expect(plat.shape, BoxShape.circle);
      expect(plat.color?.toARGB32(), kGrisTouche.toARGB32());
    });

    test('un fond de métal porte la feuille, sans couleur plate', () {
      final fond = fondDe(kOr);
      expect(fond.image, isNotNull);
      expect(
        fond.color,
        isNull,
        reason: 'une décoration ne peut porter les deux',
      );
      expect(fondDe(kGrisTouche).image, isNull);
    });

    testWidgets('une touche d’or est habillée de la feuille', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FugaButton(text: 'Jouer', color: kOr, onPressed: () {}),
          ),
        ),
      );
      final habits = tester
          .widgetList<Ink>(find.byType(Ink))
          .map((i) => i.decoration)
          .whereType<BoxDecoration>()
          .where((d) => d.image != null);
      expect(habits, isNotEmpty);
    });

    testWidgets('une touche grise reste plate', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FugaButton(
              text: 'Fermer',
              color: kGrisTouche,
              onPressed: () {},
            ),
          ),
        ),
      );
      final material = tester.widget<Material>(find.byType(Material).at(1));
      expect(material.color?.toARGB32(), kGrisTouche.toARGB32());
    });

    testWidgets('un mot d’or n’existe qu’une fois à l’écran', (tester) async {
      // On a d'abord superposé deux textes — le contour, puis le mot masqué.
      // Tout ce qui cherche un texte en trouvait alors deux, et une touche
      // devenait impossible à désigner.
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MotTouche(
              texte: '+',
              couleur: kOr,
              style: TextStyle(fontSize: 20),
            ),
          ),
        ),
      );
      expect(find.text('+'), findsOneWidget);
    });

    testWidgets('et garde son contour noir', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MotTouche(
              texte: 'Or',
              couleur: kOr,
              style: TextStyle(fontSize: 20),
            ),
          ),
        ),
      );
      final style = tester.widget<Text>(find.text('Or')).style!;
      expect(style.shadows, isNotEmpty, reason: 'le trait noir est là');
      expect(
        style.foreground?.shader,
        isNotNull,
        reason: "l'encre est la feuille",
      );
      expect(
        style.color,
        isNull,
        reason: 'une encre ne peut être couleur ET peinture',
      );
    });

    testWidgets('un mot ordinaire garde sa couleur', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MotTouche(
              texte: 'Gris',
              couleur: kGrisTouche,
              style: TextStyle(fontSize: 20),
            ),
          ),
        ),
      );
      final style = tester.widget<Text>(find.text('Gris')).style!;
      expect(style.color?.toARGB32(), kGrisTouche.toARGB32());
      expect(style.foreground, isNull);
      expect(style.shadows, isNotEmpty);
    });
  });
}
