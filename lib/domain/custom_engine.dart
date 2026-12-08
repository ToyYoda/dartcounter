import 'custom_rules.dart';
import 'dart_throw.dart';
import 'game_config.dart';
import 'match.dart';
import 'match_engine.dart';

/// Eine Aufnahme im eigenen Modus.
class CustomTurn {
  final String playerId;
  final int legIndex;
  final int round;
  final List<DartThrow> darts = [];

  /// Werte aller Spieler zu Beginn der Aufnahme (für Bust/Anzeige).
  final Map<String, Map<String, num>> before;
  bool bust = false;
  bool won = false;
  bool ended = false;

  CustomTurn(this.playerId, this.legIndex, this.round, this.before);

  bool get isComplete => ended;
}

/// Spiellogik für frei beschriebene Modi: führt [CustomRules] aus.
class CustomEngine implements MatchEngine {
  @override
  final GameConfig config;
  @override
  final List<String> playerIds;
  final CustomRules rules;

  /// Aktuelle Werte je Spieler.
  final Map<String, Map<String, num>> values = {};
  final Set<String> eliminated = {};
  final Map<String, int> _legsWon = {};
  final List<CustomTurn> turns = [];

  int _legIndex = 0;
  int _round = 1;

  /// Position in der Wurfreihenfolge der aktuellen Runde (ab Starter).
  int _pos = 0;
  @override
  String? winnerId;

  /// Gesetzt, wenn ein Leg/Spiel über das Rundenlimit entschieden wurde.
  bool decidedByLimit = false;

  /// Zustand des Zufallsgenerators (aus der Spiel-ID abgeleitet, damit
  /// Neuberechnen, Rückgängig und Online-Gegner dieselben Zahlen sehen).
  int _rng;

  CustomEngine(this.config, this.playerIds, {String seed = ''})
      : rules = config.customRules ??
            (throw ArgumentError('Eigener Modus ohne Regeln.')),
        _rng = _hash(seed) {
    if (playerIds.isEmpty) {
      throw ArgumentError('Mindestens ein Spieler wird benötigt.');
    }
    for (final id in playerIds) {
      _legsWon[id] = 0;
    }
    _resetLeg();
  }

  factory CustomEngine.replay(Match match) {
    final engine =
        CustomEngine(match.config, match.playerIds, seed: match.id);
    for (final e in match.events) {
      engine.apply(e);
    }
    return engine;
  }

  /// FNV-1a, plattformunabhängig (anders als String.hashCode).
  static int _hash(String s) {
    var h = 0x811c9dc5;
    for (final c in s.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0x7fffffff;
    }
    return h;
  }

  /// Zufallszahl von [min] bis [max], reproduzierbar (LCG).
  int random(int min, int max) {
    if (max < min) {
      final t = min;
      min = max;
      max = t;
    }
    _rng = (_rng * 1103515245 + 12345) & 0x7fffffff;
    return min + (_rng >> 8) % (max - min + 1);
  }

  void _resetLeg() {
    for (final id in playerIds) {
      values[id] = Map.of(rules.vars);
    }
    eliminated.clear();
    _round = 1;
    _pos = 0;
    _skipEliminated();
    if (rules.onLegStart.isNotEmpty) {
      for (final id in playerIds) {
        _run(rules.onLegStart, _dummyTurn(id), null);
      }
    }
    _startTurnOfCurrent();
  }

  CustomTurn _dummyTurn(String playerId) =>
      CustomTurn(playerId, _legIndex, _round, const {});

  /// Aktionen vor der Aufnahme des Spielers, der jetzt dran ist.
  void _startTurnOfCurrent() {
    if (rules.onTurnStart.isEmpty || _pos >= playerIds.length) return;
    _run(rules.onTurnStart, _dummyTurn(currentPlayerId), null);
  }

  int get _starter => _legIndex % playerIds.length;
  int get round => _round;
  int get legIndex => _legIndex;

  @override
  bool get isFinished => winnerId != null;

  @override
  String get currentPlayerId =>
      playerIds[(_starter + _pos) % playerIds.length];

  @override
  int legsWonBy(String playerId) => _legsWon[playerId] ?? 0;

  CustomTurn? get currentTurn =>
      turns.isNotEmpty && !turns.last.isComplete && !isFinished
          ? turns.last
          : null;

  @override
  int get dartsInCurrentTurn => currentTurn?.darts.length ?? 0;

  CustomTurn? lastCompletedTurnOf(String playerId) {
    for (var i = turns.length - 1; i >= 0; i--) {
      final t = turns[i];
      if (t.playerId == playerId && t.isComplete) return t;
    }
    return null;
  }

  /// Aktuelle Zielfelder eines Spielers (1–20, 25), siehe
  /// [CustomRules.targetVars].
  Set<int> targetsOf(String playerId) {
    final result = <int>{};
    for (final v in rules.targetVars) {
      final x = values[playerId]?[v];
      if (x == null) continue;
      final seg = x.round();
      if ((seg >= 1 && seg <= 20) || seg == 25) result.add(seg);
    }
    return result;
  }

  int dartsThrownBy(String playerId) => turns
      .where((t) => t.playerId == playerId)
      .fold(0, (sum, t) => sum + t.darts.length);

  @override
  void apply(GameEvent event) {
    if (event.dart == null) {
      throw ArgumentError('Eigene Modi kennen nur Einzel-Darts.');
    }
    throwDart(event.dart!);
  }

  _Scope _scope(String subject, CustomTurn turn, DartThrow? dart) => _Scope(
        engine: this,
        subject: subject,
        thrower: turn.playerId,
        turn: turn,
        dart: dart,
      );

  void _run(List<RuleAction> actions, CustomTurn turn, DartThrow? dart) {
    for (final a in actions) {
      final s = _scope(turn.playerId, turn, dart);
      if (a.cond != null && !a.cond!.test(s)) continue;
      // Erst alle neuen Werte berechnen, dann setzen.
      final updates = <void Function()>[];
      a.sets.forEach((key, expr) {
        if (key.startsWith('others.')) {
          final v = key.substring(7);
          for (final id in playerIds) {
            if (id == turn.playerId || eliminated.contains(id)) continue;
            final value = expr.eval(_scope(id, turn, dart));
            updates.add(() => values[id]![v] = value);
          }
        } else {
          final value = expr.eval(s);
          updates.add(() => values[turn.playerId]![key] = value);
        }
      });
      for (final u in updates) {
        u();
      }
    }
  }

  @override
  void throwDart(DartThrow dart) {
    if (isFinished) throw StateError('Das Spiel ist bereits beendet.');
    if (!DartThrow.isValid(dart.segment, dart.multiplier)) {
      throw ArgumentError('Ungültiger Wurf: $dart');
    }
    var turn = currentTurn;
    if (turn == null) {
      turn = CustomTurn(currentPlayerId, _legIndex, _round, {
        for (final e in values.entries) e.key: Map.of(e.value),
      });
      turns.add(turn);
    }
    turn.darts.add(dart);
    final me = turn.playerId;

    _run(rules.onDart, turn, dart);

    final s = _scope(me, turn, dart);
    if (rules.bust != null && rules.bust!.test(s)) {
      for (final e in turn.before.entries) {
        values[e.key] = Map.of(e.value);
      }
      turn.bust = true;
      _endTurn(turn, runTurnEnd: false);
      return;
    }

    if (rules.winCheckPerDart && rules.win.test(s)) {
      _legWon(turn, me);
      return;
    }
    if (_checkEliminations(turn)) return;

    if (eliminated.contains(me) ||
        turn.darts.length >= rules.dartsPerTurn ||
        (rules.endTurn != null && rules.endTurn!.test(s))) {
      _endTurn(turn, runTurnEnd: true);
    }
  }

  /// Markiert ausgeschiedene Spieler. Gibt true zurück, wenn dadurch das
  /// Leg entschieden ist.
  bool _checkEliminations(CustomTurn turn) {
    final cond = rules.eliminated;
    if (cond == null) return false;
    for (final id in playerIds) {
      if (eliminated.contains(id)) continue;
      if (cond.test(_scope(id, turn, null))) eliminated.add(id);
    }
    final active = playerIds.where((id) => !eliminated.contains(id)).toList();
    if (playerIds.length > 1 && active.length == 1) {
      _legWon(turn, active.first);
      return true;
    }
    if (active.isEmpty) {
      // Alle raus: der Werfer gewinnt nicht automatisch; Leg ohne Sieger neu.
      _legWon(turn, turn.playerId);
      return true;
    }
    return false;
  }

  void _endTurn(CustomTurn turn, {required bool runTurnEnd}) {
    turn.ended = true;
    if (runTurnEnd) {
      _run(rules.onTurnEnd, turn, null);
      final s = _scope(turn.playerId, turn, null);
      if (rules.win.test(s)) {
        _legWon(turn, turn.playerId);
        return;
      }
      if (_checkEliminations(turn)) return;
    }
    _advance(turn);
  }

  void _advance(CustomTurn turn) {
    _pos++;
    _skipEliminated();
    if (_pos < playerIds.length) {
      _startTurnOfCurrent();
      return;
    }

    // Runde vorbei.
    final limit = rules.maxRounds;
    if (limit != null && _round >= limit) {
      final best = _limitWinner();
      if (best != null) {
        decidedByLimit = true;
        _legWon(turn, best);
        return;
      }
    }
    _round++;
    _pos = 0;
    _skipEliminated();
    _startTurnOfCurrent();
  }

  void _skipEliminated() {
    while (_pos < playerIds.length && eliminated.contains(currentPlayerId)) {
      _pos++;
    }
  }

  /// Bester Spieler nach dem Rundenlimit oder null bei Gleichstand.
  String? _limitWinner() {
    final v = rules.limitVar!;
    final active = playerIds.where((id) => !eliminated.contains(id)).toList();
    if (active.isEmpty) return null;
    num bestValue = values[active.first]![v]!;
    for (final id in active) {
      final x = values[id]![v]!;
      if (rules.limitHighest ? x > bestValue : x < bestValue) bestValue = x;
    }
    final best = active.where((id) => values[id]![v] == bestValue).toList();
    return best.length == 1 ? best.first : null;
  }

  void _legWon(CustomTurn turn, String playerId) {
    turn.ended = true;
    if (playerId == turn.playerId) turn.won = true;
    _legsWon[playerId] = legsWonBy(playerId) + 1;
    if (legsWonBy(playerId) >= config.legsToWin) {
      winnerId = playerId;
      return;
    }
    _legIndex++;
    decidedByLimit = false;
    _resetLeg();
  }
}

class _Scope implements RuleScope {
  final CustomEngine engine;
  final String subject;
  final String thrower;
  final CustomTurn turn;
  @override
  final DartThrow? dart;

  _Scope({
    required this.engine,
    required this.subject,
    required this.thrower,
    required this.turn,
    required this.dart,
  });

  @override
  num own(String name) => engine.values[subject]![name] ?? 0;

  @override
  num me(String name) => engine.values[thrower]![name] ?? 0;

  @override
  num start(String name) => turn.before[thrower]?[name] ?? 0;

  @override
  List<num> others(String name) => [
        for (final id in engine.playerIds)
          if (id != subject && !engine.eliminated.contains(id))
            engine.values[id]![name] ?? 0
      ];

  @override
  int get dartIndex => turn.darts.length;

  @override
  List<DartThrow> get turnDarts => turn.darts;

  @override
  int get round => turn.round;

  @override
  int get playerCount => engine.playerIds.length;

  @override
  int random(int min, int max) => engine.random(min, max);
}
