import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

final _backLabel = RegExp(
    r'\b(back|rear|environment)\b|rück|hinten|hintere',
    caseSensitive: false);
final _frontLabel = RegExp(
    r'\b(front|user|selfie|facetime)\b|frontkamera|vorder|vorne',
    caseSensitive: false);
final _specialLens =
    RegExp(r'ultra|tele|wide|weitwinkel|dual|triple', caseSensitive: false);

/// Wählt die Kamera, auf die von [currentId] aus gewechselt werden soll:
/// bevorzugt die andere Seite des Geräts (dort die Hauptlinse), sonst
/// einfach die nächste in der Liste. `null`, wenn es keine andere gibt.
MediaDeviceInfo? nextCamera(List<MediaDeviceInfo> cameras, String? currentId) {
  final at = cameras.indexWhere((c) => c.deviceId == currentId);
  if (cameras.isEmpty || (cameras.length == 1 && at == 0)) return null;
  final others = [
    for (var i = 1; i <= cameras.length; i++)
      if ((at + i) % cameras.length != at) cameras[(at + i) % cameras.length],
  ];
  if (at >= 0) {
    final label = cameras[at].label;
    final wanted = _backLabel.hasMatch(label)
        ? _frontLabel
        : _frontLabel.hasMatch(label)
            ? _backLabel
            : null;
    if (wanted != null) {
      final side = others.where((c) => wanted.hasMatch(c.label)).toList();
      // Chrome auf Android: "camera2 0, facing back" ist die Hauptkamera.
      for (final c in side) {
        if (RegExp(r'\bcamera2? 0\b').hasMatch(c.label)) return c;
      }
      for (final c in side) {
        if (!_specialLens.hasMatch(c.label)) return c;
      }
      if (side.isNotEmpty) return side.first;
    }
  }
  return others.first;
}

/// Wechselt zwischen Rück- und Frontkamera.
///
/// In der App erledigt das flutter_webrtc direkt. Im Browser (z. B. ein
/// Handy, das über den Kopplungslink als Kamera dient) wird die andere
/// Kamera über ihre Geräte-ID geöffnet und die neue Videospur in den Stream
/// und in alle laufenden Verbindungen eingesetzt. `facingMode` taugt dafür
/// nicht: flutter_webrtc entfernt es, sobald sich der Browser nicht als
/// Handy ausgibt ("Desktop-Website"), und es öffnet sich wieder dieselbe
/// Kamera.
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
    final old = tracks.first;
    if (!kIsWeb) {
      try {
        // Der Rückgabewert sagt nur, ob jetzt die Frontkamera läuft.
        await Helper.switchCamera(old);
        return true;
      } catch (_) {
        return false;
      }
    }

    final String? currentId;
    final MediaDeviceInfo? next;
    try {
      currentId = old.getSettings()['deviceId'] as String?;
      next = nextCamera(await Helper.cameras, currentId);
    } catch (_) {
      return false;
    }
    if (next == null) return false;

    final enabled = old.enabled;
    // Handy-Browser können meist nur eine Kamera gleichzeitig öffnen,
    // deshalb die alte zuerst schließen.
    try {
      await old.stop();
    } catch (_) {}
    var switched = true;
    var fresh = await _open(next.deviceId, width, height);
    if (fresh == null && currentId != null) {
      // Andere Kamera lässt sich nicht öffnen: die bisherige wieder nehmen.
      switched = false;
      fresh = await _open(currentId, width, height);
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

  /// Öffnet die Kamera mit dieser Geräte-ID. Zweiter Versuch nach kurzer
  /// Pause, weil manche Handys die alte Kamera verzögert freigeben.
  static Future<MediaStreamTrack?> _open(
      String deviceId, int width, int height) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
      try {
        final s = await navigator.mediaDevices.getUserMedia({
          'audio': false,
          'video': {
            'deviceId': {'exact': deviceId},
            'width': width,
            'height': height,
          },
        });
        final tracks = s.getVideoTracks();
        if (tracks.isNotEmpty) return tracks.first;
      } catch (_) {}
    }
    return null;
  }
}