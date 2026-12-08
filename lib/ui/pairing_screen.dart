import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../online/pairing.dart';
import '../online/signal_socket.dart';
import 'app_scope.dart';
import 'camera_mode_screen.dart';
import 'theme.dart';

/// Auf dem Hauptgerät: ein Kamera-Gerät koppeln.
///
/// Zeigt Code und QR-Code und wartet, bis sich das Kamera-Gerät meldet.
/// Die Kopplung wird auf beiden Geräten gespeichert und gilt für alle
/// folgenden Online-Spiele.
class PairMainScreen extends StatefulWidget {
  const PairMainScreen({super.key});

  @override
  State<PairMainScreen> createState() => _PairMainScreenState();
}

class _PairMainScreenState extends State<PairMainScreen> {
  final String _code = newPairCode();
  SignalSocket? _socket;
  bool _connected = false;
  String? _pairedWith;

  @override
  void initState() {
    super.initState();
    final pairing = DevicePairing(
      pairId: _code,
      role: PairRole.main,
      partnerName: '',
      pairedAt: DateTime.now(),
    );
    _socket = SignalSocket(
      uri: pairing.channelUri(),
      reconnect: true,
      onMessage: _onMessage,
      onConnection: (c) {
        if (mounted) setState(() => _connected = c);
      },
    );
    _socket!.connect();
  }

  void _onMessage(Map<String, dynamic> msg) {
    if (msg['t'] != 'pair-request' || !mounted) return;
    final name = (msg['name'] as String?)?.trim();
    final partner = name == null || name.isEmpty ? 'Kamera-Gerät' : name;
    final state = AppScope.read(context);
    if (_pairedWith == null) {
      state.setPairing(DevicePairing(
        pairId: _code,
        role: PairRole.main,
        partnerName: partner,
        pairedAt: DateTime.now(),
      ));
    }
    _socket?.send({'t': 'pair-ok', 'name': deviceLabel()});
    setState(() => _pairedWith = partner);
  }

  @override
  void dispose() {
    _socket?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Kamera-Gerät koppeln')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: _pairedWith != null
                ? [
                    const Icon(Icons.check_circle,
                        size: 64, color: BoardColors.gold),
                    const SizedBox(height: 16),
                    Text('Gekoppelt mit „$_pairedWith“',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleLarge),
                    const SizedBox(height: 12),
                    const Text(
                      'Ab jetzt reicht es, auf dem Kamera-Gerät den '
                      'Kamera-Modus zu öffnen. Bei jedem Online-Spiel sendet '
                      'es automatisch das Bild deines Boards. Eingegeben '
                      'wird hier.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Fertig'),
                    ),
                  ]
                : [
                    Text(
                      'Auf dem Gerät, das das Board filmen soll '
                      '(z. B. Handy am Board):',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '• QR-Code mit der Handykamera scannen – öffnet die '
                      'Web-Version direkt zum Koppeln, oder\n'
                      '• in der App: Online spielen → „Dieses Gerät als '
                      'Kamera nutzen“ und den Code eingeben.',
                    ),
                    const SizedBox(height: 20),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: QrImageView(
                          data: pairLink(_code),
                          size: 200,
                          backgroundColor: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SelectableText(
                      formatPairCode(_code),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium?.copyWith(
                          color: BoardColors.gold, letterSpacing: 4),
                    ),
                    Center(
                      child: TextButton.icon(
                        onPressed: () =>
                            Clipboard.setData(ClipboardData(text: _code)),
                        icon: const Icon(Icons.copy, size: 18),
                        label: const Text('Code kopieren'),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (_connected)
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        else
                          const Icon(Icons.cloud_off,
                              size: 18, color: BoardColors.creamDim),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(_connected
                              ? 'Warte auf das Kamera-Gerät …'
                              : 'Verbinde mit dem Server …'),
                        ),
                      ],
                    ),
                  ],
          ),
        ),
      ),
    );
  }
}

/// Auf dem Kamera-Gerät: Code des Hauptgeräts eingeben und koppeln.
class PairCameraScreen extends StatefulWidget {
  final String? initialCode;

  const PairCameraScreen({super.key, this.initialCode});

  @override
  State<PairCameraScreen> createState() => _PairCameraScreenState();
}

class _PairCameraScreenState extends State<PairCameraScreen> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialCode ?? '');
  SignalSocket? _socket;
  Timer? _timeout;
  bool _busy = false;
  String? _error;

  String get _code => normalizePairCode(_controller.text);

  @override
  void initState() {
    super.initState();
    if (widget.initialCode != null && isValidPairCode(_code)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _pair());
    }
  }

  Future<void> _pair() async {
    final code = _code;
    if (!isValidPairCode(code) || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    await _socket?.close();
    final pairing = DevicePairing(
      pairId: code,
      role: PairRole.camera,
      partnerName: '',
      pairedAt: DateTime.now(),
    );
    void request() =>
        _socket?.send({'t': 'pair-request', 'name': deviceLabel()});
    _socket = SignalSocket(
      uri: pairing.channelUri(),
      onMessage: (msg) {
        if (msg['t'] == 'peer-joined') request();
        if (msg['t'] == 'pair-ok') _done(code, msg['name'] as String?);
      },
    );
    if (!await _socket!.connect()) {
      _stop('Server nicht erreichbar. Bitte Internetverbindung prüfen.');
      return;
    }
    request();
    _timeout = Timer(const Duration(seconds: 20), () {
      _stop('Hauptgerät nicht gefunden. Ist dort „Kamera-Gerät koppeln“ '
          'geöffnet und der Code richtig?');
    });
  }

  void _stop(String error) {
    _timeout?.cancel();
    _socket?.close();
    _socket = null;
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  void _done(String code, String? name) {
    _timeout?.cancel();
    _socket?.close();
    _socket = null;
    if (!mounted) return;
    final pairing = DevicePairing(
      pairId: code,
      role: PairRole.camera,
      partnerName: name == null || name.trim().isEmpty ? 'Hauptgerät' : name,
      pairedAt: DateTime.now(),
    );
    AppScope.read(context).setPairing(pairing);
    Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => CameraModeScreen(pairing: pairing)));
  }

  @override
  void dispose() {
    _timeout?.cancel();
    _socket?.close();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Als Kamera koppeln')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                'Dieses Gerät filmt dann dauerhaft das Board für dein '
                'Hauptgerät. Gespielt und eingegeben wird auf dem Hauptgerät.',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              const Text(
                'Auf dem Hauptgerät: Online spielen → „Handy als Kamera '
                'koppeln“. Den dort angezeigten Code hier eingeben:',
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _controller,
                enabled: !_busy,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9-]')),
                  LengthLimitingTextInputFormatter(20),
                ],
                decoration: const InputDecoration(
                  labelText: 'Kopplungscode',
                  hintText: 'ABCD-EFGH-JKLM',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _pair(),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _busy || !isValidPairCode(_code) ? null : _pair,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.link),
                label: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(_busy ? 'Kopple …' : 'Koppeln'),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Card(
                  color: BoardColors.redDark,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(_error!),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
