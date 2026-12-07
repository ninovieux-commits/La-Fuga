/// Aperçu des couleurs d'Impérial et de Royal : or et argent.
///
/// Nino : « les couleurs système des thèmes royal et impérial sont jaune et
/// gris. Dans l'idée c'était censé être or et argent. »
///
/// Ce fichier ne sert qu'à dessiner : il ne fait pas partie de
/// l'application. Il dessine le menu TEL QUE LE THÈME EST au moment où on le
/// lance — c'est le script `tool/apercu_or_argent.sh` qui change les
/// couleurs entre deux rendus, puis remet le fichier d'origine.
///
///     APERCU_NOM=actuel flutter test tool/apercu_or_argent.dart
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lafuga/engine/board.dart';
import 'package:lafuga/engine/move_generator.dart';
import 'package:lafuga/game/move_controller.dart';
import 'package:lafuga/game/sound_player.dart';
import 'package:lafuga/i18n/translations.dart';
import 'package:lafuga/game/enveloppe.dart';
import 'package:lafuga/net/api_client.dart';
import 'package:lafuga/net/online_client.dart';
import 'package:lafuga/net/online_service.dart';
import 'package:lafuga/state/settings.dart';
import 'package:lafuga/theme/theme_assets.dart';
import 'package:lafuga/ui/metal.dart';
import 'package:lafuga/ui/scale.dart';
import 'package:lafuga/ui/screens/conversations_screen.dart';
import 'package:lafuga/ui/screens/menu_screen.dart';
import 'package:lafuga/ui/screens/replay_screen.dart';
import 'package:lafuga/ui/widgets/move_strip.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/support/fake_realtime.dart';

const Size _ecran = Size(450, 975);
final GlobalKey _cadre = GlobalKey();

/// Un compte ouvert, sans serveur derrière : sinon la touche annonce
/// « mélo ???? » et le menu part sur le réseau.
final class _CompteOuvert extends OnlineClient {
  _CompteOuvert() : super();

  @override
  OnlineSession? get session =>
      const OnlineSession(token: 'apercu', pseudo: 'nino', melo: 1550);

  @override
  bool get isLoggedIn => true;

  @override
  String? get pseudo => session!.pseudo;

  @override
  String? get token => session!.token;

  @override
  Future<ApiResult> corrList() async => const ApiResult.ok({'games': []});

  @override
  Future<ApiResult> listConversations() async =>
      const ApiResult.ok({'conversations': []});
}

/// Un lecteur de sons MUET : le vrai ouvre un canal qui n'existe pas ici.
final class SansSon implements SoundPlayer {
  @override
  Future<void> init() async {}

  @override
  Future<void> dispose() async {}

  @override
  void noSuchMethod(Invocation invocation) {}
}

/// Une partie avec des PRISES : sans elles, les bandeaux sont vides et on ne
/// voit pas la couleur du camp sur les pièces mangées.
String _unePartie({int demiCoups = 26}) {
  final jeu = MoveController(board: Board.initial());
  final hasard = math.Random(7);
  for (var i = 0; i < demiCoups && !jeu.gameOver; i++) {
    final jouables = [
      for (final m in generateMoves(jeu.board, jeu.turn))
        if (!m.fugue && m.fugueBy == null) m,
    ];
    if (jouables.isEmpty) break;
    final mangeurs = [
      for (final m in jouables)
        if (m.ejected > 0) m,
    ];
    jeu.applyGeneratedMove(
      mangeurs.isNotEmpty
          ? mangeurs[hasard.nextInt(mangeurs.length)]
          : jouables[hasard.nextInt(jouables.length)],
    );
  }
  final lignes = <String>[];
  for (var i = 0; i < jeu.history.length; i += 2) {
    final noir = i + 1 < jeu.history.length ? '/${jeu.history[i + 1]}' : '';
    lignes.add('${i ~/ 2 + 1}.${jeu.history[i]}$noir');
  }
  return '[Date "2026-12-07"]\n[Joueur1 "nino"]\n[Joueur2 "mesange"]\n'
      '[Blanc "nino"]\n[Cadence "15"]\n\n${lignes.join('\n')}';
}

int _quand(int rang) =>
    DateTime(2026, 12, 7, 10 + rang, 20 + rang).millisecondsSinceEpoch ~/ 1000;

/// Une conversation toute faite, sans serveur derrière.
OnlineService _conversation() => OnlineService(
  socketFactory: (_) => FakeRealtime(),
  client: OnlineClient(
    api: ApiClient(
      client: MockClient((requete) async {
        final corps = requete.url.path == '/get_profile'
            ? {'ok': true}
            : {
                'ok': true,
                'messages': [
                  {
                    'texte': 'Tu joues quand ?',
                    'de_moi': false,
                    'created_at': _quand(0),
                  },
                  {
                    'texte': 'Ce soir, si tu tiens debout',
                    'de_moi': true,
                    'created_at': _quand(1),
                  },
                  {
                    'texte': '[Soldat] [Garde Noir] [Nurse]',
                    'de_moi': false,
                    'created_at': _quand(2),
                  },
                  {
                    'texte': kJetonEnveloppe,
                    'de_moi': true,
                    'created_at': _quand(3),
                  },
                  {
                    'texte': 'À tout de suite !',
                    'de_moi': false,
                    'created_at': _quand(4),
                  },
                ],
              };
        return http.Response(
          jsonEncode(corps),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    ),
  ),
);

Future<void> main() async {
  TestWidgetsFlutterBinding.ensureInitialized();

  final nom = Platform.environment['APERCU_NOM'] ?? 'actuel';

  for (final theme in ['imperial', 'royal']) {
    testWidgets('aperçu $nom — $theme', (tester) async {
      // ignore: invalid_use_of_visible_for_testing_member
      SharedPreferences.setMockInitialValues({
        'lang_chosen': true,
        'tuto_seen': true,
        'theme': theme,
      });
      await Settings.load();
      await Translations.load('fr');
      resetScale();
      setScaleSize(_ecran);
      tester.view.physicalSize = _ecran;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addTearDown(resetScale);

      await tester.runAsync(() async {
        for (final (famille, chemin) in [
          ('NotoSansCJK', 'assets/fonts/NotoSansCJKsc-Regular.otf'),
          (
            'Roboto',
            '/opt/flutter/bin/cache/artifacts/material_fonts/'
                'Roboto-Regular.ttf',
          ),
        ]) {
          final police = FontLoader(famille)
            ..addFont(
              File(chemin).readAsBytes().then((o) => ByteData.view(o.buffer)),
            );
          await police.load();
        }
        // Les feuilles d'or et d'argent : sans elles tout se peint à plat.
        await chargeLesFeuilles();
      });

      await tester.pumpWidget(
        RepaintBoundary(
          key: _cadre,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(fontFamily: 'NotoSansCJK'),
            home: MenuScreen(
              online: OnlineService(
                client: _CompteOuvert(),
                socketFactory: (_) => FakeRealtime(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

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
          // Les feuilles d'or et d'argent : le fond des touches passe par une
          // image d'asset, qui se résout en différé. Sans ce préchargement,
          // l'aperçu photographie une touche vide.
          'assets/images/feuille_or.webp',
          'assets/images/feuille_argent.webp',
        ]) {
          await precacheImage(AssetImage(asset), contexte);
        }
      });
      await tester.pumpAndSettle();

      Directory('tool/apercus/or_argent').createSync(recursive: true);
      final limite =
          _cadre.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await tester.runAsync(() => limite.toImage(pixelRatio: 2));
      final octets = await tester.runAsync(
        () => image!.toByteData(format: ui.ImageByteFormat.png),
      );
      File(
        'tool/apercus/or_argent/${theme}_$nom.png',
      ).writeAsBytesSync(Uint8List.view(octets!.buffer));
      // ignore: avoid_print
      print('écrit : tool/apercus/or_argent/${theme}_$nom.png');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('aperçu $nom — bulles $theme', (tester) async {
      // ignore: invalid_use_of_visible_for_testing_member
      SharedPreferences.setMockInitialValues({
        'lang_chosen': true,
        'tuto_seen': true,
        'theme': theme,
      });
      await Settings.load();
      await Translations.load('fr');
      resetScale();
      setScaleSize(_ecran);
      tester.view.physicalSize = _ecran;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addTearDown(resetScale);

      await tester.runAsync(() async {
        final police = FontLoader('Roboto')
          ..addFont(
            File(
              '/opt/flutter/bin/cache/artifacts/material_fonts/'
              'Roboto-Regular.ttf',
            ).readAsBytes().then((o) => ByteData.view(o.buffer)),
          );
        await police.load();
        final icones = FontLoader('MaterialIcons')
          ..addFont(
            File(
              '/opt/flutter/bin/cache/artifacts/material_fonts/'
              'MaterialIcons-Regular.otf',
            ).readAsBytes().then((o) => ByteData.view(o.buffer)),
          );
        await icones.load();
        await chargeLesFeuilles();
      });

      await tester.pumpWidget(
        RepaintBoundary(
          key: _cadre,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(fontFamily: 'Roboto'),
            home: ConversationScreen(online: _conversation(), pseudo: 'celia'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.runAsync(() async {
        for (final e in find.byType(Image).evaluate().toList()) {
          await precacheImage((e.widget as Image).image, e);
        }
        final contexte = tester.element(find.byType(MaterialApp));
        for (final asset in [
          'assets/images/feuille_or.webp',
          'assets/images/feuille_argent.webp',
        ]) {
          await precacheImage(AssetImage(asset), contexte);
        }
      });
      await tester.pumpAndSettle();

      Directory('tool/apercus/or_argent').createSync(recursive: true);
      final limite =
          _cadre.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await tester.runAsync(() => limite.toImage(pixelRatio: 2));
      final octets = await tester.runAsync(
        () => image!.toByteData(format: ui.ImageByteFormat.png),
      );
      File(
        'tool/apercus/or_argent/bulles_${theme}_$nom.png',
      ).writeAsBytesSync(Uint8List.view(octets!.buffer));
      // ignore: avoid_print
      print('écrit : tool/apercus/or_argent/bulles_${theme}_$nom.png');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('aperçu $nom — plateau $theme', (tester) async {
      // ignore: invalid_use_of_visible_for_testing_member
      SharedPreferences.setMockInitialValues({
        'lang_chosen': true,
        'tuto_seen': true,
        'theme': theme,
      });
      await Settings.load();
      await Translations.load('fr');
      resetScale();
      setScaleSize(_ecran);
      tester.view.physicalSize = _ecran;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addTearDown(resetScale);

      await tester.runAsync(() async {
        for (final (famille, chemin) in [
          ('NotoSansCJK', 'assets/fonts/NotoSansCJKsc-Regular.otf'),
          (
            'Roboto',
            '/opt/flutter/bin/cache/artifacts/material_fonts/'
                'Roboto-Regular.ttf',
          ),
        ]) {
          final police = FontLoader(famille)
            ..addFont(
              File(chemin).readAsBytes().then((o) => ByteData.view(o.buffer)),
            );
          await police.load();
        }
        // Les feuilles d'or et d'argent : sans elles tout se peint à plat.
        await chargeLesFeuilles();
      });

      await tester.pumpWidget(
        RepaintBoundary(
          key: _cadre,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(fontFamily: 'NotoSansCJK'),
            home: ReplayScreen(nmc: _unePartie(), sounds: SansSon()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final images = find.byType(Image).evaluate().toList();
      await tester.runAsync(() async {
        for (final e in images) {
          await precacheImage((e.widget as Image).image, e);
        }
        final contexte = tester.element(find.byType(ReplayScreen));
        final fond = imagesFor(Settings.instance.themeAxes.general)?.background;
        for (final asset in [
          if (fond != null) fond,
          'assets/images/feuille_or.webp',
          'assets/images/feuille_argent.webp',
        ]) {
          await precacheImage(AssetImage(asset), contexte);
        }
      });
      await tester.pumpAndSettle();

      await tester.tap(find.text('+'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lire la partie'));
      await tester.pumpAndSettle();
      final coups = tester.widget<MoveStrip>(find.byType(MoveStrip));
      coups.onSelect(coups.moves.length - 1);
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();

      Directory('tool/apercus/or_argent').createSync(recursive: true);
      final limite =
          _cadre.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await tester.runAsync(() => limite.toImage(pixelRatio: 2));
      final octets = await tester.runAsync(
        () => image!.toByteData(format: ui.ImageByteFormat.png),
      );
      File(
        'tool/apercus/or_argent/plateau_${theme}_$nom.png',
      ).writeAsBytesSync(Uint8List.view(octets!.buffer));
      // ignore: avoid_print
      print('écrit : tool/apercus/or_argent/plateau_${theme}_$nom.png');
    });
  }
}
