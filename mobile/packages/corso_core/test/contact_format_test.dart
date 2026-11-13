import 'package:corso_core/corso_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('IvorianPhone', () {
    test('keeps at most 10 digits', () {
      expect(IvorianPhone.digitsOf('07 08-12.34 56 99'), '0708123456');
    });

    test('accepts Moov, MTN and Orange mobiles only', () {
      expect(IvorianPhone.isValidMobile('0708123456'), isTrue);
      expect(IvorianPhone.isValidMobile('0508123456'), isTrue);
      expect(IvorianPhone.isValidMobile('0108123456'), isTrue);
      expect(IvorianPhone.isValidMobile('2721000000'), isFalse);
      expect(IvorianPhone.isValidMobile('070812345'), isFalse);
    });

    test('formats by pairs', () {
      expect(IvorianPhone.format('0708123456'), '07 08 12 34 56');
      expect(IvorianPhone.format('07081'), '07 08 1');
      expect(IvorianPhone.international('0708123456'), '+225 07 08 12 34 56');
    });
  });

  test('isValidEmail', () {
    expect(isValidEmail('awa@exemple.ci'), isTrue);
    expect(isValidEmail(' awa@exemple.ci '), isTrue);
    expect(isValidEmail('awa@exemple'), isFalse);
    expect(isValidEmail('awa exemple.ci'), isFalse);
  });

  test('FakeAuthService: wrong code, then new account, then known', () async {
    final auth = FakeAuthService(latency: Duration.zero);
    Future<LoginResult> verify(String code) => auth.verifyCode(
      channel: LoginChannel.sms,
      destination: '0708123456',
      code: code,
    );

    await expectLater(
      verify('000000'),
      throwsA(
        isA<InvalidCodeException>().having((e) => e.attemptsLeft, 'left', 4),
      ),
    );
    expect((await verify('123456')).isNewUser, isTrue);
    expect(auth.isLoggedIn, isTrue);
    expect((await verify('123456')).isNewUser, isFalse);
  });
}
