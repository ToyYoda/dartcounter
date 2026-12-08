import '../domain/dart_throw.dart';

/// Die Solo-Trainingsspiele.
enum TrainingGame {
  aroundTheClock,
  bobs27,
  shanghai,
  scoring,
  checkout121,
  catch40,
}

/// Eine Variante eines Trainingsspiels (z. B. "nur Doppel").
class TrainingVariant {
  final int value;
  final String label;

  const TrainingVariant(this.value, this.label);
}

/// Beschreibung eines Trainingsspiels für Auswahl und Statistik.
class TrainingInfo {
  final TrainingGame game;
  final String name;

  /// Ein Satz für die Übersicht.
  final String short;

  /// Ausführliche Regeln.
  final String rules;

  /// Was trainiert wird (Kategorie).
  final String focus;
  final List<TrainingVariant> variants;

  /// Ob ein höheres Ergebnis besser ist (sonst: weniger Darts = besser).
  final bool higherIsBetter;

  /// Einheit des Ergebnisses, z. B. "Punkte" oder "Darts".
  final String unit;

  const TrainingInfo({
    required this.game,
    required this.name,
    required this.short,
    required this.rules,
    required this.focus,
    required this.variants,
    required this.unit,
    this.higherIsBetter = true,
  });

  TrainingVariant variant(int value) => variants.firstWhere(
      (v) => v.value == value,
      orElse: () => variants.first);

  bool isBetter(int a, int b) => higherIsBetter ? a > b : a < b;

  static TrainingInfo of(TrainingGame game) =>
      all.firstWhere((i) => i.game == game);

  static const all = [
    TrainingInfo(
      game: TrainingGame.aroundTheClock,
      name: 'Around the Clock',
      focus: 'Treffsicherheit',
      short: 'Alle Zahlen von 1 bis 20 und Bull der Reihe nach treffen.',
      rules: 'Triff nacheinander 1, 2, 3 … 20 und zum Schluss Bull. '
          'Erst wenn das aktuelle Ziel getroffen ist, geht es zur nächsten '
          'Zahl. Bei „Doppel“ zählen nur Doppel (Bull = Bullseye), bei '
          '„Triple“ nur Triple (ohne Bull). Ergebnis: benötigte Darts – '
          'weniger ist besser.',
      variants: [
        TrainingVariant(1, 'Ganzes Segment'),
        TrainingVariant(2, 'Nur Doppel'),
        TrainingVariant(3, 'Nur Triple'),
      ],
      unit: 'Darts',
      higherIsBetter: false,
    ),
    TrainingInfo(
      game: TrainingGame.bobs27,
      name: "Bob's 27",
      focus: 'Doppel',
      short: 'Doppel-Training: Start mit 27 Punkten, D1 bis Bull.',
      rules: 'Du startest mit 27 Punkten und wirfst je 3 Darts auf D1, D2 … '
          'D20 und Bullseye. Jeder Treffer bringt den Wert des Doppels '
          '(D5 = 10, Bull = 50). Triffst du in einer Runde kein einziges Mal, '
          'wird der Wert einmal abgezogen. Fällt dein Stand auf 0 oder '
          'darunter, ist das Spiel vorbei. Ergebnis: Endstand.',
      variants: [TrainingVariant(1, 'Standard')],
      unit: 'Punkte',
    ),
    TrainingInfo(
      game: TrainingGame.shanghai,
      name: 'Shanghai',
      focus: 'Treffsicherheit',
      short: 'Pro Runde eine Zahl, Single, Doppel und Triple zählen.',
      rules: 'In Runde 1 zählt nur die 1, in Runde 2 nur die 2 usw. – je 3 '
          'Darts. Punkte = getroffener Wert (Triple 5 = 15). Wer in einer Runde '
          'Single, Doppel und Triple der Zahl trifft, wirft einen „Shanghai“. '
          'Ergebnis: Gesamtpunkte.',
      variants: [
        TrainingVariant(7, '1 bis 7'),
        TrainingVariant(20, '1 bis 20'),
      ],
      unit: 'Punkte',
    ),
    TrainingInfo(
      game: TrainingGame.scoring,
      name: 'Scoring',
      focus: 'Punkten',
      short: 'Möglichst viele Punkte mit einer festen Zahl an Darts.',
      rules: 'Wirf so viele Punkte wie möglich, am besten auf die T20. '
          'Jeder Treffer zählt. „99 Darts“ (33 Aufnahmen) ist der Klassiker, '
          'um den eigenen Schnitt zu messen. Ergebnis: Gesamtpunkte, dazu der '
          '3-Dart-Schnitt.',
      variants: [
        TrainingVariant(33, '99 Darts'),
        TrainingVariant(10, '30 Darts'),
      ],
      unit: 'Punkte',
    ),
    TrainingInfo(
      game: TrainingGame.checkout121,
      name: '121 Checkout',
      focus: 'Finishen',
      short: '121 mit 9 Darts auschecken – bei Erfolg steigt das Ziel.',
      rules: 'Checke das Ziel (Start 121) mit höchstens 9 Darts über ein '
          'Doppel aus. Geschafft: Das nächste Ziel ist 1 höher. Nicht '
          'geschafft: Das Ziel sinkt um 1 (nicht unter 121). Überwerfen '
          'beendet die Aufnahme wie bei X01. Ergebnis: höchstes geschafftes '
          'Finish.',
      variants: [
        TrainingVariant(10, '10 Versuche'),
        TrainingVariant(20, '20 Versuche'),
      ],
      unit: 'Finish',
    ),
    TrainingInfo(
      game: TrainingGame.catch40,
      name: 'Catch 40',
      focus: 'Finishen',
      short: 'Alle Finishes von 61 bis 100 mit je 6 Darts.',
      rules: 'Checke nacheinander 61, 62 … 100 über ein Doppel aus, je '
          'höchstens 6 Darts. Mit 1–2 Darts gibt es 3 Punkte, mit 3 Darts 2 '
          'Punkte, mit 4–6 Darts 1 Punkt. Überwerfen beendet die Zahl ohne '
          'Punkte. Ergebnis: Gesamtpunkte.',
      variants: [TrainingVariant(1, 'Standard')],
      unit: 'Punkte',
    ),
  ];
}

/// Einstellungen einer Trainingseinheit.
class TrainingConfig {
  final TrainingGame game;

  /// Bedeutung je Spiel, siehe [TrainingInfo.variants].
  final int variant;

  const TrainingConfig(this.game, this.variant);

  TrainingInfo get info => TrainingInfo.of(game);

  /// Schlüssel für Bestwerte (Spiel + Variante).
  String get key => '${game.name}:$variant';

  String get title {
    final i = info;
    return i.variants.length > 1
        ? '${i.name} · ${i.variant(variant).label}'
        : i.name;
  }

  Map<String, dynamic> toJson() => {'game': game.name, 'variant': variant};

  factory TrainingConfig.fromJson(Map<String, dynamic> json) {
    final game = TrainingGame.values.firstWhere((g) => g.name == json['game'],
        orElse: () => TrainingGame.aroundTheClock);
    return TrainingConfig(game, json['variant'] as int? ?? 1);
  }

  static TrainingConfig fromKey(String key) {
    final parts = key.split(':');
    return TrainingConfig.fromJson({
      'game': parts.first,
      'variant': parts.length > 1 ? int.tryParse(parts[1]) : null,
    });
  }

  @override
  bool operator ==(Object other) =>
      other is TrainingConfig && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

/// Eine laufende Trainingseinheit (nur Würfe, Stand wird nachgerechnet).
class TrainingSession {
  final String id;
  final String playerId;
  final TrainingConfig config;
  final List<DartThrow> darts;
  final DateTime startedAt;

  const TrainingSession({
    required this.id,
    required this.playerId,
    required this.config,
    required this.darts,
    required this.startedAt,
  });

  TrainingSession withDarts(List<DartThrow> darts) => TrainingSession(
      id: id,
      playerId: playerId,
      config: config,
      darts: darts,
      startedAt: startedAt);

  Map<String, dynamic> toJson() => {
        'id': id,
        'playerId': playerId,
        'config': config.toJson(),
        'darts': darts.map((d) => d.toJson()).toList(),
        'startedAt': startedAt.toIso8601String(),
      };

  factory TrainingSession.fromJson(Map<String, dynamic> json) =>
      TrainingSession(
        id: json['id'] as String,
        playerId: json['playerId'] as String,
        config: TrainingConfig.fromJson(
            Map<String, dynamic>.from(json['config'] as Map)),
        darts: [
          for (final d in json['darts'] as List)
            DartThrow.fromJson(Map<String, dynamic>.from(d as Map))
        ],
        startedAt: DateTime.parse(json['startedAt'] as String),
      );
}

/// Ergebnis einer beendeten Trainingseinheit.
class TrainingResult {
  final String id;
  final String playerId;
  final TrainingConfig config;

  /// Hauptwert (siehe [TrainingInfo.unit]).
  final int score;
  final int darts;

  /// Weitere Kennzahlen, z. B. {'hits': 12, 'successes': 4}.
  final Map<String, num> details;
  final DateTime finishedAt;

  const TrainingResult({
    required this.id,
    required this.playerId,
    required this.config,
    required this.score,
    required this.darts,
    required this.details,
    required this.finishedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'playerId': playerId,
        'config': config.toJson(),
        'score': score,
        'darts': darts,
        'details': details,
        'finishedAt': finishedAt.toIso8601String(),
      };

  factory TrainingResult.fromJson(Map<String, dynamic> json) => TrainingResult(
        id: json['id'] as String,
        playerId: json['playerId'] as String,
        config: TrainingConfig.fromJson(
            Map<String, dynamic>.from(json['config'] as Map)),
        score: json['score'] as int,
        darts: json['darts'] as int? ?? 0,
        details: {
          for (final e in Map<String, dynamic>.from(
                  json['details'] as Map? ?? const {})
              .entries)
            if (e.value is num) e.key: e.value as num
        },
        finishedAt: DateTime.parse(json['finishedAt'] as String),
      );
}

/// Zusammenfassung aller Ergebnisse eines Spielers in einem Spiel/Variante.
class TrainingRecord {
  final TrainingConfig config;
  final int played;
  final int best;
  final double average;
  final TrainingResult last;

  const TrainingRecord({
    required this.config,
    required this.played,
    required this.best,
    required this.average,
    required this.last,
  });

  static Map<String, TrainingRecord> compute(
      String playerId, List<TrainingResult> results) {
    final byKey = <String, List<TrainingResult>>{};
    for (final r in results) {
      if (r.playerId != playerId) continue;
      byKey.putIfAbsent(r.config.key, () => []).add(r);
    }
    return {
      for (final e in byKey.entries)
        e.key: () {
          final list = e.value
            ..sort((a, b) => a.finishedAt.compareTo(b.finishedAt));
          final info = list.first.config.info;
          var best = list.first.score;
          var sum = 0;
          for (final r in list) {
            sum += r.score;
            if (info.isBetter(r.score, best)) best = r.score;
          }
          return TrainingRecord(
            config: list.first.config,
            played: list.length,
            best: best,
            average: sum / list.length,
            last: list.last,
          );
        }(),
    };
  }
}
