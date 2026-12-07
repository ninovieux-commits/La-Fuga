/// Partie en ligne : relie les événements Socket.IO au contrôleur de jeu.
///
/// Pas d'import Flutter : la logique d'une partie en ligne se teste sans
/// interface, en lui envoyant des événements à la main.
///
/// Règle constante : **ce qui arrive du réseau passe par les mêmes contrôles
/// que ce qui est joué à la main**. Un coup adverse est résolu en coup légal,
/// puis appliqué par le contrôleur, qui juge les fins de partie exactement
/// comme pour un coup local.
library;

import 'dart:async';

import '../engine/board.dart';
import '../engine/move_generator.dart';
import '../engine/piece.dart';
import '../engine/random_fuga.dart';
import '../net/socket_client.dart';
import 'clock.dart';
import 'last_move.dart';
import 'move_controller.dart';

/// Informations d'ouverture d'une partie, telles que `partie_trouvee` les
/// donne.
final class OnlineGameInfo {
  const OnlineGameInfo({
    required this.gameId,
    required this.myCamp,
    required this.opponent,
    required this.opponentMelo,
    required this.objectif,
    required this.cadence,
    this.randomCode,
  });

  final String gameId;

  /// Camp que je joue.
  final Camp myCamp;

  final String opponent;
  final int opponentMelo;

  /// `partie` pour une partie unique, sinon un nombre de points.
  final String objectif;

  final String cadence;

  /// Code Random Fuga, quand la partie part d'une position tirée au sort.
  final String? randomCode;

  /// Lit un payload `partie_trouvee`.
  factory OnlineGameInfo.fromEvent(Map<String, dynamic> d) => OnlineGameInfo(
    gameId: (d['game_id'] ?? '').toString(),
    myCamp: Camp.fromWire((d['couleur'] ?? 'Blanc').toString()),
    opponent: (d['adversaire'] ?? '').toString(),
    opponentMelo: (d['adversaire_melo'] as num?)?.toInt() ?? 1500,
    objectif: (d['objectif'] ?? 'partie').toString(),
    cadence: (d['cadence'] ?? '').toString(),
    randomCode: d['random_code'] as String?,
  );
}

/// Ce qui peut changer et que l'interface doit refléter.
enum OnlineEvent {
  /// Le plateau a bougé (coup local ou adverse).
  boardChanged,

  /// La partie est terminée.
  gameOver,

  /// L'adversaire a proposé la nulle.
  drawOffered,

  /// L'adversaire s'est déconnecté, ou est revenu.
  opponentPresence,

  /// Nouveau message dans le chat de partie.
  chat,

  /// Le mélo a été mis à jour en fin de partie.
  meloUpdated,

  /// Le match continue, ou se termine.
  matchProgress,

  /// La partie suivante du match a commencé.
  nextGameStarted,
}

/// Une partie jouée en ligne.
class OnlineGame {
  OnlineGame({
    required this.socket,
    required this.info,
    required Cadence cadence,
    this.onChanged,
  }) : _cadence = cadence,
       clock = GameClock(cadence),
       startBoard = _boardFor(info),
       game = MoveController(board: _boardFor(info)) {
    _bind();
    _startTicking();
  }

  /// Plateau de départ d'une partie : standard, ou la position tirée au sort.
  ///
  /// Appelé deux fois, et c'est voulu : le contrôleur fait avancer SON plateau
  /// au fil des coups, donc [startBoard] doit en être un autre, sans quoi la
  /// position de départ se mettrait à jour toute seule et on ne pourrait plus
  /// revenir dessus.
  static Board _boardFor(OnlineGameInfo info) => info.randomCode == null
      ? Board.initial()
      : (buildRandomFugaBoard(info.randomCode!) ?? Board.initial());

  /// La position d'où part la partie en cours.
  ///
  /// `game.board` avance avec les coups ; revoir un coup passé demande de
  /// rejouer depuis le début, et donc de savoir où est le début.
  Board startBoard;

  final GameSocket socket;

  /// Partie en cours. Change à chaque partie du match : le serveur renvoie
  /// un nouvel identifiant et inverse les couleurs.
  OnlineGameInfo info;

  MoveController game;
  GameClock clock;
  final Cadence _cadence;

  /// Appelé à chaque changement. Modifiable : la partie peut être créée
  /// avant que l'écran qui l'affiche n'existe.
  void Function(OnlineEvent event)? onChanged;

  Timer? _ticker;

  /// Messages du chat de partie, dans l'ordre.
  final List<({String author, String text})> chat = [];

  /// Verdict de fin de partie, quand il y en a un.
  /// Coup adverse qui vient d'arriver, que l'écran consomme pour l'encadrer,
  /// l'animer et le faire SONNER. `null` quand il n'y a rien de neuf.
  ///
  /// La notation en fait partie : sans elle l'écran n'avait pas de quoi
  /// choisir le son, et le coup de l'adversaire arrivait en silence alors que
  /// celui de Deep Grey, lui, s'entendait.
  ({LastMove? lastMove, List<(Piece, Cell, Cell)> slides, String notation})?
  pendingHighlight;

  String? endReason;
  Camp? loser;

  /// Mélo après la partie, quand le serveur l'a renvoyé.
  int? newMelo;
  int? meloDelta;

  /// CELUI DE L'ADVERSAIRE, que le serveur annonce aussi.
  ///
  /// Il les calcule tous les deux depuis toujours et n'en envoyait qu'un ;
  /// `son_melo` et `son_delta` sont arrivés avec l'historique, qui écrit les
  /// deux côtés. Nuls avec un serveur d'avant — l'historique laisse alors sa
  /// place vide plutôt que de deviner.
  int? newOpponentMelo;
  int? opponentMeloDelta;

  /// Score du match en cours.
  int scoreBlanc = 0;
  int scoreNoir = 0;

  /// Vrai quand le match continue après cette partie.
  bool matchContinues = false;

  /// L'adversaire a-t-il proposé la nulle ?
  bool drawOffered = false;

  /// L'adversaire est-il présent ?
  bool opponentConnected = true;

  /// Délai de grâce annoncé par le serveur, en secondes.
  int? disconnectGrace;

  Camp get myCamp => info.myCamp;
  Camp get opponentCamp => info.myCamp.opposite;

  /// Est-ce à moi de jouer ?
  bool get isMyTurn => !game.gameOver && game.turn == myCamp;

  // ── Réception ─────────────────────────────────────────────────────────────

  /// Ce que cette partie écoute. Nommé une fois pour pouvoir se retirer
  /// exactement : d'autres écrans suivent les mêmes événements, et couper
  /// l'événement entier les rendrait sourds.
  late final Map<String, SocketHandler> _listeners = {
    FugaEvents.coupAdverse: _onOpponentMove,
    FugaEvents.partieTerminee: _onRemoteEnd,
    FugaEvents.nulleProposee: _onDrawOffered,
    FugaEvents.adversaireDeconnecte: _onOpponentGone,
    FugaEvents.adversaireRevenu: _onOpponentBack,
    FugaEvents.chatRecu: _onChat,
    FugaEvents.meloMaj: _onMelo,
    FugaEvents.matchContinue: _onMatchContinue,
    FugaEvents.matchOver: _onMatchOver,
    FugaEvents.adversairePret: _onOpponentReady,
    FugaEvents.etatPartie: _onEtatPartie,
  };

  void _bind() => _listeners.forEach(socket.on);

  /// Applique un coup reçu de l'adversaire.
  ///
  /// La notation est résolue en coup légal : si elle ne correspond à rien, on
  /// l'ignore. Rejouer approximativement un coup adverse désynchroniserait les
  /// deux plateaux sans que personne ne s'en aperçoive.
  void _onOpponentMove(Map<String, dynamic> d) {
    if (game.gameOver) return;
    final notation = (d['notation'] ?? '').toString();
    final move = resolveNotation(game.board, game.turn, notation);
    if (move == null) return;

    final before = game.board.clone();
    final result = game.applyGeneratedMove(move);

    // Coup de l'adversaire : l'écran le met en évidence et le fait glisser,
    // comme Kivy anime `_apply_remote_move`.
    pendingHighlight = (
      // Reconstruite depuis la notation reçue, comme chez Kivy
      // (`_on_coup_adverse` rappelle `_build_highlight_from_notation`).
      lastMove: lastMoveFromNotation(notation, before, game.board),
      slides: result.slides,
      notation: notation,
    );

    // Le serveur relaie le temps restant de l'adversaire.
    final clockAdverse = (d['clock_adverse'] as num?)?.toInt();
    clock.setRemaining(opponentCamp, clockAdverse);

    if (result.effect == ControllerEffect.gameOver) {
      _finish(result.endReason, result.loser, notifyServer: false);
    } else {
      _notify(OnlineEvent.boardChanged);
    }
  }

  /// Cette annonce parle-t-elle d'une AUTRE partie que celle que je joue ?
  ///
  /// Ce n'est pas de la précaution gratuite : le serveur garde désormais en
  /// base le verdict d'une partie perdue pendant une déconnexion, et le
  /// rejoue au retour. Si une nouvelle partie a commencé entre-temps, cette
  /// fin-là ne la concerne pas — et la terminer, ou lui coller le mélo de la
  /// précédente, serait pire que le bug qu'on répare.
  ///
  /// Une annonce sans identifiant passe : le serveur n'en met pas partout, et
  /// refuser par défaut couperait des fins légitimes.
  bool _pourUneAutrePartie(Map<String, dynamic> d) {
    final annoncee = (d['game_id'] ?? '').toString();
    return annoncee.isNotEmpty && annoncee != info.gameId;
  }

  void _onRemoteEnd(Map<String, dynamic> d) {
    if (game.gameOver) return;
    if (_pourUneAutrePartie(d)) return;
    final method = (d['methode'] ?? '').toString();
    final loserColor = d['loser_color'] as String?;
    _finish(
      method,
      loserColor == null ? null : Camp.fromWire(loserColor),
      notifyServer: false,
    );
  }

  void _onDrawOffered(Map<String, dynamic> d) {
    drawOffered = true;
    _notify(OnlineEvent.drawOffered);
  }

  void _onOpponentGone(Map<String, dynamic> d) {
    opponentConnected = false;
    disconnectGrace = (d['delai'] as num?)?.toInt();
    _notify(OnlineEvent.opponentPresence);
  }

  void _onOpponentBack(Map<String, dynamic> d) {
    opponentConnected = true;
    disconnectGrace = null;
    _notify(OnlineEvent.opponentPresence);
  }

  void _onChat(Map<String, dynamic> d) {
    chat.add((author: info.opponent, text: (d['texte'] ?? '').toString()));
    _notify(OnlineEvent.chat);
  }

  void _onMelo(Map<String, dynamic> d) {
    if (_pourUneAutrePartie(d)) return;
    newMelo = (d['mon_melo'] as num?)?.toInt();
    meloDelta = (d['delta'] as num?)?.toInt();
    newOpponentMelo = (d['son_melo'] as num?)?.toInt();
    opponentMeloDelta = (d['son_delta'] as num?)?.toInt();
    _notify(OnlineEvent.meloUpdated);
  }

  /// L'ÉTAT DE LA PARTIE, APRÈS UNE RECONNEXION.
  ///
  /// Le serveur l'envoie au joueur qui revient : tous les coups joués depuis
  /// le début, et ce qu'il reste aux deux pendules. Personne ne l'écoutait —
  /// l'application gardait donc le plateau et les chronos qu'elle avait au
  /// moment où le réseau a lâché, et les coups joués pendant ce temps
  /// n'existaient pas pour elle. Kivy, lui, le rejouait (`_on_etat_partie`).
  ///
  /// On rejoue depuis la position de départ plutôt que d'ajouter la fin :
  /// c'est la seule façon d'être sûr d'arriver à la position du serveur,
  /// quoi qu'on ait manqué.
  void _onEtatPartie(Map<String, dynamic> d) {
    final texte = '${d['moves_text'] ?? ''}';
    final notations = [
      for (final n in texte.split('\n'))
        if (n.trim().isNotEmpty) n.trim(),
    ];
    final neuf = MoveController(board: _boardFor(info));
    for (final n in notations) {
      final coup = resolveNotation(neuf.board, neuf.turn, n);
      // Une notation qu'on ne sait pas rejouer arrête la reconstruction : la
      // suite se jouerait sur une position fausse, ce qui est pire que de
      // garder celle qu'on avait.
      if (coup == null) return;
      neuf.applyGeneratedMove(coup);
    }
    game = neuf;
    pendingHighlight = null;
    final blanc = (d['clock_blanc'] as num?)?.toInt();
    final noir = (d['clock_noir'] as num?)?.toInt();
    if (blanc != null) clock.setRemaining(Camp.blanc, blanc);
    if (noir != null) clock.setRemaining(Camp.noir, noir);
    _notify(OnlineEvent.boardChanged);
  }

  void _onMatchContinue(Map<String, dynamic> d) {
    _readScore(d);
    matchContinues = true;
    _notify(OnlineEvent.matchProgress);
  }

  void _onMatchOver(Map<String, dynamic> d) {
    if (_pourUneAutrePartie(d)) return;
    _readScore(d);
    matchContinues = false;
    _notify(OnlineEvent.matchProgress);
  }

  void _readScore(Map<String, dynamic> d) {
    scoreBlanc = (d['score_blanc'] as num?)?.toInt() ?? scoreBlanc;
    scoreNoir = (d['score_noir'] as num?)?.toInt() ?? scoreNoir;
  }

  // ── Émission ──────────────────────────────────────────────────────────────

  /// Traite un appui du joueur local et transmet le coup s'il est validé.
  ControllerResult tapCell(Cell cell) {
    if (!isMyTurn) return const ControllerResult(ControllerEffect.none);
    final result = game.tapCell(cell);

    if (result.notation != null) _sendMove(result.notation!);
    if (result.effect == ControllerEffect.gameOver) {
      _finish(result.endReason, result.loser, notifyServer: true);
    }
    return result;
  }

  void _sendMove(String notation) {
    socket.jouerCoup(
      gameId: info.gameId,
      notation: notation,
      clockBlanc: clock.remainingFor(Camp.blanc),
      clockNoir: clock.remainingFor(Camp.noir),
      // Le serveur lit « clock_me » : sans cette clé, il relaie null et la
      // synchronisation d'horloge ne marche pas du tout.
      clockMe: clock.remainingFor(myCamp),
    );
  }

  /// Propose la nulle à l'adversaire.
  void offerDraw() => socket.proposerNulle(info.gameId);

  /// Accepte la nulle proposée.
  void acceptDraw() {
    drawOffered = false;
    _finish('nulle', null, notifyServer: true);
  }

  void declineDraw() {
    drawOffered = false;
    _notify(OnlineEvent.drawOffered);
  }

  /// Abandonne la partie en cours.
  void resign() => _finish('abandon', myCamp, notifyServer: true);

  /// Abandonne tout le match.
  ///
  /// Sert aussi à quitter entre deux parties : `_finish` ne fait alors rien,
  /// la partie étant déjà terminée, mais le serveur est prévenu.
  void resignMatch() {
    socket.abandonnerMatch(info.gameId);
    _finish('abandon', myCamp, notifyServer: false);
  }

  void sendChat(String text) {
    final t = text.trim();
    if (t.isEmpty) return;
    socket.chat(info.gameId, t);
    chat.add((author: 'moi', text: t));
    _notify(OnlineEvent.chat);
  }

  /// L'adversaire a-t-il annoncé être prêt pour la partie suivante ?
  bool opponentReady = false;

  /// Ai-je annoncé être prêt ?
  bool readySent = false;

  void _onOpponentReady(Map<String, dynamic> d) {
    opponentReady = true;
    _notify(OnlineEvent.matchProgress);
  }

  /// Signale au serveur qu'on est prêt pour la partie suivante du match.
  ///
  /// Rien ne repart localement : quand LES DEUX joueurs sont prêts, le serveur
  /// renvoie `partie_trouvee`, couleurs inversées.
  void readyForNext() {
    if (readySent) return;
    readySent = true;
    socket.pretPartieSuivante(info.gameId);
    _notify(OnlineEvent.matchProgress);
  }

  /// Score du match, quand il y en a un à montrer.
  String get scoreLine {
    if (scoreBlanc == 0 && scoreNoir == 0) return '';
    final mine = myCamp == Camp.blanc ? scoreBlanc : scoreNoir;
    final theirs = myCamp == Camp.blanc ? scoreNoir : scoreBlanc;
    return '  ·  $mine - $theirs';
  }

  /// Démarre la partie suivante du match, telle que le serveur l'annonce.
  ///
  /// Le score du match est conservé — c'est le serveur qui le tient — mais
  /// tout le reste repart à neuf, y compris le camp, qui a changé.
  void startNextGame(OnlineGameInfo next) {
    _ticker?.cancel();
    info = next;
    startBoard = _boardFor(next);
    game = MoveController(board: _boardFor(next));
    clock = GameClock(_cadence);
    endReason = null;
    loser = null;
    drawOffered = false;
    matchContinues = false;
    opponentReady = false;
    readySent = false;
    newMelo = null;
    meloDelta = null;
    newOpponentMelo = null;
    opponentMeloDelta = null;
    chat.clear();
    _startTicking();
    _notify(OnlineEvent.nextGameStarted);
  }

  // ── Chrono ────────────────────────────────────────────────────────────────

  void _startTicking() {
    if (clock.isUnlimited) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (game.gameOver) return;
      final flagged = clock.tick(game.turn);
      if (flagged == null) {
        _notify(OnlineEvent.boardChanged);
        return;
      }
      // Je ne déclare la perte au temps que pour MON horloge : pour celle de
      // l'adversaire, sa machine fait foi et j'attends son signal.
      if (flagged != myCamp) {
        _notify(OnlineEvent.boardChanged);
        return;
      }
      _finish('temps', myCamp, notifyServer: true);
    });
  }

  // ── Fin de partie ─────────────────────────────────────────────────────────

  void _finish(String? reason, Camp? loserCamp, {required bool notifyServer}) {
    if (endReason != null) return; // une seule fin
    game.gameOver = true;
    endReason = reason;
    loser = loserCamp;
    _ticker?.cancel();

    // On ne renvoie rien au serveur quand la fin découle d'un signal qu'on
    // vient de recevoir : l'adversaire le sait déjà.
    if (notifyServer) {
      socket.finPartie(
        gameId: info.gameId,
        methode: reason ?? 'abandon',
        loserColor: loserCamp?.wire,
      );
    }
    _notify(OnlineEvent.gameOver);
  }

  void _notify(OnlineEvent event) => onChanged?.call(event);

  void dispose() {
    _ticker?.cancel();
    _listeners.forEach(socket.off);
  }
}
