import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../data/app_state.dart';
import '../domain/game_config.dart';
import '../domain/player.dart';
import 'config.dart';

/// Eine Online-Partie zwischen zwei Geräten.
///
/// Ablauf:
///  1. Beide verbinden sich per WebSocket mit dem Vermittlungsserver
///     (Raum = 6-stelliger Code).
///  2. Der Gastgeber schickt ein WebRTC-Angebot, der Gast antwortet.
///  3. Danach laufen Video/Ton und ein Datenkanal direkt zwischen den
///     Geräten. Über den Datenkanal werden die Spielereignisse
///     ausgetauscht (dieselben Ereignisse, die auch gespeichert werden).
class OnlineSession extends ChangeNotifier {
  final AppState state;
  final Player me;
  final bool isHost;
  final String code;

  /// Nur beim Gastgeber: Einstellungen des Spiels.
  final GameConfig? config;

  OnlineSession({
    required this.state,
    required this.me,
    required this.isHost,
    required this.code,
    this.config,
  });

  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer remoteRenderer = RTCVideoRenderer();

  String status = 'Verbinde …';
  String? error;
  String? cameraError;
  bool gameStarted = false;
  bool hasRemoteVideo = false;
  bool micOn = true;
  bool camOn = true;
  String? remoteName;

  WebSocketChannel? _ws;
  RTCPeerConnection? _pc;
  RTCDataChannel? _dc;
  MediaStream? _local;
  final List<RTCIceCandidate> _pendingIce = [];
  bool _remoteDescriptionSet = false;
  bool _closed = false;

  static String randomCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(6, (_) => chars[r.nextInt(chars.length)]).join();
  }

  Future<void> start() async {
    await localRenderer.initialize();
    await remoteRenderer.initialize();

    try {
      _local = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': {
          'facingMode': 'environment',
          'width': 1280,
          'height': 720,
        },
      });
      localRenderer.srcObject = _local;
    } catch (e) {
      cameraError = 'Kamera nicht verfügbar – es geht ohne Video weiter.';
    }
    notifyListeners();

    try {
      final ws = WebSocketChannel.connect(Uri.parse('$signalingUrl/room/$code'));
      await ws.ready.timeout(const Duration(seconds: 10));
      _ws = ws;
    } catch (_) {
      _fail(isHost
          ? 'Server nicht erreichbar. Bitte Internetverbindung prüfen.'
          : 'Raum nicht gefunden, schon voll oder Server nicht erreichbar.');
      return;
    }
    _ws!.stream.listen(
      (data) => _onSignal(data),
      onDone: () {
        if (!gameStarted && !_closed) {
          _fail('Verbindung zum Server getrennt.');
        }
      },
      onError: (_) {},
    );
    status = isHost ? 'Warte auf Mitspieler …' : 'Verbinde mit Mitspieler …';
    notifyListeners();
  }

  // ---------------------------------------------------------------- Signale

  void _signal(Map<String, dynamic> msg) {
    try {
      _ws?.sink.add(jsonEncode(msg));
    } catch (_) {}
  }

  Future<void> _createPeerConnection() async {
    final pc = await createPeerConnection({'iceServers': iceServers});
    _pc = pc;
    final local = _local;
    if (local != null) {
      for (final track in local.getTracks()) {
        await pc.addTrack(track, local);
      }
    }
    pc.onTrack = (event) {
      if (event.streams.isNotEmpty) {
        remoteRenderer.srcObject = event.streams[0];
        hasRemoteVideo = event.streams[0].getVideoTracks().isNotEmpty;
        notifyListeners();
      }
    };
    pc.onIceCandidate = (c) {
      if (c.candidate == null) return;
      _signal({
        't': 'ice',
        'candidate': c.candidate,
        'sdpMid': c.sdpMid,
        'sdpMLineIndex': c.sdpMLineIndex,
      });
    };
    pc.onConnectionState = (s) {
      if (s == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        _fail('Direkte Verbindung fehlgeschlagen. Das Netzwerk blockiert '
            'vermutlich die Verbindung (z. B. Firmen- oder Mobilfunknetz).');
      } else if (s ==
          RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
        status = 'Verbindung unterbrochen …';
        notifyListeners();
      } else if (s == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        status = 'Verbunden';
        notifyListeners();
      }
    };
    pc.onDataChannel = _setupDataChannel;
  }

  void _setupDataChannel(RTCDataChannel channel) {
    _dc = channel;
    channel.onDataChannelState = (s) {
      if (s == RTCDataChannelState.RTCDataChannelOpen) _onChannelOpen();
    };
    channel.onMessage = (message) {
      try {
        final msg = jsonDecode(message.text);
        if (msg is Map) _onGameMessage(Map<String, dynamic>.from(msg));
      } catch (_) {}
    };
  }

  Future<void> _flushIce() async {
    final pc = _pc;
    if (pc == null) return;
    for (final c in _pendingIce) {
      await pc.addCandidate(c);
    }
    _pendingIce.clear();
  }

  Future<void> _onSignal(dynamic data) async {
    if (data is! String) return;
    final Map<String, dynamic> msg;
    try {
      msg = Map<String, dynamic>.from(jsonDecode(data) as Map);
    } catch (_) {
      return;
    }
    try {
      switch (msg['t']) {
        case 'peer-joined':
          status = 'Mitspieler gefunden, verbinde …';
          if (isHost && _pc == null) {
            await _createPeerConnection();
            final channel = await _pc!.createDataChannel(
                'game', RTCDataChannelInit()..ordered = true);
            _setupDataChannel(channel);
            final offer = await _pc!.createOffer();
            await _pc!.setLocalDescription(offer);
            _signal({'t': 'offer', 'sdp': offer.sdp, 'type': offer.type});
          }
          break;
        case 'offer':
          if (_pc == null) await _createPeerConnection();
          await _pc!.setRemoteDescription(RTCSessionDescription(
              msg['sdp'] as String?, msg['type'] as String?));
          _remoteDescriptionSet = true;
          await _flushIce();
          final answer = await _pc!.createAnswer();
          await _pc!.setLocalDescription(answer);
          _signal({'t': 'answer', 'sdp': answer.sdp, 'type': answer.type});
          break;
        case 'answer':
          await _pc?.setRemoteDescription(RTCSessionDescription(
              msg['sdp'] as String?, msg['type'] as String?));
          _remoteDescriptionSet = true;
          await _flushIce();
          break;
        case 'ice':
          final c = RTCIceCandidate(msg['candidate'] as String?,
              msg['sdpMid'] as String?, msg['sdpMLineIndex'] as int?);
          if (_remoteDescriptionSet && _pc != null) {
            await _pc!.addCandidate(c);
          } else {
            _pendingIce.add(c);
          }
          break;
        case 'peer-left':
          _fail('Dein Mitspieler hat das Spiel verlassen.');
          break;
      }
    } catch (e) {
      _fail('Verbindungsaufbau fehlgeschlagen: $e');
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------- Spiel

  void _send(Map<String, dynamic> msg) {
    final dc = _dc;
    if (dc == null) return;
    try {
      dc.send(RTCDataChannelMessage(jsonEncode(msg)));
    } catch (_) {}
  }

  void _onChannelOpen() {
    status = 'Verbunden';
    _send({
      't': 'hello',
      'v': onlineProtocolVersion,
      'id': me.id,
      'name': me.name,
    });
    notifyListeners();
  }

  void _onGameMessage(Map<String, dynamic> msg) {
    switch (msg['t']) {
      case 'hello':
        if (msg['v'] != onlineProtocolVersion) {
          _fail('Die App-Versionen passen nicht zusammen. '
              'Bitte beide auf den neuesten Stand bringen.');
          return;
        }
        final id = msg['id'] as String;
        remoteName = msg['name'] as String? ?? 'Gegner';
        if (id == me.id) {
          _fail('Beide Geräte nutzen dasselbe Spielerprofil. '
              'Bitte auf einem Gerät ein anderes Profil wählen.');
          return;
        }
        state.ensurePlayer(id, remoteName!);
        if (isHost) _startGame(config ?? state.lastConfig, [me.id, id]);
        break;
      case 'start':
        final cfg = GameConfig.fromJson(
            Map<String, dynamic>.from(msg['config'] as Map));
        final ids = List<String>.from(msg['playerIds'] as List);
        _closeCurrentMatch();
        state.startMatch(cfg, ids, id: msg['matchId'] as String?);
        _attach();
        break;
      case 'event':
      case 'undo':
        state.applyRemote(msg);
        break;
    }
    notifyListeners();
  }

  void _closeCurrentMatch() {
    final engine = state.engine;
    if (state.currentMatch == null || engine == null) return;
    if (engine.isFinished) {
      state.finishMatch();
    } else {
      state.abortMatch();
    }
  }

  void _startGame(GameConfig cfg, List<String> ids) {
    final id = newId();
    _closeCurrentMatch();
    state.startMatch(cfg, ids, id: id);
    _attach();
    _send({
      't': 'start',
      'config': cfg.toJson(),
      'playerIds': ids,
      'matchId': id,
    });
  }

  void _attach() {
    state.onlineSend = _send;
    state.onlineLocalPlayerId = me.id;
    state.onlineRematch = isHost
        ? () {
            final m = state.currentMatch;
            if (m == null) return;
            _startGame(m.config, [...m.playerIds.skip(1), m.playerIds.first]);
          }
        : null;
    gameStarted = true;
    notifyListeners();
  }

  // ---------------------------------------------------------------- Medien

  void toggleMic() {
    micOn = !micOn;
    for (final t in _local?.getAudioTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = micOn;
    }
    notifyListeners();
  }

  void toggleCam() {
    camOn = !camOn;
    for (final t in _local?.getVideoTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = camOn;
    }
    notifyListeners();
  }

  Future<void> switchCamera() async {
    final tracks = _local?.getVideoTracks() ?? <MediaStreamTrack>[];
    if (tracks.isEmpty) return;
    try {
      await Helper.switchCamera(tracks.first);
    } catch (_) {}
  }

  void _fail(String message) {
    if (_closed) return;
    error = message;
    notifyListeners();
  }

  /// Verbindung beenden; ein nicht beendetes Spiel wird verworfen.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    if (gameStarted) {
      state.detachOnline();
      _closeCurrentMatch();
    }
    try {
      await _dc?.close();
    } catch (_) {}
    try {
      await _pc?.close();
    } catch (_) {}
    try {
      await _ws?.sink.close();
    } catch (_) {}
    for (final t in _local?.getTracks() ?? <MediaStreamTrack>[]) {
      try {
        await t.stop();
      } catch (_) {}
    }
    try {
      await _local?.dispose();
    } catch (_) {}
    localRenderer.srcObject = null;
    remoteRenderer.srcObject = null;
    await localRenderer.dispose();
    await remoteRenderer.dispose();
  }
}
