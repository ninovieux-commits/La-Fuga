/// Le décompte d'abandon, quand l'adversaire se déconnecte.
///
/// Nino : « quand un adversaire se déconnecte, on ne voit pas le compte à
/// rebours d'abandon auto pour déconnexion, il faut le mettre à part du
/// pseudo du joueur. »
///
/// Il était collé au nom — « Adversaire (déco 60s) » — donc dans une ligne
/// qui s'abrège par la fin : sur un pseudo un peu long, l'ellipse mangeait
/// précisément le décompte. Il tenait en plus sa visibilité d'une encre
/// rouge, que la règle du blanc a emportée. Et il ne décomptait pas : le
/// serveur annonce le délai UNE fois, personne ne le faisait descendre.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lafuga/game/clock.dart';
import 'package:lafuga/i18n/translations.dart';
import 'package:lafuga/net/socket_client.dart';
import 'package:lafuga/state/settings.dart';
import 'package:lafuga/ui/scale.dart';
import 'package:lafuga/ui/screens/online_game_screen.dart';
import 'package:lafuga/ui/theme_fuga.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'online_game_test.dart' show FakeSocket, makeGame;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'lang_chosen': true,
      'tuto_seen': true,
    });
    await Settings.load();
    await Translations.load('fr');
    setScaleSize(const Size(393, 851));
  });
  tearDown(resetScale);

  /// L'écran d'une partie en direct, et la socket qui la nourrit.
  Future<FakeSocket> ouvrir(WidgetTester tester) async {
    final socket = FakeSocket();
    tester.view.physicalSize = const Size(393, 851);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: themeFuga(),
        home: OnlineGameScreen(
          game: makeGame(socket: socket, cadence: Cadence.quinze),
          myPseudo: 'nino',
        ),
      ),
    );
    await tester.pump();
    return socket;
  }

  testWidgets('rien tant que l adversaire est là', (tester) async {
    await ouvrir(tester);
    expect(find.textContaining('connexion perdue'), findsNothing);
    expect(find.text('Adversaire'), findsOneWidget);
  });

  testWidgets('le décompte paraît À PART du pseudo', (tester) async {
    final socket = await ouvrir(tester);
    socket.emit(FugaEvents.adversaireDeconnecte, {'delai': 60});
    await tester.pump();

    // Le nom reste un nom.
    expect(
      find.text('Adversaire'),
      findsOneWidget,
      reason: 'le pseudo ne porte plus le décompte',
    );
    // Et l'avis dit tout, ailleurs.
    expect(find.textContaining('connexion perdue'), findsOneWidget);
    expect(find.textContaining('60'), findsWidgets);
  });

  testWidgets('et il DESCEND, seconde après seconde', (tester) async {
    final socket = await ouvrir(tester);
    socket.emit(FugaEvents.adversaireDeconnecte, {'delai': 60});
    await tester.pump();
    expect(find.textContaining('60 s'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('59 s'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('58 s'), findsOneWidget);
    expect(find.textContaining('60 s'), findsNothing);
  });

  testWidgets('à zéro, l abandon est annoncé imminent', (tester) async {
    final socket = await ouvrir(tester);
    socket.emit(FugaEvents.adversaireDeconnecte, {'delai': 2});
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(find.textContaining('imminent'), findsOneWidget);
  });

  testWidgets('son retour efface l avis', (tester) async {
    final socket = await ouvrir(tester);
    socket.emit(FugaEvents.adversaireDeconnecte, {'delai': 60});
    await tester.pump();
    expect(find.textContaining('connexion perdue'), findsOneWidget);

    socket.emit(FugaEvents.adversaireRevenu, {'game_id': 'g1'});
    await tester.pump();
    expect(find.textContaining('connexion perdue'), findsNothing);
  });
}
