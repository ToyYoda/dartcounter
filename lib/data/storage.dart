import '../domain/custom_rules.dart';
import '../domain/match.dart';
import '../domain/player.dart';
import '../online/pairing.dart';
import '../platform/json_store.dart';

/// Speichert Spieler und Spiele als JSON-Dokumente (Dateien im
/// App-Datenordner, im Browser im lokalen Speicher).
///
/// Aufbau:
///   players.json          – alle Spielerprofile
///   current_match.json    – laufendes Spiel (zum Fortsetzen)
///   matches/<id>.json     – ein Dokument pro beendetem Spiel
///   custom_modes.json     – gespeicherte eigene Spielmodi (KI)
///   pairing.json          – Kopplung mit Kamera- bzw. Hauptgerät
class Storage {
  final JsonStore store;

  Storage(this.store);

  static const _players = 'players.json';
  static const _current = 'current_match.json';
  static const _custom = 'custom_modes.json';
  static const _pairing = 'pairing.json';

  Future<void> init() => store.init();

  Future<void> _writeAtomic(String name, Object json) => store.write(name, json);

  Future<Object?> _read(String name) => store.read(name);

  Future<List<Player>> loadPlayers() async {
    final data = await _read(_players);
    if (data is! List) return [];
    return data
        .map((e) => Player.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> savePlayers(List<Player> players) =>
      _writeAtomic(_players, players.map((p) => p.toJson()).toList());

  Future<List<Match>> loadMatches() async {
    final result = <Match>[];
    for (final name in await store.list('matches')) {
      final data = await _read(name);
      if (data is Map) {
        try {
          result.add(Match.fromJson(Map<String, dynamic>.from(data)));
        } catch (_) {
          // Beschädigte Datei überspringen.
        }
      }
    }
    result.sort((a, b) => a.startedAt.compareTo(b.startedAt));
    return result;
  }

  Future<void> saveMatch(Match match) => _writeAtomic(
      'matches/${match.id}.json',
      match.toJson());

  Future<Match?> loadCurrentMatch() async {
    final data = await _read(_current);
    if (data is! Map) return null;
    try {
      return Match.fromJson(Map<String, dynamic>.from(data));
    } catch (_) {
      return null;
    }
  }

  Future<void> saveCurrentMatch(Match? match) async {
    if (match == null) {
      await store.delete(_current);
      return;
    }
    await _writeAtomic(_current, match.toJson());
  }

  Future<List<SavedCustomMode>> loadCustomModes() async {
    final data = await _read(_custom);
    if (data is! List) return [];
    final result = <SavedCustomMode>[];
    for (final e in data) {
      try {
        result.add(SavedCustomMode.fromJson(Map<String, dynamic>.from(e as Map)));
      } catch (_) {
        // Ungültigen Eintrag überspringen.
      }
    }
    return result;
  }

  Future<void> saveCustomModes(List<SavedCustomMode> modes) =>
      _writeAtomic(_custom, modes.map((m) => m.toJson()).toList());

  Future<DevicePairing?> loadPairing() async =>
      DevicePairing.fromJson(await _read(_pairing));

  Future<void> savePairing(DevicePairing? pairing) async {
    if (pairing == null) {
      await store.delete(_pairing);
      return;
    }
    await _writeAtomic(_pairing, pairing.toJson());
  }
}

/// Ein gespeicherter eigener Spielmodus.
class SavedCustomMode {
  final String id;

  /// Die ursprüngliche Beschreibung des Spielers.
  final String prompt;
  final CustomRules rules;
  final DateTime createdAt;

  const SavedCustomMode({
    required this.id,
    required this.prompt,
    required this.rules,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'prompt': prompt,
        'rules': rules.toJson(),
        'createdAt': createdAt.toIso8601String(),
      };

  factory SavedCustomMode.fromJson(Map<String, dynamic> json) =>
      SavedCustomMode(
        id: json['id'] as String,
        prompt: json['prompt'] as String? ?? '',
        rules: CustomRules.fromJson(
            Map<String, dynamic>.from(json['rules'] as Map)),
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.now(),
      );
}
