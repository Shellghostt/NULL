import 'dart:io';

import 'package:null_core/null_core.dart';
import 'package:test/test.dart';

void main() {
  test('loads native sodium and reopens a persisted SQLite marker', () async {
    final directory = await Directory.systemTemp.createTemp('null-foundation-');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/foundation.sqlite');

    final first = await checkFoundation(file);
    expect(first.sodiumVersion, isNotEmpty);
    expect(first.storageReady, isTrue);
    expect(await file.exists(), isTrue);

    final second = await checkFoundation(file);
    expect(second.storageReady, isTrue);
    expect(second.sodiumVersion, first.sodiumVersion);
  });
}
