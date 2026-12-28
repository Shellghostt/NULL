import 'dart:convert';
import 'dart:io';

import 'package:flutter_driver/flutter_driver.dart';
import 'package:integration_test/common.dart';

Future<void> main() async {
  driverLog = (_, _) {};
  FlutterDriver? driver;
  try {
    driver = await FlutterDriver.connect(logCommunicationToFile: false);
    final response = Response.fromJson(
      await driver.requestData(null, timeout: const Duration(minutes: 10)),
    );
    if (!response.allTestsPassed ||
        response.data?['hardeningCheckCompleted'] != true ||
        response.data?['metrics'] is! Map) {
      stderr.writeln('Hardening benchmark did not complete.');
      exitCode = 1;
      return;
    }
    final metrics = Map<String, dynamic>.from(response.data!['metrics'] as Map);
    // Aggregate timing/counts only; no record values or platform-channel logs.
    final output = Platform.environment['NULL_BENCHMARK_OUTPUT'];
    if (output == null) {
      throw StateError('A local metrics output path is required.');
    }
    await File(output)
        .writeAsString(const JsonEncoder.withIndent('  ').convert(metrics));
    stdout.writeln('Synthetic 1000-item benchmark completed.');
    if ((metrics['withinBudgetFraction'] as num) < .95) {
      stderr.writeln(
        'Steady-state total frame budget missed; inspect local metrics.',
      );
      exitCode = 1;
    }
  } catch (_) {
    stderr.writeln('Hardening benchmark runner failed.');
    exitCode = 1;
  } finally {
    await driver?.close();
  }
}
