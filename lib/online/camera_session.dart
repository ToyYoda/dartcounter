import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'camera_switch.dart';
import 'config.dart';
import 'ice.dart';
import 'pairing.dart';
import 'rtc_link.dart';
import 'signal_socket.dart';

/// Kamera-Modus: Dieses Gerät filmt nur das Board für das gekoppelte
/// Hauptgerät.
///
/// Es hält dauerhaft den Kopplungskanal offen. Startet das Hauptgerät ein
/// Online-Spiel, schickt es den Raumcode; die Kamera tritt dem Raum bei und
/// sendet ihr Video direkt an beide Hauptgeräte (das eigene zur Kontrolle,
/// das des Gegners zum Zuschauen). Nach dem Spiel wartet sie auf das
/// nächste.
class CameraSession extends ChangeNotifier {
  final DevicePairing pairing;

  CameraSession(this.pairing);

  final RTCVideoRenderer preview = RTCVideoRenderer();

  String? error;
  bool serverConnected = false;

  /// Im Raum eines Online-Spiels.
  bool inRoom = false;

  /// Anzahl der Hauptgeräte, die das Video gerade empfangen.
  int viewers = 0;
  bool videoOn = true;

  /// Kamerawechsel läuft gerade.
  bool switching = false;
  final CameraSwitcher _switcher = CameraSwitcher();

  MediaStream? _stream;
  SignalSocket? _pair;
  SignalSocket? _room;
  String? _roomCode;
  String? _owner;
  final String _peerId = newPeerId();
  final Map<String, RtcLink> _links = {};
  final Set<String> _connected = {};
  bool _closed = false;
  Future<void> _roomQueue = Future.value();

  String get statusText {
    if (error != null) return error!;
    if (!serverConnected) {
      return 'Keine Verbindung zum Server – versuche es weiter …';
    }
    if (!inRoom) {
      return 'Bereit. Starte auf „${pairing.partnerName}“ ein Online-Spiel – '
          'das Video wird dann automatisch gesendet.';
    }
    if (viewers == 0) return 'Online-Spiel gefunden, verbinde Video …';
    return viewers == 1
        ? 'Live: Video wird an 1 Gerät gesendet.'
        : 'Live: Video wird an $viewers Geräte gesendet.';
  }

  Future<void> start() async {
    unawaited(loadIceServers());
    await preview.initialize();
    try {
      _stream = await navigator.mediaDevices.getUserMedia({
        'audio': false,
        'video': {
          'facingMode': 'environment',
          'width': 1280,
          'height': 720,
        },
      });
      preview.srcObject = _stream;
    } catch (_) {
      error = 'Kamera nicht verfügbar. Bitte den Kamerazugriff für die App '
          'erlauben und den Kamera-Modus neu starten.';
      notifyListeners();
      return;
    }
    if (_closed) return;
    notifyListeners();
    _pair = SignalSocket(
      uri: pairing.channelUri(),
      reconnect: true,
      onMessage: _onPair,
      onConnection: (connected) {
        serverConnected = connected;
        if (connected) _hello();
        notifyListeners();
      },
    );
    await _pair!.connect();
  }

  void _hello() {
    _pair?.send({'t': 'cam-hello', 'name': deviceLabel()});
    _report();
  }

  /// Meldet dem Hauptgerät den Zustand.
  void _report() {
    final String text;
    if (!inRoom) {
      text = 'Kamera-Gerät bereit';
    } else if (viewers == 0) {
      text = 'Kamera-Gerät verbindet Video …';
    } else {
      text = 'Kamera-Gerät sendet';
    }
    _pair?.send({'t': 'cam-status', 'text': text, 'live': viewers > 0});
  }

  void _onPair(Map<String, dynamic> msg) {
    switch (msg['t']) {
      case 'peer-joined':
        _hello();
        break;
      case 'join':
        final code = msg['code'];
        final owner = msg['owner'];
        if (code is String && owner is String) _joinRoom(code, owner);
        break;
      case 'leave':
        _leaveRoom();
        break;
      case 'cam-cmd':
        if (msg['cmd'] == 'switch') {
          switchCamera();
        } else if (msg['cmd'] == 'video') {
          setVideo(msg['on'] == true);
        }
        break;
    }
  }

  Future<void> _joinRoom(String code, String owner) async {
    if (_closed) return;
    if (_room != null && _roomCode == code && _owner == owner) return;
    await _leaveRoom();
    _roomCode = code;
    _owner = owner;
    late final SignalSocket room;
    room = SignalSocket(
      uri: Uri.parse('$signalingUrl/room2/$code'
          '?peer=$_peerId&role=cam&owner=$owner'),
      onMessage: (msg) {
        _roomQueue = _roomQueue.then((_) => _onRoom(msg));
      },
      onConnection: (connected) {
        if (!connected && _room == room) _leaveRoom();
      },
    );
    _room = room;
    inRoom = true;
    notifyListeners();
    if (!await room.connect()) {
      if (_room == room) await _leaveRoom();
      return;
    }
    _report();
  }

  Future<void> _leaveRoom() async {
    final room = _room;
    _room = null;
    _roomCode = null;
    _owner = null;
    for (final link in _links.values) {
      await link.close();
    }
    _links.clear();
    _connected.clear();
    viewers = 0;
    inRoom = false;
    await room?.close();
    if (!_closed) {
      _report();
      notifyListeners();
    }
  }

  Future<void> _onRoom(Map<String, dynamic> msg) async {
    try {
      await _handleRoom(msg);
    } catch (_) {}
  }

  Future<void> _handleRoom(Map<String, dynamic> msg) async {
    switch (msg['t']) {
      case 'peers':
        for (final p in msg['peers'] as List? ?? const []) {
          if (p is Map && p['role'] == 'main') {
            await _offerTo(p['peer'] as String);
          }
        }
        break;
      case 'peer-joined':
        final p = msg['peer'];
        if (p is Map && p['role'] == 'main') {
          await _offerTo(p['peer'] as String);
        }
        break;
      case 'peer-left':
        final peer = msg['peer'] as String?;
        if (peer == null) break;
        if (peer == _owner) {
          // Das eigene Hauptgerät hat das Spiel verlassen.
          await _leaveRoom();
        } else {
          await _drop(peer);
        }
        break;
      case 'answer':
        await _links[msg['from']]?.setRemote(msg);
        break;
      case 'ice':
        await _links[msg['from']]?.addIce(msg);
        break;
    }
  }

  Future<void> _offerTo(String peer) async {
    final room = _room;
    final stream = _stream;
    if (room == null || stream == null) return;
    await _drop(peer);
    try {
      final pc = await createPeerConnection({'iceServers': await loadIceServers()});
      final link = RtcLink(peer, pc);
      _links[peer] = link;
      link.forwardIce(room.send);
      for (final track in stream.getVideoTracks()) {
        await pc.addTrack(track, stream);
      }
      pc.onConnectionState = (s) {
        if (s == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
          _connected.add(peer);
        } else {
          _connected.remove(peer);
        }
        viewers = _connected.length;
        _report();
        notifyListeners();
      };
      final offer = await pc.createOffer();
      await pc.setLocalDescription(offer);
      room.send({'t': 'offer', 'to': peer, 'sdp': offer.sdp, 'type': offer.type});
    } catch (_) {
      await _drop(peer);
    }
  }

  Future<void> _drop(String peer) async {
    final link = _links.remove(peer);
    _connected.remove(peer);
    viewers = _connected.length;
    await link?.close();
  }

  /// Gibt `false` zurück, wenn der Wechsel nicht geklappt hat.
  Future<bool> switchCamera() async {
    if (switching || _closed) return true;
    switching = true;
    notifyListeners();
    try {
      final ok = await _switcher.toggle(
          _stream, _links.values.map((l) => l.pc).toList());
      if (kIsWeb && _stream != null && !_closed) preview.srcObject = _stream;
      return ok;
    } finally {
      switching = false;
      if (!_closed) notifyListeners();
    }
  }

  void setVideo(bool on) {
    videoOn = on;
    for (final t in _stream?.getVideoTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = on;
    }
    notifyListeners();
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _leaveRoom();
    await _pair?.close();
    for (final t in _stream?.getTracks() ?? <MediaStreamTrack>[]) {
      try {
        await t.stop();
      } catch (_) {}
    }
    try {
      await _stream?.dispose();
    } catch (_) {}
    preview.srcObject = null;
    await preview.dispose();
  }
}
