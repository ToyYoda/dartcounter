import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../online/camera_session.dart';
import '../online/pairing.dart';
import 'theme.dart';

/// Kamera-Modus: Vorschau des Boards und Status. Bleibt offen, solange das
/// Gerät als Kamera dient; der Bildschirm geht dabei nicht aus.
class CameraModeScreen extends StatefulWidget {
  final DevicePairing pairing;

  const CameraModeScreen({super.key, required this.pairing});

  @override
  State<CameraModeScreen> createState() => _CameraModeScreenState();
}

class _CameraModeScreenState extends State<CameraModeScreen> {
  late final CameraSession _session = CameraSession(widget.pairing);

  /// Vorschau abdunkeln (spart Akku, Video läuft weiter).
  bool _dimmed = false;

  @override
  void initState() {
    super.initState();
    _session.start();
    WakelockPlus.enable().catchError((_) {});
  }

  @override
  void dispose() {
    WakelockPlus.disable().catchError((_) {});
    final session = _session;
    Future.microtask(session.close);
    super.dispose();
  }

  Future<void> _switchCamera() async {
    final ok = await _session.switchCamera();
    if (ok || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Kamera konnte nicht gewechselt werden.')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('Kamera für ${widget.pairing.partnerName}'),
      ),
      body: SafeArea(
        top: false,
        child: ListenableBuilder(
        listenable: _session,
        builder: (context, _) {
          final live = _session.viewers > 0;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Container(
                  color: Colors.black,
                  child: _dimmed
                      ? const Center(
                          child: Icon(Icons.videocam,
                              size: 48, color: BoardColors.metalDark),
                        )
                      : RTCVideoView(
                          _session.preview,
                          objectFit: RTCVideoViewObjectFit
                              .RTCVideoViewObjectFitContain,
                        ),
                ),
              ),
              Container(
                color: live ? BoardColors.greenDark : BoardColors.surface,
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(
                      _session.error != null
                          ? Icons.error_outline
                          : live
                              ? Icons.fiber_manual_record
                              : Icons.hourglass_empty,
                      color: live ? Colors.redAccent : BoardColors.gold,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(_session.statusText,
                          style: theme.textTheme.bodyMedium),
                    ),
                  ],
                ),
              ),
              // Große, gut antippbare Bedienknöpfe (das Handy steht oft
              // auf einem Stativ, die Icons in der Titelleiste waren zu
              // klein).
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(64),
                          iconSize: 28,
                        ),
                        onPressed: _session.switching
                            ? null
                            : _switchCamera,
                        icon: _session.switching
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: BoardColors.black),
                              )
                            : const Icon(Icons.cameraswitch),
                        label: const Text('Kamera wechseln',
                            maxLines: 1, softWrap: false),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Nebenfunktion: quadratischer Knopf nur mit Symbol.
                    SizedBox(
                      width: 64,
                      height: 64,
                      child: Tooltip(
                        message: _dimmed
                            ? 'Vorschau zeigen'
                            : 'Vorschau abdunkeln',
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(64, 64),
                          ),
                          onPressed: () =>
                              setState(() => _dimmed = !_dimmed),
                          child: Icon(
                              _dimmed
                                  ? Icons.visibility
                                  : Icons.visibility_off,
                              size: 28),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Text(
                  'Richte die Kamera so aus, dass das ganze Board zu sehen '
                  'ist. Lass diesen Bildschirm offen – nach jedem Spiel '
                  'wartet die Kamera automatisch auf das nächste.',
                  style: theme.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          );
        },
        ),
      ),
    );
  }
}
