import 'package:flutter_test/flutter_test.dart';
import 'package:null_vault/src/secure_clipboard.dart';

import 'vault_controller_test.dart' show ManualTimer;

void main() {
  test('failed replacement clears the previously owned value', () async {
    String? current;
    final clipboard = SecureClipboard(
      write: (value) async {
        if (value == 'synthetic-failed-copy') throw StateError('unavailable');
        current = value;
      },
      read: () async => current,
      timerFactory: (_, callback) => ManualTimer(callback),
    );
    expect(await clipboard.copy('synthetic-first-copy'), isTrue);
    expect(await clipboard.copy('synthetic-failed-copy'), isFalse);
    expect(current, '');
    clipboard.dispose();
  });
  test(
    'clears only the value it copied and preserves a later clipboard change',
    () async {
      String? current;
      late ManualTimer timer;
      late Duration delay;
      final clipboard = SecureClipboard(
        write: (value) async => current = value,
        read: () async => current,
        timerFactory: (duration, callback) {
          delay = duration;
          return timer = ManualTimer(callback);
        },
      );
      expect(await clipboard.copy('synthetic-copy'), isTrue);
      expect(delay, const Duration(seconds: 30));
      current = 'synthetic-other-app-copy';
      timer.fire();
      await Future<void>.delayed(Duration.zero);
      expect(current, 'synthetic-other-app-copy');
      await clipboard.copy('synthetic-own-copy');
      await clipboard.clearOwned();
      expect(current, '');
      clipboard.dispose();
    },
  );
}
