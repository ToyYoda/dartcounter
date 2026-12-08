import 'package:flutter_webrtc/flutter_webrtc.dart';

/// Eine WebRTC-Verbindung zu einem anderen Gerät im Raum.
///
/// Sammelt ICE-Kandidaten, die vor der Gegenbeschreibung eintreffen.
class RtcLink {
  final String peer;
  final RTCPeerConnection pc;
  final List<RTCIceCandidate> _pendingIce = [];
  bool _remoteSet = false;

  RtcLink(this.peer, this.pc);

  Future<void> setRemote(Map<String, dynamic> msg) async {
    await pc.setRemoteDescription(
        RTCSessionDescription(msg['sdp'] as String?, msg['type'] as String?));
    _remoteSet = true;
    for (final c in _pendingIce) {
      await pc.addCandidate(c);
    }
    _pendingIce.clear();
  }

  Future<void> addIce(Map<String, dynamic> msg) async {
    final c = RTCIceCandidate(msg['candidate'] as String?,
        msg['sdpMid'] as String?, msg['sdpMLineIndex'] as int?);
    if (_remoteSet) {
      await pc.addCandidate(c);
    } else {
      _pendingIce.add(c);
    }
  }

  /// ICE-Kandidaten dieses Geräts an [send] weitergeben.
  void forwardIce(void Function(Map<String, dynamic>) send) {
    pc.onIceCandidate = (c) {
      if (c.candidate == null) return;
      send({
        't': 'ice',
        'to': peer,
        'candidate': c.candidate,
        'sdpMid': c.sdpMid,
        'sdpMLineIndex': c.sdpMLineIndex,
      });
    };
  }

  Future<void> close() async {
    try {
      await pc.close();
    } catch (_) {}
  }
}
