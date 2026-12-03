/// Les messages privés, en direct, pour toute l'application.
///
/// Un seul point d'écoute : le menu y prend sa pastille, l'écran de partie la
/// sienne, et la conversation ouverte y prend les messages à afficher. Chacun
/// s'abonnait auparavant à `message_recu` de son côté — et comme la connexion
/// ne gardait qu'un écouteur par événement, ouvrir la boîte rendait le menu
/// sourd et la refermer coupait tout le monde. Il fallait quitter l'écran et y
/// revenir pour voir un message arriver.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../game/enveloppe.dart';
import '../i18n/translations.dart';
import 'messages.dart';
import 'push_notifications.dart';
import 'online_client.dart';
import 'socket_client.dart';

/// Un message qui vient d'arriver.
///
/// [quand] est l'heure du serveur, quand il la donne : un message arrivé en
/// direct doit pouvoir dire la sienne sans attendre la relecture.
typedef IncomingMessage = ({String from, String text, DateTime? quand});

/// Un message que je viens d'envoyer, et à qui.
typedef OutgoingMessage = ({String to, String text});

/// Ce que l'application sait des messages non lus, à l'instant.
class MessageHub extends ChangeNotifier {
  /// Non-lus par correspondant.
  final Map<String, int> _unread = {};

  final StreamController<IncomingMessage> _incoming =
      StreamController<IncomingMessage>.broadcast();

  /// Les messages au fil de l'eau — ce que suit une conversation ouverte.
  Stream<IncomingMessage> get incoming => _incoming.stream;

  final StreamController<OutgoingMessage> _outgoing =
      StreamController<OutgoingMessage>.broadcast();

  /// Ce que J'ÉCRIS, d'où que je l'écrive.
  ///
  /// Les messages reçus passaient déjà par un point unique ; les miens, non :
  /// la bande de la partie ne voyait que ceux écrits depuis le plateau, et un
  /// mot tapé dans la boîte de messages n'y paraissait jamais. Nino : « il
  /// est écrit d'un autre endroit mais doit être traité de la même manière. »
  ///
  /// L'annonce part AVANT la réponse du serveur, comme la bulle qu'elle fait
  /// paraître : l'aller-retour ne doit pas se faire attendre.
  Stream<OutgoingMessage> get outgoing => _outgoing.stream;

  /// Annonce un message que je viens de confier au serveur.
  void noteEnvoi(String to, String text) {
    if (to.trim().isEmpty || text.isEmpty) return;
    _outgoing.add((to: to, text: text));
  }

  /// Nombre total de messages non lus.
  int get total => _unread.values.fold(0, (a, b) => a + b);

  bool get hasUnread => _unread.values.any((n) => n > 0);

  int unreadFrom(String? pseudo) => pseudo == null ? 0 : (_unread[pseudo] ?? 0);

  /// Y a-t-il un message non lu de cette personne ? C'est la question que
  /// pose l'écran de partie : sa pastille ne s'allume que pour l'adversaire.
  bool hasUnreadFrom(String? pseudo) => unreadFrom(pseudo) > 0;

  RealtimeSocket? _socket;

  /// Écoute la connexion temps réel. Idempotent.
  void attach(RealtimeSocket? socket) {
    if (identical(socket, _socket)) return;
    detach();
    _socket = socket;
    socket?.on(FugaEvents.messageRecu, receive);
  }

  void detach() {
    _socket?.off(FugaEvents.messageRecu, receive);
    _socket = null;
  }

  /// Prend en compte un `message_recu`.
  ///
  /// C'est ce que la connexion appelle, et le seul point d'entrée : un test
  /// peut donc simuler un message sans serveur ni socket.
  void receive(Map<String, dynamic> data) {
    final from = '${data['de'] ?? ''}'.trim();
    if (from.isEmpty) return;
    final texte = '${data['texte'] ?? ''}';
    _unread[from] = (_unread[from] ?? 0) + 1;
    _incoming.add((
      from: from,
      text: texte,
      quand: dateDuMessage(data['created_at']),
    ));
    notifyListeners();
    // ET LE VOLET EN GARDE UNE TRACE. Nino : « je crois que les notifs se
    // perdent lorsque l'App est ouverte et en arrière-plan. [...] une
    // solution pourrait être de recevoir et garder les notifs même lorsque
    // l'on est sur l'App. »
    //
    // Tant que l'application vit, sa socket reste ouverte et le message
    // arrive PAR LÀ : il ne passe par aucune notification, et il n'y a rien
    // à retrouver en revenant. On la pose donc soi-même, sauf si la
    // conversation est sous les yeux.
    unawaited(
      PushNotifications.montreMessage(
        de: from,
        // Une enveloppe n'a pas de texte : elle se dit en toutes lettres,
        // comme dans la liste des conversations.
        texte: texte.trim() == kJetonEnveloppe
            ? T('a envoyé une enveloppe')
            : texte,
      ),
    );
  }

  /// Relit les non-lus auprès du serveur.
  ///
  /// À l'ouverture et au retour au premier plan : un message reçu pendant que
  /// l'application dormait n'est passé par aucun événement.
  Future<void> refresh(OnlineClient client) async {
    if (!client.isLoggedIn) {
      clear();
      return;
    }
    // La précédente n'est pas revenue : on ne double pas la mise. Sur un
    // réseau lent, un battement de quatre secondes empilerait les requêtes.
    if (_refreshing) return;
    _refreshing = true;
    try {
      await _refresh(client);
    } finally {
      _refreshing = false;
    }
  }

  bool _refreshing = false;

  Future<void> _refresh(OnlineClient client) async {
    final r = await client.listConversations();
    if (!r.isOk) return;
    final rows = r.get<List<dynamic>>('conversations') ?? const [];
    final fresh = <String, int>{};
    for (final row in rows) {
      if (row is! Map) continue;
      final c = Conversation.fromJson(Map<String, dynamic>.from(row));
      if (c.unread > 0) fresh[c.pseudo] = c.unread;
    }
    if (mapEquals(fresh, _unread)) return;
    _unread
      ..clear()
      ..addAll(fresh);
    notifyListeners();
  }

  /// La conversation avec [pseudo] vient d'être lue.
  void markRead(String pseudo) {
    // Lu, donc plus rien à annoncer pour LUI — les autres restent.
    unawaited(PushNotifications.efface('conv:$pseudo'));
    if (_unread.remove(pseudo) == null) return;
    notifyListeners();
  }

  /// Plus de compte ouvert : plus rien à signaler.
  void clear() {
    if (_unread.isEmpty) return;
    _unread.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    detach();
    unawaited(_incoming.close());
    unawaited(_outgoing.close());
    super.dispose();
  }
}
