/// Effacer son compte, depuis l'application.
///
/// Google l'exige de toute application qui permet d'en créer un, et par deux
/// chemins : celui-ci, et une page web qui fait la même demande sans rien
/// installer. C'est le dernier obstacle avant le test fermé.
///
/// Deux portes, et la seconde n'est pas une touche : un téléphone laissé
/// déverrouillé ne doit pas suffire à effacer un compte.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lafuga/i18n/translations.dart';
import 'package:lafuga/net/api_client.dart';
import 'package:lafuga/net/online_client.dart';
import 'package:lafuga/net/online_service.dart';
import 'package:lafuga/state/settings.dart';
import 'package:lafuga/ui/scale.dart';
import 'package:lafuga/ui/screens/account_screen.dart';
import 'package:lafuga/ui/theme_fuga.dart';
import 'package:lafuga/ui/widgets/fuga_button.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<({String path, Map<String, dynamic> body})> appels;
  late Map<String, Map<String, dynamic>> reponses;
  late OnlineService online;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'lang_chosen': true,
      'tuto_seen': true,
    });
    await Settings.load();
    await Translations.load('fr');
    setScaleSize(const Size(393, 851));
    appels = [];
    reponses = {
      '/login': {'ok': true, 'token': 't', 'pseudo': 'nino'},
      '/get_profile': {
        'ok': true,
        'pseudo': 'nino',
        'is_self': true,
        'melo': 1500,
        'melo_random': 1500,
        'email': 'nino@exemple.fr',
        'description': '',
        'followers': const [],
        'following': const [],
        'blocked': const [],
      },
    };
    online = OnlineService(
      client: OnlineClient(
        api: ApiClient(
          client: MockClient((req) async {
            appels.add((
              path: req.url.path,
              body: Map<String, dynamic>.from(jsonDecode(req.body) as Map),
            ));
            return http.Response(
              jsonEncode(reponses[req.url.path] ?? {'ok': true}),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        ),
      ),
    );
    await online.client.login('nino', 'mdp');
  });
  tearDown(resetScale);

  Map<String, dynamic>? corpsDe(String path) {
    for (final a in appels.reversed) {
      if (a.path == path) return a.body;
    }
    return null;
  }

  Future<void> ouvrir(WidgetTester tester) async {
    tester.view.physicalSize = const Size(393, 851);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: themeFuga(),
        home: AccountScreen(online: online),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('la touche est sur MON profil, et dit ce qu elle fait', (
    tester,
  ) async {
    await ouvrir(tester);
    final touche = find.widgetWithText(FugaButton, T('Supprimer mon compte'));
    await tester.scrollUntilVisible(touche, 80);
    await tester.pumpAndSettle();

    expect(touche, findsOneWidget);
    expect(find.textContaining("C'est définitif"), findsWidgets);
  });

  testWidgets('pas sur le profil de quelqu un d autre', (tester) async {
    reponses['/get_profile'] = {
      'ok': true,
      'pseudo': 'mesange',
      'is_self': false,
      'melo': 1500,
      'melo_random': 1500,
      'description': '',
      'followers': const [],
      'following': const [],
      'blocked': const [],
    };
    tester.view.physicalSize = const Size(393, 851);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: themeFuga(),
        home: AccountScreen(online: online, pseudo: 'mesange'),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.widgetWithText(FugaButton, T('Supprimer mon compte')),
      findsNothing,
    );
  });

  testWidgets('deux portes avant d effacer, et le mot de passe part', (
    tester,
  ) async {
    await ouvrir(tester);
    final touche = find.widgetWithText(FugaButton, T('Supprimer mon compte'));
    await tester.scrollUntilVisible(touche, 80);
    await tester.pumpAndSettle();
    await tester.tap(touche);
    await tester.pumpAndSettle();

    // Première porte : l'avertissement.
    expect(find.widgetWithText(FugaButton, T('Continuer')), findsOneWidget);
    expect(corpsDe('/supprimer_compte'), isNull);
    await tester.tap(find.widgetWithText(FugaButton, T('Continuer')));
    await tester.pumpAndSettle();

    // Seconde porte : le mot de passe.
    expect(corpsDe('/supprimer_compte'), isNull);
    await tester.enterText(find.byType(TextField), 'mdp');
    await tester.tap(find.text(T('Supprimer')));
    await tester.pumpAndSettle();

    final corps = corpsDe('/supprimer_compte');
    expect(corps, isNotNull);
    expect(corps!['password'], 'mdp');
    expect(corps['token'], isNotNull, reason: 'la route demande le jeton');
    expect(
      online.isLoggedIn,
      isFalse,
      reason: 'le compte n existe plus, la session locale non plus',
    );
  });

  testWidgets('annuler à la première porte n efface rien', (tester) async {
    await ouvrir(tester);
    final touche = find.widgetWithText(FugaButton, T('Supprimer mon compte'));
    await tester.scrollUntilVisible(touche, 80);
    await tester.pumpAndSettle();
    await tester.tap(touche);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FugaButton, T('Annuler')));
    await tester.pumpAndSettle();

    expect(corpsDe('/supprimer_compte'), isNull);
    expect(online.isLoggedIn, isTrue);
  });
}
