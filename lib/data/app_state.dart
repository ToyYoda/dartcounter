import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../domain/custom_rules.dart';
import '../domain/dart_throw.dart';
import '../domain/game_config.dart';
import '../domain/game_engine.dart';
import '../domain/match_engine.dart';
import '../domain/match.dart';
import '../domain/player.dart';
import '../domain/statistics.dart';
import '../online/pairing.dart';
import '../pro/pro_match.dart';
import '../pro/pro_opponent.dart';
import '../training/training_controller.dart';
import 'storage.dart';

String newId() {
  final r = Random.secure();
  return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0'))
      .join();
}

/// Zentraler App-Zustand: Spieler, gespeicherte Spiele, laufendes Spiel.
class AppState extends ChangeNotifier {
  final Storage storage;

  List<Player> _players = [];
  List<Match> _matches = [];
  List<SavedCustomMode> _customModes = [];
  List<ProMatch> _proMatches = [];
  Match? _current;
  MatchEngine? _engine;
  GameConfig lastConfig = const GameConfig();

  /// X01: Eingabe pro Aufnahme statt pro Dart (umschaltbar im Spiel).
  bool perTurnInput = false;

  /// Kopplung mit einem Kamera- oder Hauptgerät (dauerhaft gespeichert).
  DevicePairing? _pairing;
  DevicePairing? get pairing => _pairing;

  /// Anonyme Geräte-ID und Autorenname für öffentliche Modi.
  DeviceIdentity _device = DeviceIdentity(newId(), '');
  String get deviceId => _device.id;
  String get authorName => _device.author;

  /// Schreibvorgänge nacheinander ausführen.
  Future<void> _writeQueue = Future.value();

  /// Trainingsbereich (Solo-Trainingsspiele).
  late final TrainingController training = TrainingController(
    TrainingStorage(storage.store),
    onChanged: notifyListeners,
    newId: newId,
  );

  AppState(this.storage);

  List<Player> get players => List.unmodifiable(_players);
  List<Player> get activePlayers =>
      _players.where((p) => !p.archived).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  List<Match> get matches => List.unmodifiable(_matches);
  List<SavedCustomMode> get customModes => List.unmodifiable(_customModes);
  Match? get currentMatch => _current;
  MatchEngine? get engine => _engine;

  Player? playerById(String id) {
    for (final p in _players) {
      if (p.id == id) return p;
    }
    return null;
  }

  String nameOf(String id) =>
      playerById(id)?.name ?? _proNames[id] ?? 'Unbekannt';

  /// Namen der Profis (Spieler-ID "pro:…") aus gespielten Profi-Spielen.
  final Map<String, String> _proNames = {};

  void _rememberProName(Match m) {
    final pro = m.config.pro;
    if (pro != null) _proNames[pro.proPlayerId] = pro.proName;
  }

  Future<void> load() async {
    await storage.init();
    _players = await storage.loadPlayers();
    _matches = await storage.loadMatches();
    _customModes = await storage.loadCustomModes();
    _proMatches = await storage.loadProMatches();
    _matches.forEach(_rememberProName);
    _pairing = await storage.loadPairing();
    final device = await storage.loadDevice();
    if (device != null) {
      _device = device;
    } else {
      final d = _device;
      _persist(() => storage.saveDevice(d));
    }
    await training.load();
    _current = await storage.loadCurrentMatch();
    if (_current != null) {
      try {
        _engine = MatchEngine.replay(_current!);
        lastConfig = _current!.config;
        perTurnInput = lastConfig.perTurnInput;
        _rememberProName(_current!);
        _setupPro();
      } catch (_) {
        _current = null;
        _engine = null;
      }
    }
    notifyListeners();
    _scheduleProTurn();
  }

  void _persist(Future<void> Function() action) {
    _writeQueue = _writeQueue.then((_) => action()).catchError((Object e) {
      debugPrint('Speichern fehlgeschlagen: $e');
    });
  }

  // ---------- Kamera-Kopplung ----------

  void setPairing(DevicePairing? pairing) {
    _pairing = pairing;
    _persist(() => storage.savePairing(pairing));
    notifyListeners();
  }

  // ---------- Spieler ----------

  Player addPlayer(String name) {
    final player = Player(
        id: newId(), name: name.trim(), createdAt: DateTime.now());
    _players = [..._players, player];
    _persist(() => storage.savePlayers(_players));
    notifyListeners();
    return player;
  }

  void renamePlayer(String id, String name) {
    _players = [
      for (final p in _players) p.id == id ? p.copyWith(name: name.trim()) : p
    ];
    _persist(() => storage.savePlayers(_players));
    notifyListeners();
  }

  void setArchived(String id, bool archived) {
    _players = [
      for (final p in _players)
        p.id == id ? p.copyWith(archived: archived) : p
    ];
    _persist(() => storage.savePlayers(_players));
    notifyListeners();
  }

  PlayerStats statsFor(String playerId) =>
      PlayerStats.compute(playerId, _matches);

  // ---------- Eigene Modi ----------

  SavedCustomMode saveCustomMode(CustomRules rules, String prompt,
      {List<String> tags = const []}) {
    final mode = SavedCustomMode(
        id: newId(),
        prompt: prompt,
        rules: rules,
        createdAt: DateTime.now(),
        tags: cleanTags(tags));
    _customModes = [..._customModes, mode];
    _persist(() => storage.saveCustomModes(_customModes));
    notifyListeners();
    return mode;
  }

  /// Ersetzt die Regeln eines gespeicherten Modus (nach "Regeln ändern").
  void updateCustomMode(String id, CustomRules rules, String prompt) {
    _customModes = [
      for (final m in _customModes)
        if (m.id == id) m.copyWith(prompt: prompt, rules: rules) else m
    ];
    _persist(() => storage.saveCustomModes(_customModes));
    notifyListeners();
  }

  /// Der gespeicherte Modus mit genau diesen Regeln (oder diesem Namen).
  SavedCustomMode? customModeFor(CustomRules rules) {
    final raw = jsonEncode(rules.toJson());
    for (final m in _customModes) {
      if (jsonEncode(m.rules.toJson()) == raw) return m;
    }
    for (final m in _customModes) {
      if (m.rules.name == rules.name) return m;
    }
    return null;
  }

  void renameCustomMode(String id, String name) {
    _customModes = [
      for (final m in _customModes)
        if (m.id == id)
          m.copyWith(
              rules: CustomRules.fromJson(
                  {...m.rules.toJson(), 'name': name.trim()}))
        else
          m
    ];
    _persist(() => storage.saveCustomModes(_customModes));
    notifyListeners();
  }

  void setCustomModeTags(String id, List<String> tags) =>
      _changeCustomMode(id, (m) => m.copyWith(tags: cleanTags(tags)));

  /// Merkt sich die Katalog-ID nach dem Veröffentlichen (null: zurückgezogen).
  void setCustomModePublicId(String id, String? publicId) =>
      _changeCustomMode(id, (m) => m.copyWith(publicId: () => publicId));

  void _changeCustomMode(
      String id, SavedCustomMode Function(SavedCustomMode) change) {
    _customModes = [
      for (final m in _customModes) m.id == id ? change(m) : m
    ];
    _persist(() => storage.saveCustomModes(_customModes));
    notifyListeners();
  }

  /// Übernimmt einen Modus aus dem öffentlichen Katalog in die eigenen
  /// Modi. War er schon übernommen, wird er aktualisiert.
  SavedCustomMode importPublicMode({
    required String publicId,
    required CustomRules rules,
    required String prompt,
    required List<String> tags,
  }) {
    for (final m in _customModes) {
      if (m.sourceId == publicId || m.publicId == publicId) {
        final updated = m.copyWith(rules: rules, prompt: prompt, tags: tags);
        _changeCustomMode(m.id, (_) => updated);
        return updated;
      }
    }
    final mode = SavedCustomMode(
      id: newId(),
      prompt: prompt,
      rules: rules,
      createdAt: DateTime.now(),
      tags: cleanTags(tags),
      sourceId: publicId,
    );
    _customModes = [..._customModes, mode];
    _persist(() => storage.saveCustomModes(_customModes));
    notifyListeners();
    return mode;
  }

  /// Der eigene Modus zu einer Katalog-ID (veröffentlicht oder übernommen).
  SavedCustomMode? customModeForPublic(String publicId) {
    for (final m in _customModes) {
      if (m.sourceId == publicId || m.publicId == publicId) return m;
    }
    return null;
  }

  void setAuthorName(String name) {
    _device = DeviceIdentity(_device.id, name.trim());
    final d = _device;
    _persist(() => storage.saveDevice(d));
    notifyListeners();
  }

  void deleteCustomMode(String id) {
    _customModes = _customModes.where((m) => m.id != id).toList();
    _persist(() => storage.saveCustomModes(_customModes));
    notifyListeners();
  }

  // ---------- Spiel ----------

  void startMatch(GameConfig config, List<String> playerIds, {String? id}) {
    lastConfig = config;
    _current = Match(
      id: id ?? newId(),
      config: config,
      playerIds: List.of(playerIds),
      events: const [],
      startedAt: DateTime.now(),
    );
    _engine = MatchEngine.create(config, playerIds, matchId: _current!.id);
    perTurnInput = config.perTurnInput;
    _rememberProName(_current!);
    _setupPro();
    _saveCurrent();
    notifyListeners();
    _scheduleProTurn();
  }

  void throwDart(DartThrow dart) {
    final match = _current;
    final engine = _engine;
    if (match == null || engine == null || engine.isFinished) return;
    if (!canInput) return;
    final event = GameEvent(
      seq: match.events.length,
      playerId: engine.currentPlayerId,
      dart: dart,
      at: DateTime.now(),
    );
    engine.throwDart(dart);
    _current = match.copyWith(events: [...match.events, event]);
    _saveCurrent();
    notifyListeners();
    onlineSend?.call({'t': 'event', 'e': event.toJson()});
    _scheduleProTurn();
  }

  /// X01: ganze Aufnahme als Summe eintragen.
  void enterTurn(int score, {int darts = 3}) {
    final match = _current;
    final engine = _engine;
    if (match == null || engine is! GameEngine || engine.isFinished) return;
    if (!canInput) return;
    final event = GameEvent(
      seq: match.events.length,
      playerId: engine.currentPlayerId,
      turnScore: score,
      turnDarts: darts,
      at: DateTime.now(),
    );
    engine.enterTurn(score, darts: darts);
    _current = match.copyWith(events: [...match.events, event]);
    _saveCurrent();
    notifyListeners();
    onlineSend?.call({'t': 'event', 'e': event.toJson()});
    _scheduleProTurn();
  }

  void togglePerTurnInput() {
    perTurnInput = !perTurnInput;
    lastConfig = lastConfig.copyWith(perTurnInput: perTurnInput);
    notifyListeners();
  }

  void undo() {
    if (!canUndo) return;
    final pro = _proOpponent;
    if (pro != null) {
      // Aufnahmen des Profis mit zurücknehmen, dann den letzten eigenen Wurf.
      _proTimer?.cancel();
      final proId = pro.setup.proPlayerId;
      while ((_current?.events.isNotEmpty ?? false) &&
          _current!.events.last.playerId == proId) {
        _removeLastEvent();
      }
    }
    _removeLastEvent();
    onlineSend?.call({'t': 'undo'});
    _scheduleProTurn();
  }

  void _removeLastEvent() {
    final match = _current;
    if (match == null || match.events.isEmpty) return;
    _current = match.copyWith(
        events: match.events.sublist(0, match.events.length - 1));
    _engine = MatchEngine.replay(_current!);
    _saveCurrent();
    notifyListeners();
  }

  // ---------- Online ----------

  /// Gesetzt, solange ein Online-Spiel läuft: schickt eigene Aktionen
  /// an das andere Gerät.
  void Function(Map<String, dynamic> msg)? onlineSend;

  /// Spieler, der auf diesem Gerät wirft.
  String? onlineLocalPlayerId;

  /// Nur beim Gastgeber gesetzt: startet eine Revanche für beide.
  void Function()? onlineRematch;

  bool get isOnline => onlineSend != null;

  /// Darf auf diesem Gerät gerade geworfen werden?
  bool get canInput {
    final e = _engine;
    if (e == null || e.isFinished) return false;
    if (_proOpponent != null &&
        e.currentPlayerId == _proOpponent!.setup.proPlayerId) {
      return false;
    }
    return !isOnline || e.currentPlayerId == onlineLocalPlayerId;
  }

  /// Rückgängig nur für eigene Würfe (online) bzw. immer (lokal).
  bool get canUndo {
    final m = _current;
    if (m == null || m.events.isEmpty) return false;
    final pro = _proOpponent;
    if (pro != null) {
      return m.events.any((e) => e.playerId != pro.setup.proPlayerId);
    }
    return !isOnline || m.events.last.playerId == onlineLocalPlayerId;
  }

  void detachOnline() {
    onlineSend = null;
    onlineLocalPlayerId = null;
    onlineRematch = null;
    notifyListeners();
  }

  /// Legt ein Profil für den Online-Gegner an (gleiche ID auf beiden
  /// Geräten, damit die Statistik zusammenpasst).
  void ensurePlayer(String id, String name) {
    final existing = playerById(id);
    if (existing != null) {
      if (existing.name != name && name.trim().isNotEmpty) {
        renamePlayer(id, name);
      }
      return;
    }
    _players = [
      ..._players,
      Player(id: id, name: name.trim(), createdAt: DateTime.now()),
    ];
    _persist(() => storage.savePlayers(_players));
    notifyListeners();
  }

  /// Aktion vom anderen Gerät übernehmen (ohne zurückzusenden).
  void applyRemote(Map<String, dynamic> msg) {
    final match = _current;
    final engine = _engine;
    if (match == null || engine == null) return;
    switch (msg['t']) {
      case 'event':
        if (engine.isFinished) return;
        final raw = GameEvent.fromJson(
            Map<String, dynamic>.from(msg['e'] as Map));
        if (raw.playerId != engine.currentPlayerId) return;
        final event = GameEvent(
          seq: match.events.length,
          playerId: raw.playerId,
          dart: raw.dart,
          turnScore: raw.turnScore,
          turnDarts: raw.turnDarts,
          at: raw.at,
        );
        try {
          engine.apply(event);
        } catch (_) {
          _engine = MatchEngine.replay(match);
          return;
        }
        _current = match.copyWith(events: [...match.events, event]);
        _saveCurrent();
        notifyListeners();
        break;
      case 'undo':
        _removeLastEvent();
        break;
    }
  }

  /// Beendetes Spiel in die Statistik übernehmen.
  void finishMatch() {
    final match = _current;
    final engine = _engine;
    if (match == null || engine == null || !engine.isFinished) return;
    final done =
        match.copyWith(finishedAt: DateTime.now(), winnerId: engine.winnerId);
    _matches = [..._matches, done];
    _current = null;
    _engine = null;
    _clearPro();
    _persist(() => storage.saveMatch(done));
    _saveCurrent();
    notifyListeners();
  }

  /// Laufendes Spiel verwerfen (fließt nicht in die Statistik ein).
  void abortMatch() {
    _current = null;
    _engine = null;
    _clearPro();
    _saveCurrent();
    notifyListeners();
  }

  // ---------- Spiel gegen Profi ----------

  List<ProMatch> get proMatches => List.unmodifiable(_proMatches);

  ProMatch? proMatchById(String id) {
    for (final m in _proMatches) {
      if (m.id == id) return m;
    }
    return null;
  }

  ProOpponent? _proOpponent;
  Timer? _proTimer;

  /// Gesetzt, solange ein Spiel gegen einen Profi läuft.
  ProOpponent? get proOpponent => _proOpponent;

  /// Wie lange der Profi "überlegt", bevor seine Aufnahme erscheint.
  Duration proDelay = const Duration(milliseconds: 1100);

  /// Übernimmt Profi-Spiele (gleiche ID wird ersetzt). Liefert die Anzahl.
  int importProMatches(List<ProMatch> matches) {
    final byId = {for (final m in _proMatches) m.id: m};
    for (final m in matches) {
      byId[m.id] = m;
    }
    _proMatches = byId.values.toList();
    final snapshot = _proMatches;
    _persist(() => storage.saveProMatches(snapshot));
    notifyListeners();
    return matches.length;
  }

  void deleteProMatch(String id) {
    _proMatches = _proMatches.where((m) => m.id != id).toList();
    final snapshot = _proMatches;
    _persist(() => storage.saveProMatches(snapshot));
    notifyListeners();
  }

  /// Startet ein Spiel gegen den Profi [proIndex] aus [data].
  /// [singleLeg]: nur dieses Leg (Index) spielen statt des ganzen Spiels.
  void startProMatch(ProMatch data,
      {required int proIndex, required String playerId, int? singleLeg}) {
    final offset = singleLeg ?? 0;
    final pro = data.players[proIndex];
    final setup = ProGameSetup(
      proMatchId: data.id,
      proIndex: proIndex,
      legOffset: offset,
      proName: pro.name,
      roleName: data.players[1 - proIndex].name,
      proAverage: data.averageOf(proIndex),
      proCheckoutPct: pro.checkoutPct,
      matchTitle: '${data.title} · ${data.subtitle}',
    );
    final config = GameConfig(
      startScore: data.startScore,
      doubleIn: false,
      doubleOut: data.doubleOut,
      legsToWin: singleLeg != null ? 1 : data.legsToWin,
      perTurnInput: perTurnInput,
      pro: setup,
    );
    final proFirst = data.legs[offset].starter == proIndex;
    startMatch(config,
        proFirst ? [setup.proPlayerId, playerId] : [playerId, setup.proPlayerId]);
  }

  void _setupPro() {
    _proTimer?.cancel();
    final match = _current;
    final setup = match?.config.pro;
    _proOpponent = setup == null
        ? null
        : ProOpponent(setup, proMatchById(setup.proMatchId), seed: match!.id);
  }

  void _clearPro() {
    _proTimer?.cancel();
    _proTimer = null;
    _proOpponent = null;
  }

  void _scheduleProTurn() {
    final pro = _proOpponent;
    final engine = _engine;
    if (pro == null || engine is! GameEngine || engine.isFinished) return;
    if (engine.currentPlayerId != pro.setup.proPlayerId) return;
    if (engine.currentTurn != null) return;
    _proTimer?.cancel();
    _proTimer = Timer(proDelay, playProTurn);
  }

  /// Wirft die nächste Aufnahme des Profis (sofort, ohne Verzögerung).
  void playProTurn() {
    final pro = _proOpponent;
    final match = _current;
    final engine = _engine;
    if (pro == null || match == null || engine is! GameEngine) return;
    if (engine.isFinished || engine.currentPlayerId != pro.setup.proPlayerId) {
      return;
    }
    final visit = pro.next(engine);
    final event = GameEvent(
      seq: match.events.length,
      playerId: pro.setup.proPlayerId,
      turnScore: visit.score,
      turnDarts: visit.darts,
      at: DateTime.now(),
      simulated: visit.simulated,
    );
    engine.apply(event);
    _current = match.copyWith(events: [...match.events, event]);
    _saveCurrent();
    notifyListeners();
    _scheduleProTurn();
  }

  void _saveCurrent() {
    final snapshot = _current;
    _persist(() => storage.saveCurrentMatch(snapshot));
  }
}
