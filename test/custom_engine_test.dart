import 'dart:convert';

import 'package:dartcounter/domain/custom_engine.dart';
import 'package:dartcounter/domain/custom_rules.dart';
import 'package:dartcounter/domain/dart_throw.dart';
import 'package:dartcounter/domain/game_config.dart';
import 'package:dartcounter/domain/match_engine.dart';
import 'package:flutter_test/flutter_test.dart';

CustomEngine engineFor(Map<String, dynamic> rules,
    {List<String> players = const ['a', 'b'], int legs = 1}) {
  final config = GameConfig(
    mode: GameMode.custom,
    legsToWin: legs,
    customRules: CustomRules.fromJson(rules),
  );
  return MatchEngine.create(config, players) as CustomEngine;
}

const t17 = DartThrow(17, 3);
const s20 = DartThrow(20, 1);
const t20 = DartThrow(20, 3);
const miss = DartThrow.miss();

void main() {
  group('Ausdrücke', () {
    test('Fehler werden verständlich gemeldet', () {
      expect(
          () => CustomRules.fromJson({'name': 'x', 'win': 'foo > 1'}),
          throwsA(isA<FormatException>()
              .having((e) => e.message, 'message', contains('foo'))));
      expect(() => CustomRules.fromJson({'name': 'x'}),
          throwsA(isA<FormatException>()));
      expect(
          () => CustomRules.fromJson({
                'name': 'x',
                'win': 'false',
                'onDart': [
                  {'set': {'nope': '1'}}
                ]
              }),
          throwsA(isA<FormatException>()));
    });

    test('Punkt vor Strich, Vergleiche, Ternär, and/or', () {
      final e = engineFor({
        'name': 'x',
        'vars': {'v': 0},
        'onDart': [
          {'set': {'v': '1 + 2 * 3 == 7 and (dart == T17 ? 5 : 2) == 5'}}
        ],
        'win': 'false',
      });
      e.throwDart(t17);
      expect(e.values['a']!['v'], 1);
    });
  });

  test('Beispiel: T17 und mindestens 80 in einer Aufnahme', () {
    final e = engineFor({
      'name': 'T17 + 80',
      'vars': {},
      'win': 'hits(T17) >= 1 && turn.sum >= 80',
    });
    // a: T17 + 20 + Miss = 71 -> nichts
    e.throwDart(t17);
    e.throwDart(s20);
    e.throwDart(miss);
    expect(e.currentPlayerId, 'b');
    // b: T20 T20 -> 120, aber keine T17
    e.throwDart(t20);
    e.throwDart(t20);
    e.throwDart(miss);
    // a: T20 + T17 = 111 -> Sieg nach dem 2. Dart
    e.throwDart(t20);
    expect(e.isFinished, isFalse);
    e.throwDart(t17);
    expect(e.winnerId, 'a');
  });

  test('Around the Clock', () {
    final e = engineFor({
      'name': 'ATC',
      'vars': {'target': 1},
      'onDart': [
        {
          'if': 'dart.segment == target',
          'set': {'target': 'target == 20 ? 25 : target + 1'}
        }
      ],
      'win': 'target > 25',
    }, players: ['a']);
    for (var n = 1; n <= 20; n++) {
      e.throwDart(DartThrow(n, 1));
    }
    expect(e.values['a']!['target'], 25);
    e.throwDart(const DartThrow(25, 2));
    expect(e.winnerId, 'a');
  });

  test('Rundenlimit mit Höchstwert, Gleichstand spielt weiter', () {
    final e = engineFor({
      'name': 'HS',
      'vars': {'score': 0},
      'onDart': [
        {'set': {'score': 'score + dart.score'}}
      ],
      'win': 'false',
      'maxRounds': 1,
      'atLimit': {'var': 'score', 'best': 'highest'},
    });
    for (final d in [s20, s20, s20, s20, s20, s20]) {
      e.throwDart(d);
    }
    expect(e.isFinished, isFalse);
    expect(e.round, 2);
    for (final d in [s20, s20, s20, miss, miss, miss]) {
      e.throwDart(d);
    }
    expect(e.winnerId, 'a');
    expect(e.decidedByLimit, isTrue);
  });

  test('Bust setzt die Aufnahme zurück', () {
    final e = engineFor({
      'name': '100',
      'vars': {'score': 100},
      'onDart': [
        {'set': {'score': 'score - dart.score'}}
      ],
      'bust': 'score < 0',
      'win': 'score == 0',
    });
    e.throwDart(t20); // 40
    e.throwDart(t20); // -20 -> Bust
    expect(e.values['a']!['score'], 100);
    expect(e.currentPlayerId, 'b');
    expect(e.turns.first.bust, isTrue);
  });

  test('Leben, Ausscheiden und Gegner-Variablen', () {
    final e = engineFor({
      'name': 'Angriff',
      'vars': {'hp': 20},
      'onDart': [
        {
          'if': 'dart.triple',
          'set': {'others.hp': 'hp - 10'}
        }
      ],
      'eliminated': 'hp <= 0',
      'win': 'false',
    }, players: ['a', 'b', 'c']);
    e.throwDart(t20);
    expect(e.values['b']!['hp'], 10);
    expect(e.values['c']!['hp'], 10);
    expect(e.values['a']!['hp'], 20);
    e.throwDart(t20);
    expect(e.eliminated, containsAll(['b', 'c']));
    expect(e.winnerId, 'a');
  });

  test('Ausgeschiedene werden übersprungen', () {
    final e = engineFor({
      'name': 'Unter 40',
      'vars': {'lives': 1},
      'onTurnEnd': [
        {'if': 'turn.sum < 40', 'set': {'lives': 'lives - 1'}}
      ],
      'eliminated': 'lives <= 0',
      'win': 'false',
    }, players: ['a', 'b', 'c']);
    for (final d in [miss, miss, miss]) {
      e.throwDart(d); // a raus
    }
    expect(e.eliminated, contains('a'));
    expect(e.currentPlayerId, 'b');
    for (final d in [t20, miss, miss]) {
      e.throwDart(d);
    }
    expect(e.currentPlayerId, 'c');
    for (final d in [t20, miss, miss]) {
      e.throwDart(d);
    }
    expect(e.currentPlayerId, 'b');
    expect(e.round, 2);
  });

  test('Mehrere Legs und Wiederherstellung aus dem Protokoll', () {
    final rules = {
      'name': 'Erster T20',
      'vars': {},
      'win': 'dart == T20',
    };
    final e = engineFor(rules, legs: 2);
    e.throwDart(t20); // a gewinnt Leg 1
    expect(e.legsWonBy('a'), 1);
    expect(e.currentPlayerId, 'b'); // Leg 2 beginnt b
    e.throwDart(t20);
    expect(e.legsWonBy('b'), 1);
    e.throwDart(t20);
    expect(e.winnerId, 'a');

    final json = GameConfig(
            mode: GameMode.custom,
            legsToWin: 2,
            customRules: CustomRules.fromJson(rules))
        .toJson();
    final restored = GameConfig.fromJson(json);
    expect(restored.customRules!.name, 'Erster T20');
  });

  test('Zufallsziel: reproduzierbar, im Bereich und nicht immer gleich', () {
    final rules = CustomRules.fromJson({
      'name': 'Zufall',
      'vars': {'target': 0, 'score': 0},
      'onTurnStart': [
        {'set': {'target': 'random(1, 20)'}}
      ],
      'onDart': [
        {'if': 'dart.segment == target', 'set': {'score': 'score + 1'}}
      ],
      'win': 'false',
      'maxRounds': 30,
      'atLimit': {'var': 'score', 'best': 'highest'},
    });
    final config = GameConfig(mode: GameMode.custom, customRules: rules);
    List<num> run(String seed) {
      final e = MatchEngine.create(config, ['a', 'b'], matchId: seed)
          as CustomEngine;
      final targets = <num>[];
      for (var i = 0; i < 20; i++) {
        targets.add(e.values[e.currentPlayerId]!['target']!);
        for (var d = 0; d < 3; d++) {
          e.throwDart(miss);
        }
      }
      return targets;
    }

    final a1 = run('spiel-1');
    final a2 = run('spiel-1');
    final b = run('spiel-2');
    expect(a1, a2);
    expect(a1.every((t) => t >= 1 && t <= 20), isTrue);
    expect(a1.toSet().length, greaterThan(5));
    expect(a1, isNot(b));
  });

  test('onLegStart setzt Startwerte je Spieler', () {
    final e = engineFor({
      'name': 'Start',
      'vars': {'target': 0},
      'onLegStart': [
        {'set': {'target': 'random(5, 5)'}}
      ],
      'win': 'false',
    });
    expect(e.values['a']!['target'], 5);
    expect(e.values['b']!['target'], 5);
  });

  test('Zielfelder werden erkannt', () {
    final e = engineFor({
      'name': 'ATC',
      'vars': {'target': 1, 'score': 0},
      'onDart': [
        {
          'if': 'dart.segment == target',
          'set': {'target': 'target == 20 ? 25 : target + 1'}
        }
      ],
      'win': 'target > 25',
    });
    expect(e.rules.targetVars, ['target']);
    expect(e.targetsOf('a'), {1});
    e.throwDart(const DartThrow(1, 1));
    expect(e.targetsOf('a'), {2});
    final explicit = CustomRules.fromJson({
      'name': 'x',
      'vars': {'feld': 3},
      'targets': ['feld'],
      'win': 'false',
    });
    expect(explicit.targetVars, ['feld']);
  });

  test('Online: Gast spielt mit übertragenen Regeln synchron', () {
    final host = GameConfig(
      mode: GameMode.custom,
      legsToWin: 2,
      customRules: CustomRules.fromJson({
        'name': 'Zufallsjagd',
        'description': 'Triff das Zufallsfeld',
        'vars': {'target': 0, 'score': 0},
        'targets': ['target'],
        'onTurnStart': [
          {'set': {'target': 'random(1, 20)'}}
        ],
        'onDart': [
          {'if': 'dart.segment == target', 'set': {'score': 'score + 1'}}
        ],
        'win': 'score >= 3',
      }),
    );
    // So wie beim Start-Signal: Einstellungen als JSON übers Netz.
    final wire = jsonDecode(jsonEncode({'config': host.toJson()}));
    final guest =
        GameConfig.fromJson(Map<String, dynamic>.from(wire['config'] as Map));
    expect(guest.isCustom, isTrue);
    expect(jsonEncode(guest.customRules!.toJson()),
        jsonEncode(host.customRules!.toJson()));

    final a = MatchEngine.create(host, ['h', 'g'], matchId: 'm-42')
        as CustomEngine;
    final b = MatchEngine.create(guest, ['h', 'g'], matchId: 'm-42')
        as CustomEngine;
    for (var i = 0; i < 60 && !a.isFinished; i++) {
      // Wer am Zug ist, wirft auf sein aktuelles Ziel; beide Geräte
      // bekommen denselben Wurf.
      final t = a.values[a.currentPlayerId]!['target']!.toInt();
      final dart = i % 2 == 0 ? DartThrow(t, 1) : miss;
      expect(b.currentPlayerId, a.currentPlayerId);
      expect(b.targetsOf(b.currentPlayerId), a.targetsOf(a.currentPlayerId));
      a.throwDart(dart);
      b.throwDart(dart);
    }
    expect(a.isFinished, isTrue);
    expect(b.winnerId, a.winnerId);
    expect(b.values, a.values);
  });
}
