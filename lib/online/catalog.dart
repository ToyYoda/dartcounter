import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/custom_rules.dart';
import '../domain/rating.dart';
import 'config.dart';

/// Öffentlicher Katalog eigener Spielmodi (im selben Cloudflare Worker wie
/// der Vermittlungsserver, siehe server/src/catalog.js).

String get _base => signalingUrl
    .replaceFirst('wss://', 'https://')
    .replaceFirst('ws://', 'http://');

class CatalogException implements Exception {
  final String message;
  const CatalogException(this.message);
  @override
  String toString() => message;
}

/// Ein veröffentlichter Modus in der Liste (ohne Regeln).
class PublicMode {
  final String id;
  final String name;
  final String description;
  final List<String> tags;
  final String author;
  final int up;
  final int down;
  final DateTime created;

  /// Eigene Stimme dieses Geräts: 1, -1 oder 0.
  final int myVote;

  /// Von diesem Gerät veröffentlicht.
  final bool mine;

  const PublicMode({
    required this.id,
    required this.name,
    required this.description,
    required this.tags,
    required this.author,
    required this.up,
    required this.down,
    required this.created,
    required this.myVote,
    required this.mine,
  });

  Rating get rating => Rating(up, down);

  PublicMode withVote(int up, int down, int myVote) => PublicMode(
        id: id,
        name: name,
        description: description,
        tags: tags,
        author: author,
        up: up,
        down: down,
        created: created,
        myVote: myVote,
        mine: mine,
      );

  factory PublicMode.fromJson(Map<String, dynamic> json) => PublicMode(
        id: json['id'].toString(),
        name: (json['name'] ?? '').toString(),
        description: (json['description'] ?? '').toString(),
        tags: json['tags'] is List
            ? [for (final t in json['tags'] as List) t.toString()]
            : const [],
        author: (json['author'] ?? '').toString(),
        up: (json['up'] as num?)?.toInt() ?? 0,
        down: (json['down'] as num?)?.toInt() ?? 0,
        created: DateTime.fromMillisecondsSinceEpoch(
            (json['created'] as num?)?.toInt() ?? 0),
        myVote: (json['myVote'] as num?)?.toInt() ?? 0,
        mine: json['mine'] == true,
      );
}

/// Ein veröffentlichter Modus mit geprüften Regeln.
class PublicModeDetail {
  final PublicMode mode;
  final CustomRules rules;
  final String prompt;

  const PublicModeDetail(this.mode, this.rules, this.prompt);
}

/// Sortierung der Liste.
enum CatalogSort {
  /// Zustimmung, gewichtet nach Anzahl der Stimmen (Wilson-Score).
  rating('Beste Bewertung'),

  /// Reiner Anteil positiver Stimmen; ohne Stimmen ans Ende.
  percent('Zustimmung in %'),
  votes('Meiste Stimmen'),
  newest('Neueste');

  final String label;
  const CatalogSort(this.label);
}

/// Sortiert eine Liste (neue Liste).
List<PublicMode> sortModes(List<PublicMode> modes, CatalogSort sort) {
  int byNewest(PublicMode a, PublicMode b) => b.created.compareTo(a.created);
  final list = List.of(modes);
  switch (sort) {
    case CatalogSort.rating:
      list.sort((a, b) {
        final c = b.rating.score.compareTo(a.rating.score);
        return c != 0 ? c : byNewest(a, b);
      });
    case CatalogSort.percent:
      list.sort((a, b) {
        final pa = a.rating.percent ?? -1;
        final pb = b.rating.percent ?? -1;
        if (pa != pb) return pb.compareTo(pa);
        final c = b.rating.total.compareTo(a.rating.total);
        return c != 0 ? c : byNewest(a, b);
      });
    case CatalogSort.votes:
      list.sort((a, b) {
        final c = b.rating.total.compareTo(a.rating.total);
        return c != 0 ? c : byNewest(a, b);
      });
    case CatalogSort.newest:
      list.sort(byNewest);
  }
  return list;
}

/// Filtert nach Suchtext (Name, Beschreibung, Autor, Tags) und Tag.
List<PublicMode> filterModes(List<PublicMode> modes,
    {String query = '', String? tag}) {
  final q = query.trim().toLowerCase();
  final t = tag?.toLowerCase();
  return [
    for (final m in modes)
      if ((t == null || m.tags.any((x) => x.toLowerCase() == t)) &&
          (q.isEmpty ||
              m.name.toLowerCase().contains(q) ||
              m.description.toLowerCase().contains(q) ||
              m.author.toLowerCase().contains(q) ||
              m.tags.any((x) => x.toLowerCase().contains(q))))
        m
  ];
}

Future<List<PublicMode>> fetchPublicModes(String deviceId) async {
  final data = await _send(http.get(Uri.parse('$_base/modes?device=$deviceId')));
  final list = data['modes'];
  if (list is! List) throw const CatalogException('Unerwartete Antwort vom Server.');
  final result = <PublicMode>[];
  for (final e in list) {
    if (e is Map) {
      try {
        result.add(PublicMode.fromJson(Map<String, dynamic>.from(e)));
      } catch (_) {
        // Fehlerhaften Eintrag überspringen.
      }
    }
  }
  return result;
}

/// Lädt einen Modus mit Regeln. Die Regeln stammen von fremden Geräten und
/// werden hier wie beim KI-Modus vollständig geprüft.
Future<PublicModeDetail> fetchPublicMode(String id, String deviceId) async {
  final data = await _send(
      http.get(Uri.parse('$_base/modes/${Uri.encodeComponent(id)}?device=$deviceId')));
  final mode = data['mode'];
  if (mode is! Map || mode['rules'] is! Map) {
    throw const CatalogException('Unerwartete Antwort vom Server.');
  }
  final json = Map<String, dynamic>.from(mode);
  final CustomRules rules;
  try {
    rules = CustomRules.fromJson(Map<String, dynamic>.from(json['rules'] as Map));
  } on FormatException catch (e) {
    throw CatalogException(
        'Die Regeln dieses Modus sind fehlerhaft und können nicht gespielt werden (${e.message}).');
  }
  return PublicModeDetail(
      PublicMode.fromJson(json), rules, (json['prompt'] ?? '').toString());
}

/// Veröffentlicht einen Modus. Mit [publicId] wird die eigene
/// Veröffentlichung ersetzt. Liefert die Katalog-ID.
Future<String> publishMode({
  required String deviceId,
  required CustomRules rules,
  required String prompt,
  required List<String> tags,
  required String author,
  String? publicId,
}) async {
  final data = await _post('/modes', {
    'device': deviceId,
    'rules': rules.toJson(),
    'prompt': prompt,
    'tags': tags,
    'author': author,
    if (publicId != null) 'id': publicId,
  });
  final id = data['id'];
  if (id is! String) throw const CatalogException('Unerwartete Antwort vom Server.');
  return id;
}

/// Stimme abgeben (1 hoch, -1 runter, 0 zurücknehmen). Liefert die neuen
/// Zähler (up, down, myVote).
Future<(int, int, int)> voteMode(String id, String deviceId, int vote) async {
  final data = await _post(
      '/modes/${Uri.encodeComponent(id)}/vote', {'device': deviceId, 'vote': vote});
  return (
    (data['up'] as num?)?.toInt() ?? 0,
    (data['down'] as num?)?.toInt() ?? 0,
    (data['myVote'] as num?)?.toInt() ?? 0,
  );
}

Future<void> unpublishMode(String id, String deviceId) =>
    _post('/modes/${Uri.encodeComponent(id)}/delete', {'device': deviceId});

Future<void> reportMode(String id, String deviceId) =>
    _post('/modes/${Uri.encodeComponent(id)}/report', {'device': deviceId});

Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) =>
    _send(http.post(
      Uri.parse('$_base$path'),
      // Als einfache Anfrage (text/plain), damit der Browser keine
      // CORS-Vorabprüfung braucht; der Server liest JSON trotzdem.
      headers: {'content-type': 'text/plain; charset=utf-8'},
      body: utf8.encode(jsonEncode(body)),
    ));

Future<Map<String, dynamic>> _send(Future<http.Response> request) async {
  final http.Response res;
  try {
    res = await request.timeout(const Duration(seconds: 20));
  } on TimeoutException {
    throw const CatalogException(
        'Der Server antwortet nicht. Bitte später erneut versuchen.');
  } on http.ClientException {
    throw const CatalogException(
        'Keine Verbindung. Für öffentliche Modi braucht es Internet.');
  }
  Object? data;
  try {
    data = jsonDecode(utf8.decode(res.bodyBytes));
  } catch (_) {
    throw CatalogException('Unerwartete Antwort vom Server (${res.statusCode}).');
  }
  if (data is! Map) {
    throw CatalogException('Unerwartete Antwort vom Server (${res.statusCode}).');
  }
  if (data['error'] != null) throw CatalogException(data['error'].toString());
  if (res.statusCode >= 400) {
    throw CatalogException('Serverfehler (${res.statusCode}).');
  }
  return Map<String, dynamic>.from(data);
}
