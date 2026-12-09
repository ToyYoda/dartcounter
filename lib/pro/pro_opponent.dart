import 'dart:math';

import '../domain/game_config.dart';
import '../domain/game_engine.dart';
import 'pro_match.dart';
import 'pro_simulator.dart';

/// Die nächste Aufnahme des Profis.
class ProVisit {
  final int score;
  final int darts;

  /// true: simuliert, false: echte Aufnahme aus den Daten.
  final bool simulated;

  const ProVisit(this.score, this.darts, {required this.simulated});
}

/// Bestimmt die Aufnahmen des Profis im "Spiel gegen Profi".
///
/// Solange das Original-Leg Aufnahmen des Profis hat, werden diese
/// übernommen. Danach (der Nutzer braucht länger als der Original-Spieler,
/// oder es werden mehr Legs gespielt als im Original) wird mit
/// [ProSimulator] passend zum Schnitt des Profis weitergespielt.
class ProOpponent {
  final ProGameSetup setup;

  /// Die Original-Daten (null, wenn das Spiel nicht mehr in der Datenbank
  /// ist: dann wird komplett simuliert).
  final ProMatch? data;

  /// Startwert für die Simulation (Match-ID), damit sie reproduzierbar ist.
  final String seed;

  ProOpponent(this.setup, this.data, {this.seed = ''});

  ProSimulator? _sim;
  ProSimulator get simulator => _sim ??= ProSimulator.forAverage(
        setup.proAverage,
        checkoutPct: setup.proCheckoutPct,
        doubleOut: data?.doubleOut ?? true,
      );

  /// Das Original-Leg zum aktuellen Leg der Engine (oder null).
  ProLeg? originalLeg(GameEngine engine) {
    final d = data;
    if (d == null) return null;
    final i = engine.currentLeg.index + setup.legOffset;
    return i < d.legs.length ? d.legs[i] : null;
  }

  /// Ist im aktuellen Leg schon simuliert worden (oder gibt es kein
  /// Original-Leg)?
  bool currentLegSimulated(GameEngine engine) {
    if (originalLeg(engine) == null) return true;
    return engine.currentLeg.turns
        .any((t) => t.playerId == setup.proPlayerId && t.simulated);
  }

  /// Wurde im ganzen Spiel schon irgendwo simuliert?
  bool anySimulated(GameEngine engine) =>
      engine.turns.any((t) => t.playerId == setup.proPlayerId && t.simulated);

  /// Rest des Original-Spielers (Rolle des Nutzers) nach [visits] Aufnahmen
  /// im aktuellen Leg, oder null, wenn es keine Daten (mehr) gibt.
  int? originalRoleRemaining(GameEngine engine, int visits) {
    final leg = originalLeg(engine);
    if (leg == null) return null;
    final v = leg.visits[setup.roleIndex];
    if (visits > v.length) return null;
    var rest = data!.startScore;
    for (var k = 0; k < visits; k++) {
      rest -= v[k];
    }
    return rest;
  }

  /// Hat der Original-Spieler das aktuelle Leg mit seiner [visits]-ten
  /// Aufnahme gewonnen?
  bool originalRoleCheckedOutBy(GameEngine engine, int visits) {
    final leg = originalLeg(engine);
    if (leg == null || leg.winner != setup.roleIndex) return false;
    return visits >= leg.visits[setup.roleIndex].length;
  }

  /// Nächste Aufnahme des Profis. Der Profi muss am Zug sein.
  ProVisit next(GameEngine engine) {
    final id = setup.proPlayerId;
    final remaining = engine.players[id]!.remaining;
    final k = engine.currentLeg.turns.where((t) => t.playerId == id).length;
    final leg = originalLeg(engine);

    if (leg != null && !currentLegSimulated(engine)) {
      final visits = leg.visits[setup.proIndex];
      if (k < visits.length) {
        final score = visits[k];
        final real = _realVisit(engine, leg, score, remaining, k == visits.length - 1);
        if (real != null) return real;
      }
    }
    return _simulate(engine, remaining, k);
  }

  ProVisit? _realVisit(
      GameEngine engine, ProLeg leg, int score, int remaining, bool last) {
    if (engine.validateTurnScore(score) != null) return null;
    if (score > remaining) return null;
    if (score == remaining) {
      final options = engine.possibleCheckoutDarts(score);
      if (options.isEmpty) return null;
      final wanted = last && leg.winner == setup.proIndex ? leg.checkoutDarts : 3;
      final darts = options.contains(wanted) ? wanted : options.first;
      return ProVisit(score, darts, simulated: false);
    }
    final doubleOut = engine.config.doubleOut;
    if (doubleOut && remaining - score == 1) return null;
    return ProVisit(score, 3, simulated: false);
  }

  ProVisit _simulate(GameEngine engine, int remaining, int k) {
    final rnd = Random(Object.hash(seed, engine.currentLeg.index, k));
    final v = simulator.visit(remaining, rnd);
    if (v.checkout) return ProVisit(v.scored, v.dartCount, simulated: true);
    return ProVisit(v.scored, 3, simulated: true);
  }
}
