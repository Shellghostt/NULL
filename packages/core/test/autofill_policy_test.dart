import 'dart:convert';

import 'package:null_core/null_core.dart';
import 'package:test/test.dart';

void main() {
  const cert =
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  test('exact HTTPS hosts only; untrusted claims, suffixes and changed signatures fail closed', () {
    final association = AutofillAssociation(
      package: 'com.example.browser',
      certificate: cert,
      browser: true,
    );
    final item = VaultItem(
      id: 'VVVVVVVVVVVVVVVVVVVVVV',
      type: 'login',
      title: 'Synthetic login',
      fields: {
        'website': 'https://login.null.example/path',
        'username': 'synthetic',
        'password': 'synthetic',
      },
      autofill: AutofillPolicy(associations: [association]),
    );
    AutofillTarget target(
      String host, {
      String signature = cert,
      bool browser = true,
      bool verified = false,
    }) => AutofillTarget(
      package: 'com.example.browser',
      certificate: signature,
      browser: browser,
      host: host,
      websiteVerified: verified,
    );
    expect(AutofillMatcher.matches(item, target('login.null.example')), isTrue);
    for (final host in [
      'null.example',
      'login.null.example.evil.example',
      'evil.login.null.example',
    ]) {
      expect(AutofillMatcher.matches(item, target(host)), isFalse);
    }
    expect(
      AutofillMatcher.matches(
        item,
        target('login.null.example', signature: 'b' * 64),
      ),
      isFalse,
    );
    expect(
      AutofillMatcher.matches(
        item.copyWith(autofill: null),
        target('login.null.example'),
      ),
      isFalse,
    );
    for (final host in [
      'http://login.null.example',
      'https://user@login.null.example',
      'https://login.null.example:8443',
      '*.null.example',
      'login.null.example.',
    ]) {
      expect(
        () => normalizeAutofillHost(host),
        throwsA(isA<VaultDataException>()),
      );
    }
    expect(
      normalizeAutofillHost('https://LOGIN.NULL.EXAMPLE/path'),
      'login.null.example',
    );
  });
  test('native website claims require verified association; policy survives encrypted payload serialization', () {
    final item = VaultItem(
      id: 'VVVVVVVVVVVVVVVVVVVVVV',
      type: 'login',
      title: 'Synthetic app login',
      fields: {'website': 'https://null.example', 'password': 'synthetic'},
      autofill: AutofillPolicy(
        associations: [
          AutofillAssociation(
            package: 'com.example.app',
            certificate: cert,
            browser: false,
          ),
        ],
      ),
    );
    for (final verified in [true, false]) {
      expect(
        AutofillMatcher.matches(
          item,
          AutofillTarget(
            package: 'com.example.app',
            certificate: cert,
            browser: false,
            host: 'null.example',
            websiteVerified: verified,
          ),
        ),
        verified,
      );
    }
    final payload = item.encodePayload();
    try {
      final reopened = VaultItem.decodePayload(item.id, item.type, payload);
      expect(
        jsonEncode(reopened.autofill!.toJson()),
        jsonEncode(item.autofill!.toJson()),
      );
    } finally {
      payload.fillRange(0, payload.length, 0);
    }
  });
}
