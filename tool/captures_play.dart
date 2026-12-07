/// Les captures d'écran de la fiche Play Store, aux trois formats exigés.
///
/// Google en demande au moins deux par format d'écran : téléphone, tablette
/// 7 pouces, tablette 10 pouces. Ce ne sont pas des maquettes — c'est la
/// vraie application, dessinée aux vraies dimensions, avec ses vraies
/// polices et ses vraies images.
///
/// Ce fichier ne sert qu'à dessiner : il ne fait pas partie de
/// l'application.
///
///     flutter test tool/captures_play.dart
///
/// écrit les PNG dans `docs/play/captures/`.
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:lafuga/engine/board.dart';
import 'package:lafuga/engine/move_generator.dart';
import 'package:lafuga/game/move_controller.dart';
import 'package:lafuga/game/sound_player.dart';
import 'package:lafuga/i18n/translations.dart';
import 'package:lafuga/net/api_client.dart';
import 'package:lafuga/net/online_client.dart';
import 'package:lafuga/net/online_service.dart';
import 'package:lafuga/state/settings.dart';
import 'package:lafuga/theme/theme_assets.dart';
import 'package:lafuga/ui/scale.dart';
import 'package:lafuga/ui/screens/menu_screen.dart';
import 'package:lafuga/ui/screens/replay_screen.dart';
import 'package:lafuga/ui/widgets/move_strip.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/support/fake_realtime.dart';

/// Les trois formats, en unités logiques. Dessinés au double, ils donnent
/// 1080×1920, 1200×1920 et 1600×2560 — tous dans les clous de Google, et
/// tous d'un rapport entre 1:2 et 2:1, qu'il exige aussi.
const List<({String nom, Size taille})> _formats = [
  (nom: 'telephone', taille: Size(540, 960)),
  (nom: 'tablette7', taille: Size(600, 960)),
  (nom: 'tablette10', taille: Size(800, 1280)),
];

final GlobalKey _cadre = GlobalKey();

/// Un lecteur de sons MUET : le vrai ouvre un canal de plateforme qui
/// n'existe pas dans un test, et l'erreur tombe au milieu du dessin.
final class SansSon implements SoundPlayer {
  @override
  Future<void> init() async {}

  @override
  Future<void> dispose() async {}

  @override
  void noSuchMethod(Invocation invocation) {}
}

/// Un compte ouvert, sans serveur derrière.
///
/// Sans lui, la touche « Jouer en ligne » annonce « mélo ???? » — vrai pour
/// qui n'a pas encore de compte, mais ce n'est pas ce qu'on veut montrer sur
/// une fiche de magasin.
final class _CompteOuvert extends OnlineClient {
  _CompteOuvert() : super();

  @override
  OnlineSession? get session => const OnlineSession(
    token: 'apercu',
    pseudo: 'nino',
    melo: 1612,
    meloRandom: 1544,
  );

  @override
  bool get isLoggedIn => true;

  // `pseudo` et `token` lisent le champ privé, pas le getter redéfini
  // au-dessus : sans ces deux-là, la touche du compte affiche « ? ».
  @override
  String? get pseudo => session!.pseudo;

  @override
  String? get token => session!.token;

  // Les deux routes que le menu appelle en s'ouvrant. Sans elles, il part
  // sur le réseau — qui ne répond pas ici — et laisse derrière lui une
  // minuterie que le test refuse. Avec elles, la grille des parties par
  // correspondance montre quelque chose, ce qui vaut mieux sur une fiche
  // qu'un écran vide.
  @override
  Future<ApiResult> corrList() async => const ApiResult.ok({
    'games': [
      {
        'id': 'a1',
        'statut': 'en_cours',
        'ma_couleur': 'Blanc',
        'adversaire': 'mesange',
        'adversaire_melo': 1588,
        'mon_score': 1,
        'score_adverse': 0,
        'objectif': '3',
        'turn': 'Blanc',
        'my_turn': true,
        'moves_text': '1.Fa2-Fa3/Fa7-Fa6 2.Mi1-Mi2>Fa4',
        'updated_at': '2026-12-07 11:02',
      },
      {
        'id': 'a2',
        'statut': 'en_cours',
        'ma_couleur': 'Noir',
        'adversaire': 'celia',
        'adversaire_melo': 1472,
        'mon_score': 0,
        'score_adverse': 1,
        'objectif': 'partie',
        'turn': 'Blanc',
        'my_turn': false,
        'moves_text': '1.Sol1-Sol2/La8-La7',
        'chat_non_lus': 2,
        'updated_at': '2026-12-07 09:41',
      },
      {
        'id': 'a3',
        'statut': 'defi',
        'ma_couleur': 'Blanc',
        'adversaire': 'tristan',
        'adversaire_melo': 1655,
        'objectif': '3',
        'is_defieur': false,
        'updated_at': '2026-12-06 22:18',
      },
    ],
  });

  @override
  Future<ApiResult> listConversations() async =>
      const ApiResult.ok({'conversations': []});
}

/// Une partie jouée ici même, en préférant les coups qui mangent : sans
/// prises, les deux bandeaux sont vides et la capture ne montre rien de ce
/// qui fait le jeu.
String _unePartieAnimee({int demiCoups = 26}) {
  final jeu = MoveController(board: Board.initial());
  final hasard = math.Random(7);
  for (var i = 0; i < demiCoups && !jeu.gameOver; i++) {
    final coups = generateMoves(jeu.board, jeu.turn);
    final jouables = [
      for (final m in coups)
        if (!m.fugue && m.fugueBy == null) m,
    ];
    if (jouables.isEmpty) break;
    final mangeurs = [
      for (final m in jouables)
        if (m.ejected > 0) m,
    ];
    final choix = mangeurs.isNotEmpty
        ? mangeurs[hasard.nextInt(mangeurs.length)]
        : jouables[hasard.nextInt(jouables.length)];
    jeu.applyGeneratedMove(choix);
  }
  final lignes = <String>[];
  for (var i = 0; i < jeu.history.length; i += 2) {
    final noir = i + 1 < jeu.history.length ? '/${jeu.history[i + 1]}' : '';
    lignes.add('${i ~/ 2 + 1}.${jeu.history[i]}$noir');
  }
  return '[Date "2026-12-07"]\n'
      '[Joueur1 "nino"]\n'
      '[Joueur2 "mesange"]\n'
      '[Blanc "nino"]\n'
      '[Cadence "15"]\n\n'
      '${lignes.join('\n')}';
}

/// Les polices de l'APPLICATION : sans elles, chaque lettre sort en carré.
Future<void> _chargeLesPolices(WidgetTester tester) =>
    tester.runAsync(() async {
      for (final (famille, chemin) in [
        ('NotoSansCJK', 'assets/fonts/NotoSansCJKsc-Regular.otf'),
        (
          'Roboto',
          '/opt/flutter/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
        ),
      ]) {
        final police = FontLoader(famille)
          ..addFont(
            File(chemin).readAsBytes().then((o) => ByteData.view(o.buffer)),
          );
        await police.load();
      }
    });

/// Les images ne sont pas chargées dans un test : sans ce passage, les
/// pictos des touches et le fond sortent vides.
Future<void> _chargeLesImages(WidgetTester tester) async {
  final images = find.byType(Image).evaluate().toList();
  await tester.runAsync(() async {
    for (final e in images) {
      await precacheImage((e.widget as Image).image, e);
    }
    final contexte = tester.element(find.byType(MaterialApp));
    final fond = imagesFor(Settings.instance.themeAxes.general)?.background;
    for (final asset in [
      if (fond != null) fond,
      'assets/images/chat.webp',
      'assets/images/podium.webp',
      'assets/images/deepgrey_silhouette.webp',
      'assets/images/plus.webp',
      'assets/images/titre.webp',
    ]) {
      await precacheImage(AssetImage(asset), contexte);
    }
  });
  await tester.pumpAndSettle();
}

Future<void> _ecrit(WidgetTester tester, String chemin) async {
  final limite =
      _cadre.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await tester.runAsync(() => limite.toImage(pixelRatio: 2));
  final octets = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.png),
  );
  Directory('docs/play/captures').createSync(recursive: true);
  File(chemin).writeAsBytesSync(Uint8List.view(octets!.buffer));
  // ignore: avoid_print
  print('écrit : $chemin  (${image!.width}×${image.height})');
}

Future<void> _prepare(WidgetTester tester, Size taille) async {
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({
    'lang_chosen': true,
    'tuto_seen': true,
    'theme': 'original',
    'immersion': false,
  });
  await Settings.load();
  await Translations.load('fr');
  resetScale();
  setScaleSize(taille);
  tester.view.physicalSize = taille;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(resetScale);
  await _chargeLesPolices(tester);
}

Future<void> main() async {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (nom: nom, taille: taille) in _formats) {
    testWidgets('capture : le menu, $nom', (tester) async {
      await _prepare(tester, taille);
      await tester.pumpWidget(
        RepaintBoundary(
          key: _cadre,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(fontFamily: 'NotoSansCJK'),
            home: MenuScreen(
              // Une connexion EN CARTON : la vraie ouvre un socket et laisse
              // derrière elle des minuteries de reconnexion sans fin.
              online: OnlineService(
                client: _CompteOuvert(),
                socketFactory: (_) => FakeRealtime(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _chargeLesImages(tester);
      await _ecrit(tester, 'docs/play/captures/${nom}_1_menu.png');
      // On démonte l'écran : son `dispose` arrête la minuterie des parties
      // par correspondance, que le test refuse de laisser courir.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('capture : le plateau, $nom', (tester) async {
      await _prepare(tester, taille);
      await tester.pumpWidget(
        RepaintBoundary(
          key: _cadre,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(fontFamily: 'NotoSansCJK'),
            home: ReplayScreen(nmc: _unePartieAnimee(), sounds: SansSon()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _chargeLesImages(tester);

      // On entre en lecture, puis on va au bout : c'est là que les deux
      // bandeaux ont des pièces mangées à montrer.
      await tester.tap(find.text('+'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lire la partie'));
      await tester.pumpAndSettle();
      final coups = tester.widget<MoveStrip>(find.byType(MoveStrip));
      coups.onSelect(coups.moves.length - 1);
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      await _ecrit(tester, 'docs/play/captures/${nom}_2_plateau.png');

      // ET LE MÊME EN GRAND, comme après un écartement de deux doigts :
      // le plateau seul, du bord au bord.
      await Settings.instance.setImmersion(true);
      await tester.pumpAndSettle();
      await _ecrit(tester, 'docs/play/captures/${nom}_3_immersion.png');
    });
  }
}
