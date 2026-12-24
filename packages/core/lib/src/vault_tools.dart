import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:sodium/sodium_sumo.dart';

final class VaultToolsException implements Exception {
  const VaultToolsException();
  @override
  String toString() => 'Vault tool could not process these settings.';
}

Never _invalid() => throw const VaultToolsException();

/// RFC 4226/6238 interoperability, using the maintained HMAC implementation.
final class TotpConfig {
  factory TotpConfig({
    required String secret,
    String algorithm = 'SHA1',
    int digits = 6,
    int period = 30,
  }) {
    Uint8List? key;
    try {
      key = _decodeBase32(secret);
      if (!const {'SHA1', 'SHA256', 'SHA512'}.contains(algorithm) ||
          !const {6, 8}.contains(digits) ||
          period < 5 ||
          period > 120 ||
          key.length < 10 ||
          key.length > 128)
        _invalid();
      return TotpConfig._(encodeBase32(key), algorithm, digits, period);
    } catch (_) {
      return _invalid();
    } finally {
      key?.fillRange(0, key.length, 0);
    }
  }
  const TotpConfig._(this.secret, this.algorithm, this.digits, this.period);
  final String secret;
  final String algorithm;
  final int digits;
  final int period;

  factory TotpConfig.parse(String input) {
    try {
      if (input.length > 2048) _invalid();
      if (!input.trim().startsWith('otpauth:'))
        return TotpConfig(secret: input);
      final uri = Uri.parse(input.trim());
      if (uri.scheme != 'otpauth' ||
          uri.host != 'totp' ||
          uri.path.length < 2 ||
          uri.hasPort ||
          uri.userInfo.isNotEmpty ||
          uri.fragment.isNotEmpty)
        _invalid();
      const allowed = {'secret', 'issuer', 'algorithm', 'digits', 'period'};
      if (uri.queryParametersAll.entries.any(
        (entry) => !allowed.contains(entry.key) || entry.value.length != 1,
      ))
        _invalid();
      final q = uri.queryParameters;
      if (!q.containsKey('secret')) _invalid();
      final label = Uri.decodeComponent(uri.path.substring(1));
      final issuer = q['issuer'];
      if (issuer != null &&
          label.contains(':') &&
          label.split(':').first != issuer)
        _invalid();
      return TotpConfig(
        secret: q['secret']!,
        algorithm: q['algorithm'] ?? 'SHA1',
        digits: int.parse(q['digits'] ?? '6'),
        period: int.parse(q['period'] ?? '30'),
      );
    } catch (_) {
      return _invalid();
    }
  }

  String codeAt(int unixSeconds) {
    if (unixSeconds < 0 || unixSeconds > 9007199254740991) _invalid();
    final key = _decodeBase32(secret);
    final message = ByteData(8)
      ..setUint64(0, unixSeconds ~/ period, Endian.big);
    final hash = switch (algorithm) {
      'SHA256' => crypto.sha256,
      'SHA512' => crypto.sha512,
      _ => crypto.sha1,
    };
    final digest = crypto.Hmac(
      hash,
      key,
    ).convert(message.buffer.asUint8List()).bytes;
    try {
      final offset = digest.last & 15;
      final number =
          ((digest[offset] & 127) << 24) |
          (digest[offset + 1] << 16) |
          (digest[offset + 2] << 8) |
          digest[offset + 3];
      return (number % (digits == 8 ? 100000000 : 1000000)).toString().padLeft(
        digits,
        '0',
      );
    } finally {
      key.fillRange(0, key.length, 0);
    }
  }

  int remainingAt(int unixSeconds) {
    if (unixSeconds < 0) _invalid();
    return period - unixSeconds % period;
  }

  static const _alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  static String encodeBase32(List<int> data) {
    var value = 0;
    var bits = 0;
    final output = StringBuffer();
    for (final byte in data) {
      if (byte < 0 || byte > 255) _invalid();
      value = (value << 8) | byte;
      bits += 8;
      while (bits >= 5) {
        bits -= 5;
        output.write(_alphabet[(value >> bits) & 31]);
      }
      value &= (1 << bits) - 1;
    }
    if (bits > 0) output.write(_alphabet[(value << (5 - bits)) & 31]);
    return output.toString();
  }

  static Uint8List _decodeBase32(String input) {
    final text = input.replaceAll(RegExp(r'\s'), '').toUpperCase();
    if (text.isEmpty ||
        text.length > 256 ||
        !RegExp(r'^[A-Z2-7]+=*$').hasMatch(text))
      _invalid();
    final unpadded = text.replaceAll('=', '');
    if (text.contains('=') &&
        (text.length % 8 != 0 ||
            text.length - unpadded.length != (8 - unpadded.length % 8) % 8))
      _invalid();
    final output = <int>[];
    var value = 0;
    var bits = 0;
    for (final character in unpadded.codeUnits) {
      value = (value << 5) | _alphabet.indexOf(String.fromCharCode(character));
      bits += 5;
      if (bits >= 8) {
        bits -= 8;
        output.add((value >> bits) & 255);
      }
      value &= (1 << bits) - 1;
    }
    if (value != 0 || encodeBase32(output) != unpadded) _invalid();
    return Uint8List.fromList(output);
  }
}

final class VaultPasswordGenerator {
  VaultPasswordGenerator._(this._sodium);
  final SodiumSumo _sodium;
  static Future<VaultPasswordGenerator> initialize() async =>
      VaultPasswordGenerator._(await SodiumSumoInit.init());
  String generate({
    int length = 24,
    bool lowercase = true,
    bool uppercase = true,
    bool digits = true,
    bool symbols = true,
  }) {
    final classes = [
      if (lowercase) 'abcdefghijklmnopqrstuvwxyz',
      if (uppercase) 'ABCDEFGHIJKLMNOPQRSTUVWXYZ',
      if (digits) '0123456789',
      if (symbols) '!@#%+_=?:-',
    ];
    if (length < 12 || length > 128 || classes.isEmpty) _invalid();
    final alphabet = classes.join();
    while (true) {
      final candidate = String.fromCharCodes(
        List.generate(
          length,
          (_) =>
              alphabet.codeUnitAt(_sodium.randombytes.uniform(alphabet.length)),
        ),
      );
      if (classes.every(
        (group) =>
            candidate.codeUnits.any((byte) => group.codeUnits.contains(byte)),
      ))
        return candidate;
    }
  }
}
