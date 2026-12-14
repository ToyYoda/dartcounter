import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../data/app_state.dart';
import '../domain/game_config.dart';
import '../domain/player.dart';
import 'camera_switch.dart';
import 'config.dart';
import 'ice.dart';
import 'pairing.dart';
import 'rtc_link.dart';
import 'signal_socket.dart';

/// Eine Online-Partie zwischen zwei Spielern.
///
/// Ablauf (Protokoll 2):
///  1. Jedes Gerät verbindet sich per WebSocket mit dem Raum
///     /room2/<Code> des Vermittlungsservers und bekommt eine Geräte-ID.
///  2. Der Gastgeber schickt dem Hauptgerät des Gegners ein WebRTC-Angebot,
///     der Gast antwortet. Darüber laufen Ton, ggf. Video und ein
///     Datenkanal für die Spielereignisse.
///  3. Hat ein Spieler ein gekoppeltes Kamera-Gerät, schickt das Hauptgerät
///     ihm über den Kopplungskanal den Raumcode. Die Kamera tritt dem Raum
///     bei und sendet ihr Video direkt an beide Hauptgeräte.
class OnlineSession extends ChangeNotifier {
  final AppState state;
  final Player me;
  final bool isHost;
  final String code;

  /// Nur beim Gastgeber: Einstellungen des Spiels.
  final GameConfig? config;

  /// Gekoppeltes Kamera-Gerät, das das Board filmt (null = eigene Kamera).
  final DevicePairing? camPairing;

  OnlineSession({
    required this.state,
    required this.me,
    required this.isHost,
    required this.code,
    this.config,
    this.camPairing,
  });

  bool get usesCamDevice => camPairing != null;

  /// Geräte-ID dieses Hauptgeräts im Raum.
  final String peerId = newPeerId();

  /// Eigenes Board (eigene Kamera oder Bild vom Kamera-Gerät).
  final RTCVideoRenderer localRenderer = RTCVideoRenderer();

  /// Board des Gegners.
  final RTCVideoRenderer remoteRenderer = RTCVideoRenderer();

  /// Ton des Gegners, wenn sein Bild von einem Kamera-Gerät kommt.
  final RTCVideoRenderer remoteAudioRenderer = RTCVideoRenderer();

  String status = 'Verbinde …';
  String? error;
  String? cameraError;
  bool gameStarted = false;
  bool hasRemoteVideo = false;
  bool hasLocalVideo = false;
  bool micOn = true;
  bool camOn = true;
  String? remoteName;

  /// Zustand des gekoppelten Kamera-Geräts (nur mit [camPairing]).
  String? camStatus;

  SignalSocket? _room;
  SignalSocket? _pair;
  String? _opponentPeer;
  RtcLink? _main;
  RTCDataChannel? _dc;
  MediaStream? _local;
  MediaStream? _opponentMainStream;
  MediaStream? _opponentCamStream;
  final Map<String, Map<String, dynamic>> _peers = {};
  final Map<String, RtcLink> _cams = {};
  bool _closed = false;
  final CameraSwitcher _camSwitcher = CameraSwitcher();
  Future<void> _signalQueue = Future.value();

  static String randomCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(6, (_) => chars[r.nextInt(chars.length)]).join();
  }

  Future<void> start() async {
    unawaited(loadIceServers());
    await localRenderer.initialize();
    await remoteRenderer.initialize();
    await remoteAudioRenderer.initialize();

    try {
      _local = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': usesCamDevice
            ? false
            : {
                'facingMode': 'environment',
                'width': 1280,
                'height': 720,
              },
      });
      if (!usesCamDevice) {
        await _camSwitcher.preferBack(_local, const []);
        localRenderer.srcObject = _local;
        hasLocalVideo = _local!.getVideoTracks().isNotEmpty;
      }
    } catch (e) {
      cameraError = usesCamDevice
          ? 'Mikrofon nicht verfügbar – es geht ohne Ton weiter.'
          : 'Kamera nicht verfügbar – es geht ohne Video weiter.';
    }
    notifyListeners();

    if (usesCamDevice) {
      camStatus = 'Warte auf das Kamera-Gerät '
          '(${camPairing!.partnerName}) …';
      _pair = SignalSocket(
        uri: camPairing!.channelUri(),
        reconnect: true,
        onMessage: _onPairMessage,
        onConnection: (connected) {
          if (connected) _sendJoinToCam();
        },
      );
      unawaited(_pair!.connect());
    }

    final room = SignalSocket(
      uri: Uri.parse('$signalingUrl/room2/$code'
          '?peer=$peerId&role=main&owner=$peerId'),
      // Nacheinander abarbeiten: ICE-Kandidaten kommen direkt nach dem
      // Angebot an, während die Verbindung dafür noch angelegt wird.
      onMessage: (msg) {
        _signalQueue = _signalQueue.then((_) => _onSignal(msg));
      },
      onConnection: (connected) {
        if (!connected && !_closed) {
          if (gameStarted) {
            status = 'Verbindung zum Server getrennt.';
            notifyListeners();
          } else {
            _fail('Verbindung zum Server getrennt.');
          }
        }
      },
    );
    if (!await room.connect()) {
      _fail(isHost
          ? 'Server nicht erreichbar. Bitte Internetverbindung prüfen.'
          : 'Raum nicht gefunden, schon voll oder Server nicht erreichbar.');
      return;
    }
    _room = room;
    status = isHost ? 'Warte auf Mitspieler …' : 'Verbinde mit Mitspieler …';
    notifyListeners();
  }

  // ---------------------------------------------------------- Kamera-Gerät

  void _sendJoinToCam() {
    _pair?.send({'t': 'join', 'code': code, 'owner': peerId});
  }

  void _onPairMessage(Map<String, dynamic> msg) {
    switch (msg['t']) {
      case 'peer-joined':
      case 'cam-hello':
        _sendJoinToCam();
        break;
      case 'peer-left':
        camStatus = 'Kamera-Gerät getrennt – warte auf erneute Verbindung …';
        notifyListeners();
        break;
      case 'cam-status':
        camStatus = msg['text'] as String?;
        notifyListeners();
        break;
    }
  }

  // ---------------------------------------------------------------- Signale

  void _signal(Map<String, dynamic> msg) => _room?.send(msg);

  Future<RtcLink> _createMainLink(String peer) async {
    final pc = await createPeerConnection({'iceServers': await loadIceServers()});
    final link = RtcLink(peer, pc);
    _main = link;
    final local = _local;
    if (local != null) {
      for (final track in local.getTracks()) {
        await pc.addTrack(track, local);
      }
    }
    link.forwardIce(_signal);
    pc.onTrack = (event) {
      if (event.streams.isNotEmpty) {
        _opponentMainStream = event.streams[0];
        _updateRemote();
      }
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
    return link;
  }

  /// Bild und Ton des Gegners den Anzeigen zuordnen.
  void _updateRemote() {
    final cam = _opponentCamStream;
    if (cam != null) {
      remoteRenderer.srcObject = cam;
      remoteAudioRenderer.srcObject = _opponentMainStream;
      hasRemoteVideo = true;
    } else {
      remoteAudioRenderer.srcObject = null;
      remoteRenderer.srcObject = _opponentMainStream;
      hasRemoteVideo =
          _opponentMainStream?.getVideoTracks().isNotEmpty ?? false;
    }
    notifyListeners();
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

  void _addPeer(Map<String, dynamic> info) {
    final peer = info['peer'];
    if (peer is! String || peer == peerId) return;
    _peers[peer] = info;
    if (info['role'] == 'main') _opponentFound(peer);
  }

  Future<void> _opponentFound(String peer) async {
    if (_opponentPeer != null) return;
    _opponentPeer = peer;
    status = 'Mitspieler gefunden, verbinde …';
    notifyListeners();
    if (!isHost) return;
    final link = await _createMainLink(peer);
    final pc = link.pc;
    final channel = await pc.createDataChannel(
        'game', RTCDataChannelInit()..ordered = true);
    _setupDataChannel(channel);
    // Ton und Bild des Gegners auch empfangen, wenn hier selbst keine
    // Kamera bzw. kein Mikrofon sendet.
    final local = _local;
    if (local == null || local.getAudioTracks().isEmpty) {
      await pc.addTransceiver(
          kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
          init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly));
    }
    if (local == null || local.getVideoTracks().isEmpty) {
      await pc.addTransceiver(
          kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
          init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly));
    }
    final offer = await pc.createOffer();
    await pc.setLocalDescription(offer);
    _signal({'t': 'offer', 'to': peer, 'sdp': offer.sdp, 'type': offer.type});
  }

  /// Ein Kamera-Gerät (eigenes oder des Gegners) bietet sein Video an.
  Future<void> _acceptCamOffer(String peer, Map<String, dynamic> msg) async {
    await _cams.remove(peer)?.close();
    final pc = await createPeerConnection({'iceServers': await loadIceServers()});
    final link = RtcLink(peer, pc);
    _cams[peer] = link;
    link.forwardIce(_signal);
    final own = _peers[peer]?['owner'] == peerId;
    pc.onTrack = (event) {
      if (event.streams.isEmpty) return;
      final stream = event.streams[0];
      if (own) {
        localRenderer.srcObject = stream;
        hasLocalVideo = true;
        notifyListeners();
      } else {
        _opponentCamStream = stream;
        _updateRemote();
      }
    };
    await link.setRemote(msg);
    final answer = await pc.createAnswer();
    await pc.setLocalDescription(answer);
    _signal({'t': 'answer', 'to': peer, 'sdp': answer.sdp, 'type': answer.type});
  }

  Future<void> _camLeft(String peer) async {
    final link = _cams.remove(peer);
    if (link == null) return;
    final own = _peers[peer]?['owner'] == peerId;
    await link.close();
    if (own) {
      localRenderer.srcObject = null;
      hasLocalVideo = false;
    } else {
      _opponentCamStream = null;
      _updateRemote();
    }
    notifyListeners();
  }

  Future<void> _onSignal(Map<String, dynamic> msg) async {
    final from = msg['from'] as String?;
    try {
      switch (msg['t']) {
        case 'peers':
          for (final p in msg['peers'] as List? ?? const []) {
            if (p is Map) _addPeer(Map<String, dynamic>.from(p));
          }
          break;
        case 'peer-joined':
          final p = msg['peer'];
          if (p is Map) _addPeer(Map<String, dynamic>.from(p));
          break;
        case 'peer-left':
          final peer = msg['peer'] as String?;
          if (peer == null) break;
          if (peer == _opponentPeer) {
            _fail('Dein Mitspieler hat das Spiel verlassen.');
          } else {
            await _camLeft(peer);
          }
          _peers.remove(peer);
          break;
        case 'offer':
          if (from == null) break;
          if (_peers[from]?['role'] == 'cam') {
            await _acceptCamOffer(from, msg);
          } else if (from == _opponentPeer) {
            final link = _main ?? await _createMainLink(from);
            await link.setRemote(msg);
            final answer = await link.pc.createAnswer();
            await link.pc.setLocalDescription(answer);
            _signal({
              't': 'answer',
              'to': from,
              'sdp': answer.sdp,
              'type': answer.type,
            });
          }
          break;
        case 'answer':
          if (from != null && from == _opponentPeer) {
            await _main?.setRemote(msg);
          }
          break;
        case 'ice':
          if (from == null) break;
          final link = from == _opponentPeer ? _main : _cams[from];
          await link?.addIce(msg);
          break;
      }
    } catch (e) {
      if (from != null && _cams.containsKey(from)) {
        // Fehler beim Kamera-Gerät: Spiel läuft trotzdem weiter.
        await _camLeft(from);
      } else {
        _fail('Verbindungsaufbau fehlgeschlagen: $e');
      }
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
        // Bei eigenen Modi stecken die kompletten Regeln in der Config;
        // der Zufall ist aus der Match-ID geseedet, beide spielen gleich.
        final GameConfig cfg;
        try {
          cfg = GameConfig.fromJson(
              Map<String, dynamic>.from(msg['config'] as Map));
        } on FormatException catch (e) {
          _fail('Der Spielmodus des Gegners lässt sich hier nicht '
              'spielen: ${e.message}');
          return;
        }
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
    if (usesCamDevice) {
      _pair?.send({'t': 'cam-cmd', 'cmd': 'video', 'on': camOn});
      notifyListeners();
      return;
    }
    for (final t in _local?.getVideoTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = camOn;
    }
    notifyListeners();
  }

  Future<void> switchCamera() async {
    if (usesCamDevice) {
      _pair?.send({'t': 'cam-cmd', 'cmd': 'switch'});
      return;
    }
    await _camSwitcher.toggle(_local, [if (_main != null) _main!.pc]);
    if (kIsWeb && _local != null) localRenderer.srcObject = _local;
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
    await _main?.close();
    for (final link in _cams.values) {
      await link.close();
    }
    _cams.clear();
    await _room?.close();
    final pair = _pair;
    if (pair != null) {
      // Kamera-Gerät verlässt den Raum und wartet auf das nächste Spiel.
      pair.send({'t': 'leave'});
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await pair.close();
    }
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
    remoteAudioRenderer.srcObject = null;
    await localRenderer.dispose();
    await remoteRenderer.dispose();
    await remoteAudioRenderer.dispose();
  }
}
