import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

/// WebSocket zum Vermittlungsserver mit JSON-Nachrichten.
///
/// Hält die Verbindung mit "ping" offen und verbindet sich auf Wunsch
/// nach einer Unterbrechung selbst wieder (für den Kopplungskanal, der
/// beim Kamera-Gerät stundenlang offen bleibt).
class SignalSocket {
  final Uri uri;
  final bool reconnect;
  final void Function(Map<String, dynamic> msg) onMessage;

  /// Verbindung hergestellt (true) oder verloren (false).
  final void Function(bool connected)? onConnection;

  SignalSocket({
    required this.uri,
    required this.onMessage,
    this.onConnection,
    this.reconnect = false,
  });

  WebSocketChannel? _ws;
  StreamSubscription<dynamic>? _sub;
  Timer? _ping;
  Timer? _retry;
  bool _closed = false;
  int _attempt = 0;
  bool connected = false;

  /// Verbindet; true, wenn die erste Verbindung geklappt hat. Bei
  /// [reconnect] wird es im Fehlerfall im Hintergrund weiter versucht.
  Future<bool> connect() async {
    if (_closed) return false;
    try {
      final ws = WebSocketChannel.connect(uri);
      await ws.ready.timeout(const Duration(seconds: 10));
      if (_closed) {
        await ws.sink.close();
        return false;
      }
      _ws = ws;
      _attempt = 0;
      connected = true;
      _sub = ws.stream.listen(
        _onData,
        onDone: _onDown,
        onError: (_) => _onDown(),
        cancelOnError: true,
      );
      _ping?.cancel();
      _ping = Timer.periodic(const Duration(seconds: 25), (_) {
        try {
          _ws?.sink.add('ping');
        } catch (_) {}
      });
      onConnection?.call(true);
      return true;
    } catch (_) {
      _scheduleRetry();
      return false;
    }
  }

  void _onData(dynamic data) {
    if (data is! String || data == 'pong') return;
    try {
      final msg = jsonDecode(data);
      if (msg is Map) onMessage(Map<String, dynamic>.from(msg));
    } catch (_) {}
  }

  void _onDown() {
    if (!connected && _ws == null) return;
    connected = false;
    _ping?.cancel();
    _sub?.cancel();
    _sub = null;
    _ws = null;
    if (_closed) return;
    onConnection?.call(false);
    _scheduleRetry();
  }

  void _scheduleRetry() {
    if (!reconnect || _closed) return;
    _retry?.cancel();
    // 1, 2, 4, 8 … höchstens 30 Sekunden.
    final seconds = (1 << _attempt.clamp(0, 5)).clamp(1, 30);
    _attempt++;
    _retry = Timer(Duration(seconds: seconds), connect);
  }

  void send(Map<String, dynamic> msg) {
    try {
      _ws?.sink.add(jsonEncode(msg));
    } catch (_) {}
  }

  Future<void> close() async {
    _closed = true;
    connected = false;
    _ping?.cancel();
    _retry?.cancel();
    await _sub?.cancel();
    try {
      await _ws?.sink.close();
    } catch (_) {}
    _ws = null;
  }
}
