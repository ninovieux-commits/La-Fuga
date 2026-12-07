/// L'or et l'argent d'Impérial et de Royal.
///
/// Nino : « les couleurs système des thèmes royal et impérial sont jaune et
/// gris. Dans l'idée c'était censé être or et argent. » Puis : « toutes les
/// couleurs grises et jaunes des thèmes royal et impérial doivent passer en
/// argent et or. »
///
/// Un aplat ne peut pas faire un métal — c'est le reflet qui le fait. Ce qui
/// se vérifie ici : que le reflet se pose là où il faut, qu'il ne se pose
/// nulle part ailleurs, et qu'il n'abîme rien au passage.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lafuga/theme/themes.dart';
import 'package:lafuga/ui/metal.dart';
import 'package:lafuga/ui/widgets/fuga_button.dart';
import 'package:lafuga/ui/widgets/picto_touche.dart';

void main() {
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
  });

  group('Le reflet', () {
    test('va du clair au sombre, et remonte au ras du bord', () {
      final d = metal(kOr);
      double clarte(Color c) => c.computeLuminance();
      expect(
        clarte(d.colors.first),
        greaterThan(clarte(kOr)),
        reason: 'le haut est un reflet',
      );
      expect(
        clarte(d.colors[3]),
        lessThan(clarte(kOr)),
        reason: 'le bas est une ombre',
      );
      expect(
        clarte(d.colors.last),
        greaterThan(clarte(d.colors[3])),
        reason: "le bord remonte : c'est lui qui donne l'épaisseur",
      );
      expect(d.begin, Alignment.topCenter);
      expect(d.end, Alignment.bottomCenter);
    });

    test('un fond ordinaire reste un aplat', () {
      final fond = fondDe(kGrisTouche);
      expect(fond.gradient, isNull);
      expect(fond.color?.toARGB32(), kGrisTouche.toARGB32());
    });

    test('un fond de métal est un dégradé, sans couleur plate', () {
      final fond = fondDe(kArgent);
      expect(fond.gradient, isNotNull);
      expect(
        fond.color,
        isNull,
        reason: 'une décoration ne peut porter les deux',
      );
    });

    test('une peinture de métal porte un shader, pas une couleur', () {
      const zone = Rect.fromLTWH(0, 0, 40, 40);
      expect(peintureDe(kOr, zone).shader, isNotNull);
      expect(peintureDe(kGrisTouche, zone).shader, isNull);
      // Comparée sur ses octets : une couleur relue d'une peinture ne vaut
      // pas celle qu'on y a posée, Flutter la reconstruisant en flottants.
      expect(
        peintureDe(kGrisTouche, zone).color.toARGB32(),
        kGrisTouche.toARGB32(),
      );
    });

    test('le même reflet n’est fabriqué qu’une fois', () {
      // LA FLUIDITÉ PASSE AVANT LE DÉCOR : quarante pièces à soixante images
      // par seconde, ce sont deux mille quatre cents dégradés par seconde
      // refaits pour redessiner la même chose.
      const zone = Rect.fromLTWH(0, 0, 40, 40);
      final premier = peintureDe(kOr, zone).shader;
      final second = peintureDe(kOr, zone).shader;
      expect(identical(premier, second), isTrue);

      // Une autre zone, ou une autre couleur, en demande bien un autre.
      expect(
        identical(
          premier,
          peintureDe(kOr, const Rect.fromLTWH(0, 0, 41, 40)).shader,
        ),
        isFalse,
      );
      expect(identical(premier, peintureDe(kArgent, zone).shader), isFalse);
    });

    test('une zone vide ne fabrique pas de shader', () {
      // `createShader` sur un rectangle plat lève : mieux vaut un aplat
      // qu'une exception au milieu d'un dessin.
      expect(peintureDe(kOr, Rect.zero).shader, isNull);
    });
  });

  group('Les touches', () {
    testWidgets('une touche d’or porte le dégradé', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FugaButton(text: 'Jouer', color: kOr, onPressed: () {}),
          ),
        ),
      );
      final fonds = tester
          .widgetList<Ink>(find.byType(Ink))
          .where((i) => i.decoration is BoxDecoration)
          .map((i) => i.decoration! as BoxDecoration)
          .where((d) => d.gradient != null);
      expect(fonds, isNotEmpty, reason: 'le fond est un métal');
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
      final material = tester.widget<Material>(
        find.byType(Material).at(1), // le premier est celui du Scaffold
      );
      expect(material.color?.toARGB32(), kGrisTouche.toARGB32());
    });
  });

  group('Un mot d’or', () {
    testWidgets('n’existe qu’une fois à l’écran', (tester) async {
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

    testWidgets('garde son contour noir', (tester) async {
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
        reason: "l'encre même est le dégradé",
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
