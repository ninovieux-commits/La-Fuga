/// Les notifications qui ne disent rien ne s'affichent pas.
///
/// Un message de données pures — sans charge `notification`, et sans `title`
/// ni `body` dans `data` — donnait une carte vide dans le volet : « La Fuga »
/// et rien d'autre.
///
/// Le test n'interroge pas seulement le prédicat : il INTERCEPTE le canal du
/// greffon de notifications et regarde ce qui y passe. C'est la seule façon
/// de prouver que la garde est bien branchée sur `show`, et pas seulement
/// écrite à côté.
library;

import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_local_notifications_platform_interface/flutter_local_notifications_platform_interface.dart';
import 'package:lafuga/game/enveloppe.dart';
import 'package:lafuga/i18n/translations.dart';
import 'package:lafuga/net/ecran_courant.dart';
import 'package:lafuga/net/message_hub.dart';
import 'package:lafuga/net/push_notifications.dart';

/// Ce que le greffon a reçu : un appel par notification réellement posée.
class _Greffon {
  final List<Map<Object?, Object?>> posees = [];

  /// Nombre d'appels à « tout effacer ».
  int annulations = 0;

  void brancher() {
    // Hors appareil, le greffon n'a pas d'implémentation Android enregistrée
    // et `show` ne fait rien du tout — le test passerait donc quoi qu'il
    // arrive. On l'enregistre à la main pour que les appels partent vraiment
    // sur le canal, où on les intercepte.
    FlutterLocalNotificationsPlatform.instance =
        AndroidFlutterLocalNotificationsPlugin();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dexterous.com/flutter/local_notifications'),
          (call) async {
            if (call.method == 'show') {
              posees.add(call.arguments as Map<Object?, Object?>);
            }
            // « cancel » efface UNE annonce, « cancelAll » tout le volet.
            if (call.method == 'cancelAll' || call.method == 'cancel') {
              annulations++;
            }
            // `initialize` attend un booléen : lui rendre `null` faisait
            // échouer l'appel, et tout ce qui suit ne partait jamais.
            return call.method == 'initialize' ? true : null;
          },
        );
  }

  void debrancher() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dexterous.com/flutter/local_notifications'),
          null,
        );
  }
}

RemoteMessage _message({
  String? titre,
  String? corps,
  Map<String, String> data = const {},
}) => RemoteMessage(
  data: data,
  notification: (titre == null && corps == null)
      ? null
      : RemoteNotification(title: titre, body: corps),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Ce qu un message dit', () {
    test('un message sans texte ni type connu ne dit rien', () {
      final c = contentOf(_message(data: {'google.c.a.e': '1'}));
      expect(c.title, kDefaultTitle, reason: 'le titre retombe sur le défaut');
      expect(c.body, '');
      expect(hasSomethingToSay(c), isFalse);
    });

    test('un message entièrement nu ne dit rien', () {
      expect(hasSomethingToSay(contentOf(_message())), isFalse);
    });

    test('un message qui porte un type mais pas de texte se tait', () {
      // On n'invente rien a partir du `type` : ces cartes-la n'annoncent
      // aucun evenement — rien ne bouge dans l'application quand elles
      // tombent — et leur fabriquer un texte en ferait de nouvelles.
      for (final type in const [
        'corr_turn',
        'corr_fin',
        'defi_corr',
        'message',
        'corr_chat',
      ]) {
        final c = contentOf(_message(data: {'type': type, 'game_id': '7'}));
        expect(c.body, '', reason: 'type $type');
        expect(hasSomethingToSay(c), isFalse, reason: 'type $type');
      }
    });

    test('un corps de blancs ne dit rien non plus', () {
      expect(hasSomethingToSay((title: 'mesange', body: '   ')), isFalse);
      expect(hasSomethingToSay((title: 'mesange', body: '\n')), isFalse);
    });

    test('une vraie notification dit quelque chose', () {
      final c = contentOf(
        _message(titre: 'mesange', corps: 'a joué 6.Sol1-Sol2>Fa3'),
      );
      expect(c.title, 'mesange');
      expect(c.body, 'a joué 6.Sol1-Sol2>Fa3');
      expect(hasSomethingToSay(c), isTrue);
    });

    test('un titre seul ne suffit pas', () {
      // C est exactement la carte vide du volet : « La Fuga », et rien.
      expect(hasSomethingToSay((title: 'La Fuga', body: '')), isFalse);
    });
  });

  group('Ce que le greffon reçoit', () {
    late _Greffon greffon;

    setUp(() {
      greffon = _Greffon()..brancher();
      // Deux annonces identiques comptent pour une seule pendant trente
      // secondes : sans cet oubli, un cas effacerait le suivant.
      PushNotifications.oublieLesAnnonces();
    });
    tearDown(() => greffon.debrancher());

    test('rien, pour un message sans contenu', () async {
      await PushNotifications.show(_message(data: {'google.c.a.e': '1'}));
      expect(
        greffon.posees,
        isEmpty,
        reason: 'une carte vide est arrivée dans le volet',
      );
    });

    test('rien non plus, pour un message entièrement vide', () async {
      await PushNotifications.show(_message());
      expect(greffon.posees, isEmpty);
    });

    test('une notification, pour un vrai message', () async {
      await PushNotifications.show(
        _message(titre: 'mesange', corps: 'a joué 6.Sol1-Sol2>Fa3'),
      );
      expect(
        greffon.posees.length,
        1,
        reason: 'la garde a mangé une vraie notification',
      );
      expect(greffon.posees.single['title'], 'mesange');
      expect(greffon.posees.single['body'], 'a joué 6.Sol1-Sol2>Fa3');
    });
  });

  group('Quand on est déjà dans l application', () {
    late _Greffon greffon;

    setUp(() {
      greffon = _Greffon()..brancher();
      // Deux annonces identiques comptent pour une seule pendant trente
      // secondes : sans cet oubli, un cas effacerait le suivant.
      PushNotifications.oublieLesAnnonces();
    });
    tearDown(() async {
      greffon.debrancher();
      EcranCourant.oublie();
      await PushNotifications.setForeground(false);
    });

    // Nino, réseau coupé puis rallumé pendant qu'il regardait l'appli : « je
    // te confirme que si je désactive internet sur mon téléphone et qu'on me
    // répond dans une partie, quand mon téléphone se reconnecte à internet je
    // ne reçois pas la notif. » La push arrivait bien — vérifié, elle tombe
    // parfaitement application fermée — et l'application la jetait, quelle
    // que soit la partie dont elle parlait.
    testWidgets('elle s affiche quand même : on n est pas dans CETTE partie', (
      tester,
    ) async {
      await PushNotifications.setForeground(true);
      greffon.posees.clear();

      await PushNotifications.show(
        _message(
          titre: 'mesange',
          corps: 'a joué 6.Sol1-Sol2>Fa3',
          data: {'type': 'corr_turn', 'game_id': '42'},
        ),
      );
      expect(
        greffon.posees.length,
        1,
        reason: 'rien à l écran ne dit ce qui vient d arriver',
      );
    });

    testWidgets('mais pas si c est la partie qu on regarde', (tester) async {
      EcranCourant.ouvrePartieCorr('42');
      await PushNotifications.setForeground(true);
      greffon.posees.clear();

      await PushNotifications.show(
        _message(
          titre: 'mesange',
          corps: 'a joué 6.Sol1-Sol2>Fa3',
          data: {'type': 'corr_turn', 'game_id': '42'},
        ),
      );
      expect(
        greffon.posees,
        isEmpty,
        reason: 'le coup se joue sous ses yeux : la carte n apprend rien',
      );
    });

    testWidgets('ni le message de la conversation qu on lit', (tester) async {
      EcranCourant.ouvreConversation('mesange');
      await PushNotifications.setForeground(true);
      greffon.posees.clear();

      await PushNotifications.show(
        _message(
          titre: 'mesange',
          corps: 'coucou',
          data: {'type': 'msg', 'de': 'mesange'},
        ),
      );
      expect(greffon.posees, isEmpty);

      // Celui d'une AUTRE personne, lui, s'affiche.
      await PushNotifications.show(
        _message(
          titre: 'celia',
          corps: 'coucou',
          data: {'type': 'msg', 'de': 'celia'},
        ),
      );
      expect(greffon.posees.length, 1);
    });

    testWidgets('un défi s affiche toujours', (tester) async {
      EcranCourant.ouvrePartieCorr('42');
      await PushNotifications.setForeground(true);
      greffon.posees.clear();

      await PushNotifications.show(
        _message(
          titre: 'celia',
          corps: 'vous défie en correspondance !',
          data: {'type': 'defi_corr', 'game_id': '77'},
        ),
      );
      expect(greffon.posees.length, 1);
    });

    // Nino : « je crois que les notifs se perdent lorsque l'App est ouverte
    // [...] une solution pourrait être de recevoir et GARDER les notifs même
    // lorsque l'on est sur l'App. » Revenir sur l'application vidait le volet
    // d'un coup : une annonce jamais lue disparaissait parce qu'on avait
    // ouvert l'application pour autre chose.
    testWidgets('revenir dessus ne les efface plus', (tester) async {
      await PushNotifications.setForeground(false);
      await PushNotifications.show(
        _message(titre: 'celia', corps: 'coucou', data: {'de': 'celia'}),
      );
      greffon.annulations = 0;

      await PushNotifications.setForeground(true);

      expect(
        greffon.annulations,
        0,
        reason: 'ce qui n est pas lu doit rester dans le volet',
      );
      expect(PushNotifications.sujetsEnAttente, contains('conv:celia'));
    });

    testWidgets('mais ouvrir SA conversation efface la sienne', (tester) async {
      await PushNotifications.setForeground(false);
      await PushNotifications.show(
        _message(titre: 'celia', corps: 'coucou', data: {'de': 'celia'}),
      );
      await PushNotifications.show(
        _message(titre: 'mesange', corps: 'salut', data: {'de': 'mesange'}),
      );
      greffon.annulations = 0;

      await PushNotifications.efface('conv:celia');

      expect(greffon.annulations, 1, reason: 'une seule, pas toutes');
      expect(PushNotifications.sujetsEnAttente, isNot(contains('conv:celia')));
      expect(
        PushNotifications.sujetsEnAttente,
        contains('conv:mesange'),
        reason: 'celle qu on n a pas lue reste',
      );
    });

    testWidgets('mais en arrière-plan, elle s affiche', (tester) async {
      await PushNotifications.setForeground(false);
      greffon.posees.clear();

      await PushNotifications.show(
        _message(titre: 'mesange', corps: 'a joué 6.Sol1-Sol2>Fa3'),
      );
      expect(
        greffon.posees.length,
        1,
        reason: 'la garde du premier plan mange tout',
      );
    });
  });

  // Nino : « je crois que les notifs se perdent lorsque l'App est ouverte et
  // en arrière-plan. S'il n'y a pas mieux, une solution pourrait être de
  // recevoir et garder les notifs même lorsque l'on est sur l'App. »
  //
  // Tant que l'application vit — même rangée derrière une autre — sa socket
  // reste ouverte et le serveur lui parle PAR LÀ : le message arrive dans
  // l'application, et rien ne se pose dans le volet.
  group('Ce qui arrive par la socket', () {
    late _Greffon greffon;

    setUp(() {
      greffon = _Greffon()..brancher();
      PushNotifications.oublieLesAnnonces();
      EcranCourant.oublie();
    });
    tearDown(() async {
      greffon.debrancher();
      EcranCourant.oublie();
      await PushNotifications.setForeground(false);
    });

    test('la règle : tout, sauf ce qui est sous les yeux', () {
      expect(
        annonceDepuisLaSocket(de: 'celia', auPremierPlan: false),
        isTrue,
        reason: 'application derrière : rien ne s affiche tout seul',
      );
      expect(
        annonceDepuisLaSocket(
          de: 'celia',
          auPremierPlan: true,
          conversationOuverte: 'celia',
        ),
        isFalse,
        reason: 'on la lit : l annoncer n aurait aucun sens',
      );
      expect(
        annonceDepuisLaSocket(
          de: 'mesange',
          auPremierPlan: true,
          conversationOuverte: 'celia',
        ),
        isTrue,
        reason: 'une autre conversation s annonce, même application ouverte',
      );
      expect(annonceDepuisLaSocket(de: '  ', auPremierPlan: false), isFalse);
    });

    testWidgets('un message reçu derrière se pose dans le volet', (
      tester,
    ) async {
      await PushNotifications.setForeground(false);
      final hub = MessageHub();

      hub.receive({'de': 'celia', 'texte': 'tu joues quand ?'});
      await tester.pump();

      expect(greffon.posees.length, 1);
      expect(greffon.posees.single['title'], 'celia');
      expect(greffon.posees.single['body'], 'tu joues quand ?');
      expect(PushNotifications.sujetsEnAttente, contains('conv:celia'));
    });

    testWidgets('mais pas celui de la conversation ouverte', (tester) async {
      await PushNotifications.setForeground(true);
      EcranCourant.conversation = 'celia';
      final hub = MessageHub();

      hub.receive({'de': 'celia', 'texte': 'coucou'});
      await tester.pump();

      expect(greffon.posees, isEmpty);
    });

    testWidgets('et le même message, deux fois, n en fait qu une', (
      tester,
    ) async {
      await PushNotifications.setForeground(false);
      final hub = MessageHub();

      // Par la socket, puis par Firebase : c'est le même message.
      hub.receive({'de': 'celia', 'texte': 'coucou'});
      await tester.pump();
      await PushNotifications.show(
        _message(titre: 'celia', corps: 'coucou', data: {'de': 'celia'}),
      );

      expect(
        greffon.posees.length,
        1,
        reason: 'le volet en montrerait deux pour un seul message',
      );
    });

    // Le serveur prévient DEUX fois quand l'application est ouverte : par la
    // socket et par une push. Les deux cartes portent le même numéro, donc
    // la seconde remplace la première au lieu de s'empiler.
    testWidgets('les deux annonces d un même sujet portent un seul numéro', (
      tester,
    ) async {
      await PushNotifications.setForeground(false);
      final hub = MessageHub();

      hub.receive({'de': 'celia', 'texte': kJetonEnveloppe});
      await tester.pump();
      // La push du serveur, dont le texte n'est pas tout à fait le nôtre.
      await PushNotifications.show(
        _message(
          titre: 'celia',
          corps: 'vous a envoye une enveloppe',
          data: {'de': 'celia'},
        ),
      );

      final numeros = greffon.posees.map((p) => p['id']).toSet();
      expect(
        numeros,
        hasLength(1),
        reason: 'deux numéros feraient deux cartes pour un seul envoi',
      );
      expect(numeros.single, PushNotifications.numeroDuSujet('conv:celia'));
    });

    testWidgets('une enveloppe se dit en toutes lettres', (tester) async {
      await PushNotifications.setForeground(false);
      final hub = MessageHub();

      hub.receive({'de': 'celia', 'texte': kJetonEnveloppe});
      await tester.pump();

      expect(greffon.posees.single['body'], T('a envoyé une enveloppe'));
    });
  });

  group('Le salon du manifeste', () {
    final manifeste = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();

    test('c est celui que l application crée', () {
      // Android pose LUI-MÊME les notifications reçues en arrière-plan, dans
      // le salon nommé ici. S il nomme un salon que l application efface au
      // démarrage, ces notifications-là perdent le son.
      final m = RegExp(
        r'default_notification_channel_id"\s*\n?\s*android:value="([^"]+)"',
      ).firstMatch(manifeste);
      expect(m, isNotNull, reason: 'salon par défaut absent du manifeste');
      expect(m!.group(1), kChannelId);
    });

    test('ce n est aucun des salons effacés au démarrage', () {
      for (final vieux in kLegacyChannelIds) {
        expect(
          manifeste.contains('android:value="$vieux"'),
          isFalse,
          reason: '$vieux est effacé au démarrage : Android n y poserait rien',
        );
      }
    });
  });
}
