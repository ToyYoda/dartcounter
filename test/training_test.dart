import 'package:dartcounter/domain/dart_throw.dart';
import 'package:dartcounter/training/training_engine.dart';
import 'package:dartcounter/training/training_game.dart';
import 'package:flutter_test/flutter_test.dart';

DartThrow s(int n) => DartThrow(n, 1);
DartThrow d(int n) => DartThrow(n, 2);
DartThrow t(int n) => DartThrow(n, 3);
const miss = DartThrow.miss();

TrainingEngine play(TrainingGame game, int variant, List<DartThrow> darts) =>
    TrainingEngine.replay(TrainingConfig(game, variant), darts);

void main() {
  group('Around the Clock', () {
    test('perfektes Spiel braucht 21 Darts', () {
      final e = play(TrainingGame.aroundTheClock, 1,
          [for (var i = 1; i <= 20; i++) s(i), s(25)]);
      expect(e.isFinished, isTrue);
      expect(e.score, 21);
    });

    test('nur Doppel: Single zählt nicht', () {
      final e = play(TrainingGame.aroundTheClock, 2, [s(1), t(1), d(1)]);
      expect((e as AroundTheClockEngine).target, 2);
      expect(e.darts.length, 3);
      expect(e.targetLabel, 'D2');
    });

    test('Triple-Variante endet bei 20', () {
      final e = play(TrainingGame.aroundTheClock, 3,
          [for (var i = 1; i <= 20; i++) t(i)]);
      expect(e.isFinished, isTrue);
      expect(e.score, 20);
    });
  });

  group("Bob's 27", () {
    test('Treffer addieren, Fehlrunde zieht ab', () {
      final e = play(TrainingGame.bobs27, 1, [
        d(1), d(1), miss, // +4 -> 31
        miss, miss, miss, // -4 -> 27
      ]) as Bobs27Engine;
      expect(e.points, 27);
      expect(e.round, 2);
      expect(e.target, 3);
    });

    test('unter null ist Schluss', () {
      final e = play(TrainingGame.bobs27, 1, [
        for (var i = 0; i < 4 * 3; i++) miss, // 27-2-4-6-8 = 7
        miss, miss, miss, // -10 -> -3
      ]) as Bobs27Engine;
      expect(e.busted, isTrue);
      expect(e.isFinished, isTrue);
      expect(e.score, -3);
    });

    test('perfektes Spiel', () {
      final darts = [
        for (final n in Bobs27Engine.targets) ...[d(n), d(n), d(n)]
      ];
      final e = play(TrainingGame.bobs27, 1, darts);
      // 27 + 3 * (2 * 210 + 50)
      expect(e.score, 27 + 3 * (2 * 210 + 50));
      expect(e.isFinished, isTrue);
    });
  });

  group('Shanghai', () {
    test('nur die Rundenzahl zählt, Shanghai wird erkannt', () {
      final e = play(TrainingGame.shanghai, 7, [
        s(1), d(1), t(1), // 6, Shanghai
        s(20), t(2), miss, // 6
      ]) as ShanghaiEngine;
      expect(e.points, 12);
      expect(e.shanghais, 1);
      expect(e.round, 3);
    });

    test('endet nach 7 Runden', () {
      final e = play(TrainingGame.shanghai, 7,
          [for (var i = 0; i < 21; i++) miss]);
      expect(e.isFinished, isTrue);
    });
  });

  group('Scoring', () {
    test('30 Darts mit Schnitt und 180', () {
      final e = play(TrainingGame.scoring, 10, [
        t(20), t(20), t(20),
        for (var i = 0; i < 27; i++) s(20),
      ]) as ScoringEngine;
      expect(e.isFinished, isTrue);
      expect(e.score, 180 + 27 * 20);
      expect(e.count180, 1);
      expect(e.average, closeTo(72, 0.01));
    });
  });

  group('121 Checkout', () {
    test('Erfolg erhöht das Ziel', () {
      final e = play(TrainingGame.checkout121, 10, [t(20), t(11), d(14)])
          as Checkout121Engine;
      expect(e.successes, 1);
      expect(e.best, 121);
      expect(e.target, 122);
      expect(e.remaining, 122);
    });

    test('9 Darts ohne Finish: Ziel bleibt bei 121', () {
      final e = play(TrainingGame.checkout121, 10,
          [for (var i = 0; i < 9; i++) s(1)]) as Checkout121Engine;
      expect(e.attempts, 1);
      expect(e.successes, 0);
      expect(e.target, 121);
    });

    test('Überwerfen beendet die Aufnahme, Versuch läuft weiter', () {
      final e = play(TrainingGame.checkout121, 10, [t(20), t(20)])
          as Checkout121Engine; // 121-120 = 1 -> überworfen
      expect(e.remaining, 121);
      expect(e.used, 3);
      expect(e.visit, isEmpty);
      expect(e.attempts, 0);
      // zweite Aufnahme checkt
      e.throwDart(t(20));
      e.throwDart(t(11));
      e.throwDart(d(14));
      expect(e.successes, 1);
      expect(e.target, 122);
    });

    test('nach Fehlversuch sinkt das Ziel wieder', () {
      final e = play(TrainingGame.checkout121, 10, [
        t(20), t(11), d(14), // 121 geschafft -> 122
        for (var i = 0; i < 9; i++) miss, // 122 nicht geschafft -> 121
      ]) as Checkout121Engine;
      expect(e.target, 121);
      expect(e.best, 121);
      expect(e.attempts, 2);
    });
  });

  group('Catch 40', () {
    test('Punkte je nach Darts', () {
      expect(Catch40Engine.pointsFor(2), 3);
      expect(Catch40Engine.pointsFor(3), 2);
      expect(Catch40Engine.pointsFor(6), 1);
    });

    test('61 mit 2 Darts = 3 Punkte, weiter mit 62', () {
      final e = play(TrainingGame.catch40, 1, [t(15), d(8)]) as Catch40Engine;
      expect(e.points, 3);
      expect(e.target, 62);
      expect(e.visit, isEmpty);
    });

    test('Überwerfen beendet die Zahl ohne Punkte', () {
      final e = play(TrainingGame.catch40, 1, [t(20), s(1)]) as Catch40Engine;
      expect(e.points, 0);
      expect(e.target, 62);
    });

    test('6 Darts ohne Finish', () {
      final e = play(TrainingGame.catch40, 1,
          [for (var i = 0; i < 6; i++) miss]) as Catch40Engine;
      expect(e.attempts, 1);
      expect(e.target, 62);
    });

    test('nach 40 Zahlen beendet', () {
      final e = play(TrainingGame.catch40, 1,
          [for (var i = 0; i < 40 * 6; i++) miss]);
      expect(e.isFinished, isTrue);
      expect(e.score, 0);
    });
  });

  group('Bestwerte', () {
    TrainingResult r(TrainingConfig c, int score, int day) => TrainingResult(
          id: '$day',
          playerId: 'p',
          config: c,
          score: score,
          darts: 0,
          details: const {},
          finishedAt: DateTime(2026, 12, day),
        );

    test('weniger Darts ist bei Around the Clock besser', () {
      const c = TrainingConfig(TrainingGame.aroundTheClock, 1);
      final rec = TrainingRecord.compute('p', [r(c, 40, 1), r(c, 30, 2), r(c, 50, 3)]);
      expect(rec[c.key]!.best, 30);
      expect(rec[c.key]!.played, 3);
      expect(rec[c.key]!.last.score, 50);
    });

    test('mehr Punkte ist bei Bob\'s 27 besser', () {
      const c = TrainingConfig(TrainingGame.bobs27, 1);
      final rec = TrainingRecord.compute('p', [r(c, 40, 1), r(c, 300, 2)]);
      expect(rec[c.key]!.best, 300);
    });

    test('JSON hin und zurück', () {
      const c = TrainingConfig(TrainingGame.shanghai, 20);
      final x = r(c, 77, 4);
      final y = TrainingResult.fromJson(x.toJson());
      expect(y.config, c);
      expect(y.score, 77);
    });
  });
}
