import 'checkout.dart';
import 'dart_throw.dart';
import 'game_config.dart';
import 'match.dart';
import 'match_engine.dart';

/// Eine Aufnahme (bis zu 3 Darts) eines Spielers.
class Turn {
  final String playerId;
  final int legIndex;

  /// Rest vor der Aufnahme.
  final int startRemaining;

  /// War der Spieler vor der Aufnahme schon "drin" (Double-In erfüllt)?
  final bool startOpened;

  /// Einzeln erfasste Darts (leer, wenn die Aufnahme als Summe erfasst wurde).
  final List<DartThrow> darts = [];

  /// Bei Eingabe als Summe: Anzahl geworfener Darts.
  int? enteredDarts;

  /// Gezählte Punkte dieser Aufnahme (0 bei Bust).
  int scored = 0;
  bool bust = false;
  bool checkout = false;

  /// Spiel gegen Profi: simulierte statt echter Aufnahme.
  bool simulated = false;

  Turn({
    required this.playerId,
    required this.legIndex,
    required this.startRemaining,
    required this.startOpened,
  });

  bool get isManual => enteredDarts != null;
  int get dartCount => enteredDarts ?? darts.length;
  bool get isComplete => bust || checkout || isManual || darts.length >= 3;
}

class Leg {
  final int index;
  final int starterIndex;
  final List<Turn> turns = [];
  String? winnerId;

  Leg(this.index, this.starterIndex);

  /// Anzahl Darts, die [playerId] in diesem Leg geworfen hat.
  int dartsOf(String playerId) => turns
      .where((t) => t.playerId == playerId)
      .fold(0, (sum, t) => sum + t.dartCount);
}

class PlayerState {
  final String id;
  int remaining;
  bool opened;
  int legsWon = 0;

  PlayerState(this.id, this.remaining, this.opened);
}

/// Spiellogik für X01 (301/501) mit optionalem Double-In und Double-Out.
///
/// Der Zustand wird ausschließlich durch [throwDart] / [enterTurn] verändert;
/// ein Spiel lässt sich jederzeit aus seinem Ereignisprotokoll neu berechnen.
class GameEngine implements MatchEngine {
  @override
  final GameConfig config;
  @override
  final List<String> playerIds;
  final Map<String, PlayerState> players = {};
  final List<Leg> legs = [];
  final List<Turn> turns = [];
  int _currentIndex = 0;
  @override
  String? winnerId;

  /// Punktzahlen, die mit 3 Darts nicht möglich sind.
  static const Set<int> impossibleScores = {
    163, 166, 169, 172, 173, 175, 176, 178, 179,
  };

  GameEngine(this.config, this.playerIds) {
    if (playerIds.isEmpty) {
      throw ArgumentError('Mindestens ein Spieler wird benötigt.');
    }
    for (final id in playerIds) {
      players[id] = PlayerState(id, config.startScore, !config.doubleIn);
    }
    _startLeg();
  }

  factory GameEngine.replay(Match match) {
    final engine = GameEngine(match.config, match.playerIds);
    for (final e in match.events) {
      engine.apply(e);
    }
    return engine;
  }

  @override
  void apply(GameEvent event) {
    if (event.dart != null) {
      throwDart(event.dart!);
    } else {
      enterTurn(event.turnScore!,
          darts: event.turnDarts ?? 3, simulated: event.simulated);
    }
  }

  @override
  bool get isFinished => winnerId != null;
  Leg get currentLeg => legs.last;
  @override
  String get currentPlayerId => playerIds[_currentIndex];
  PlayerState get currentPlayer => players[currentPlayerId]!;

  @override
  int legsWonBy(String playerId) => players[playerId]!.legsWon;

  /// Die gerade laufende (unvollständige) Aufnahme, falls vorhanden.
  Turn? get currentTurn =>
      turns.isNotEmpty && !turns.last.isComplete && !isFinished
          ? turns.last
          : null;

  @override
  int get dartsInCurrentTurn => currentTurn?.darts.length ?? 0;

  /// Darts, die in der aktuellen Aufnahme noch übrig sind.
  int get dartsLeftInTurn => 3 - dartsInCurrentTurn;

  /// Letzte abgeschlossene Aufnahme eines Spielers im aktuellen Leg.
  Turn? lastCompletedTurnOf(String playerId) {
    for (final t in currentLeg.turns.reversed) {
      if (t.playerId == playerId && t.isComplete) return t;
    }
    return null;
  }

  void _startLeg() {
    final legIndex = legs.length;
    final starter = legIndex % playerIds.length;
    legs.add(Leg(legIndex, starter));
    for (final p in players.values) {
      p.remaining = config.startScore;
      p.opened = !config.doubleIn;
    }
    _currentIndex = starter;
  }

  void _nextPlayer() {
    _currentIndex = (_currentIndex + 1) % playerIds.length;
  }

  Turn _newTurn(PlayerState player) {
    final turn = Turn(
      playerId: player.id,
      legIndex: currentLeg.index,
      startRemaining: player.remaining,
      startOpened: player.opened,
    );
    turns.add(turn);
    currentLeg.turns.add(turn);
    return turn;
  }

  void _legWon(PlayerState player) {
    player.legsWon++;
    currentLeg.winnerId = player.id;
    if (player.legsWon >= config.legsToWin) {
      winnerId = player.id;
    } else {
      _startLeg();
    }
  }

  /// Wertet einen Dart für den Spieler am Zug aus.
  @override
  void throwDart(DartThrow dart) {
    if (isFinished) {
      throw StateError('Das Spiel ist bereits beendet.');
    }
    if (!DartThrow.isValid(dart.segment, dart.multiplier)) {
      throw ArgumentError('Ungültiger Wurf: $dart');
    }
    final player = currentPlayer;
    final turn = currentTurn ?? _newTurn(player);
    turn.darts.add(dart);

    var points = dart.score;
    if (!player.opened) {
      if (dart.isDouble) {
        player.opened = true;
      } else {
        points = 0;
      }
    }

    final newRemaining = player.remaining - points;
    final bust = newRemaining < 0 ||
        (config.doubleOut && newRemaining == 1) ||
        (config.doubleOut && newRemaining == 0 && !dart.isDouble);

    if (bust) {
      turn.bust = true;
      turn.scored = 0;
      player.remaining = turn.startRemaining;
      player.opened = turn.startOpened;
      _nextPlayer();
      return;
    }

    player.remaining = newRemaining;
    turn.scored += points;

    if (newRemaining == 0) {
      turn.checkout = true;
      _legWon(player);
      return;
    }

    if (turn.darts.length >= 3) _nextPlayer();
  }

  /// Prüft eine Aufnahme-Summe, bevor sie eingetragen wird.
  /// Liefert eine Fehlermeldung oder `null`, wenn alles passt.
  String? validateTurnScore(int score) {
    if (score < 0 || score > 180) return 'Maximal 180 Punkte pro Aufnahme.';
    if (impossibleScores.contains(score)) {
      return '$score ist mit drei Darts nicht möglich.';
    }
    if (currentTurn != null) {
      return 'Die Aufnahme wurde schon pro Dart begonnen.';
    }
    return null;
  }

  /// Würde [score] den aktuellen Spieler genau auf 0 bringen?
  bool isCheckoutScore(int score) =>
      currentPlayer.opened && currentPlayer.remaining == score;

  /// Mit wie vielen Darts ein Checkout von [score] möglich ist (1–3).
  List<int> possibleCheckoutDarts(int score) => [
        for (var n = 1; n <= 3; n++)
          if (Checkout.suggest(score,
                  maxDarts: n, doubleOut: config.doubleOut) !=
              null)
            n
      ];

  /// Trägt eine ganze Aufnahme als Summe ein.
  ///
  /// [score] sind die tatsächlich gezählten Punkte. Bei Double-In gilt der
  /// Spieler als "drin", sobald er mehr als 0 Punkte erzielt.
  /// [darts] ist nur beim Checkout relevant (1–3), sonst immer 3.
  void enterTurn(int score, {int darts = 3, bool simulated = false}) {
    if (isFinished) {
      throw StateError('Das Spiel ist bereits beendet.');
    }
    final error = validateTurnScore(score);
    if (error != null) throw ArgumentError(error);

    final player = currentPlayer;
    final turn = _newTurn(player)..simulated = simulated;
    final points = score;
    if (!player.opened && points > 0) player.opened = true;

    final newRemaining = player.remaining - points;
    final bust = newRemaining < 0 ||
        (config.doubleOut && newRemaining == 1) ||
        (newRemaining == 0 && possibleCheckoutDarts(points).isEmpty);

    if (bust) {
      turn.enteredDarts = 3;
      turn.bust = true;
      player.remaining = turn.startRemaining;
      player.opened = turn.startOpened;
      _nextPlayer();
      return;
    }

    player.remaining = newRemaining;
    turn.scored = points;

    if (newRemaining == 0) {
      turn.enteredDarts = darts < 1 ? 1 : (darts > 3 ? 3 : darts);
      turn.checkout = true;
      _legWon(player);
      return;
    }
    turn.enteredDarts = 3;
    _nextPlayer();
  }

  /// Drei-Dart-Schnitt eines Spielers in diesem Spiel.
  double averageOf(String playerId) {
    var points = 0;
    var darts = 0;
    for (final t in turns) {
      if (t.playerId != playerId) continue;
      points += t.scored;
      darts += t.dartCount;
    }
    return darts == 0 ? 0 : points / darts * 3;
  }

  int dartsThrownBy(String playerId) => turns
      .where((t) => t.playerId == playerId)
      .fold(0, (sum, t) => sum + t.dartCount);
}
