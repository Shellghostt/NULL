import 'dart:io';

import 'package:test/test.dart';

import 'support/sync_scenario.dart';

void main() {
  final bootstrap = Platform.environment['NULL_SYNC_BOOTSTRAP'];
  test(
    'real HTTPS two-device sync, revocation, password change and new-device recovery',
    () async {
      await liveSyncScenario(Uri.parse(bootstrap!));
    },
    skip: bootstrap == null
        ? 'Requires an isolated free-tier fixture bootstrap.'
        : false,
    timeout: const Timeout(Duration(minutes: 10)),
  );
}
