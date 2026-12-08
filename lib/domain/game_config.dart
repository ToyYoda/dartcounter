import 'custom_rules.dart';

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

  /// Anzahl gewonnener Legs, die zum Spielsieg nötig sind ("First to").
  final int legsToWin;

  /// Bevorzugte Eingabe bei X01: pro Aufnahme statt pro Dart.
  /// (Reine Bedienung, beeinflusst die Regeln nicht.)
  final bool perTurnInput;

  /// Eigener Modus: von der KI erzeugte Regeln.
  final CustomRules? customRules;

  const GameConfig({
    this.mode = GameMode.x01,
    this.startScore = 501,
    this.doubleIn = false,
    this.doubleOut = true,
    this.cricketScoring = CricketScoring.standard,
    this.legsToWin = 1,
    this.perTurnInput = false,
    this.customRules,
  });

  bool get isCricket => mode == GameMode.cricket;
  bool get isCustom => mode == GameMode.custom;
  bool get isX01 => mode == GameMode.x01;

  String get description {
    final parts = <String>[];
    if (isCustom) {
      parts.add(customRules?.name ?? 'Eigener Modus');
    } else if (isCricket) {
      parts.add(switch (cricketScoring) {
        CricketScoring.standard => 'Cricket',
        CricketScoring.cutThroat => 'Cricket Cut-Throat',
        CricketScoring.noScore => 'Cricket ohne Punkte',
      });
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
        legsToWin: legsToWin,
        perTurnInput: perTurnInput ?? this.perTurnInput,
        customRules: customRules,
      );

  Map<String, dynamic> toJson() => {
        'mode': mode.name,
        'startScore': startScore,
        'doubleIn': doubleIn,
        'doubleOut': doubleOut,
        'cricketScoring': cricketScoring.name,
        'legsToWin': legsToWin,
        'perTurnInput': perTurnInput,
        if (customRules != null) 'custom': customRules!.toJson(),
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
        legsToWin: json['legsToWin'] as int? ?? 1,
        perTurnInput: json['perTurnInput'] as bool? ?? false,
        customRules: json['custom'] is Map
            ? CustomRules.fromJson(
                Map<String, dynamic>.from(json['custom'] as Map))
            : null,
      );
}
