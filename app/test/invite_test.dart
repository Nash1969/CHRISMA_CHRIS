import 'package:chrisma_chris/core/invite/invite_qr.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('invitation QR payload', () {
    test('contains only the app link with the code (no user data, no website)', () {
      final link = inviteLink('SNOW-4827');
      expect(link, 'com.chrismachris.game://app/join?invite=SNOW-4827');
      expect(link.contains('http'), isFalse);
    });

    test('a scanned app link or a bare code yields the normalised code', () {
      expect(extractInviteCode('com.chrismachris.game://app/join?invite=SNOW-4827'), 'SNOW-4827');
      expect(extractInviteCode('  snow-4827 '), 'SNOW-4827');
      expect(extractInviteCode(inviteLink('AB12-0001')), 'AB12-0001');
    });

    test('anything else is rejected before reaching the backend', () {
      for (final bad in [
        '',
        'SNOW4827',
        'SNOW-48270',
        'https://chrismachris.app/j/SNOW-4827', // websites are never accepted
        'com.chrismachris.game://auth-callback?code=abc', // auth links are not invitations
        'com.chrismachris.game://app/join?code=SNOW-4827', // wrong parameter
        'com.chrismachris.game://app/admin?invite=SNOW-4827', // wrong path
        'other.app://app/join?invite=SNOW-4827', // other apps
        'com.chrismachris.game://app/join?invite=DROP TABLE',
      ]) {
        expect(extractInviteCode(bad), isNull, reason: bad);
      }
    });
  });
}
