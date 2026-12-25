import 'package:dartcounter/domain/checkout.dart';
import 'package:dartcounter/domain/cricket_engine.dart';
import 'package:dartcounter/domain/dart_throw.dart';
import 'package:dartcounter/domain/game_config.dart';
import 'package:dartcounter/domain/game_engine.dart';
import 'package:dartcounter/domain/match.dart';
import 'package:dartcounter/domain/match_engine.dart';
import 'package:dartcounter/domain/statistics.dart';
import 'package:flutter_test/flutter_test.dart';

DartThrow t(int n) => DartThrow(n, 3);
DartThrow d(int n) => DartThrow(n, 2);
DartThrow single(int n) => DartThrow(n, 1);

void throwAll(MatchEngine e, List<DartThrow> darts) {
  for (final x in darts) {
    e.throwDart(x);
  }
}

void main() {
  group('Grundregeln', () {
    test('Punkte werden abgezogen und Spieler wechselt nach 3 Darts', () {
      final e = GameEngine(const GameConfig(startScore: 501), ['a', 'b']);
      throwAll(e, [t(20), t(20), t(20)]);
      expect(e.players['a']!.remaining, 321);
      expect(e.currentPlayerId, 'b');
    });

    test('Bust bei Überwerfen setzt Rest zurück', () {
      final e = GameEngine(
          const GameConfig(startScore: 301, doubleOut: true), ['a', 'b']);
      throwAll(e, [t(20), t(20), t(20)]); // 121
      throwAll(e, [single(1), single(1), single(1)]); // b
      throwAll(e, [t(20), t(20)]); // 121 - 120 = 1 -> bust (Double-Out)
      expect(e.players['a']!.remaining, 121);
      expect(e.turns[2].bust, isTrue);
      expect(e.currentPlayerId, 'b');
    });

    test('Double-Out: Rest 0 ohne Doppel ist Bust', () {
      final e = GameEngine(const GameConfig(startScore: 301), ['a']);
      throwAll(e, [t(20), t(20), t(20)]); // 121
      throwAll(e, [t(20), t(17), single(10)]); // 0 mit Single -> Bust
      expect(e.players['a']!.remaining, 121);
      expect(e.isFinished, isFalse);
    });

    test('Double-Out: Checkout mit Doppel gewinnt', () {
      final e = GameEngine(const GameConfig(startScore: 301), ['a']);
      throwAll(e, [t(20), t(20), t(20)]); // 121
      throwAll(e, [t(20), t(11), d(14)]); // 121 -> 0
      expect(e.isFinished, isTrue);
      expect(e.winnerId, 'a');
      expect(e.turns.last.checkout, isTrue);
    });

    test('Single-Out: Rest 0 mit Single gewinnt, Rest 1 ist erlaubt', () {
      final e = GameEngine(
          const GameConfig(startScore: 301, doubleOut: false), ['a']);
      throwAll(e, [t(20), t(20), t(20)]); // 121
      throwAll(e, [t(20), t(20)]); // 1
      expect(e.players['a']!.remaining, 1);
      e.throwDart(single(1));
      expect(e.winnerId, 'a');
    });

    test('Double-In: Punkte zählen erst ab dem ersten Doppel', () {
      final e = GameEngine(
          const GameConfig(startScore: 301, doubleIn: true), ['a']);
      throwAll(e, [t(20), d(10), t(20)]); // 0 + 20 + 60
      expect(e.players['a']!.remaining, 221);
      expect(e.players['a']!.opened, isTrue);
    });

    test('Double-In: ohne Doppel bleibt der Rest', () {
      final e = GameEngine(
          const GameConfig(startScore: 301, doubleIn: true), ['a', 'b']);
      throwAll(e, [t(20), t(20), t(20)]);
      expect(e.players['a']!.remaining, 301);
      expect(e.players['a']!.opened, isFalse);
    });

    test('Bull zählt als Doppel zum Auschecken', () {
      final e = GameEngine(const GameConfig(startScore: 301), ['a']);
      throwAll(e, [t(20), t(20), t(20)]); // 121
      throwAll(e, [t(20), t(17)]); // 10? -> 121-60-51 = 10
      e.throwDart(d(5));
      expect(e.winnerId, 'a');

      final e2 = GameEngine(const GameConfig(startScore: 301), ['a']);
      throwAll(e2, [t(20), t(20), t(20)]); // 121
      throwAll(e2, [t(20), single(11), d(25)]); // 121-60-11-50 = 0
      expect(e2.winnerId, 'a');
    });
  });

  group('Legs', () {
    test('First to 2: neues Leg, Anwurf wechselt', () {
      final e = GameEngine(
          const GameConfig(startScore: 301, legsToWin: 2), ['a', 'b']);
      // Leg 1: a checkt 301 in 6 Darts aus.
      throwAll(e, [t(20), t(20), t(20)]);
      throwAll(e, [single(1), single(1), single(1)]);
      throwAll(e, [t(20), t(11), d(14)]);
      expect(e.players['a']!.legsWon, 1);
      expect(e.isFinished, isFalse);
      expect(e.legs.length, 2);
      expect(e.currentPlayerId, 'b'); // b beginnt Leg 2
      expect(e.players['a']!.remaining, 301);
      expect(e.players['b']!.remaining, 301);
    });
  });

  group('Replay', () {
    test('Ereignisprotokoll ergibt denselben Stand', () {
      final darts = [t(20), t(20), t(20), single(5), d(3), t(1)];
      final match = Match(
        id: 'm',
        config: const GameConfig(startScore: 501),
        playerIds: const ['a', 'b'],
        events: [
          for (var i = 0; i < darts.length; i++)
            GameEvent(
                seq: i,
                playerId: i < 3 ? 'a' : 'b',
                dart: darts[i],
                at: DateTime(2026)),
        ],
        startedAt: DateTime(2026),
      );
      final json = match.toJson();
      final copy = Match.fromJson(json);
      final e = GameEngine.replay(copy);
      expect(e.players['a']!.remaining, 321);
      expect(e.players['b']!.remaining, 501 - 5 - 6 - 3);
    });
  });

  group('Checkout', () {
    test('Bekannte Finishes', () {
      expect(Checkout.suggest(170)!.map((x) => x.label).toList(),
          ['T20', 'T20', 'Bull']);
      expect(Checkout.suggest(40)!.map((x) => x.label).toList(), ['D20']);
      expect(Checkout.suggest(100)!.length, 2);
      expect(Checkout.suggest(169), isNull);
      expect(Checkout.suggest(159), isNull);
      expect(Checkout.suggest(1), isNull);
      expect(Checkout.suggest(2)!.map((x) => x.label).toList(), ['D1']);
    });

    test('Begrenzte Darts', () {
      expect(Checkout.suggest(100, maxDarts: 1), isNull);
      expect(Checkout.suggest(50, maxDarts: 1)!.single.label, 'Bull');
    });
  });

  group('Statistik', () {
    test('Schnitt, Checkout und Siege', () {
      final darts = [
        t(20), t(20), t(20), // a: 180
        single(1), single(1), single(1), // b: 3
        t(20), t(11), d(14), // a: 121 Checkout
      ];
      final players = ['a', 'b', 'a', 'a', 'b', 'b', 'a', 'a', 'a'];
      final match = Match(
        id: 'm',
        config: const GameConfig(startScore: 301),
        playerIds: const ['a', 'b'],
        events: [
          for (var i = 0; i < darts.length; i++)
            GameEvent(
                seq: i,
                playerId: players[i],
                dart: darts[i],
                at: DateTime(2026)),
        ],
        startedAt: DateTime(2026),
        finishedAt: DateTime(2026),
        winnerId: 'a',
      );
      final a = PlayerStats.compute('a', [match]);
      expect(a.matchesWon, 1);
      expect(a.average, closeTo(150.5, 0.01)); // 301 Punkte / 6 Darts * 3
      expect(a.count180, 1);
      expect(a.highestCheckout, 121);
      expect(a.checkoutsHit, 1);
      expect(a.checkoutChances, 1);
      expect(a.bestLegDarts, 6);

      final b = PlayerStats.compute('b', [match]);
      expect(b.matchesWon, 0);
      expect(b.average, closeTo(3, 0.01));
    });
  });

  group('Eingabe pro Aufnahme', () {
    test('Summe wird abgezogen, Spieler wechselt', () {
      final e = GameEngine(const GameConfig(startScore: 501), ['a', 'b']);
      e.enterTurn(100);
      expect(e.players['a']!.remaining, 401);
      expect(e.currentPlayerId, 'b');
      expect(e.dartsThrownBy('a'), 3);
    });

    test('Unmögliche Summen werden abgelehnt', () {
      final e = GameEngine(const GameConfig(startScore: 501), ['a']);
      expect(e.validateTurnScore(179), isNotNull);
      expect(e.validateTurnScore(181), isNotNull);
      expect(() => e.enterTurn(179), throwsArgumentError);
    });

    test('Bust und Checkout mit Dartanzahl', () {
      final e = GameEngine(const GameConfig(startScore: 301), ['a']);
      e.enterTurn(180); // 121
      e.enterTurn(120); // 1 -> Bust bei Double-Out
      expect(e.players['a']!.remaining, 121);
      expect(e.turns.last.bust, isTrue);
      expect(e.possibleCheckoutDarts(121), [3]);
      e.enterTurn(121, darts: 3);
      expect(e.winnerId, 'a');
      expect(e.dartsThrownBy('a'), 9);
    });

    test('Mischen von Dart- und Aufnahme-Eingabe über Replay', () {
      final match = Match(
        id: 'm',
        config: const GameConfig(startScore: 301),
        playerIds: const ['a'],
        events: [
          GameEvent(seq: 0, playerId: 'a', turnScore: 140, turnDarts: 3, at: DateTime(2026)),
          GameEvent(seq: 1, playerId: 'a', dart: t(20), at: DateTime(2026)),
        ],
        startedAt: DateTime(2026),
      );
      final copy = Match.fromJson(match.toJson());
      final e = MatchEngine.replay(copy) as GameEngine;
      expect(e.players['a']!.remaining, 101);
      expect(e.dartsInCurrentTurn, 1);
    });

    test('Double-In: Aufnahme > 0 öffnet', () {
      final e = GameEngine(
          const GameConfig(startScore: 301, doubleIn: true), ['a']);
      e.enterTurn(0);
      expect(e.players['a']!.opened, isFalse);
      e.enterTurn(60);
      expect(e.players['a']!.opened, isTrue);
      expect(e.players['a']!.remaining, 241);
    });
  });

  group('Cricket', () {
    const standard = GameConfig(mode: GameMode.cricket);
    const cut = GameConfig(
        mode: GameMode.cricket, cricketScoring: CricketScoring.cutThroat);

    test('Schließen und Pluspunkte (Standard)', () {
      final e = CricketEngine(standard, ['a', 'b']);
      throwAll(e, [t(20), t(20), single(5)]); // zu + 60 Punkte
      expect(e.players['a']!.isClosed(20), isTrue);
      expect(e.players['a']!.points, 60);
      expect(e.currentPlayerId, 'b');
      expect(e.turns.first.marks, 6);
    });

    test('Keine Punkte, wenn alle Gegner zu haben', () {
      final e = CricketEngine(standard, ['a', 'b']);
      throwAll(e, [t(20), single(1), single(1)]);
      throwAll(e, [t(20), single(1), single(1)]);
      throwAll(e, [t(20), single(1), single(1)]);
      expect(e.players['a']!.points, 0);
    });

    test('Cut-Throat: Minuspunkte nur für Spieler mit offener Zahl', () {
      final e = CricketEngine(cut, ['a', 'b', 'c']);
      throwAll(e, [t(20), single(1), single(1)]); // a schließt 20
      throwAll(e, [t(20), single(1), single(1)]); // b schließt 20
      throwAll(e, [single(1), single(1), single(1)]); // c nichts
      throwAll(e, [t(20), single(1), single(1)]); // a: 60 für c
      expect(e.players['a']!.points, 0);
      expect(e.players['b']!.points, 0);
      expect(e.players['c']!.points, 60);
    });

    test('Sieg: alles zu und vorne (Standard)', () {
      final e = CricketEngine(standard, ['a']);
      throwAll(e, [t(20), t(19), t(18)]);
      throwAll(e, [t(17), t(16), t(15)]);
      throwAll(e, [d(25)]);
      expect(e.isFinished, isFalse);
      e.throwDart(single(25));
      expect(e.winnerId, 'a');
    });

    test('Kein Sieg mit weniger Punkten (Standard)', () {
      final e = CricketEngine(standard, ['a', 'b']);
      throwAll(e, [single(1), single(1), single(1)]); // a
      throwAll(e, [t(20), t(20), t(20)]); // b: 120 Punkte
      throwAll(e, [t(20), t(19), t(18)]); // a
      throwAll(e, [single(1), single(1), single(1)]); // b
      throwAll(e, [t(17), t(16), t(15)]); // a
      throwAll(e, [single(1), single(1), single(1)]); // b
      throwAll(e, [d(25), single(25), single(1)]); // a alles zu, aber 0 < 120
      expect(e.isFinished, isFalse);
    });

    test('Cut-Throat: Sieg mit wenigsten Punkten', () {
      final e = CricketEngine(cut, ['a', 'b']);
      throwAll(e, [t(20), t(19), t(18)]);
      throwAll(e, [single(1), single(1), single(1)]);
      throwAll(e, [t(17), t(16), t(15)]);
      throwAll(e, [single(1), single(1), single(1)]);
      throwAll(e, [d(25), single(25)]);
      expect(e.winnerId, 'a');
    });

    test('Bull: Triple ist ungültig', () {
      final e = CricketEngine(standard, ['a']);
      expect(() => e.throwDart(const DartThrow(25, 3)), throwsArgumentError);
    });

    test('Statistik: MPR', () {
      final darts = [t(20), t(20), single(5)];
      final match = Match(
        id: 'c',
        config: standard,
        playerIds: const ['a'],
        events: [
          for (var i = 0; i < darts.length; i++)
            GameEvent(seq: i, playerId: 'a', dart: darts[i], at: DateTime(2026)),
        ],
        startedAt: DateTime(2026),
        finishedAt: DateTime(2026),
        winnerId: 'a',
      );
      final s = PlayerStats.compute('a', [match]);
      expect(s.cricketPlayed, 1);
      // Solo: Extra-Treffer zählen nicht (kein Gegner offen) -> 3 Marks
      expect(s.mpr, closeTo(3, 0.01));
    });
  });

  group('Cricket mit Zufallszahlen', () {
    const random = GameConfig(mode: GameMode.cricket, cricketRandom: true);
    CricketEngine create(GameConfig config, String id,
            [List<String> ids = const ['a', 'b']]) =>
        MatchEngine.create(config, ids, matchId: id) as CricketEngine;

    /// Schließt alle Zahlen für den Spieler, der gerade dran ist (solo).
    void closeAll(CricketEngine e) {
      for (final n in List.of(e.targets)) {
        for (var i = 0; i < 3; i++) {
          e.throwDart(single(n));
        }
      }
    }

    test('Sechs verschiedene Zahlen von 1 bis 20 plus Bull', () {
      final seen = <int>{};
      for (var i = 0; i < 300; i++) {
        final targets = create(random, 'spiel-$i').targets;
        expect(targets, hasLength(7));
        expect(targets.toSet(), hasLength(7));
        expect(targets.last, 25);
        final numbers = targets.take(6).toList();
        expect(numbers.every((n) => n >= 1 && n <= 20), isTrue);
        expect(numbers, [...numbers]..sort((a, b) => b - a));
        seen.addAll(numbers);
      }
      expect(seen, hasLength(20));
    });

    test('Ohne Zufall bleibt es bei 15 bis 20 und Bull', () {
      final e = create(const GameConfig(mode: GameMode.cricket), 'x');
      expect(e.targets, [20, 19, 18, 17, 16, 15, 25]);
    });

    test('Gleiche Spiel-ID ergibt gleiche Zahlen', () {
      expect(create(random, 'm-42').targets, create(random, 'm-42').targets);
      expect(create(random, 'm-42').targets,
          isNot(create(random, 'm-43').targets));
      // Fester Wert: gespeicherte Spiele dürfen sich nie ändern.
      expect(create(random, 'm-42').targets, [17, 12, 11, 6, 4, 2, 25]);
    });

    test('Nur ausgeloste Zahlen zählen', () {
      final e = create(random, 'm-42');
      final hit = e.targets.first;
      final other = [for (var i = 1; i <= 20; i++) i]
          .firstWhere((n) => !e.targets.contains(n));
      throwAll(e, [t(hit), t(hit), t(other)]);
      expect(e.players['a']!.isClosed(hit), isTrue);
      expect(e.players['a']!.points, 3 * hit);
      expect(e.turns.first.marks, 6);
    });

    test('Jedes Leg wird neu ausgelost, Wiederholen ergibt dasselbe', () {
      const config = GameConfig(
          mode: GameMode.cricket, cricketRandom: true, legsToWin: 2);
      final e = create(config, 'm-42', ['a']);
      final first = e.targets;
      closeAll(e);
      expect(e.legsWonBy('a'), 1);
      expect(e.targets, isNot(first));
      expect(e.players['a']!.marks.keys, e.targets);
      final second = e.targets;
      closeAll(e);
      expect(e.winnerId, 'a');
      // Nach dem Sieg bleibt die letzte Tafel stehen.
      expect(e.targets, second);

      final darts = [for (final turn in e.turns) ...turn.darts];
      final match = Match(
        id: 'm-42',
        config: config,
        playerIds: const ['a'],
        events: [
          for (var i = 0; i < darts.length; i++)
            GameEvent(
                seq: i, playerId: 'a', dart: darts[i], at: DateTime(2026)),
        ],
        startedAt: DateTime(2026),
        finishedAt: DateTime(2026),
        winnerId: 'a',
      );
      final back = Match.fromJson(match.toJson());
      expect(back.config.cricketRandom, isTrue);
      final replay = MatchEngine.replay(back) as CricketEngine;
      expect(replay.winnerId, 'a');
      expect(replay.targets, second);
      expect(PlayerStats.compute('a', [back]).mpr, closeTo(3, 0.01));
    });

    test('Einstellung: alte Spiele ohne Feld, Beschreibung', () {
      final old = const GameConfig(mode: GameMode.cricket).toJson()
        ..remove('cricketRandom');
      expect(GameConfig.fromJson(old).cricketRandom, isFalse);
      expect(random.copyWith(perTurnInput: true).cricketRandom, isTrue);
      expect(random.description, 'Cricket · Zufallszahlen');
    });
  });
}
