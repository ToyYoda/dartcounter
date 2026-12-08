/// Ein gespeichertes Spielerprofil.
class Player {
  final String id;
  final String name;
  final DateTime createdAt;

  /// Archivierte Spieler tauchen nicht mehr in der Auswahl auf,
  /// ihre Statistiken bleiben aber erhalten.
  final bool archived;

  const Player({
    required this.id,
    required this.name,
    required this.createdAt,
    this.archived = false,
  });

  Player copyWith({String? name, bool? archived}) => Player(
        id: id,
        name: name ?? this.name,
        createdAt: createdAt,
        archived: archived ?? this.archived,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'createdAt': createdAt.toIso8601String(),
        'archived': archived,
      };

  factory Player.fromJson(Map<String, dynamic> json) => Player(
        id: json['id'] as String,
        name: json['name'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        archived: json['archived'] as bool? ?? false,
      );
}
