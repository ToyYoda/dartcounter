import 'dart_throw.dart';
import 'game_config.dart';
import 'match.dart';
import 'match_engine.dart';

class CricketPlayerState {
  final String id;

  /// Treffer (0–3) je Zahl: 15–20 und 25 (Bull).
  final Map<int, int> marks = {for (final t in CricketEngine.targets) t: 0};
  int points = 0;
  int legsWon = 0;

  CricketPlayerState(this.id);

  bool isClosed(int target) => marks[target]! >= 3;
  bool get allClosed => CricketEngine.targets.every(isClosed);

  void reset() {
    for (final t in CricketEngine.targets) {
      marks[t] = 0;
    }
    points = 0;
  }
}

class CricketTurn {
  final String playerId;
  final int legIndex;
  final List<DartThrow> darts = [];

  /// Gewertete Treffer (Marks) dieser Aufnahme, für die MPR-Statistik.
  int marks = 0;
  bool won = false;

  CricketTurn(this.playerId, this.legIndex);

  bool get isComplete => won || darts.length >= 3;
}

/// Spiellogik für Cricket (15–20 und Bull).
///
/// * Standard: Treffer auf eine selbst geschlossene Zahl zählen als
///   Pluspunkte, solange mindestens ein Gegner sie noch offen hat.
///   Sieg: alle Zahlen zu und mindestens so viele Punkte wie jeder Gegner.
/// * Cut-Throat: dieselben Treffer geben stattdessen jedem Gegner, der die
///   Zahl noch offen hat, Minuspunkte. Sieg: alle Zahlen zu und höchstens so
///   viele Punkte wie jeder Gegner.
/// * Ohne Punkte: wer zuerst alles geschlossen hat, gewinnt.
class CricketEngine implements MatchEngine {
  static const List<int> targets = [20, 19, 18, 17, 16, 15, 25];

  @override
  final GameConfig config;
  @override
  final List<String> playerIds;
  final Map<String, CricketPlayerState> players = {};
  final List<CricketTurn> turns = [];
  int _legIndex = 0;
  int _currentIndex = 0;
  @override
  String? winnerId;

  CricketEngine(this.config, this.playerIds) {
    if (playerIds.isEmpty) {
      throw ArgumentError('Mindestens ein Spieler wird benötigt.');
    }
    for (final id in playerIds) {
      players[id] = CricketPlayerState(id);
    }
  }

  factory CricketEngine.replay(Match match) {
    final engine = CricketEngine(match.config, match.playerIds);
    for (final e in match.events) {
      engine.apply(e);
    }
    return engine;
  }

  @override
  void apply(GameEvent event) {
    if (event.dart == null) {
      throw ArgumentError('Cricket kennt nur Einzel-Darts.');
    }
    throwDart(event.dart!);
  }

  @override
  bool get isFinished => winnerId != null;
  @override
  String get currentPlayerId => playerIds[_currentIndex];
  int get legIndex => _legIndex;

  @override
  int legsWonBy(String playerId) => players[playerId]!.legsWon;

  CricketTurn? get currentTurn =>
      turns.isNotEmpty && !turns.last.isComplete && !isFinished
          ? turns.last
          : null;

  @override
  int get dartsInCurrentTurn => currentTurn?.darts.length ?? 0;

  /// Ob [target] noch für irgendeinen Spieler offen ist.
  bool isOpenForSomeone(int target) =>
      players.values.any((p) => !p.isClosed(target));

  @override
  void throwDart(DartThrow dart) {
    if (isFinished) throw StateError('Das Spiel ist bereits beendet.');
    if (!DartThrow.isValid(dart.segment, dart.multiplier)) {
      throw ArgumentError('Ungültiger Wurf: $dart');
    }
    final me = players[currentPlayerId]!;
    var turn = currentTurn;
    if (turn == null) {
      turn = CricketTurn(me.id, _legIndex);
      turns.add(turn);
    }
    turn.darts.add(dart);

    final target = dart.segment;
    if (targets.contains(target)) {
      final hits = dart.multiplier;
      final before = me.marks[target]!;
      final closing = 3 - before < hits ? 3 - before : hits;
      final extra = hits - closing;
      me.marks[target] = before + closing;
      turn.marks += closing;

      if (extra > 0 && config.cricketScoring != CricketScoring.noScore) {
        final open = players.values
            .where((p) => p.id != me.id && !p.isClosed(target))
            .toList();
        if (open.isNotEmpty) {
          final value = extra * target;
          turn.marks += extra;
          if (config.cricketScoring == CricketScoring.cutThroat) {
            for (final p in open) {
              p.points += value;
            }
          } else {
            me.points += value;
          }
        }
      }
    }

    if (_hasWon(me)) {
      turn.won = true;
      me.legsWon++;
      if (me.legsWon >= config.legsToWin) {
        winnerId = me.id;
      } else {
        _startNextLeg();
      }
      return;
    }

    if (turn.darts.length >= 3) {
      _currentIndex = (_currentIndex + 1) % playerIds.length;
    }
  }

  bool _hasWon(CricketPlayerState me) {
    if (!me.allClosed) return false;
    final others = players.values.where((p) => p.id != me.id);
    switch (config.cricketScoring) {
      case CricketScoring.standard:
        return others.every((p) => me.points >= p.points);
      case CricketScoring.cutThroat:
        return others.every((p) => me.points <= p.points);
      case CricketScoring.noScore:
        return true;
    }
  }

  void _startNextLeg() {
    _legIndex++;
    for (final p in players.values) {
      p.reset();
    }
    _currentIndex = _legIndex % playerIds.length;
  }

  /// Marks pro Runde (3 Darts) eines Spielers in diesem Spiel.
  double mprOf(String playerId) {
    var marks = 0;
    var darts = 0;
    for (final t in turns) {
      if (t.playerId != playerId) continue;
      marks += t.marks;
      darts += t.darts.length;
    }
    return darts == 0 ? 0 : marks / darts * 3;
  }

  int dartsThrownBy(String playerId) => turns
      .where((t) => t.playerId == playerId)
      .fold(0, (sum, t) => sum + t.darts.length);
}
