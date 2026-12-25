import 'cricket_engine.dart';
import 'custom_engine.dart';
import 'dart_throw.dart';
import 'game_config.dart';
import 'game_engine.dart';
import 'match.dart';

/// Gemeinsame Schnittstelle aller Spielmodi (X01, Cricket, eigene Modi).
abstract class MatchEngine {
  GameConfig get config;
  List<String> get playerIds;
  bool get isFinished;
  String? get winnerId;
  String get currentPlayerId;

  /// Darts, die in der aktuellen Aufnahme bereits geworfen wurden.
  int get dartsInCurrentTurn;

  int legsWonBy(String playerId);

  void throwDart(DartThrow dart);

  /// Wendet ein gespeichertes Ereignis an.
  void apply(GameEvent event);

  /// [matchId] dient im eigenen Modus und bei Cricket mit Zufallszahlen als
  /// Startwert für den Zufall.
  static MatchEngine create(GameConfig config, List<String> playerIds,
          {String matchId = ''}) =>
      switch (config.mode) {
        GameMode.cricket => CricketEngine(config, playerIds, seed: matchId),
        GameMode.custom => CustomEngine(config, playerIds, seed: matchId),
        GameMode.x01 => GameEngine(config, playerIds),
      };

  static MatchEngine replay(Match match) {
    final engine = create(match.config, match.playerIds, matchId: match.id);
    for (final e in match.events) {
      engine.apply(e);
    }
    return engine;
  }
}
