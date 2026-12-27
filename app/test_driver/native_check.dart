import 'dart:io';

import 'package:flutter_driver/flutter_driver.dart';
import 'package:integration_test/common.dart';

Future<void> runNativeCheck(
  String completionField,
  String label, {
  Duration timeout = const Duration(minutes: 3),
}) async {
  driverLog = (_, _) {};
  FlutterDriver? driver;
  try {
    driver = await FlutterDriver.connect(logCommunicationToFile: false);
    final response = Response.fromJson(
      await driver.requestData(null, timeout: timeout),
    );
    if (!response.allTestsPassed || response.data?[completionField] != true) {
      stderr.writeln('$label failed or did not execute.');
      exitCode = 1;
      return;
    }
    stdout.writeln('$label: 1 passed.');
    for (final name in ['createMilliseconds', 'unlockMilliseconds']) {
      final value = response.data?[name];
      if (value is int) stdout.writeln('$name: $value');
    }
  } catch (error) {
    stderr.writeln('$label runner failed (${error.runtimeType}).');
    exitCode = 1;
  } finally {
    await driver?.close();
  }
}
