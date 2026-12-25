import 'custom_rules.dart';

/// "Spiel gegen Profi": Bezug auf ein historisches Profi-Spiel.
///
/// Der Profi ist ein eigener Spieler mit der ID [proPlayerId]. Seine
/// Aufnahmen kommen aus den echten Daten; reichen sie nicht (Leg dauert
/// länger als im Original), wird simuliert.
class ProGameSetup {
  /// ID des Profi-Spiels in der Profi-Datenbank.
  final String proMatchId;

  /// Welcher Spieler der Daten (0/1) ist der Gegner? Der andere ist die
  /// Rolle, die der Nutzer übernimmt.
  final int proIndex;

  /// Erstes Leg der Daten, mit dem gespielt wird (bei "einzelnes Leg").
  final int legOffset;

  final String proName;
  final String roleName;

  /// Drei-Dart-Schnitt des Profis für die Simulation.
  final double proAverage;
  final double? proCheckoutPct;

  /// Titel des Original-Spiels (für die Anzeige).
  final String matchTitle;

  const ProGameSetup({
    required this.proMatchId,
    required this.proIndex,
    this.legOffset = 0,
    required this.proName,
    required this.roleName,
    required this.proAverage,
    this.proCheckoutPct,
    this.matchTitle = '',
  });

  /// Spieler-ID des Profis (stabil, damit die Statistik zusammenpasst).
  String get proPlayerId => 'pro:${proName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}';

  int get roleIndex => 1 - proIndex;

  Map<String, dynamic> toJson() => {
        'match': proMatchId,
        'proIndex': proIndex,
        'legOffset': legOffset,
        'proName': proName,
        'roleName': roleName,
        'proAverage': proAverage,
        if (proCheckoutPct != null) 'proCheckoutPct': proCheckoutPct,
        'title': matchTitle,
      };

  factory ProGameSetup.fromJson(Map<String, dynamic> json) => ProGameSetup(
        proMatchId: json['match'] as String,
        proIndex: json['proIndex'] as int? ?? 0,
        legOffset: json['legOffset'] as int? ?? 0,
        proName: json['proName'] as String? ?? 'Profi',
        roleName: json['roleName'] as String? ?? '',
        proAverage: (json['proAverage'] as num?)?.toDouble() ?? 90,
        proCheckoutPct: (json['proCheckoutPct'] as num?)?.toDouble(),
        matchTitle: json['title'] as String? ?? '',
      );
}

enum GameMode { x01, cricket, custom }

/// Punktevariante beim Cricket.
enum CricketScoring {
  /// Wer eine Zahl geschlossen hat, bekommt Pluspunkte, solange Gegner offen
  /// sind. Gewinner: alles zu und mindestens gleich viele Punkte.
  standard,

  /// Cut-Throat: Treffer auf eine geschlossene Zahl geben allen Gegnern
  /// Minuspunkte, die sie noch offen haben. Gewinner: alles zu und die
  /// wenigsten Punkte.
  cutThroat,

  /// Nur schließen, keine Punkte.
  noScore,
}

/// Einstellungen eines Spiels.
class GameConfig {
  final GameMode mode;

  /// X01: Startpunkte (301 / 501).
  final int startScore;
  final bool doubleIn;
  final bool doubleOut;

  final CricketScoring cricketScoring;

  /// Cricket: sechs ausgeloste Zahlen (je Leg neu) statt 15 bis 20.
  final bool cricketRandom;

  /// Anzahl gewonnener Legs, die zum Spielsieg nötig sind ("First to").
  final int legsToWin;

  /// Bevorzugte Eingabe bei X01: pro Aufnahme statt pro Dart.
  /// (Reine Bedienung, beeinflusst die Regeln nicht.)
  final bool perTurnInput;

  /// Eigener Modus: von der KI erzeugte Regeln.
  final CustomRules? customRules;

  /// Spiel gegen Profi (nur X01).
  final ProGameSetup? pro;

  const GameConfig({
    this.mode = GameMode.x01,
    this.startScore = 501,
    this.doubleIn = false,
    this.doubleOut = true,
    this.cricketScoring = CricketScoring.standard,
    this.cricketRandom = false,
    this.legsToWin = 1,
    this.perTurnInput = false,
    this.customRules,
    this.pro,
  });

  bool get isPro => pro != null;

  bool get isCricket => mode == GameMode.cricket;
  bool get isCustom => mode == GameMode.custom;
  bool get isX01 => mode == GameMode.x01;

  String get description {
    final parts = <String>[];
    if (pro != null) parts.add('Gegen ${pro!.proName}');
    if (isCustom) {
      parts.add(customRules?.name ?? 'Eigener Modus');
    } else if (isCricket) {
      parts.add(switch (cricketScoring) {
        CricketScoring.standard => 'Cricket',
        CricketScoring.cutThroat => 'Cricket Cut-Throat',
        CricketScoring.noScore => 'Cricket ohne Punkte',
      });
      if (cricketRandom) parts.add('Zufallszahlen');
    } else {
      parts.add('$startScore');
      parts.add(doubleIn ? 'Double-In' : 'Straight-In');
      parts.add(doubleOut ? 'Double-Out' : 'Single-Out');
    }
    if (legsToWin > 1) parts.add('First to $legsToWin');
    return parts.join(' · ');
  }

  GameConfig copyWith({bool? perTurnInput}) => GameConfig(
        mode: mode,
        startScore: startScore,
        doubleIn: doubleIn,
        doubleOut: doubleOut,
        cricketScoring: cricketScoring,
        cricketRandom: cricketRandom,
        legsToWin: legsToWin,
        perTurnInput: perTurnInput ?? this.perTurnInput,
        customRules: customRules,
        pro: pro,
      );

  Map<String, dynamic> toJson() => {
        'mode': mode.name,
        'startScore': startScore,
        'doubleIn': doubleIn,
        'doubleOut': doubleOut,
        'cricketScoring': cricketScoring.name,
        'cricketRandom': cricketRandom,
        'legsToWin': legsToWin,
        'perTurnInput': perTurnInput,
        if (customRules != null) 'custom': customRules!.toJson(),
        if (pro != null) 'pro': pro!.toJson(),
      };

  factory GameConfig.fromJson(Map<String, dynamic> json) => GameConfig(
        mode: GameMode.values.firstWhere((m) => m.name == json['mode'],
            orElse: () => GameMode.x01),
        startScore: json['startScore'] as int? ?? 501,
        doubleIn: json['doubleIn'] as bool? ?? false,
        doubleOut: json['doubleOut'] as bool? ?? true,
        cricketScoring: CricketScoring.values.firstWhere(
            (s) => s.name == json['cricketScoring'],
            orElse: () => CricketScoring.standard),
        cricketRandom: json['cricketRandom'] as bool? ?? false,
        legsToWin: json['legsToWin'] as int? ?? 1,
        perTurnInput: json['perTurnInput'] as bool? ?? false,
        customRules: json['custom'] is Map
            ? CustomRules.fromJson(
                Map<String, dynamic>.from(json['custom'] as Map))
            : null,
        pro: json['pro'] is Map
            ? ProGameSetup.fromJson(
                Map<String, dynamic>.from(json['pro'] as Map))
            : null,
      );
}
