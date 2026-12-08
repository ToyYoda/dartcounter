import 'checkout.dart';
import 'cricket_engine.dart';
import 'game_engine.dart';
import 'match.dart';

/// Ergebnis eines Spielers in einem einzelnen Spiel (für Verlauf/Trend).
class MatchSummary {
  final Match match;

  /// X01: 3-Dart-Schnitt, Cricket: Marks pro Runde.
  final double value;
  final bool won;
  final int legsWon;

  const MatchSummary({
    required this.match,
    required this.value,
    required this.won,
    required this.legsWon,
  });

  String get valueLabel => match.config.isCricket
      ? 'MPR ${value.toStringAsFixed(2)}'
      : 'Ø ${value.toStringAsFixed(1)}';
}

/// Langzeitstatistik eines Spielers, berechnet aus allen beendeten Spielen.
class PlayerStats {
  // Gesamt
  int matchesPlayed = 0;
  int matchesWon = 0;

  // X01
  int x01Played = 0;
  int x01Won = 0;
  int legsPlayed = 0;
  int legsWon = 0;
  int dartsThrown = 0;
  int pointsScored = 0;
  int first9Points = 0;
  int first9Darts = 0;
  int highestTurn = 0;
  int count180 = 0;
  int count140plus = 0;
  int count100plus = 0;
  int checkoutChances = 0;
  int checkoutsHit = 0;
  int highestCheckout = 0;
  int? bestLegDarts;
  int busts = 0;

  // Eigene Modi (nur Spiele/Siege)
  int customPlayed = 0;
  int customWon = 0;

  // Cricket
  int cricketPlayed = 0;
  int cricketWon = 0;
  int cricketMarks = 0;
  int cricketDarts = 0;

  final List<MatchSummary> history = [];

  double get average => dartsThrown == 0 ? 0 : pointsScored / dartsThrown * 3;
  double get first9Average =>
      first9Darts == 0 ? 0 : first9Points / first9Darts * 3;
  double get checkoutRate =>
      checkoutChances == 0 ? 0 : checkoutsHit / checkoutChances * 100;
  double get winRate =>
      matchesPlayed == 0 ? 0 : matchesWon / matchesPlayed * 100;
  double get mpr => cricketDarts == 0 ? 0 : cricketMarks / cricketDarts * 3;

  static PlayerStats compute(String playerId, Iterable<Match> matches) {
    final stats = PlayerStats();
    final relevant = matches
        .where((m) => m.isFinished && m.playerIds.contains(playerId))
        .toList()
      ..sort((a, b) => a.startedAt.compareTo(b.startedAt));

    for (final match in relevant) {
      final won = match.winnerId == playerId;
      stats.matchesPlayed++;
      if (won) stats.matchesWon++;
      try {
        if (match.config.isCustom) {
          stats.customPlayed++;
          if (won) stats.customWon++;
        } else if (match.config.isCricket) {
          stats._addCricket(playerId, match, won);
        } else {
          stats._addX01(playerId, match, won);
        }
      } catch (_) {
        // Fehlerhaftes Spiel überspringen.
      }
    }
    return stats;
  }

  void _addCricket(String playerId, Match match, bool won) {
    final engine = CricketEngine.replay(match);
    cricketPlayed++;
    if (won) cricketWon++;
    for (final t in engine.turns) {
      if (t.playerId != playerId) continue;
      cricketMarks += t.marks;
      cricketDarts += t.darts.length;
    }
    history.add(MatchSummary(
      match: match,
      value: engine.mprOf(playerId),
      won: won,
      legsWon: engine.legsWonBy(playerId),
    ));
  }

  void _addX01(String playerId, Match match, bool won) {
    final engine = GameEngine.replay(match);
    final doubleOut = match.config.doubleOut;
    x01Played++;
    if (won) x01Won++;

    for (final leg in engine.legs) {
      final myTurns = leg.turns.where((t) => t.playerId == playerId).toList();
      if (myTurns.isEmpty && leg.winnerId == null) continue;
      legsPlayed++;
      if (leg.winnerId == playerId) {
        legsWon++;
        final darts = leg.dartsOf(playerId);
        if (bestLegDarts == null || darts < bestLegDarts!) {
          bestLegDarts = darts;
        }
      }
      for (var i = 0; i < myTurns.length; i++) {
        final t = myTurns[i];
        dartsThrown += t.dartCount;
        pointsScored += t.scored;
        if (i < 3) {
          first9Points += t.scored;
          first9Darts += t.dartCount;
        }
        if (t.bust) busts++;
        if (t.scored > highestTurn) highestTurn = t.scored;
        if (t.scored == 180) {
          count180++;
        } else if (t.scored >= 140) {
          count140plus++;
        } else if (t.scored >= 100) {
          count100plus++;
        }
        if (t.startOpened &&
            Checkout.isFinishable(t.startRemaining, doubleOut: doubleOut)) {
          checkoutChances++;
        }
        if (t.checkout) {
          checkoutsHit++;
          if (t.startRemaining > highestCheckout) {
            highestCheckout = t.startRemaining;
          }
        }
      }
    }

    history.add(MatchSummary(
      match: match,
      value: engine.averageOf(playerId),
      won: won,
      legsWon: engine.legsWonBy(playerId),
    ));
  }
}
