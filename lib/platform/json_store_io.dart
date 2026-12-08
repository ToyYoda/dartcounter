import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'json_store.dart';

Future<JsonStore> openJsonStore() async {
  final support = await getApplicationSupportDirectory();
  return FileJsonStore(
      Directory('${support.path}${Platform.pathSeparator}data'));
}

/// JSON-Dateien in einem Ordner; Schreiben atomar über eine .tmp-Datei.
class FileJsonStore implements JsonStore {
  final Directory root;

  FileJsonStore(this.root);

  File _file(String name) => File(
      '${root.path}${Platform.pathSeparator}${name.replaceAll('/', Platform.pathSeparator)}');

  @override
  Future<void> init() async {
    await root.create(recursive: true);
  }

  @override
  Future<Object?> read(String name) async {
    final file = _file(name);
    if (!await file.exists()) return null;
    try {
      return jsonDecode(await file.readAsString());
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String name, Object json) async {
    final file = _file(name);
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(json), flush: true);
    if (await file.exists()) await file.delete();
    await tmp.rename(file.path);
  }

  @override
  Future<void> delete(String name) async {
    final file = _file(name);
    if (await file.exists()) await file.delete();
  }

  @override
  Future<List<String>> list(String folder) async {
    final dir = Directory(
        '${root.path}${Platform.pathSeparator}${folder.replaceAll('/', Platform.pathSeparator)}');
    if (!await dir.exists()) return [];
    final result = <String>[];
    await for (final entity in dir.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      result.add('$folder/${entity.uri.pathSegments.last}');
    }
    return result;
  }
}
