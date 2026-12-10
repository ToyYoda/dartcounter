import '../domain/custom_rules.dart';
import '../domain/match.dart';
import '../domain/player.dart';
import '../online/pairing.dart';
import '../platform/json_store.dart';
import '../pro/pro_match.dart';

/// Speichert Spieler und Spiele als JSON-Dokumente (Dateien im
/// App-Datenordner, im Browser im lokalen Speicher).
///
/// Aufbau:
///   players.json          – alle Spielerprofile
///   current_match.json    – laufendes Spiel (zum Fortsetzen)
///   matches/<id>.json     – ein Dokument pro beendetem Spiel
///   custom_modes.json     – gespeicherte eigene Spielmodi (KI)
///   pairing.json          – Kopplung mit Kamera- bzw. Hauptgerät
///   device.json           – anonyme Geräte-ID für öffentliche Modi
///   pro_matches.json      – Profi-Spiele für "Spiel gegen Profi"
class Storage {
  final JsonStore store;

  Storage(this.store);

  static const _players = 'players.json';
  static const _current = 'current_match.json';
  static const _custom = 'custom_modes.json';
  static const _pairing = 'pairing.json';
  static const _device = 'device.json';
  static const _pro = 'pro_matches.json';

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

  Future<List<ProMatch>> loadProMatches() async {
    final data = await _read(_pro);
    if (data is! List) return [];
    final result = <ProMatch>[];
    for (final e in data) {
      try {
        result.add(ProMatch.fromJson(Map<String, dynamic>.from(e as Map)));
      } catch (_) {
        // Ungültigen Eintrag überspringen.
      }
    }
    return result;
  }

  Future<void> saveProMatches(List<ProMatch> matches) =>
      _writeAtomic(_pro, matches.map((m) => m.toJson()).toList());

  Future<DeviceIdentity?> loadDevice() async =>
      DeviceIdentity.fromJson(await _read(_device));

  Future<void> saveDevice(DeviceIdentity device) =>
      _writeAtomic(_device, device.toJson());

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

  /// Eigene Schlagworte (z. B. „Party“, „Training“); werden beim
  /// Veröffentlichen mitgeschickt.
  final List<String> tags;

  /// ID im öffentlichen Katalog, wenn dieses Gerät den Modus
  /// veröffentlicht hat.
  final String? publicId;

  /// ID im öffentlichen Katalog, wenn der Modus von dort übernommen wurde.
  final String? sourceId;

  const SavedCustomMode({
    required this.id,
    required this.prompt,
    required this.rules,
    required this.createdAt,
    this.tags = const [],
    this.publicId,
    this.sourceId,
  });

  SavedCustomMode copyWith({
    String? prompt,
    CustomRules? rules,
    List<String>? tags,
    String? Function()? publicId,
  }) =>
      SavedCustomMode(
        id: id,
        prompt: prompt ?? this.prompt,
        rules: rules ?? this.rules,
        createdAt: createdAt,
        tags: tags ?? this.tags,
        publicId: publicId != null ? publicId() : this.publicId,
        sourceId: sourceId,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'prompt': prompt,
        'rules': rules.toJson(),
        'createdAt': createdAt.toIso8601String(),
        if (tags.isNotEmpty) 'tags': tags,
        if (publicId != null) 'publicId': publicId,
        if (sourceId != null) 'sourceId': sourceId,
      };

  factory SavedCustomMode.fromJson(Map<String, dynamic> json) =>
      SavedCustomMode(
        id: json['id'] as String,
        prompt: json['prompt'] as String? ?? '',
        rules: CustomRules.fromJson(
            Map<String, dynamic>.from(json['rules'] as Map)),
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.now(),
        tags: json['tags'] is List
            ? cleanTags([for (final t in json['tags'] as List) t.toString()])
            : const [],
        publicId: json['publicId'] as String?,
        sourceId: json['sourceId'] as String?,
      );
}

/// Höchstens so viele Tags je Modus, je höchstens [maxTagLength] Zeichen.
const int maxTags = 8;
const int maxTagLength = 24;

/// Bereinigt Tags: ohne #, ohne Leerzeichen am Rand, ohne Doppelte
/// (Groß-/Kleinschreibung egal), höchstens [maxTags].
List<String> cleanTags(Iterable<String> tags) {
  final seen = <String>{};
  final result = <String>[];
  for (final raw in tags) {
    var tag = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (tag.startsWith('#')) tag = tag.substring(1).trim();
    if (tag.length > maxTagLength) tag = tag.substring(0, maxTagLength).trim();
    if (tag.isEmpty || !seen.add(tag.toLowerCase())) continue;
    result.add(tag);
    if (result.length >= maxTags) break;
  }
  return result;
}

/// Anonyme Kennung dieses Geräts für den öffentlichen Katalog
/// (eine Stimme pro Gerät) und der Name, unter dem veröffentlicht wird.
class DeviceIdentity {
  final String id;
  final String author;

  const DeviceIdentity(this.id, this.author);

  Map<String, dynamic> toJson() => {'id': id, 'author': author};

  static DeviceIdentity? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    if (id is! String || !RegExp(r'^[a-f0-9]{32}$').hasMatch(id)) return null;
    return DeviceIdentity(id, json['author'] as String? ?? '');
  }
}
