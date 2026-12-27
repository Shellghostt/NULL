import 'native_check.dart';

Future<void> main() => runNativeCheck(
  'androidIntegrationCheckCompleted',
  'Android biometric key check',
  timeout: const Duration(minutes: 10),
);
