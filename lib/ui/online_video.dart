import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../online/online_session.dart';
import 'theme.dart';

/// Videobereich im Online-Spiel: Gegner groß, eigene Kamera klein.
class OnlineVideoPanel extends StatelessWidget {
  final OnlineSession session;

  const OnlineVideoPanel({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        return AspectRatio(
          aspectRatio: 16 / 9,
          child: Container(
            margin: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: BoardColors.line),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                Positioned.fill(
                  child: session.hasRemoteVideo
                      ? RTCVideoView(
                          session.remoteRenderer,
                          objectFit:
                              RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
                        )
                      : Center(
                          child: Text(
                            session.error ??
                                'Warte auf das Video von '
                                    '${session.remoteName ?? 'deinem Gegner'} …',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: BoardColors.creamDim),
                          ),
                        ),
                ),
                if (session.hasLocalVideo || session.usesCamDevice)
                  Positioned(
                    right: 8,
                    bottom: 8,
                    width: 112,
                    height: 63,
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: BoardColors.gold),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: session.camOn && session.hasLocalVideo
                          ? RTCVideoView(
                              session.localRenderer,
                              mirror: false,
                              objectFit: RTCVideoViewObjectFit
                                  .RTCVideoViewObjectFitCover,
                            )
                          : ColoredBox(
                              color: BoardColors.surface,
                              child: Center(
                                child: Tooltip(
                                  message: session.camStatus ?? 'Kamera aus',
                                  child: const Icon(Icons.videocam_off,
                                      color: BoardColors.creamDim),
                                ),
                              ),
                            ),
                    ),
                  ),
                Positioned(
                  left: 8,
                  bottom: 8,
                  child: Row(
                    children: [
                      _RoundButton(
                        icon: session.micOn ? Icons.mic : Icons.mic_off,
                        label: session.micOn
                            ? 'Mikrofon ausschalten'
                            : 'Mikrofon einschalten',
                        onTap: session.toggleMic,
                      ),
                      const SizedBox(width: 6),
                      _RoundButton(
                        icon: session.camOn
                            ? Icons.videocam
                            : Icons.videocam_off,
                        label: session.camOn
                            ? 'Kamera ausschalten'
                            : 'Kamera einschalten',
                        onTap: session.toggleCam,
                      ),
                      const SizedBox(width: 6),
                      _RoundButton(
                        icon: Icons.cameraswitch,
                        label: 'Kamera wechseln',
                        onTap: session.switchCamera,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _RoundButton(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Material(
        color: Colors.black54,
        shape: const CircleBorder(),
        child: IconButton(
          onPressed: onTap,
          iconSize: 24,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: Icon(icon, color: BoardColors.cream),
          tooltip: null,
        ),
      ),
    );
  }
}
