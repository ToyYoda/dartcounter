import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

/// Wechselt zwischen Rück- und Frontkamera.
///
/// In der App erledigt das flutter_webrtc direkt. Im Browser (z. B. ein
/// Handy, das über den Kopplungslink als Kamera dient) kennt flutter_webrtc
/// keinen Wechsel ohne Geräte-ID; dort wird die Kamera mit der anderen
/// Blickrichtung neu geöffnet und die neue Videospur in den Stream und in
/// alle laufenden Verbindungen eingesetzt.
class CameraSwitcher {
  /// Aktuelle Blickrichtung (nur im Browser verfolgt).
  String facing = 'environment';

  /// Gibt `true` zurück, wenn die Kamera gewechselt wurde.
  Future<bool> toggle(
    MediaStream? stream,
    Iterable<RTCPeerConnection> connections, {
    int width = 1280,
    int height = 720,
  }) async {
    final tracks = stream?.getVideoTracks() ?? <MediaStreamTrack>[];
    if (stream == null || tracks.isEmpty) return false;
    if (!kIsWeb) {
      try {
        return await Helper.switchCamera(tracks.first);
      } catch (_) {
        return false;
      }
    }

    final old = tracks.first;
    final enabled = old.enabled;
    final next = facing == 'user' ? 'environment' : 'user';
    // Handy-Browser können meist nur eine Kamera gleichzeitig öffnen,
    // deshalb die alte zuerst schließen.
    try {
      await old.stop();
    } catch (_) {}
    var now = next;
    MediaStreamTrack? fresh;
    try {
      fresh = await _open(next, width, height);
    } catch (_) {
      // Keine zweite Kamera: die bisherige wieder öffnen.
      try {
        fresh = await _open(facing, width, height);
        now = facing;
      } catch (_) {}
    }
    if (fresh == null) return false;
    fresh.enabled = enabled;
    try {
      await stream.removeTrack(old);
    } catch (_) {}
    await stream.addTrack(fresh);
    for (final pc in connections) {
      try {
        for (final sender in await pc.getSenders()) {
          if (sender.track?.kind == 'video') {
            await sender.replaceTrack(fresh);
          }
        }
      } catch (_) {}
    }
    facing = now;
    return now == next;
  }

  static Future<MediaStreamTrack> _open(
      String facing, int width, int height) async {
    final s = await navigator.mediaDevices.getUserMedia({
      'audio': false,
      'video': {
        'facingMode': {'exact': facing},
        'width': width,
        'height': height,
      },
    });
    final tracks = s.getVideoTracks();
    if (tracks.isEmpty) throw 'Keine Videospur';
    return tracks.first;
  }
}
