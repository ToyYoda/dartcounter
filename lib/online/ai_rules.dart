import 'dart:convert';
import 'dart:io';

import '../domain/custom_rules.dart';
import 'config.dart';

/// Adresse des KI-Endpunkts im selben Worker wie der Vermittlungsserver.
Uri get _aiUri => Uri.parse(
    '${signalingUrl.replaceFirst('wss://', 'https://').replaceFirst('ws://', 'http://')}/ai/mode');

class AiRulesException implements Exception {
  final String message;
  const AiRulesException(this.message);
  @override
  String toString() => message;
}

/// Lässt die KI eine freie Beschreibung in [CustomRules] übersetzen.
///
/// Mit [previous] und [feedback] werden bestehende Regeln angepasst.
/// Liefert die KI ungültige Regeln, wird sie einmal mit der Fehlermeldung
/// um Korrektur gebeten.
Future<CustomRules> generateRules(
  String description, {
  CustomRules? previous,
  String? feedback,
}) async {
  var body = <String, dynamic>{
    'text': description,
    if (previous != null) 'previous': previous.toJson(),
    if (feedback != null && feedback.trim().isNotEmpty) 'feedback': feedback,
  };
  String? lastError;
  for (var attempt = 0; attempt < 2; attempt++) {
    final raw = await _post(body);
    try {
      return CustomRules.fromJson(raw);
    } on FormatException catch (e) {
      lastError = e.message;
      body = {
        'text': description,
        'previous': raw,
        if (feedback != null && feedback.trim().isNotEmpty) 'feedback': feedback,
        'error': e.message,
      };
    }
  }
  throw AiRulesException(
      'Die KI konnte keine gültigen Regeln erstellen ($lastError). '
      'Beschreibe den Modus etwas genauer und versuche es erneut.');
}

Future<Map<String, dynamic>> _post(Map<String, dynamic> body) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final req = await client.postUrl(_aiUri);
    req.headers.contentType = ContentType.json;
    req.add(utf8.encode(jsonEncode(body)));
    final res = await req.close().timeout(const Duration(seconds: 90));
    final text = await res.transform(utf8.decoder).join();
    Object? data;
    try {
      data = jsonDecode(text);
    } catch (_) {
      throw AiRulesException('Unerwartete Antwort vom Server (${res.statusCode}).');
    }
    if (data is Map && data['rules'] is Map) {
      return Map<String, dynamic>.from(data['rules'] as Map);
    }
    if (data is Map && data['error'] != null) {
      throw AiRulesException(data['error'].toString());
    }
    throw AiRulesException('Unerwartete Antwort vom Server (${res.statusCode}).');
  } on SocketException {
    throw const AiRulesException(
        'Keine Verbindung. Für das Erstellen eines Modus braucht es Internet, '
        'zum Spielen danach nicht mehr.');
  } on HandshakeException {
    throw const AiRulesException('Sichere Verbindung fehlgeschlagen.');
  } finally {
    client.close();
  }
}
