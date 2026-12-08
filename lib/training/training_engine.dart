import '../domain/checkout.dart';
import '../domain/dart_throw.dart';
import 'training_game.dart';

/// Rechnet den Stand einer Trainingseinheit aus den geworfenen Darts.
///
/// Wie bei den Spielen wird nur die Wurfliste gespeichert; Rückgängig
/// heißt: letzten Dart entfernen und neu berechnen ([replay]).
abstract class TrainingEngine {
  final TrainingConfig config;
  final List<DartThrow> darts = [];

  /// Darts der laufenden Aufnahme.
  final List<DartThrow> visit = [];

  /// Darts der zuletzt abgeschlossenen Aufnahme.
  List<DartThrow> lastVisit = const [];

  TrainingEngine(this.config);

  static TrainingEngine create(TrainingConfig config) => switch (config.game) {
        TrainingGame.aroundTheClock => AroundTheClockEngine(config),
        TrainingGame.bobs27 => Bobs27Engine(config),
        TrainingGame.shanghai => ShanghaiEngine(config),
        TrainingGame.scoring => ScoringEngine(config),
        TrainingGame.checkout121 => Checkout121Engine(config),
        TrainingGame.catch40 => Catch40Engine(config),
      };

  static TrainingEngine replay(TrainingConfig config, List<DartThrow> darts) {
    final e = create(config);
    for (final d in darts) {
      e.throwDart(d);
    }
    return e;
  }

  bool get isFinished;

  /// Hauptwert für Anzeige und Statistik.
  int get score;

  /// Weitere Kennzahlen für das Ergebnis.
  Map<String, num> get details => const {};

  /// Zielfelder für die Dartscheibe (1–20, 25 = Bull).
  Set<int> get highlight;

  /// Großes Ziel, z. B. "D7", "T20" oder "121".
  String get targetLabel;

  /// Kleine Zeile unter dem Ziel, z. B. Finish-Weg.
  String? get targetHint => null;

  /// Fortschritt, z. B. "Zahl 5 / 21".
  String get progress;

  /// Weitere Kennzahlen als (Bezeichnung, Wert) für die Anzeige.
  List<(String, String)> get stats;

  /// Darts, die in der aktuellen Aufnahme noch übrig sind.
  int get dartsLeftInVisit => 3 - visit.length;

  /// Eine Meldung zum letzten Dart, z. B. "Shanghai!" oder "Überworfen".
  String? message;

  void throwDart(DartThrow d) {
    if (isFinished) return;
    message = null;
    darts.add(d);
    visit.add(d);
    onDart(d);
    if (visit.length >= 3) endVisit();
  }

  void onDart(DartThrow d);

  void endVisit() {
    if (visit.isEmpty) return;
    lastVisit = List.unmodifiable(visit);
    visit.clear();
    onVisitEnd();
  }

  void onVisitEnd() {}

  static String fieldLabel(int segment, int multiplier) {
    if (segment == 25) return multiplier == 2 ? 'Bull' : '25';
    return switch (multiplier) { 2 => 'D$segment', 3 => 'T$segment', _ => '$segment' };
  }
}

// ------------------------------------------------------- Around the Clock

class AroundTheClockEngine extends TrainingEngine {
  /// 1 = ganzes Segment, 2 = nur Doppel, 3 = nur Triple.
  final int mode;
  late final List<int> targets = [
    for (var i = 1; i <= 20; i++) i,
    if (mode != 3) 25,
  ];
  int index = 0;
  int hits = 0;

  AroundTheClockEngine(super.config) : mode = config.variant.clamp(1, 3);

  int get target => targets[index.clamp(0, targets.length - 1)];

  bool isHit(DartThrow d) =>
      d.segment == target && (mode == 1 || d.multiplier == mode);

  @override
  void onDart(DartThrow d) {
    if (isHit(d)) {
      hits++;
      index++;
      if (isFinished) endVisit();
    }
  }

  @override
  bool get isFinished => index >= targets.length;

  @override
  int get score => darts.length;

  @override
  Map<String, num> get details => {'hits': hits};

  @override
  Set<int> get highlight => isFinished ? const {} : {target};

  @override
  String get targetLabel => TrainingEngine.fieldLabel(target, mode == 1 ? 1 : mode)
      .replaceFirst('25', 'Bull');

  @override
  String get progress => 'Ziel ${(index + 1).clamp(1, targets.length)} / ${targets.length}';

  @override
  List<(String, String)> get stats => [
        ('Darts', '${darts.length}'),
        ('Trefferquote', _pct(hits, darts.length)),
      ];
}

// ---------------------------------------------------------------- Bob's 27

class Bobs27Engine extends TrainingEngine {
  static const targets = [
    1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 25
  ];
  int round = 0;
  int points = 27;
  int hitsThisRound = 0;
  int hits = 0;
  bool busted = false;

  Bobs27Engine(super.config);

  int get target => targets[round.clamp(0, targets.length - 1)];
  int get value => target * 2;

  @override
  void onDart(DartThrow d) {
    if (d.segment == target && d.multiplier == 2) {
      hitsThisRound++;
      hits++;
      points += value;
    }
  }

  @override
  void onVisitEnd() {
    if (hitsThisRound == 0) {
      points -= value;
      message = '−$value';
    }
    hitsThisRound = 0;
    round++;
    if (points <= 0) busted = true;
  }

  @override
  bool get isFinished => busted || round >= targets.length;

  @override
  int get score => points;

  @override
  Map<String, num> get details =>
      {'hits': hits, 'rounds': round, 'busted': busted ? 1 : 0};

  @override
  Set<int> get highlight => isFinished ? const {} : {target};

  @override
  String get targetLabel => TrainingEngine.fieldLabel(target, 2);

  @override
  String? get targetHint =>
      'Treffer +$value · kein Treffer −$value';

  @override
  String get progress => 'Runde ${(round + 1).clamp(1, 21)} / 21';

  @override
  List<(String, String)> get stats => [
        ('Stand', '$points'),
        ('Doppelquote', _pct(hits, darts.length)),
      ];
}

// ----------------------------------------------------------------- Shanghai

class ShanghaiEngine extends TrainingEngine {
  final int rounds;
  int round = 1;
  int points = 0;
  int shanghais = 0;
  int hits = 0;
  final Set<int> _multipliers = {};

  ShanghaiEngine(super.config) : rounds = config.variant == 20 ? 20 : 7;

  @override
  void onDart(DartThrow d) {
    if (d.segment == round) {
      points += d.score;
      hits++;
      _multipliers.add(d.multiplier);
      if (_multipliers.length == 3) {
        shanghais++;
        message = 'Shanghai!';
      }
    }
  }

  @override
  void onVisitEnd() {
    _multipliers.clear();
    round++;
  }

  @override
  bool get isFinished => round > rounds;

  @override
  int get score => points;

  @override
  Map<String, num> get details => {'shanghais': shanghais, 'hits': hits};

  @override
  Set<int> get highlight => isFinished ? const {} : {round};

  @override
  String get targetLabel => '${round.clamp(1, rounds)}';

  @override
  String? get targetHint => 'Single · Doppel · Triple = Shanghai';

  @override
  String get progress => 'Runde ${round.clamp(1, rounds)} / $rounds';

  @override
  List<(String, String)> get stats => [
        ('Punkte', '$points'),
        ('Trefferquote', _pct(hits, darts.length)),
        ('Shanghais', '$shanghais'),
      ];
}

// ------------------------------------------------------------------ Scoring

class ScoringEngine extends TrainingEngine {
  final int visits;
  int points = 0;
  int visitsDone = 0;
  int highestVisit = 0;
  int count100 = 0;
  int count140 = 0;
  int count180 = 0;
  int _visitPoints = 0;

  ScoringEngine(super.config) : visits = config.variant.clamp(1, 100);

  @override
  void onDart(DartThrow d) {
    points += d.score;
    _visitPoints += d.score;
  }

  @override
  void onVisitEnd() {
    visitsDone++;
    final v = _visitPoints;
    _visitPoints = 0;
    if (v > highestVisit) highestVisit = v;
    if (v == 180) {
      count180++;
      message = '180!';
    } else if (v >= 140) {
      count140++;
    } else if (v >= 100) {
      count100++;
    }
  }

  double get average => darts.isEmpty ? 0 : points / darts.length * 3;

  @override
  bool get isFinished => visitsDone >= visits;

  @override
  int get score => points;

  @override
  Map<String, num> get details => {
        'average': double.parse(average.toStringAsFixed(2)),
        'highest': highestVisit,
        '180': count180,
        '140': count140,
        '100': count100,
      };

  @override
  Set<int> get highlight => const {20};

  @override
  String get targetLabel => 'T20';

  @override
  String? get targetHint => 'Jeder Treffer zählt';

  @override
  String get progress =>
      'Aufnahme ${(visitsDone + 1).clamp(1, visits)} / $visits';

  @override
  List<(String, String)> get stats => [
        ('Punkte', '$points'),
        ('Ø 3 Darts', average.toStringAsFixed(1)),
        ('Höchste', '$highestVisit'),
        ('100+ / 140+ / 180', '$count100 / $count140 / $count180'),
      ];
}

// ---------------------------------------------------------- Checkout-Basis

/// Gemeinsame Logik für Finish-Training: eine Zahl mit begrenzten Darts
/// über ein Doppel auschecken.
abstract class _CheckoutEngine extends TrainingEngine {
  _CheckoutEngine(super.config);

  /// Darts pro Versuch.
  int get maxDarts;

  /// Ob Überwerfen den ganzen Versuch beendet (sonst nur die Aufnahme).
  bool get bustEndsAttempt;

  int target = 0;
  int remaining = 0;
  int _visitStart = 0;

  /// Bereits verbrauchte Darts im Versuch (nach Überwerfen aufgerundet).
  int used = 0;
  int attempts = 0;
  int successes = 0;

  void startAttempt(int value) {
    target = value;
    remaining = value;
    _visitStart = value;
    used = 0;
  }

  /// Versuch beendet. [darts] = benötigte Darts bei Erfolg, sonst null.
  void onAttemptEnd(int? darts);

  @override
  void onDart(DartThrow d) {
    used++;
    final rest = remaining - d.score;
    if (rest == 0 && d.isDouble) {
      remaining = 0;
      successes++;
      attempts++;
      message = 'Gecheckt!';
      final n = used;
      _forceEndVisit();
      onAttemptEnd(n);
      return;
    }
    if (rest < 2) {
      message = 'Überworfen';
      remaining = _visitStart;
      if (bustEndsAttempt) {
        attempts++;
        _forceEndVisit();
        onAttemptEnd(null);
        return;
      }
      used = ((used + 2) ~/ 3) * 3;
      _forceEndVisit();
    } else {
      remaining = rest;
    }
    if (used >= maxDarts && visit.isNotEmpty) {
      attempts++;
      _forceEndVisit();
      onAttemptEnd(null);
    } else if (used >= maxDarts) {
      attempts++;
      onAttemptEnd(null);
    }
  }

  bool _ending = false;

  void _forceEndVisit() {
    if (_ending) return;
    _ending = true;
    endVisit();
    _ending = false;
  }

  @override
  void onVisitEnd() {
    _visitStart = remaining;
  }

  @override
  Set<int> get highlight {
    if (isFinished) return const {};
    final path = _path;
    if (path == null) return const {20};
    return {path.first.segment};
  }

  List<DartThrow>? get _path =>
      Checkout.suggest(remaining, maxDarts: dartsLeftInVisit);

  @override
  String get targetLabel => '$remaining';

  @override
  String? get targetHint {
    if (isFinished) return null;
    final path = _path;
    final left = maxDarts - used;
    final dartsText = left == 1 ? '1 Dart' : '$left Darts';
    if (path == null) return 'Ziel $target · noch $dartsText';
    return '${path.map((d) => d.label).join(' · ')}  ($dartsText)';
  }
}

// ------------------------------------------------------------ 121 Checkout

class Checkout121Engine extends _CheckoutEngine {
  static const start = 121;
  final int totalAttempts;
  int best = 0;

  Checkout121Engine(super.config) : totalAttempts = config.variant.clamp(1, 100) {
    startAttempt(start);
  }

  @override
  int get maxDarts => 9;

  @override
  bool get bustEndsAttempt => false;

  @override
  void onAttemptEnd(int? darts) {
    if (darts != null) {
      if (target > best) best = target;
      startAttempt(target + 1);
    } else {
      message = 'Nicht geschafft';
      startAttempt(target > start ? target - 1 : start);
    }
  }

  @override
  bool get isFinished => attempts >= totalAttempts;

  @override
  int get score => best;

  @override
  Map<String, num> get details =>
      {'successes': successes, 'attempts': attempts};

  @override
  String get progress =>
      'Versuch ${(attempts + 1).clamp(1, totalAttempts)} / $totalAttempts';

  @override
  List<(String, String)> get stats => [
        ('Ziel', '$target'),
        ('Geschafft', '$successes / $attempts'),
        ('Höchstes', best == 0 ? '–' : '$best'),
      ];
}

// ----------------------------------------------------------------- Catch 40

class Catch40Engine extends _CheckoutEngine {
  static const first = 61;
  static const last = 100;
  int points = 0;

  Catch40Engine(super.config) {
    startAttempt(first);
  }

  @override
  int get maxDarts => 6;

  @override
  bool get bustEndsAttempt => true;

  static int pointsFor(int darts) => darts <= 2 ? 3 : darts == 3 ? 2 : 1;

  @override
  void onAttemptEnd(int? darts) {
    if (darts != null) {
      final p = pointsFor(darts);
      points += p;
      message = '+$p';
    } else if (message == null) {
      message = 'Nicht geschafft';
    }
    if (target < last) startAttempt(target + 1);
  }

  @override
  bool get isFinished => attempts >= last - first + 1;

  @override
  int get score => points;

  @override
  Map<String, num> get details => {'successes': successes};

  @override
  String get progress =>
      'Zahl ${(attempts + 1).clamp(1, 40)} / 40';

  @override
  List<(String, String)> get stats => [
        ('Punkte', '$points'),
        ('Gecheckt', '$successes / $attempts'),
      ];
}

String _pct(int a, int b) =>
    b == 0 ? '–' : '${(a / b * 100).toStringAsFixed(0)} %';
