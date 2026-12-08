import 'dart_throw.dart';

/// Berechnet Finish-Vorschläge (z. B. 121 → T20 T11 D14).
class Checkout {
  Checkout._();

  static final List<DartThrow> _allDarts = [
    for (var s = 1; s <= 20; s++) DartThrow(s, 3),
    for (var s = 1; s <= 20; s++) DartThrow(s, 1),
    const DartThrow(25, 1),
    for (var s = 1; s <= 20; s++) DartThrow(s, 2),
    const DartThrow(25, 2),
  ];

  /// Bevorzugte Doppel zum Auschecken (niedriger Index = besser).
  static const List<int> _doublePreference = [
    20, 16, 18, 12, 10, 8, 19, 17, 14, 15, 13, 11, 6, 4, 9, 7, 5, 3, 2, 1, 25,
  ];

  static final Map<String, List<DartThrow>?> _cache = {};

  /// Liefert den besten Weg, [remaining] mit höchstens [maxDarts] Darts
  /// zu beenden, oder `null`, wenn das nicht möglich ist.
  static List<DartThrow>? suggest(int remaining,
      {int maxDarts = 3, bool doubleOut = true}) {
    if (remaining <= 0 || maxDarts <= 0) return null;
    if (remaining > 180) return null;
    final key = '$remaining/$maxDarts/$doubleOut';
    if (_cache.containsKey(key)) return _cache[key];

    List<DartThrow>? best;
    var bestCost = 1 << 30;

    bool isFinisher(DartThrow d) => doubleOut ? d.isDouble : true;

    void consider(List<DartThrow> path) {
      final cost = _cost(path, doubleOut);
      if (cost < bestCost) {
        bestCost = cost;
        best = List.of(path);
      }
    }

    for (final last in _allDarts) {
      if (!isFinisher(last)) continue;
      if (last.score == remaining) consider([last]);
    }
    if (best == null && maxDarts >= 2) {
      for (final a in _allDarts) {
        for (final last in _allDarts) {
          if (!isFinisher(last)) continue;
          if (a.score + last.score == remaining) consider([a, last]);
        }
      }
    }
    if (best == null && maxDarts >= 3) {
      for (final a in _allDarts) {
        if (a.score >= remaining) continue;
        for (final b in _allDarts) {
          if (a.score + b.score >= remaining) continue;
          for (final last in _allDarts) {
            if (!isFinisher(last)) continue;
            if (a.score + b.score + last.score == remaining) {
              consider([a, b, last]);
            }
          }
        }
      }
    }
    _cache[key] = best;
    return best;
  }

  /// Ob [remaining] mit 3 Darts zu beenden ist.
  static bool isFinishable(int remaining, {bool doubleOut = true}) =>
      suggest(remaining, doubleOut: doubleOut) != null;

  static int _cost(List<DartThrow> path, bool doubleOut) {
    var cost = 0;
    final last = path.last;
    if (doubleOut) {
      final idx = _doublePreference.indexOf(last.segment);
      cost += (idx < 0 ? 30 : idx) * 100;
    } else {
      cost += _setupCost(last) * 10;
    }
    for (var i = 0; i < path.length - 1; i++) {
      cost += _setupCost(path[i]);
    }
    return cost;
  }

  /// Wie angenehm ein Dart als Vorbereitungswurf ist.
  static int _setupCost(DartThrow d) {
    if (d.segment == 25) return d.multiplier == 2 ? 60 : 45;
    switch (d.multiplier) {
      case 3:
        return 20 - d.segment; // T20 am liebsten
      case 1:
        return 22 + (20 - d.segment);
      default:
        return 50 + (20 - d.segment); // Doppel als Vorbereitung vermeiden
    }
  }
}
