/// Aperçu de l'avis de déconnexion, au-dessus du plateau.
///
/// Nino : « quand un adversaire se déconnecte, on ne voit pas le compte à
/// rebours d'abandon auto pour déconnexion, il faut le mettre à part du
/// pseudo du joueur. »
///
/// Ce fichier ne sert qu'à dessiner. `flutter test tool/apercu_deconnexion
/// .dart`, et le PNG part dans `tool/apercus/`.
library;

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:lafuga/game/clock.dart';
import 'package:lafuga/game/sound_player.dart';
import 'package:lafuga/i18n/translations.dart';
import 'package:lafuga/net/socket_client.dart';
import 'package:lafuga/state/settings.dart';
import 'package:lafuga/ui/scale.dart';
import 'package:lafuga/ui/screens/online_game_screen.dart';
import 'package:lafuga/ui/theme_fuga.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/online_game_test.dart' show FakeSocket, makeGame;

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

const Size _ecran = Size(393, 851);
final GlobalKey _cadre = GlobalKey();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('l avis de déconnexion, et son décompte', (tester) async {
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({
      'lang_chosen': true,
      'tuto_seen': true,
      'theme': 'original',
    });
    await Settings.load();
    await Translations.load('fr');
    setScaleSize(_ecran);
    tester.view.physicalSize = _ecran;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.runAsync(() async {
      for (final (famille, chemin) in [
        (
          'Roboto',
          '/opt/flutter/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
        ),
        ('NotoSansCJK', 'assets/fonts/NotoSansCJKsc-Regular.otf'),
      ]) {
        final police = FontLoader(famille)
          ..addFont(
            File(chemin).readAsBytes().then((o) => ByteData.view(o.buffer)),
          );
        await police.load();
      }
    });

    final socket = FakeSocket();
    await tester.pumpWidget(
      RepaintBoundary(
        key: _cadre,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: themeFuga(),
          home: OnlineGameScreen(
            game: makeGame(socket: socket, cadence: Cadence.quinze),
            myPseudo: 'nino',
            sounds: SansSon(),
          ),
        ),
      ),
    );
    await tester.pump();

    socket.emit(FugaEvents.adversaireDeconnecte, {'delai': 60});
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    final images = find.byType(Image).evaluate().toList();
    await tester.runAsync(() async {
      for (final e in images) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await tester.pump();

    final limite =
        _cadre.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await tester.runAsync(() => limite.toImage(pixelRatio: 2));
    final octets = await tester.runAsync(
      () => image!.toByteData(format: ui.ImageByteFormat.png),
    );
    Directory('tool/apercus').createSync(recursive: true);
    File(
      'tool/apercus/avis_deconnexion.png',
    ).writeAsBytesSync(Uint8List.view(octets!.buffer));
  });
}
