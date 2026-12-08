import 'dart:convert';

import 'package:web/web.dart' as web;

import 'json_store.dart';

Future<JsonStore> openJsonStore() async => WebJsonStore();

/// JSON-Dokumente im localStorage des Browsers, Schlüssel mit Präfix.
class WebJsonStore implements JsonStore {
  static const _prefix = 'dartcounter/';

  web.Storage get _ls => web.window.localStorage;

  @override
  Future<void> init() async {}

  @override
  Future<Object?> read(String name) async {
    final text = _ls.getItem('$_prefix$name');
    if (text == null) return null;
    try {
      return jsonDecode(text);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String name, Object json) async {
    _ls.setItem('$_prefix$name', jsonEncode(json));
  }

  @override
  Future<void> delete(String name) async {
    _ls.removeItem('$_prefix$name');
  }

  @override
  Future<List<String>> list(String folder) async {
    final start = '$_prefix$folder/';
    final result = <String>[];
    for (var i = 0; i < _ls.length; i++) {
      final key = _ls.key(i);
      if (key != null && key.startsWith(start) && key.endsWith('.json')) {
        result.add(key.substring(_prefix.length));
      }
    }
    return result;
  }
}
