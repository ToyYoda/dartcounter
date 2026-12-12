import 'package:dartcounter/online/camera_switch.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

MediaDeviceInfo cam(String id, String label) =>
    MediaDeviceInfo(deviceId: id, label: label, kind: 'videoinput');

void main() {
  group('nextCamera', () {
    final android = [
      cam('f', 'camera2 1, facing front'),
      cam('w', 'camera2 2, facing back'),
      cam('b', 'camera2 0, facing back'),
    ];
    final iphone = [
      cam('f', 'Frontkamera'),
      cam('u', 'Rückseitige Ultra-Weitwinkelkamera'),
      cam('b', 'Rückkamera'),
    ];

    test('wechselt auf Android zur Hauptkamera und zurück', () {
      expect(nextCamera(android, 'f')?.deviceId, 'b');
      expect(nextCamera(android, 'b')?.deviceId, 'f');
      expect(nextCamera(android, 'w')?.deviceId, 'f');
    });

    test('wechselt auf dem iPhone zur Hauptkamera und zurück', () {
      expect(nextCamera(iphone, 'f')?.deviceId, 'b');
      expect(nextCamera(iphone, 'b')?.deviceId, 'f');
    });

    test('unbekannte Namen: der Reihe nach', () {
      final cams = [cam('1', 'Cam A'), cam('2', 'Cam B'), cam('3', '')];
      expect(nextCamera(cams, '1')?.deviceId, '2');
      expect(nextCamera(cams, '2')?.deviceId, '3');
      expect(nextCamera(cams, '3')?.deviceId, '1');
    });

    test('keine andere Kamera', () {
      expect(nextCamera([], null), isNull);
      expect(nextCamera([cam('1', 'Webcam')], '1'), isNull);
    });

    test('aktuelle Kamera nicht in der Liste: erste nehmen', () {
      expect(nextCamera(android, null)?.deviceId, 'f');
    });
  });
}