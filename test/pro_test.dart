import 'dart:math';

import 'package:dartcounter/domain/game_config.dart';
import 'package:dartcounter/domain/game_engine.dart';
import 'package:dartcounter/domain/match.dart';
import 'package:dartcounter/domain/match_engine.dart';
import 'package:dartcounter/pro/pro_match.dart';
import 'package:dartcounter/pro/pro_opponent.dart';
import 'package:dartcounter/pro/pro_simulator.dart';
import 'package:flutter_test/flutter_test.dart';

/// Erfundenes Beispiel-Spiel (keine echten Daten).
ProMatch sample() => ProMatch.fromJson({
      'id': 'beispiel',
      'event': 'Beispiel',
      'legsToWin': 2,
      'players': [
        {'name': 'Spieler A'},
        {'name': 'Spieler B', 'average': 95.0},
      ],
      'legs': [
        // A wirft an und gewinnt mit 12 Darts; B hat 3 Aufnahmen.
        {
          'starter': 0,
          'winner': 0,
          'checkoutDarts': 3,
          'visits': [
            [100, 140, 140, 121],
            [60, 100, 45],
          ],
        },
        // B wirft an und gewinnt mit 9 Darts.
        {
          'starter': 1,
          'winner': 1,
          'checkoutDarts': 3,
          'visits': [
            [60, 60],
            [180, 180, 141],
          ],
        },
      ],
    });

ProGameSetup setupFor(ProMatch m, {int proIndex = 1, int legOffset = 0}) =>
    ProGameSetup(
      proMatchId: m.id,
      proIndex: proIndex,
      legOffset: legOffset,
      proName: m.players[proIndex].name,
      roleName: m.players[1 - proIndex].name,
      proAverage: m.averageOf(proIndex),
    );

void main() {
  group('Profi-Daten', () {
    test('Beispiel ist gültig und JSON-Rundreise klappt', () {
      final m = sample();
      expect(m.validate(), isNull);
      final again = ProMatch.fromJson(m.toJson());
      expect(again.validate(), isNull);
      expect(again.legs[1].checkoutDarts, 3);
      expect(m.legScore, [1, 1]);
      expect(m.legs[1].dartsOf(1), 9);
    });

    test('Fehler werden erkannt', () {
      final bad = ProMatch.fromJson({
        'id': 'x',
        'event': '',
        'players': [
          {'name': 'A'},
          {'name': 'B'},
        ],
        'legs': [
          {
            'starter': 0,
            'winner': 0,
            'visits': [
              [180, 180, 100], // Rest 41, nicht ausgecheckt
              [60, 60],
            ],
          },
        ],
      });
      expect(bad.validate(), contains('nicht ausgecheckt'));
    });

    test('Unmögliche Checkout-Darts werden erkannt', () {
      final json = sample().toJson();
      (json['legs'] as List)[1]['checkoutDarts'] = 2; // 141 geht nicht mit 2
      expect(ProMatch.fromJson(json).validate(), contains('141'));
    });

    test('normalized korrigiert unmögliche Checkout-Darts', () {
      final json = sample().toJson();
      (json['legs'] as List)[1]['checkoutDarts'] = 1;
      final fixed = ProMatch.fromJson(json).normalized();
      expect(fixed.legs[1].checkoutDarts, 3);
      expect(fixed.validate(), isNull);
    });

    test('Liste und Einzelspiel lassen sich lesen', () {
      final one = sample().toJson();
      expect(ProMatch.listFromJson(one), hasLength(1));
      expect(ProMatch.listFromJson([one, one]), hasLength(2));
      expect(ProMatch.listFromJson({'matches': [one]}), hasLength(1));
    });
  });

  group('Profi-Gegner', () {
    test('spielt echte Aufnahmen, danach simuliert', () {
      final m = sample();
      final setup = setupFor(m);
      final config = GameConfig(legsToWin: 2, pro: setup);
      final engine = GameEngine(config, ['me', setup.proPlayerId]);
      final pro = ProOpponent(setup, m, seed: 'test');

      // Nutzer wirft langsamer als Spieler A im Original.
      for (var i = 0; i < 3; i++) {
        engine.enterTurn(60);
        final v = pro.next(engine);
        expect(v.simulated, isFalse);
        engine.enterTurn(v.score, darts: v.darts, simulated: v.simulated);
      }
      expect(engine.players[setup.proPlayerId]!.remaining, 501 - 205);
      expect(pro.currentLegSimulated(engine), isFalse);
      expect(pro.originalRoleRemaining(engine, 3), 501 - 380);

      engine.enterTurn(60);
      final v = pro.next(engine);
      expect(v.simulated, isTrue);
      engine.enterTurn(v.score, darts: v.darts, simulated: true);
      expect(pro.currentLegSimulated(engine), isTrue);
      expect(pro.anySimulated(engine), isTrue);
    });

    test('Profi checkt wie im Original aus', () {
      final m = sample();
      final setup = setupFor(m, legOffset: 1);
      final config = GameConfig(pro: setup);
      // Leg 2: B wirft an.
      final engine = GameEngine(config, [setup.proPlayerId, 'me']);
      final pro = ProOpponent(setup, m);
      for (var i = 0; i < 3; i++) {
        final v = pro.next(engine);
        expect(v.simulated, isFalse);
        engine.enterTurn(v.score, darts: v.darts);
        if (engine.isFinished) break;
        engine.enterTurn(26);
      }
      expect(engine.winnerId, setup.proPlayerId);
      expect(engine.dartsThrownBy(setup.proPlayerId), 9);
    });

    test('Legs über das Original hinaus werden simuliert', () {
      final m = sample();
      final setup = setupFor(m, legOffset: 2);
      final engine =
          GameEngine(GameConfig(pro: setup), ['me', setup.proPlayerId]);
      final pro = ProOpponent(setup, m);
      expect(pro.originalLeg(engine), isNull);
      engine.enterTurn(60);
      expect(pro.next(engine).simulated, isTrue);
    });

    test('Simuliert-Kennzeichen übersteht Speichern und Wiederherstellen', () {
      final m = sample();
      final setup = setupFor(m);
      final config = GameConfig(pro: setup);
      final events = [
        GameEvent(seq: 0, playerId: 'me', turnScore: 60, at: DateTime(2026)),
        GameEvent(
            seq: 1,
            playerId: setup.proPlayerId,
            turnScore: 81,
            turnDarts: 3,
            simulated: true,
            at: DateTime(2026)),
      ];
      final match = Match(
          id: 'x',
          config: config,
          playerIds: ['me', setup.proPlayerId],
          events: events,
          startedAt: DateTime(2026));
      final back = Match.fromJson(match.toJson());
      expect(back.config.pro?.proName, 'Spieler B');
      final engine = MatchEngine.replay(back) as GameEngine;
      expect(engine.turns[1].simulated, isTrue);
      expect(engine.turns[0].simulated, isFalse);
    });
  });

  group('Simulation', () {
    for (final target in [45.0, 70.0, 95.0, 105.0]) {
      test('trifft den Schnitt $target ungefähr', () {
        final sim = ProSimulator.forAverage(target);
        final measured = sim.measureAverage(legs: 400, seed: 99);
        expect(measured, closeTo(target, target * 0.06));
      });
    }

    test('Aufnahmen sind gültig und enden nie auf Rest 1', () {
      final sim = ProSimulator.forAverage(90);
      final engine = GameEngine(const GameConfig(), ['p']);
      final rnd = Random(5);
      var guard = 0;
      while (!engine.isFinished && guard++ < 100) {
        final v = sim.visit(engine.players['p']!.remaining,
            rnd);
        engine.enterTurn(v.scored, darts: v.checkout ? v.dartCount : 3);
      }
      expect(engine.isFinished, isTrue);
    });
  });
}
