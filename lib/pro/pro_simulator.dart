import 'dart:math';

import '../domain/checkout.dart';
import '../domain/dart_throw.dart';

/// Eine simulierte Aufnahme.
class SimVisit {
  final List<DartThrow> darts;

  /// Gezählte Punkte (0 bei Bust).
  final int scored;
  final bool bust;
  final bool checkout;

  const SimVisit(this.darts, this.scored, {this.bust = false, this.checkout = false});

  int get dartCount => darts.length;
}

/// Simuliert plausible Würfe für einen Spieler mit gegebenem Drei-Dart-Schnitt.
///
/// Modell: Der Spieler zielt wie ein Profi (T20 zum Scoren, Finish-Weg laut
/// [Checkout.suggest], sonst Stellwurf). Jeder Dart trifft das Ziel mit einer
/// Wahrscheinlichkeit, die von der Treffsicherheit [accuracy] abhängt; sonst
/// landet er im Single desselben Feldes, im Nachbarfeld oder (beim Doppel)
/// außerhalb. [accuracy] wird einmalig so eingestellt, dass simulierte 501-Legs
/// den gewünschten Schnitt ergeben.
class ProSimulator {
  final double accuracy;

  /// Trefferquote auf Doppel (pro Dart).
  final double doubleRate;
  final bool doubleOut;

  ProSimulator._(this.accuracy, this.doubleRate, this.doubleOut);

  /// Simulator für einen Drei-Dart-Schnitt [average]. [checkoutPct] ist die
  /// optionale Doppelquote in Prozent (pro Dart aufs Doppel).
  factory ProSimulator.forAverage(double average,
      {double? checkoutPct, bool doubleOut = true}) {
    final key = '${average.toStringAsFixed(1)}/$checkoutPct/$doubleOut';
    final cached = _cache[key];
    if (cached != null) return cached;
    final dr = checkoutPct != null ? (checkoutPct / 100).clamp(0.03, 0.9) : null;
    // Binäre Suche über die Treffsicherheit.
    var lo = 0.0, hi = 0.97;
    for (var i = 0; i < 16; i++) {
      final mid = (lo + hi) / 2;
      final sim = ProSimulator._(mid, dr ?? _defaultDoubleRate(mid), doubleOut);
      if (sim.measureAverage(legs: 250, seed: 7) < average) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final a = (lo + hi) / 2;
    final sim = ProSimulator._(a, dr ?? _defaultDoubleRate(a), doubleOut);
    _cache[key] = sim;
    return sim;
  }

  static final Map<String, ProSimulator> _cache = {};

  static double _defaultDoubleRate(double a) => (0.06 + 0.8 * a).clamp(0.05, 0.6);

  /// Uhrzeigersinn-Reihenfolge der Felder auf der Scheibe.
  static const List<int> boardOrder = [
    20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5,
  ];

  static int _neighbor(int segment, int dir) {
    final i = boardOrder.indexOf(segment);
    return boardOrder[(i + dir + 20) % 20];
  }

  /// Wohin zielt der Spieler bei Rest [remaining] mit [dartsLeft] Darts?
  DartThrow aimFor(int remaining, int dartsLeft) {
    final path = Checkout.suggest(remaining,
        maxDarts: dartsLeft, doubleOut: doubleOut);
    if (path != null) return path.first;
    if (remaining > 170) {
      // Bei Rest knapp über 180 nicht auf "Bogey"-Zahlen stellen: einfach T20.
      return const DartThrow(20, 3);
    }
    final setup = Checkout.suggest(remaining, maxDarts: 3, doubleOut: doubleOut);
    if (setup != null && setup.length > 1) {
      // Erster Dart des Drei-Dart-Wegs (z. B. T19 bei 159 nicht möglich →
      // T20). Nur nehmen, wenn er keinen Bust riskiert.
      final first = setup.first;
      if (remaining - first.score >= 2) return first;
    }
    if (remaining > 60) return const DartThrow(20, 3);
    // Kleiner Rest ohne Finish mit den restlichen Darts: Single so stellen,
    // dass ein gutes Doppel bleibt.
    for (final d in const [32, 40, 16, 24, 36, 20, 8, 12, 4, 2]) {
      final s = remaining - d;
      if (s >= 1 && s <= 20) return DartThrow(s, 1);
    }
    return const DartThrow(1, 1);
  }

  /// Wo landet ein Dart, der auf [aim] geworfen wird?
  DartThrow land(DartThrow aim, Random rnd) {
    final r = rnd.nextDouble();
    final s = aim.segment;
    final a = accuracy;
    if (s == 25) {
      if (aim.multiplier == 2) {
        final pDb = doubleRate * 0.75;
        if (r < pDb) return const DartThrow(25, 2);
        if (r < pDb + 0.25 + 0.2 * a) return const DartThrow(25, 1);
      } else {
        if (r < 0.35 + 0.4 * a) return const DartThrow(25, 1);
        if (r < 0.45 + 0.45 * a) return const DartThrow(25, 2);
      }
      return DartThrow(boardOrder[rnd.nextInt(20)], 1);
    }
    final dir = rnd.nextBool() ? 1 : -1;
    switch (aim.multiplier) {
      case 3:
        if (r < a) return DartThrow(s, 3);
        final q = (r - a) / (1 - a);
        if (q < 0.68) return DartThrow(s, 1);
        if (q < 0.94) return DartThrow(_neighbor(s, dir), 1);
        if (q < 0.985) return DartThrow(_neighbor(s, dir), 3);
        return const DartThrow.miss();
      case 2:
        if (r < doubleRate) return DartThrow(s, 2);
        final q = (r - doubleRate) / (1 - doubleRate);
        if (q < 0.45) return const DartThrow.miss();
        if (q < 0.85) return DartThrow(s, 1);
        if (q < 0.93) return DartThrow(_neighbor(s, dir), 2);
        return DartThrow(_neighbor(s, dir), 1);
      default:
        final hit = 0.8 + 0.17 * a;
        if (r < hit) return DartThrow(s, 1);
        final q = (r - hit) / (1 - hit);
        if (q < 0.25) return DartThrow(s, 3);
        if (q < 0.35) return DartThrow(s, 2);
        return DartThrow(_neighbor(s, dir), 1);
    }
  }

  /// Simuliert eine Aufnahme bei Rest [remaining] (Spieler ist "drin").
  SimVisit visit(int remaining, Random rnd) {
    final darts = <DartThrow>[];
    var rest = remaining;
    for (var i = 0; i < 3; i++) {
      final d = land(aimFor(rest, 3 - i), rnd);
      darts.add(d);
      final next = rest - d.score;
      final bust = next < 0 ||
          (doubleOut && next == 1) ||
          (next == 0 && doubleOut && !d.isDouble);
      if (bust) return SimVisit(darts, 0, bust: true);
      rest = next;
      if (rest == 0) return SimVisit(darts, remaining, checkout: true);
    }
    return SimVisit(darts, remaining - rest);
  }

  /// Durchschnitt simulierter 501-Legs (zum Einstellen und für Tests).
  double measureAverage({int legs = 250, int seed = 1, int start = 501}) {
    final rnd = Random(seed);
    var points = 0;
    var darts = 0;
    for (var l = 0; l < legs; l++) {
      var rest = start;
      var guard = 0;
      while (rest > 0 && guard++ < 200) {
        final v = visit(rest, rnd);
        points += v.scored;
        darts += v.dartCount;
        rest -= v.scored;
      }
    }
    return darts == 0 ? 0 : points / darts * 3;
  }
}
