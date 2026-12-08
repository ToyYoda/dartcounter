import 'package:dartcounter/online/pairing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Kopplungscode ist gültig und lässt sich formatieren', () {
    final code = newPairCode();
    expect(code.length, 12);
    expect(isValidPairCode(code), isTrue);
    final shown = formatPairCode(code);
    expect(shown.split('-').length, 3);
    expect(normalizePairCode(shown.toLowerCase()), code);
  });

  test('Ungültige Codes werden abgelehnt', () {
    expect(isValidPairCode('ABC'), isFalse);
    expect(isValidPairCode('abcdefghjklm'), isFalse);
    expect(DevicePairing.fromJson({'pairId': 'x'}), isNull);
    expect(DevicePairing.fromJson(null), isNull);
  });

  test('Kopplung wird gespeichert und wieder gelesen', () {
    final p = DevicePairing(
      pairId: 'ABCDEFGHJKLM',
      role: PairRole.camera,
      partnerName: 'Windows-PC',
      pairedAt: DateTime(2026, 12, 8),
    );
    final back = DevicePairing.fromJson(p.toJson())!;
    expect(back.pairId, p.pairId);
    expect(back.role, PairRole.camera);
    expect(back.partnerName, 'Windows-PC');
    expect(back.channelUri().toString(), endsWith('/pair/ABCDEFGHJKLM?role=cam'));
    expect(pairLink('ABCDEFGHJKLM'), contains('?pair=ABCDEFGHJKLM'));
  });
}
