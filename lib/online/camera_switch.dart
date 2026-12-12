import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

/// Wechselt zwischen Rück- und Frontkamera.
///
/// In der App erledigt das flutter_webrtc direkt. Im Browser (z. B. ein
/// Handy, das über den Kopplungslink als Kamera dient) kennt flutter_webrtc
/// keinen Wechsel ohne Geräte-ID, und `facingMode` wird verworfen, wenn der
/// Browser sich nicht als Handy ausgibt (z. B. "Desktop-Website"). Deshalb
/// wählt der Switcher im Browser die Kamera über ihre Geräte-ID: die
/// nächste Kamera mit der anderen Blickrichtung (erkannt am Namen, z. B.
/// "camera2 0, facing back" / "Rückkamera"), sonst einfach die nächste.
/// Die neue Videospur wird in den Stream und in alle laufenden
/// Verbindungen eingesetzt.
class CameraSwitcher {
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
    final cams = await _cameras();
    final currentId = _deviceId(old);
    final others = cams.where((c) => c.deviceId != currentId).toList();
    if (others.isEmpty) return false;
    final current = cams.where((c) => c.deviceId == currentId).firstOrNull;
    final currentBack = current == null ? null : isBackCamera(current.label);
    MediaDeviceInfo target = others.first;
    if (currentBack != null) {
      target = others
              .where((c) => isBackCamera(c.label) == !currentBack)
              .firstOrNull ??
          others.first;
    } else if (current != null) {
      // Ohne erkennbare Richtung reihum zur nächsten Kamera.
      final i = cams.indexOf(current);
      target = cams[(i + 1) % cams.length];
    }
    return _replace(stream, old, target.deviceId, currentId, connections,
        width, height);
  }

  /// Im Browser auf die Rückkamera wechseln, falls gerade eine andere läuft
  /// (der Browser öffnet sonst oft die Frontkamera).
  Future<void> preferBack(
    MediaStream? stream,
    Iterable<RTCPeerConnection> connections, {
    int width = 1280,
    int height = 720,
  }) async {
    if (!kIsWeb) return;
    final tracks = stream?.getVideoTracks() ?? <MediaStreamTrack>[];
    if (stream == null || tracks.isEmpty) return;
    final cams = await _cameras();
    final currentId = _deviceId(tracks.first);
    final current = cams.where((c) => c.deviceId == currentId).firstOrNull;
    if (current == null || isBackCamera(current.label) != false) return;
    final back = cams.where((c) => isBackCamera(c.label) == true).firstOrNull;
    if (back == null) return;
    await _replace(stream, tracks.first, back.deviceId, currentId,
        connections, width, height);
  }

  /// `true` = Rückkamera, `false` = Frontkamera, `null` = unbekannt.
  static bool? isBackCamera(String label) {
    final l = label.toLowerCase();
    const back = ['back', 'rear', 'environment', 'rück', 'rueck', 'hinten'];
    const front = ['front', 'user', 'vorder', 'selfie', 'facetime'];
    if (back.any(l.contains)) return true;
    if (front.any(l.contains)) return false;
    return null;
  }

  static Future<List<MediaDeviceInfo>> _cameras() async {
    try {
      return (await Helper.cameras)
          .where((c) => c.deviceId.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  static String? _deviceId(MediaStreamTrack track) {
    try {
      final id = track.getSettings()['deviceId'];
      return id is String && id.isNotEmpty ? id : null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _replace(
    MediaStream stream,
    MediaStreamTrack old,
    String targetId,
    String? fallbackId,
    Iterable<RTCPeerConnection> connections,
    int width,
    int height,
  ) async {
    final enabled = old.enabled;
    // Handy-Browser können meist nur eine Kamera gleichzeitig öffnen,
    // deshalb die alte zuerst schließen.
    try {
      await old.stop();
    } catch (_) {}
    var switched = true;
    MediaStreamTrack? fresh;
    try {
      fresh = await _open(targetId, width, height);
    } catch (_) {
      switched = false;
      // Die bisherige Kamera wieder öffnen.
      try {
        fresh = fallbackId != null
            ? await _open(fallbackId, width, height)
            : await _open(null, width, height);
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
    return switched;
  }

  static Future<MediaStreamTrack> _open(
      String? deviceId, int width, int height) async {
    final s = await navigator.mediaDevices.getUserMedia({
      'audio': false,
      'video': {
        if (deviceId != null) 'deviceId': {'exact': deviceId},
        'width': width,
        'height': height,
      },
    });
    final tracks = s.getVideoTracks();
    if (tracks.isEmpty) throw 'Keine Videospur';
    return tracks.first;
  }
}
