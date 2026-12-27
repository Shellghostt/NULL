import 'native_check.dart';

Future<void> main() => runNativeCheck(
  'syncCheckCompleted',
  'Native HTTPS sync check',
  timeout: const Duration(minutes: 10),
);
