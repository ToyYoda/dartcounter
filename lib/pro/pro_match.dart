/// Datenmodell für historische Profi-Spiele ("Spiel gegen Profi").
///
/// Gespeichert wird pro Leg nur, was man aus einer TV-Übertragung oder einem
/// Spielbericht ablesen kann: die Punktzahl jeder Aufnahme beider Spieler
/// (Bust = 0) und beim Gewinner, mit wie vielen Darts er ausgecheckt hat.
///
/// JSON-Format (eine Datei kann ein Spiel oder eine Liste von Spielen sein):
/// ```json
/// {
///   "id": "wm2024-finale",
///   "event": "PDC World Championship 2024",
///   "round": "Finale",
///   "date": "2024-01-03",
///   "startScore": 501,
///   "legsToWin": 7,
///   "source": "TV-Übertragung, selbst erfasst",
///   "players": [ {"name": "Spieler A", "average": 102.3},
///                {"name": "Spieler B"} ],
///   "legs": [
///     {"starter": 0, "winner": 0, "checkoutDarts": 2,
///      "visits": [[100, 140, 85, 60, 116], [60, 81, 45, 100]]}
///   ]
/// }
/// ```
library;

import '../domain/checkout.dart';

class ProPlayer {
  final String name;

  /// Drei-Dart-Schnitt im Spiel (optional; sonst aus den Aufnahmen berechnet).
  final double? average;

  /// Checkout-Quote in Prozent (optional, für die Simulation).
  final double? checkoutPct;

  const ProPlayer({required this.name, this.average, this.checkoutPct});

  Map<String, dynamic> toJson() => {
        'name': name,
        if (average != null) 'average': average,
        if (checkoutPct != null) 'checkoutPct': checkoutPct,
      };

  factory ProPlayer.fromJson(Map<String, dynamic> json) => ProPlayer(
        name: (json['name'] as String).trim(),
        average: (json['average'] as num?)?.toDouble(),
        checkoutPct: (json['checkoutPct'] as num?)?.toDouble(),
      );
}

class ProLeg {
  /// Wer hat das Leg angeworfen (0 oder 1)?
  final int starter;

  /// Gewinner des Legs (0 oder 1).
  final int winner;

  /// Darts der letzten (Checkout-)Aufnahme des Gewinners, 1–3.
  final int checkoutDarts;

  /// Aufnahmen je Spieler: visits[0] = Spieler 0, visits[1] = Spieler 1.
  final List<List<int>> visits;

  const ProLeg({
    required this.starter,
    required this.winner,
    required this.visits,
    this.checkoutDarts = 3,
  });

  int dartsOf(int player) {
    final n = visits[player].length;
    if (n == 0) return 0;
    return player == winner ? (n - 1) * 3 + checkoutDarts : n * 3;
  }

  int pointsOf(int player) => visits[player].fold(0, (a, b) => a + b);

  Map<String, dynamic> toJson() => {
        'starter': starter,
        'winner': winner,
        'checkoutDarts': checkoutDarts,
        'visits': visits,
      };

  factory ProLeg.fromJson(Map<String, dynamic> json) => ProLeg(
        starter: json['starter'] as int? ?? 0,
        winner: json['winner'] as int,
        checkoutDarts: json['checkoutDarts'] as int? ?? 3,
        visits: [
          for (final v in (json['visits'] as List))
            [for (final s in (v as List)) (s as num).toInt()]
        ],
      );
}

class ProMatch {
  final String id;
  final String event;
  final String round;
  final String date;
  final int startScore;
  final bool doubleOut;

  /// "First to" in Legs (Satz-Formate werden als Legs nacheinander gespielt).
  final int legsToWin;
  final List<ProPlayer> players;
  final List<ProLeg> legs;

  /// Herkunft der Daten (z. B. "TV-Übertragung, selbst erfasst").
  final String source;

  const ProMatch({
    required this.id,
    required this.event,
    this.round = '',
    this.date = '',
    this.startScore = 501,
    this.doubleOut = true,
    required this.legsToWin,
    required this.players,
    required this.legs,
    this.source = '',
  });

  String get title =>
      '${players[0].name} – ${players[1].name}';

  String get subtitle => [
        event,
        if (round.isNotEmpty) round,
        if (date.isNotEmpty) date,
      ].join(' · ');

  /// Gewonnene Legs je Spieler laut Daten.
  List<int> get legScore => [
        legs.where((l) => l.winner == 0).length,
        legs.where((l) => l.winner == 1).length,
      ];

  /// Drei-Dart-Schnitt eines Spielers: aus den Daten oder berechnet.
  double averageOf(int player) {
    final given = players[player].average;
    if (given != null && given > 0) return given;
    var points = 0;
    var darts = 0;
    for (final l in legs) {
      points += l.pointsOf(player);
      darts += l.dartsOf(player);
    }
    return darts == 0 ? 60 : points / darts * 3;
  }

  /// Korrigiert Kleinigkeiten aus fremden Quellen: Checkout-Darts, die für
  /// das Finish nicht reichen, werden auf die kleinste mögliche Zahl gesetzt.
  ProMatch normalized() {
    final fixed = [
      for (final l in legs)
        if (l.visits.length == 2 &&
            l.winner >= 0 &&
            l.winner <= 1 &&
            l.visits[l.winner].isNotEmpty)
          ProLeg(
            starter: l.starter,
            winner: l.winner,
            visits: l.visits,
            checkoutDarts: _fixCheckoutDarts(
                l.visits[l.winner].last, l.checkoutDarts),
          )
        else
          l
    ];
    return ProMatch(
      id: id,
      event: event,
      round: round,
      date: date,
      startScore: startScore,
      doubleOut: doubleOut,
      legsToWin: legsToWin,
      players: players,
      legs: fixed,
      source: source,
    );
  }

  int _fixCheckoutDarts(int score, int darts) {
    final d = darts.clamp(1, 3);
    if (Checkout.suggest(score, maxDarts: d, doubleOut: doubleOut) != null) {
      return d;
    }
    for (var n = d + 1; n <= 3; n++) {
      if (Checkout.suggest(score, maxDarts: n, doubleOut: doubleOut) != null) {
        return n;
      }
    }
    return d;
  }

  /// Prüft die Daten; liefert eine Fehlermeldung oder null.
  String? validate() {
    if (players.length != 2) return 'Genau zwei Spieler nötig.';
    if (legs.isEmpty) return 'Mindestens ein Leg nötig.';
    for (var i = 0; i < legs.length; i++) {
      final l = legs[i];
      final n = 'Leg ${i + 1}';
      if (l.visits.length != 2) return '$n: Aufnahmen für beide Spieler nötig.';
      if (l.winner != 0 && l.winner != 1) return '$n: Gewinner fehlt.';
      if (l.checkoutDarts < 1 || l.checkoutDarts > 3) {
        return '$n: Checkout-Darts müssen 1–3 sein.';
      }
      for (var p = 0; p < 2; p++) {
        var rest = startScore;
        final v = l.visits[p];
        for (var k = 0; k < v.length; k++) {
          final s = v[k];
          if (s < 0 || s > 180) return '$n: Aufnahme $s ist ungültig.';
          if (s <= rest - (doubleOut ? 2 : 1) || s == rest) {
            rest -= s;
          } else {
            return '$n, ${players[p].name}: $s passt nicht zum Rest $rest '
                '(Bust bitte als 0 eintragen).';
          }
          if (rest == 0 && k != v.length - 1) {
            return '$n, ${players[p].name}: Aufnahmen nach dem Checkout.';
          }
        }
        if (p == l.winner && v.isNotEmpty && rest == 0) {
          final last = v.last;
          if (Checkout.suggest(last,
                  maxDarts: l.checkoutDarts, doubleOut: doubleOut) ==
              null) {
            return '$n: $last lässt sich nicht mit ${l.checkoutDarts} '
                '${l.checkoutDarts == 1 ? 'Dart' : 'Darts'} auschecken.';
          }
        }
        if (p == l.winner && rest != 0) {
          return '$n: ${players[p].name} hat das Leg nicht ausgecheckt '
              '(Rest $rest).';
        }
        if (p != l.winner && rest == 0) {
          return '$n: beide Spieler haben ausgecheckt.';
        }
      }
      // Reihenfolge: der Gewinner hat zuletzt geworfen.
      final w = l.visits[l.winner].length;
      final o = l.visits[1 - l.winner].length;
      final expected = l.starter == l.winner ? w - 1 : w;
      if (o != expected) {
        return '$n: Der Verlierer muss ${expected == 1 ? '1 Aufnahme' : '$expected Aufnahmen'} '
            'haben (hat $o).';
      }
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'event': event,
        if (round.isNotEmpty) 'round': round,
        if (date.isNotEmpty) 'date': date,
        'startScore': startScore,
        if (!doubleOut) 'doubleOut': false,
        'legsToWin': legsToWin,
        if (source.isNotEmpty) 'source': source,
        'players': players.map((p) => p.toJson()).toList(),
        'legs': legs.map((l) => l.toJson()).toList(),
      };

  factory ProMatch.fromJson(Map<String, dynamic> json) {
    final legs = [
      for (final l in (json['legs'] as List))
        ProLeg.fromJson(Map<String, dynamic>.from(l as Map))
    ];
    final players = [
      for (final p in (json['players'] as List))
        ProPlayer.fromJson(Map<String, dynamic>.from(p as Map))
    ];
    final wins = [
      legs.where((l) => l.winner == 0).length,
      legs.where((l) => l.winner == 1).length,
    ];
    return ProMatch(
      id: json['id'] as String,
      event: json['event'] as String? ?? '',
      round: json['round'] as String? ?? '',
      date: json['date'] as String? ?? '',
      startScore: json['startScore'] as int? ?? 501,
      doubleOut: json['doubleOut'] as bool? ?? true,
      legsToWin: json['legsToWin'] as int? ??
          (wins[0] > wins[1] ? wins[0] : wins[1]),
      source: json['source'] as String? ?? '',
      players: players,
      legs: legs,
    );
  }

  /// Liest eine JSON-Datei mit einem Spiel oder einer Liste von Spielen.
  static List<ProMatch> listFromJson(Object? data) {
    if (data is List) {
      return [
        for (final m in data)
          ProMatch.fromJson(Map<String, dynamic>.from(m as Map))
      ];
    }
    if (data is Map) {
      if (data['matches'] is List) return listFromJson(data['matches']);
      return [ProMatch.fromJson(Map<String, dynamic>.from(data))];
    }
    throw const FormatException('Kein Profi-Spiel im JSON gefunden.');
  }
}
