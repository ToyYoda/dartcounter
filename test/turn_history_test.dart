import 'package:dartcounter/domain/cricket_engine.dart';
import 'package:dartcounter/domain/dart_throw.dart';
import 'package:dartcounter/domain/game_config.dart';
import 'package:dartcounter/domain/game_engine.dart';
import 'package:dartcounter/domain/turn_history.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Spielverlauf', () {
    test('X01: Aufnahmen mit Rest, laufende Aufnahme markiert', () {
      final e = GameEngine(const GameConfig(startScore: 501), ['a', 'b']);
      e.throwDart(const DartThrow(20, 3));
      e.throwDart(const DartThrow(20, 3));
      e.throwDart(const DartThrow(20, 1));
      e.enterTurn(100);
      e.throwDart(const DartThrow(19, 3));

      final h = turnHistoryOf(e);
      expect(h.length, 3);
      expect(h[0].playerId, 'a');
      expect(h[0].score, '140');
      expect(h[0].note, 'Rest 361');
      expect(h[0].darts.map((d) => d.label), ['T20', 'T20', '20']);
      expect(h[0].running, isFalse);
      expect(h[1].enteredDarts, 3);
      expect(h[1].note, 'Rest 401');
      expect(h[2].running, isTrue);
      expect(h[2].score, '57');
    });

    test('X01: Bust zeigt alten Rest', () {
      final e = GameEngine(
          const GameConfig(startScore: 101, doubleOut: true), ['a']);
      e.throwDart(const DartThrow(20, 3)); // 41
      e.throwDart(const DartThrow(20, 3)); // Bust
      final h = turnHistoryOf(e);
      expect(h.single.bust, isTrue);
      expect(h.single.score, 'Bust');
      expect(h.single.note, 'Rest 101');
    });

    test('Cricket: Marks je Aufnahme', () {
      final e = CricketEngine(
          const GameConfig(mode: GameMode.cricket), ['a', 'b']);
      e.throwDart(const DartThrow(20, 3));
      e.throwDart(const DartThrow(19, 1));
      e.throwDart(const DartThrow(5, 1));
      final h = turnHistoryOf(e);
      expect(h.single.score, '4 Marks');
      expect(h.single.running, isFalse);
    });
  });
}
