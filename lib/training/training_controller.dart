import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../domain/dart_throw.dart';
import 'training_engine.dart';
import 'training_game.dart';

/// Speichert Trainingsergebnisse und die laufende Einheit als JSON:
///   training_results.json  – alle beendeten Einheiten
///   current_training.json  – laufende Einheit (zum Fortsetzen)
class TrainingStorage {
  final Directory root;

  TrainingStorage(this.root);

  File _file(String name) =>
      File('${root.path}${Platform.pathSeparator}$name');

  File get _resultsFile => _file('training_results.json');
  File get _currentFile => _file('current_training.json');

  Future<Object?> _read(File file) async {
    if (!await file.exists()) return null;
    try {
      return jsonDecode(await file.readAsString());
    } catch (_) {
      return null;
    }
  }

  Future<void> _write(File file, Object json) async {
    await root.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(json), flush: true);
    if (await file.exists()) await file.delete();
    await tmp.rename(file.path);
  }

  Future<List<TrainingResult>> loadResults() async {
    final data = await _read(_resultsFile);
    if (data is! List) return [];
    final result = <TrainingResult>[];
    for (final e in data) {
      try {
        result.add(TrainingResult.fromJson(Map<String, dynamic>.from(e as Map)));
      } catch (_) {
        // Ungültigen Eintrag überspringen.
      }
    }
    return result;
  }

  Future<void> saveResults(List<TrainingResult> results) =>
      _write(_resultsFile, results.map((r) => r.toJson()).toList());

  Future<TrainingSession?> loadCurrent() async {
    final data = await _read(_currentFile);
    if (data is! Map) return null;
    try {
      return TrainingSession.fromJson(Map<String, dynamic>.from(data));
    } catch (_) {
      return null;
    }
  }

  Future<void> saveCurrent(TrainingSession? session) async {
    if (session == null) {
      if (await _currentFile.exists()) await _currentFile.delete();
      return;
    }
    await _write(_currentFile, session.toJson());
  }
}

/// Trainingsbereich: laufende Einheit, Ergebnisse und Bestwerte.
class TrainingController {
  final TrainingStorage storage;
  final VoidCallback onChanged;
  final String Function() newId;

  List<TrainingResult> _results = [];
  TrainingSession? _session;
  TrainingEngine? _engine;

  /// Zuletzt gewählter Spieler im Trainingsbereich.
  String? lastPlayerId;

  Future<void> _writeQueue = Future.value();

  TrainingController(this.storage,
      {required this.onChanged, required this.newId});

  List<TrainingResult> get results => List.unmodifiable(_results);
  TrainingSession? get session => _session;
  TrainingEngine? get engine => _engine;

  Future<void> load() async {
    _results = await storage.loadResults();
    _session = await storage.loadCurrent();
    if (_session != null) {
      try {
        _engine = TrainingEngine.replay(_session!.config, _session!.darts);
        lastPlayerId = _session!.playerId;
      } catch (_) {
        _session = null;
        _engine = null;
      }
    }
  }

  void _persist(Future<void> Function() action) {
    _writeQueue = _writeQueue.then((_) => action()).catchError((Object e) {
      debugPrint('Training speichern fehlgeschlagen: $e');
    });
  }

  void _saveCurrent() {
    final snapshot = _session;
    _persist(() => storage.saveCurrent(snapshot));
  }

  Map<String, TrainingRecord> recordsFor(String playerId) =>
      TrainingRecord.compute(playerId, _results);

  List<TrainingResult> resultsFor(String playerId) =>
      _results.where((r) => r.playerId == playerId).toList()
        ..sort((a, b) => b.finishedAt.compareTo(a.finishedAt));

  void start(String playerId, TrainingConfig config) {
    lastPlayerId = playerId;
    _session = TrainingSession(
      id: newId(),
      playerId: playerId,
      config: config,
      darts: const [],
      startedAt: DateTime.now(),
    );
    _engine = TrainingEngine.create(config);
    _saveCurrent();
    onChanged();
  }

  void throwDart(DartThrow dart) {
    final s = _session;
    final e = _engine;
    if (s == null || e == null || e.isFinished) return;
    e.throwDart(dart);
    _session = s.withDarts([...s.darts, dart]);
    _saveCurrent();
    onChanged();
  }

  bool get canUndo => (_session?.darts.isNotEmpty ?? false);

  void undo() {
    final s = _session;
    if (s == null || s.darts.isEmpty) return;
    _session = s.withDarts(s.darts.sublist(0, s.darts.length - 1));
    _engine = TrainingEngine.replay(_session!.config, _session!.darts);
    _saveCurrent();
    onChanged();
  }

  /// Bisheriger Bestwert vor dieser Einheit (null = erstes Mal).
  int? bestBefore(String playerId, TrainingConfig config) =>
      recordsFor(playerId)[config.key]?.best;

  /// Beendete Einheit speichern. Liefert das Ergebnis.
  TrainingResult? finish() {
    final s = _session;
    final e = _engine;
    if (s == null || e == null || !e.isFinished) return null;
    final result = TrainingResult(
      id: s.id,
      playerId: s.playerId,
      config: s.config,
      score: e.score,
      darts: e.darts.length,
      details: e.details,
      finishedAt: DateTime.now(),
    );
    _results = [..._results, result];
    _session = null;
    _engine = null;
    final all = _results;
    _persist(() => storage.saveResults(all));
    _saveCurrent();
    onChanged();
    return result;
  }

  /// Laufende Einheit verwerfen.
  void abort() {
    _session = null;
    _engine = null;
    _saveCurrent();
    onChanged();
  }
}
