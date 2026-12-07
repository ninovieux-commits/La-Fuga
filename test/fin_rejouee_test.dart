/// Le verdict d'une partie perdue pendant une déconnexion, rejoué au retour.
///
/// Le serveur tranchait, prévenait le gagnant — lui seul — puis effaçait la
/// partie de sa mémoire. Le perdant déconnecté n'apprenait jamais rien : en
/// revenant il retrouvait la partie à l'écran et devait l'abandonner, alors
/// qu'elle était perdue depuis longtemps.
///
/// Il la garde désormais en base et la rejoue à la reconnexion, sous la forme
/// des trois annonces d'une fin normale. Ce qui se vérifie ici, c'est l'autre
/// moitié : qu'une annonce venue du passé ne vienne pas terminer la partie
/// EN COURS, ni lui coller le mélo de la précédente.
library;

import 'package:lafuga/engine/piece.dart';
import 'package:lafuga/game/online_game.dart';
import 'package:lafuga/net/socket_client.dart';
import 'package:test/test.dart';

import 'online_game_test.dart' show FakeSocket, makeGame;

void main() {
  group('Une fin rejouée au retour', () {
    test('termine la partie quand elle la désigne', () {
      final socket = FakeSocket();
      final g = makeGame(socket: socket);

      socket.emit(FugaEvents.partieTerminee, {
        'game_id': 'g1',
        'methode': 'abandon',
        'loser_color': 'Blanc',
      });

      expect(g.game.gameOver, isTrue);
      expect(g.endReason, 'abandon');
      expect(g.loser, Camp.blanc);
      // Rien n'est renvoyé au serveur : il nous l'annonce, il le sait déjà.
      expect(socket.didSend('fin_partie'), isFalse);
    });

    test("ne touche pas à une partie qu'elle ne désigne pas", () {
      final socket = FakeSocket();
      final g = makeGame(socket: socket);

      // Le verdict d'une partie d'avant, servi juste après la reconnexion,
      // alors qu'une nouvelle a déjà commencé.
      socket.emit(FugaEvents.partieTerminee, {
        'game_id': 'une-vieille-partie',
        'methode': 'abandon',
        'loser_color': 'Blanc',
      });

      expect(g.game.gameOver, isFalse);
      expect(g.endReason, isNull);
    });

    test('une annonce sans identifiant passe quand même', () {
      // Le serveur n'en met pas partout, et refuser par défaut couperait des
      // fins parfaitement légitimes.
      final socket = FakeSocket();
      final g = makeGame(socket: socket);

      socket.emit(FugaEvents.partieTerminee, {
        'methode': 'fugue',
        'loser_color': 'Noir',
      });

      expect(g.game.gameOver, isTrue);
      expect(g.endReason, 'fugue');
    });

    test("le mélo d'une autre partie ne s'affiche pas sur celle-ci", () {
      final socket = FakeSocket();
      final g = makeGame(socket: socket);

      socket.emit(FugaEvents.meloMaj, {
        'game_id': 'une-vieille-partie',
        'mon_melo': 1200,
        'delta': -300,
        'son_melo': 1800,
        'son_delta': 300,
      });

      expect(g.newMelo, isNull);
      expect(g.meloDelta, isNull);

      // Celui de la partie en cours, lui, s'affiche.
      socket.emit(FugaEvents.meloMaj, {
        'game_id': 'g1',
        'mon_melo': 1512,
        'delta': 12,
        'son_melo': 1488,
        'son_delta': -12,
      });

      expect(g.newMelo, 1512);
      expect(g.meloDelta, 12);
      expect(g.newOpponentMelo, 1488);
      expect(g.opponentMeloDelta, -12);
    });

    test("le score d'une autre partie ne remplace pas le mien", () {
      final socket = FakeSocket();
      final g = makeGame(socket: socket);

      socket.emit(FugaEvents.matchContinue, {
        'score_blanc': 2,
        'score_noir': 1,
      });
      socket.emit(FugaEvents.matchOver, {
        'game_id': 'une-vieille-partie',
        'score_blanc': 0,
        'score_noir': 6,
      });

      expect(g.scoreBlanc, 2);
      expect(g.scoreNoir, 1);
      expect(g.matchContinues, isTrue, reason: 'le match continue bel et bien');
    });

    test('et le vrai match_over, lui, est entendu', () {
      final socket = FakeSocket();
      final g = makeGame(socket: socket);

      socket.emit(FugaEvents.matchOver, {
        'game_id': 'g1',
        'score_blanc': 3,
        'score_noir': 1,
      });

      expect(g.scoreBlanc, 3);
      expect(g.scoreNoir, 1);
      expect(g.matchContinues, isFalse);
    });

    test('les trois annonces dans la foulée, comme le serveur les rejoue', () {
      final socket = FakeSocket();
      final vus = <OnlineEvent>[];
      final g = makeGame(socket: socket, onChanged: vus.add);

      for (final (event, data) in [
        (
          FugaEvents.partieTerminee,
          {'game_id': 'g1', 'methode': 'abandon', 'loser_color': 'Blanc'},
        ),
        (FugaEvents.meloMaj, {'game_id': 'g1', 'mon_melo': 1488, 'delta': -12}),
        (
          FugaEvents.matchOver,
          {'game_id': 'g1', 'score_blanc': 0, 'score_noir': 2},
        ),
      ]) {
        socket.emit(event, data);
      }

      expect(g.game.gameOver, isTrue);
      expect(g.loser, Camp.blanc, reason: 'la défaite est bien la mienne');
      expect(g.newMelo, 1488);
      expect(g.meloDelta, -12);
      expect(g.scoreNoir, 2);
      expect(g.matchContinues, isFalse);
      expect(vus, contains(OnlineEvent.meloUpdated));
    });
  });
}
