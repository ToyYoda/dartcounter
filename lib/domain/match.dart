import 'dart_throw.dart';
import 'game_config.dart';

/// Ein Ereignis im Spielverlauf.
///
/// Das Spiel wird nur als Liste von Ereignissen gespeichert; der aktuelle
/// Stand wird daraus neu berechnet (siehe [MatchEngine.replay]). Damit lässt
/// sich ein Spiel später einfach zwischen Geräten synchronisieren
/// (Online-Modus): es müssen nur neue Ereignisse übertragen werden.
///
/// Zwei Arten:
///  * ein einzelner Dart ([dart] gesetzt)
///  * eine ganze Aufnahme als Summe ([turnScore] + [turnDarts] gesetzt, nur X01)
class GameEvent {
  /// Laufende Nummer innerhalb des Spiels (0, 1, 2, ...).
  final int seq;
  final String playerId;
  final DartThrow? dart;
  final int? turnScore;
  final int? turnDarts;
  final DateTime at;

  /// Spiel gegen Profi: Aufnahme wurde simuliert (keine echten Daten).
  final bool simulated;

  const GameEvent({
    required this.seq,
    required this.playerId,
    this.dart,
    this.turnScore,
    this.turnDarts,
    required this.at,
    this.simulated = false,
  }) : assert(dart != null || turnScore != null);

  bool get isTurn => dart == null;

  Map<String, dynamic> toJson() => isTurn
      ? {
          'type': 'turn',
          'seq': seq,
          'playerId': playerId,
          'score': turnScore,
          'darts': turnDarts,
          'at': at.toIso8601String(),
          if (simulated) 'sim': true,
        }
      : {
          'type': 'dart',
          'seq': seq,
          'playerId': playerId,
          'dart': dart!.toJson(),
          'at': at.toIso8601String(),
        };

  factory GameEvent.fromJson(Map<String, dynamic> json) {
    final at = DateTime.parse(json['at'] as String);
    if (json['type'] == 'turn') {
      return GameEvent(
        seq: json['seq'] as int,
        playerId: json['playerId'] as String,
        turnScore: json['score'] as int,
        turnDarts: json['darts'] as int? ?? 3,
        at: at,
        simulated: json['sim'] as bool? ?? false,
      );
    }
    return GameEvent(
      seq: json['seq'] as int,
      playerId: json['playerId'] as String,
      dart: DartThrow.fromJson(Map<String, dynamic>.from(json['dart'] as Map)),
      at: at,
    );
  }
}

/// Ein Spiel (Match) mit Einstellungen, Spielerreihenfolge und Wurfprotokoll.
class Match {
  final String id;
  final GameConfig config;
  final List<String> playerIds;
  final List<GameEvent> events;
  final DateTime startedAt;
  final DateTime? finishedAt;
  final String? winnerId;

  const Match({
    required this.id,
    required this.config,
    required this.playerIds,
    required this.events,
    required this.startedAt,
    this.finishedAt,
    this.winnerId,
  });

  bool get isFinished => finishedAt != null;

  Match copyWith({
    List<GameEvent>? events,
    DateTime? finishedAt,
    String? winnerId,
  }) =>
      Match(
        id: id,
        config: config,
        playerIds: playerIds,
        events: events ?? this.events,
        startedAt: startedAt,
        finishedAt: finishedAt ?? this.finishedAt,
        winnerId: winnerId ?? this.winnerId,
      );

  Map<String, dynamic> toJson() => {
        'version': 1,
        'id': id,
        'config': config.toJson(),
        'playerIds': playerIds,
        'events': events.map((e) => e.toJson()).toList(),
        'startedAt': startedAt.toIso8601String(),
        'finishedAt': finishedAt?.toIso8601String(),
        'winnerId': winnerId,
      };

  factory Match.fromJson(Map<String, dynamic> json) => Match(
        id: json['id'] as String,
        config: GameConfig.fromJson(
            Map<String, dynamic>.from(json['config'] as Map)),
        playerIds: List<String>.from(json['playerIds'] as List),
        events: (json['events'] as List)
            .map((e) => GameEvent.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        startedAt: DateTime.parse(json['startedAt'] as String),
        finishedAt: json['finishedAt'] == null
            ? null
            : DateTime.parse(json['finishedAt'] as String),
        winnerId: json['winnerId'] as String?,
      );
}
