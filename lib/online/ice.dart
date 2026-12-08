import 'dart:convert';

import 'package:http/http.dart' as http;

import 'config.dart';

List<Map<String, dynamic>>? _cached;
DateTime? _cachedAt;

/// ICE-Server für WebRTC vom Vermittlungsserver holen (STUN und, falls
/// eingerichtet, TURN-Relay von Cloudflare). TURN hilft, wenn sich zwei
/// Geräte nicht direkt erreichen, z. B. über Mobilfunk oder DS-Lite.
///
/// Fällt auf die festen STUN-Server zurück, wenn der Server nicht antwortet.
Future<List<Map<String, dynamic>>> loadIceServers() async {
  final at = _cachedAt;
  if (_cached != null &&
      at != null &&
      DateTime.now().difference(at) < const Duration(hours: 2)) {
    return _cached!;
  }
  try {
    final base = signalingUrl
        .replaceFirst('wss://', 'https://')
        .replaceFirst('ws://', 'http://');
    final res = await http
        .get(Uri.parse('$base/ice'))
        .timeout(const Duration(seconds: 6));
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      final list = data is Map ? data['iceServers'] : null;
      if (list is List && list.isNotEmpty) {
        final servers = [
          for (final s in list)
            if (s is Map) Map<String, dynamic>.from(s),
        ];
        _cached = servers;
        _cachedAt = DateTime.now();
        return servers;
      }
    }
  } catch (_) {}
  return iceServers;
}
