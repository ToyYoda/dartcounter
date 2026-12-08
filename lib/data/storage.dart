import 'dart:convert';
import 'dart:io';

import '../domain/custom_rules.dart';
import '../domain/match.dart';
import '../domain/player.dart';

/// Speichert Spieler und Spiele als JSON-Dateien im App-Datenordner.
///
/// Aufbau:
///   players.json          – alle Spielerprofile
///   current_match.json    – laufendes Spiel (zum Fortsetzen)
///   matches/<id>.json     – ein Datei pro beendetem Spiel
///   custom_modes.json     – gespeicherte eigene Spielmodi (KI)
class Storage {
  final Directory root;

  Storage(this.root);

  String _path(String name) => '${root.path}${Platform.pathSeparator}$name';

  Directory get _matchesDir => Directory(_path('matches'));
  File get _playersFile => File(_path('players.json'));
  File get _currentFile => File(_path('current_match.json'));
  File get _customFile => File(_path('custom_modes.json'));

  Future<void> init() async {
    await root.create(recursive: true);
    await _matchesDir.create(recursive: true);
  }

  Future<void> _writeAtomic(File file, Object json) async {
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(json), flush: true);
    if (await file.exists()) await file.delete();
    await tmp.rename(file.path);
  }

  Future<Object?> _read(File file) async {
    if (!await file.exists()) return null;
    try {
      return jsonDecode(await file.readAsString());
    } catch (_) {
      return null;
    }
  }

  Future<List<Player>> loadPlayers() async {
    final data = await _read(_playersFile);
    if (data is! List) return [];
    return data
        .map((e) => Player.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> savePlayers(List<Player> players) =>
      _writeAtomic(_playersFile, players.map((p) => p.toJson()).toList());

  Future<List<Match>> loadMatches() async {
    final result = <Match>[];
    await for (final entity in _matchesDir.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      final data = await _read(entity);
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
      File('${_matchesDir.path}${Platform.pathSeparator}${match.id}.json'),
      match.toJson());

  Future<Match?> loadCurrentMatch() async {
    final data = await _read(_currentFile);
    if (data is! Map) return null;
    try {
      return Match.fromJson(Map<String, dynamic>.from(data));
    } catch (_) {
      return null;
    }
  }

  Future<void> saveCurrentMatch(Match? match) async {
    if (match == null) {
      if (await _currentFile.exists()) await _currentFile.delete();
      return;
    }
    await _writeAtomic(_currentFile, match.toJson());
  }

  Future<List<SavedCustomMode>> loadCustomModes() async {
    final data = await _read(_customFile);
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
      _writeAtomic(_customFile, modes.map((m) => m.toJson()).toList());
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
