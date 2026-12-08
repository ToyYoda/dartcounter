import 'json_store_io.dart' if (dart.library.js_interop) 'json_store_web.dart'
    as impl;

/// Ablage für JSON-Dokumente unter einem Namen wie `players.json` oder
/// `matches/<id>.json`.
///
/// Auf Windows/Android liegen sie als Dateien im App-Datenordner, im
/// Browser im lokalen Speicher (localStorage) der Seite.
abstract class JsonStore {
  Future<void> init();

  /// Liest ein Dokument; null, wenn es fehlt oder beschädigt ist.
  Future<Object?> read(String name);

  Future<void> write(String name, Object json);

  Future<void> delete(String name);

  /// Namen aller Dokumente im Ordner [folder] (z. B. `matches`),
  /// vollständig mit Ordner (`matches/abc.json`).
  Future<List<String>> list(String folder);
}

/// Die passende Ablage für die aktuelle Plattform.
Future<JsonStore> openJsonStore() => impl.openJsonStore();
