import 'dart:convert';

import 'package:null_core/null_core.dart';
import 'package:test/test.dart';

void main() {
  test('RFC 6238 Appendix B vectors for SHA1, SHA256 and SHA512', () {
    // Published RFC test keys, never live authenticator seeds.
    const times = [
      59,
      1111111109,
      1111111111,
      1234567890,
      2000000000,
      20000000000,
    ];
    const expected = {
      'SHA1': [
        '94287082',
        '07081804',
        '14050471',
        '89005924',
        '69279037',
        '65353130',
      ],
      'SHA256': [
        '46119246',
        '68084774',
        '67062674',
        '91819424',
        '90698825',
        '77737706',
      ],
      'SHA512': [
        '90693936',
        '25091201',
        '99943326',
        '93441116',
        '38618901',
        '47863826',
      ],
    };
    for (final algorithm in expected.keys) {
      final length = {'SHA1': 20, 'SHA256': 32, 'SHA512': 64}[algorithm]!;
      final key = List<int>.generate(
        length,
        (index) => '1234567890'.codeUnitAt(index % 10),
      );
      final config = TotpConfig(
        secret: TotpConfig.encodeBase32(key),
        algorithm: algorithm,
        digits: 8,
      );
      for (var index = 0; index < times.length; index++) {
        expect(config.codeAt(times[index]), expected[algorithm]![index]);
      }
    }
  });
  test('strict provisioning URI, boundaries and redacted exceptions', () {
    final config = TotpConfig.parse(
      'otpauth://totp/NULL%3Ademo?secret=GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ&issuer=NULL',
    );
    expect(config.codeAt(59), '287082');
    expect(config.remainingAt(60), 30);
    expect(config.remainingAt(59), 1);
    for (final value in [
      'otpauth://hotp/demo?secret=GEZDGNBVGY3TQOJQ',
      'otpauth://totp/demo?secret=ABC!',
      'otpauth://totp/demo?secret=GEZDGNBVGY3TQOJQ&secret=GEZDGNBVGY3TQOJQ',
      'otpauth://totp/demo?secret=GEZDGNBVGY3TQOJQ&algorithm=MD5',
      'otpauth://totp/demo?secret=GEZDGNBVGY3TQOJQ&period=0',
      'otpauth://totp/demo?secret=GEZDGNBVGY3TQOJQ&digits=12',
    ]) {
      expect(
        () => TotpConfig.parse(value),
        throwsA(isA<VaultToolsException>()),
      );
    }
    expect(() => config.codeAt(-1), throwsA(isA<VaultToolsException>()));
    expect(() => TotpConfig(secret: 'A'), throwsA(isA<VaultToolsException>()));
    expect(const VaultToolsException().toString(), isNot(contains('secret=')));
  });
  test('generator uses enabled classes, bounds and CSPRNG output', () async {
    final generator = await VaultPasswordGenerator.initialize();
    final values = <String>{};
    for (var i = 0; i < 40; i++) {
      final value = generator.generate(length: 24);
      values.add(value);
      expect(value.length, 24);
      for (final pattern in ['[a-z]', '[A-Z]', '[0-9]', '[!@#%+_=?:-]']) {
        expect(RegExp(pattern).hasMatch(value), isTrue);
      }
    }
    expect(values.length, 40);
    expect(
      RegExp(r'^\d{12}$').hasMatch(
        generator.generate(
          length: 12,
          lowercase: false,
          uppercase: false,
          symbols: false,
        ),
      ),
      isTrue,
    );
    expect(
      () => generator.generate(length: 5),
      throwsA(isA<VaultToolsException>()),
    );
    expect(
      () => generator.generate(
        lowercase: false,
        uppercase: false,
        digits: false,
        symbols: false,
      ),
      throwsA(isA<VaultToolsException>()),
    );
    expect(utf8.encode(generator.generate(length: 128)).length, 128);
  });
}
