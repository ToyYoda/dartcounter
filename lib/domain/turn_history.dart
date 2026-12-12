import 'cricket_engine.dart';
import 'custom_engine.dart';
import 'dart_throw.dart';
import 'game_engine.dart';
import 'match_engine.dart';

/// Eine Zeile im Spielverlauf: eine Aufnahme eines Spielers.
class TurnHistoryEntry {
  final String playerId;
  final int legIndex;

  /// Einzeln erfasste Darts (leer bei Eingabe als Summe).
  final List<DartThrow> darts;

  /// Bei Eingabe als Summe: Anzahl Darts.
  final int? enteredDarts;

  /// Hauptwert der Aufnahme, z. B. "100", "Bust", "3 Marks".
  final String score;

  /// Zusatz, z. B. "Rest 401" oder "Check-out".
  final String? note;

  /// Aufnahme läuft noch (weniger als 3 Darts geworfen).
  final bool running;

  /// Leg mit dieser Aufnahme gewonnen.
  final bool won;

  final bool bust;
  final bool simulated;

  const TurnHistoryEntry({
    required this.playerId,
    required this.legIndex,
    required this.darts,
    this.enteredDarts,
    required this.score,
    this.note,
    this.running = false,
    this.won = false,
    this.bust = false,
    this.simulated = false,
  });
}

/// Alle Aufnahmen des Spiels in Wurfreihenfolge (älteste zuerst).
List<TurnHistoryEntry> turnHistoryOf(MatchEngine engine) {
  if (engine is GameEngine) {
    return [
      for (final t in engine.turns)
        TurnHistoryEntry(
          playerId: t.playerId,
          legIndex: t.legIndex,
          darts: List.of(t.darts),
          enteredDarts: t.enteredDarts,
          score: t.bust ? 'Bust' : '${t.scored}',
          note: t.checkout
              ? 'Check-out'
              : 'Rest ${t.bust ? t.startRemaining : t.startRemaining - t.scored}',
          running: !t.isComplete && !engine.isFinished,
          won: t.checkout,
          bust: t.bust,
          simulated: t.simulated,
        ),
    ];
  }
  if (engine is CricketEngine) {
    return [
      for (final t in engine.turns)
        TurnHistoryEntry(
          playerId: t.playerId,
          legIndex: t.legIndex,
          darts: List.of(t.darts),
          score: t.marks == 1 ? '1 Mark' : '${t.marks} Marks',
          note: t.won ? 'Leg gewonnen' : null,
          running: !t.isComplete && !engine.isFinished,
          won: t.won,
        ),
    ];
  }
  if (engine is CustomEngine) {
    return [
      for (final t in engine.turns)
        TurnHistoryEntry(
          playerId: t.playerId,
          legIndex: t.legIndex,
          darts: List.of(t.darts),
          // Punkte hängen von den Regeln ab; nur die Darts zeigen.
          score: t.bust ? 'Bust' : '',
          note: t.won ? 'Leg gewonnen' : null,
          running: !t.isComplete && !engine.isFinished,
          won: t.won,
          bust: t.bust,
        ),
    ];
  }
  return const [];
}
