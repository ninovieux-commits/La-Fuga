/// Notifications push — portage de `_init_firebase`, `_register_fcm_token`
/// (main.py) et de `FugaMessagingService.java`.
///
/// Le chemin est le même que chez Kivy :
///
///   1. Firebase s'initialise avec les quatre valeurs de l'application —
///      aucun `google-services.json`, comme en Kivy ;
///   2. on demande le jeton de l'appareil et on l'envoie à `/set_fcm_token` ;
///      s'il n'y a pas encore de compte, il repartira à la connexion ;
///   3. un message reçu devient une notification Android : le titre et le
///      texte viennent de la charge `notification`, et les clés `title` et
///      `body` de la charge `data` l'emportent si elles existent.
///
/// L'icône affichée est `notif_icon` — la silhouette blanche de Kivy, que
/// `tool/gen_android_icons.py` installe dans les cinq densités.
library;

import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'ecran_courant.dart';
import 'firebase_options.dart';
import 'online_service.dart';

/// Salons d'autrefois, à effacer : l'ancien muet, et ceux d'une version
/// intermédiaire qui donnait un son par instrument. Les laisser empilerait
/// des lignes mortes dans les réglages Android du téléphone.
const List<String> kLegacyChannelIds = [
  'lafuga_default',
  'lafuga_piano',
  'lafuga_orgue',
  'lafuga_guitare',
  'lafuga_cloche',
  'lafuga_notif',
  // Le salon du glissando MONTANT, au milieu de la tessiture. Le son
  // descend maintenant, et part des notes les plus graves : il a fallu un
  // salon neuf pour que le changement s'entende.
  'lafuga_notif_2',
];

/// Le salon de notification. Un seul.
///
/// Android FIGE le son d'un salon à sa création : pour qu'il suive
/// l'instrument choisi, il en faudrait un PAR instrument — quatre lignes dans
/// les réglages du téléphone et quatre fichiers dans l'APK. Pour un son de
/// trois secondes, ça ne valait pas son prix : c'est le piano pour tout le
/// monde.
/// Le NUMÉRO fait partie de l'identifiant, et c'est délibéré.
///
/// Android fige le son d'un salon à sa création, et le garde même après une
/// mise à jour de l'application. Un salon créé une seule fois sans le bon
/// son — par Android lui-même, quand une notification le nomme avant que
/// l'application ne l'ait créé — reste muet POUR TOUJOURS : le corriger dans
/// le code n'y change rien. La seule issue est un salon neuf, donc un
/// identifiant neuf. Le précédent est dans la liste des salons à effacer.
///
/// À changer de nouveau si le son change un jour.
const String kChannelId = 'lafuga_notif_3';
const String kChannelName = 'La Fuga';

/// Fichier de son embarqué, fabriqué par `tool/gen_notif_sound.dart` à partir
/// des vraies notes du jeu : un glissando DESCENDANT sur les trois notes les
/// plus graves du plateau — mi2, ré2, do2 — au piano.
const String kChannelSound = 'notif_piano';

/// Titre par défaut, quand le message n'en porte pas — comme en Kivy.
const String kDefaultTitle = 'La Fuga';

/// Ce qu'un message push contient, une fois démêlé.
typedef PushContent = ({String title, String body});

/// Ce message a-t-il quelque chose à dire ?
///
/// Un message de données pures — sans charge `notification`, et sans `title`
/// ni `body` dans `data` — donnait une carte vide dans le volet : « La Fuga »
/// et rien d'autre, ou même rien du tout. Le titre par défaut ne dit rien
/// qu'Android n'écrive déjà au-dessus, avec l'icône.
///
/// Les six notifications du serveur portent toutes un corps ; une carte sans
/// corps ne peut donc rien annoncer. On ne l'affiche pas.
///
/// On a essayé d'annoncer quelque chose quand même, à partir du `type` des
/// données — « À vous de jouer » et compagnie — au cas où ces cartes vides
/// auraient été de vraies notifications arrivées sans leur texte. Elles n'en
/// sont pas : rien ne bouge dans l'application quand elles tombent. Ce repli
/// n'aurait donc rien sauvé, et aurait au contraire FABRIQUÉ des cartes
/// inutiles si ces messages portent un `type`.
bool hasSomethingToSay(PushContent content) => content.body.trim().isNotEmpty;

/// Démêle un message comme le fait `onMessageReceived` : la charge
/// `notification` d'abord, puis les clés `data` qui l'emportent.
PushContent contentOf(RemoteMessage message) {
  var title = message.notification?.title ?? kDefaultTitle;
  var body = message.notification?.body ?? '';
  final data = message.data;
  if (data['title'] is String) title = data['title'] as String;
  if (data['body'] is String) body = data['body'] as String;
  return (title: title, body: body);
}

/// DE QUOI PARLE cette notification : `conv:<pseudo>`, `corr:<id>`, ou rien.
///
/// C'est ce qui permet d'en effacer UNE quand on vient de la lire, au lieu
/// de toutes les effacer en revenant sur l'application. Nino : « une
/// solution pourrait être de recevoir et GARDER les notifs même lorsque l'on
/// est sur l'App » — les garder, c'est n'effacer que ce qui est lu.
String? sujetDe(RemoteMessage message) {
  final data = message.data;
  final type = '${data['type'] ?? ''}'.trim();
  final partie = '${data['game_id'] ?? ''}'.trim();
  if (type.startsWith('corr') && partie.isNotEmpty) return 'corr:$partie';
  for (final n in [
    '${data['de'] ?? ''}'.trim(),
    '${data['from'] ?? ''}'.trim(),
    '${data['pseudo'] ?? ''}'.trim(),
    message.notification?.title?.trim() ?? '',
    '${data['title'] ?? ''}'.trim(),
  ]) {
    if (n.isNotEmpty) return 'conv:$n';
  }
  return null;
}

/// Faut-il annoncer SOI-MÊME un message arrivé par la socket ?
///
/// Nino : « je crois que les notifs se perdent lorsque l'App est ouverte et
/// en arrière-plan. S'il n'y a pas mieux, une solution pourrait être de
/// recevoir et garder les notifs même lorsque l'on est sur l'App. »
///
/// C'est exactement cela. Tant que l'application vit — même rangée derrière
/// une autre —, sa socket reste ouverte et le serveur lui parle PAR LÀ : le
/// message arrive donc dans l'application, et nulle part ailleurs. Rien ne
/// se pose dans le volet, et il n'y a rien à retrouver en revenant.
///
/// La règle est la même que pour une notification venue de Firebase : on se
/// tait pour ce qui est DÉJÀ SOUS LES YEUX — la conversation ouverte, au
/// premier plan — et on annonce tout le reste.
bool annonceDepuisLaSocket({
  required String de,
  required bool auPremierPlan,
  String? conversationOuverte,
}) {
  final qui = de.trim();
  if (qui.isEmpty) return false;
  if (!auPremierPlan) return true;
  final ouverte = conversationOuverte?.trim() ?? '';
  return ouverte != qui;
}

/// Reçoit les messages quand l'application est en arrière-plan ou fermée.
///
/// Doit rester une fonction de premier niveau : Android la rappelle dans un
/// isolate neuf, sans rien de l'application en cours.
///
/// **Un message qui porte une charge `notification` a déjà été affiché par
/// Android avant d'arriver ici**, et en poster une seconde en faisait deux.
/// C'est la différence avec le service Java de Kivy, dont `onMessageReceived`
/// n'est tout simplement pas appelé dans ce cas : Flutter, lui, réveille
/// quand même l'application. Seuls les messages de données pures nous
/// reviennent donc à afficher.
/// Faut-il afficher nous-mêmes ce message reçu en arrière-plan ?
///
/// Non s'il porte une charge `notification` : Android l'a déjà posée.
bool shouldShowInBackground(RemoteMessage message) =>
    message.notification == null;

@pragma('vm:entry-point')
Future<void> handleBackgroundMessage(RemoteMessage message) async {
  if (!shouldShowInBackground(message)) return;
  await Firebase.initializeApp(options: kFirebaseOptions);
  await PushNotifications.show(message);
}

/// Les notifications push de l'application.
class PushNotifications {
  static final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();

  /// L'application est-elle sous les yeux du joueur ?
  ///
  /// Faux dans l'isolate d'arrière-plan, qui repart de zéro : une
  /// notification reçue application fermée s'affiche donc normalement.
  static bool _auPremierPlan = false;

  /// Suit le cycle de vie de l'application.
  ///
  /// Au premier plan on n'affiche plus rien : le joueur est déjà là, la
  /// partie est devant lui, une notification ne lui apprendrait rien. Et en
  /// revenant, on efface celles qui attendaient : il vient de les lire en
  /// ouvrant l'application.
  /// L'application se croit-elle devant les yeux du joueur ?
  static bool get auPremierPlan => _auPremierPlan;

  /// ON N'EFFACE PLUS TOUT EN REVENANT.
  ///
  /// Revenir sur l'application vidait le volet d'un coup : une annonce qu'on
  /// n'avait pas encore lue disparaissait parce qu'on avait ouvert
  /// l'application pour autre chose. Nino : « les notifs se perdent lorsque
  /// l'App est ouverte [...] une solution pourrait être de recevoir et
  /// GARDER les notifs même lorsque l'on est sur l'App. »
  ///
  /// Chaque annonce s'efface maintenant quand SON sujet est lu — la
  /// conversation qu'on ouvre, la partie qu'on ouvre — voir [efface].
  static Future<void> setForeground(bool value) async {
    _auPremierPlan = value;
  }

  /// Retire du volet toutes les notifications de l'application.
  ///
  /// Pas de garde « Android seulement » : effacer des notifications locales
  /// ne touche pas à Firebase, et ailleurs le greffon ne fait rien.
  static Future<void> clearAll() async {
    try {
      await _local.cancelAll();
    } catch (_) {
      // Une notification qui s'efface mal ne doit pas gêner le jeu.
    }
  }

  /// Jeton de l'appareil, une fois connu.
  static String? token;

  /// Prépare Firebase, le salon de notification et l'écoute des messages.
  ///
  /// Ne fait rien hors Android : Kivy s'arrête aussi à `platform != "android"`.
  /// N'échoue jamais — une notification qui ne marche pas ne doit pas empêcher
  /// de jouer.
  static Future<void> init() async {
    if (!_supported) return;
    try {
      await Firebase.initializeApp(options: kFirebaseOptions);
      await _prepareChannel();

      // Android 13 et au-delà demandent la permission d'afficher.
      await FirebaseMessaging.instance.requestPermission();

      FirebaseMessaging.onBackgroundMessage(handleBackgroundMessage);
      FirebaseMessaging.onMessage.listen(show);

      // Le jeton peut changer : on renvoie le nouveau au serveur.
      FirebaseMessaging.instance.onTokenRefresh.listen(registerToken);
      final current = await FirebaseMessaging.instance.getToken();
      if (current != null) await registerToken(current);
    } catch (_) {
      // Pas de Firebase sur cet appareil : on continue sans notifications.
    }
  }

  static bool get _supported {
    if (kIsWeb) return false;
    try {
      return Platform.isAndroid;
    } catch (_) {
      return false;
    }
  }

  /// Dernier couple (compte, jeton) déjà déclaré au serveur.
  ///
  /// Le jeton part à l'initialisation ET après la reconnexion automatique :
  /// sans repère, le serveur le recevait deux fois de suite pour le même
  /// compte — et s'il les empile au lieu de les remplacer, cela fait deux
  /// notifications par message.
  static String? _declared;

  /// Mémorise le jeton et l'envoie au serveur si un compte est ouvert.
  ///
  /// Sans compte, il attend : [sendPendingToken] le renverra à la connexion.
  static Future<void> registerToken(String value) async {
    if (value.isEmpty) return;
    token = value;
    await _declare(value);
  }

  /// Renvoie le jeton connu, à appeler après chaque connexion — Kivy le fait
  /// au même endroit (`_on_login_ok` et la reconnexion automatique).
  static Future<void> sendPendingToken() async {
    final value = token;
    if (value == null || value.isEmpty) return;
    await _declare(value);
  }

  static Future<void> _declare(String value) async {
    final online = OnlineService.instance;
    if (!online.isLoggedIn) return;
    final mark = '${online.pseudo}|$value';
    if (mark == _declared) return;
    // LE REPÈRE SE POSE APRÈS LA RÉPONSE, ET SEULEMENT SI ELLE EST BONNE.
    //
    // Il se posait avant l'appel : une déclaration perdue — réseau coupé au
    // lancement, serveur qui tousse — passait alors pour faite, et le jeton
    // n'était plus jamais renvoyé de la session. Le serveur gardait l'ancien
    // ou n'en avait aucun, et plus une seule notification n'arrivait jusqu'au
    // redémarrage de l'application. Nino : « des fois je reçois pas de
    // notif. »
    //
    // Redéclarer ne coûte rien et ne double rien : le serveur remplace le
    // jeton de ce compte, et Kivy le lui renvoie à chaque connexion comme à
    // chaque `ping`.
    final r = await online.client.setFcmToken(value);
    if (r.isOk) _declared = mark;
  }

  /// Oublie ce qui a été déclaré — à la déconnexion, et pour les tests.
  static void forgetDeclaredToken() => _declared = null;

  /// Ce message annonce-t-il L'ÉCRAN OÙ L'ON EST DÉJÀ ?
  ///
  /// L'application ne montrait rien tant qu'elle était devant le joueur. Trop
  /// large : Nino, réseau coupé puis rallumé pendant qu'il la regardait, « je
  /// ne reçois pas la notif » — la push arrivait (elle tombe parfaitement
  /// application fermée, mesuré), et l'application la jetait, fût-elle d'une
  /// autre partie ou d'une autre personne.
  ///
  /// Ne se taisent donc plus que le coup d'une partie qu'on regarde et le
  /// message d'une conversation qu'on lit. Un défi, un coup d'ailleurs, un
  /// message d'un autre : tout cela s'affiche, application ouverte ou non.
  ///
  /// Rien de tout ceci ne touche au chemin de l'application FERMÉE : là, le
  /// message porte une charge `notification` et c'est Android qui l'affiche,
  /// sans jamais passer par ici.
  static bool dejaSousLesYeux(RemoteMessage message) {
    final data = message.data;
    final type = '${data['type'] ?? ''}'.trim();
    final partie = '${data['game_id'] ?? ''}'.trim();
    if (type.startsWith('corr') &&
        partie.isNotEmpty &&
        partie == EcranCourant.partieCorr) {
      return true;
    }
    // Le serveur nomme l'expéditeur `de` dans ses événements ; on accepte
    // aussi le titre, qui porte son pseudo depuis que les notifications
    // l'écrivent là.
    final ouverte = EcranCourant.conversation;
    if (ouverte == null || ouverte.isEmpty) return false;
    final qui = [
      '${data['de'] ?? ''}'.trim(),
      '${data['from'] ?? ''}'.trim(),
      '${data['pseudo'] ?? ''}'.trim(),
      message.notification?.title?.trim() ?? '',
      '${data['title'] ?? ''}'.trim(),
    ];
    return qui.any((n) => n.isNotEmpty && n == ouverte);
  }

  /// Combien de temps deux annonces identiques comptent pour une seule.
  ///
  /// Le même message peut arriver DEUX FOIS : par la socket, et par Firebase
  /// si le serveur pousse aussi. Sans garde, le volet en montrerait deux.
  static const Duration kMemeAnnonce = Duration(seconds: 30);

  /// Ce qui vient d'être posé, et quand.
  static final Map<String, DateTime> _posees = {};

  /// Le numéro de la dernière annonce de chaque sujet, pour l'effacer seule.
  static final Map<String, int> _numerosParSujet = {};

  /// LE NUMÉRO D'UN SUJET NE CHANGE PAS, et c'est ce qui empêche les
  /// doublons.
  ///
  /// Le serveur prévient DEUX fois quand l'application est ouverte : par la
  /// socket et par une push (`_notify_user` fait les deux, sans condition).
  /// Deux numéros auraient donné deux cartes dans le volet pour un seul
  /// message. Avec le même, la seconde remplace la première — et une
  /// conversation n'a jamais qu'une carte, comme dans les autres
  /// messageries.
  ///
  /// Un hachage à nous, et non `hashCode` : celui de Dart n'est pas garanti
  /// d'un isolat à l'autre, et les messages reçus en arrière-plan arrivent
  /// précisément dans un autre isolat.
  static int numeroDuSujet(String sujet) {
    var h = 2166136261;
    for (final c in sujet.codeUnits) {
      h = ((h ^ c) * 16777619) & 0x7fffffff;
    }
    return h % 100000;
  }

  /// Vrai si la même annonce vient d'être posée — et la retient sinon.
  static bool _dejaPosee(String cle) {
    final maintenant = DateTime.now();
    _posees.removeWhere((_, t) => maintenant.difference(t) > kMemeAnnonce);
    if (_posees.containsKey(cle)) return true;
    _posees[cle] = maintenant;
    return false;
  }

  /// Pour les essais : on repart d'un volet vierge.
  @visibleForTesting
  static void oublieLesAnnonces() {
    _posees.clear();
    _numerosParSujet.clear();
  }

  /// Les sujets dont une annonce attend dans le volet — pour les essais.
  @visibleForTesting
  static Iterable<String> get sujetsEnAttente => _numerosParSujet.keys;

  /// Efface l'annonce d'UN sujet : sa conversation ou sa partie vient d'être
  /// ouverte, donc lue.
  static Future<void> efface(String sujet) async {
    final numero = _numerosParSujet.remove(sujet);
    _posees.removeWhere((cle, _) => cle.startsWith('$sujet|'));
    if (numero == null) return;
    try {
      await _local.cancel(numero);
    } catch (_) {
      // Une notification qui s'efface mal ne doit pas gêner le jeu.
    }
  }

  /// Annonce un message reçu PAR LA SOCKET, application vivante.
  static Future<void> montreMessage({
    required String de,
    required String texte,
  }) async {
    if (!annonceDepuisLaSocket(
      de: de,
      auPremierPlan: _auPremierPlan,
      conversationOuverte: EcranCourant.conversation,
    )) {
      return;
    }
    if (texte.trim().isEmpty) return;
    await _pose(de.trim(), texte.trim(), sujet: 'conv:${de.trim()}');
  }

  /// Affiche une notification. Reprend l'icône, le salon et l'importance du
  /// service Java de Kivy.
  static Future<void> show(RemoteMessage message) async {
    // Déjà sous les yeux : rien à annoncer, on y est.
    if (_auPremierPlan && dejaSousLesYeux(message)) return;
    final content = contentOf(message);
    if (!hasSomethingToSay(content)) return;
    await _pose(content.title, content.body, sujet: sujetDe(message));
  }

  /// Pose une notification dans le volet — le seul endroit qui le fasse.
  static Future<void> _pose(String titre, String corps, {String? sujet}) async {
    if (_dejaPosee('${sujet ?? ''}|$titre|$corps')) return;
    final numero = sujet == null
        ? DateTime.now().millisecondsSinceEpoch % 100000
        : numeroDuSujet(sujet);
    if (sujet != null) _numerosParSujet[sujet] = numero;
    try {
      await _prepareChannel();
      await _local.show(
        numero,
        titre,
        corps,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            kChannelId,
            kChannelName,
            importance: Importance.high,
            priority: Priority.high,
            icon: 'notif_icon',
            // Le salon décide sur Android 8 et au-delà ; avant, c'est cette
            // ligne-ci. Les deux disent la même chose.
            sound: RawResourceAndroidNotificationSound(kChannelSound),
          ),
        ),
      );
    } catch (_) {
      // Ne jamais planter à cause d'une notification — comme le service Java.
    }
  }

  static bool _channelReady = false;

  static Future<void> _prepareChannel() async {
    if (_channelReady) return;
    await _local.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('notif_icon'),
      ),
    );
    final android = _local
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    for (final vieux in kLegacyChannelIds) {
      await android?.deleteNotificationChannel(vieux);
    }
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        kChannelId,
        kChannelName,
        importance: Importance.high,
        sound: RawResourceAndroidNotificationSound(kChannelSound),
      ),
    );
    _channelReady = true;
  }
}
