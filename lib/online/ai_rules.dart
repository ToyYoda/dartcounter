import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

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
  final http.Response res;
  try {
    res = await http
        .post(
          _aiUri,
          // Im Browser als einfache Anfrage (text/plain) senden, damit keine
          // CORS-Vorabprüfung nötig ist; der Server liest JSON trotzdem.
          headers: {
            'content-type':
                kIsWeb ? 'text/plain; charset=utf-8' : 'application/json',
          },
          body: utf8.encode(jsonEncode(body)),
        )
        .timeout(const Duration(seconds: 90));
  } on TimeoutException {
    throw const AiRulesException(
        'Der Server antwortet nicht. Bitte später erneut versuchen.');
  } on http.ClientException {
    throw const AiRulesException(
        'Keine Verbindung. Für das Erstellen eines Modus braucht es Internet, '
        'zum Spielen danach nicht mehr.');
  }
  Object? data;
  try {
    data = jsonDecode(utf8.decode(res.bodyBytes));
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
}
