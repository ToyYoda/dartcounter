import 'dart:math';

import 'package:flutter/foundation.dart';

import 'config.dart';

/// Rolle dieses Geräts in einer Kopplung.
enum PairRole {
  /// Hauptgerät: hier wird gespielt und eingegeben.
  main,

  /// Kamera-Gerät: filmt nur das Board für das Hauptgerät.
  camera,
}

/// Dauerhafte Kopplung von Hauptgerät und Kamera-Gerät.
///
/// Beide Geräte speichern dieselbe [pairId]. Darüber finden sie sich beim
/// Vermittlungsserver (Kanal /pair/<pairId>), ohne dass für jedes Spiel
/// neu gekoppelt werden muss.
class DevicePairing {
  final String pairId;
  final PairRole role;

  /// Anzeigename des anderen Geräts.
  final String partnerName;
  final DateTime pairedAt;

  const DevicePairing({
    required this.pairId,
    required this.role,
    required this.partnerName,
    required this.pairedAt,
  });

  Map<String, dynamic> toJson() => {
        'pairId': pairId,
        'role': role.name,
        'partnerName': partnerName,
        'pairedAt': pairedAt.toIso8601String(),
      };

  static DevicePairing? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['pairId'];
    if (id is! String || !isValidPairCode(id)) return null;
    return DevicePairing(
      pairId: id,
      role: json['role'] == 'camera' ? PairRole.camera : PairRole.main,
      partnerName: json['partnerName'] as String? ?? 'Gerät',
      pairedAt: DateTime.tryParse(json['pairedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  /// Adresse des Kopplungskanals für dieses Gerät.
  Uri channelUri() => Uri.parse(
      '$signalingUrl/pair/$pairId?role=${role == PairRole.camera ? 'cam' : 'main'}');
}

const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

/// Neuer Kopplungscode: 12 Zeichen (≈ 60 Bit), schwer zu erraten.
String newPairCode() {
  final r = Random.secure();
  return List.generate(12, (_) => _alphabet[r.nextInt(_alphabet.length)])
      .join();
}

/// Entfernt Leerzeichen/Bindestriche und macht Großbuchstaben.
String normalizePairCode(String input) =>
    input.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');

bool isValidPairCode(String code) => RegExp(r'^[A-Z0-9]{10,32}$').hasMatch(code);

/// Zur Anzeige in Vierergruppen: ABCD-EFGH-JKLM.
String formatPairCode(String code) {
  final parts = <String>[];
  for (var i = 0; i < code.length; i += 4) {
    parts.add(code.substring(i, min(i + 4, code.length)));
  }
  return parts.join('-');
}

/// Link für den QR-Code: öffnet die Web-App direkt im Kopplungsdialog.
String pairLink(String code) => '$webAppUrl?pair=$code';

/// Einfache Gerätebezeichnung für die Gegenseite.
String deviceLabel() {
  if (kIsWeb) return 'Browser';
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      return 'Android-Gerät';
    case TargetPlatform.iOS:
      return 'iPhone/iPad';
    case TargetPlatform.windows:
      return 'Windows-PC';
    case TargetPlatform.macOS:
      return 'Mac';
    case TargetPlatform.linux:
      return 'Linux-PC';
    case TargetPlatform.fuchsia:
      return 'Gerät';
  }
}

/// Zufällige Geräte-ID für einen Online-Raum (Protokoll 2).
String newPeerId() {
  final r = Random.secure();
  return List.generate(16, (_) => _alphabet[r.nextInt(_alphabet.length)])
      .join();
}
