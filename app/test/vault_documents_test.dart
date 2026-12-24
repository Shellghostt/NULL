import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:null_vault/src/vault_documents.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Android read-only channel replies become owned mutable import buffers',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(VaultDocuments.channel, (
        MethodCall call,
      ) async {
        expect(call.method, 'readDocument');
        expect((call.arguments as Map)['uri'], 'content://synthetic/test.csv');
        return Uint8List.fromList([1, 2, 3]).asUnmodifiableView();
      });
      final documents = VaultDocuments(android: true);
      try {
        final data = await documents.read(
          const VaultDocument('content://synthetic/test.csv', 'csv'),
        );
        expect(data, [1, 2, 3]);
        data.fillRange(0, data.length, 0);
        expect(data, [0, 0, 0]);
      } finally {
        documents.dispose();
        messenger.setMockMethodCallHandler(VaultDocuments.channel, null);
      }
    },
  );
  test('document reads leave the synthetic source unchanged without cache copies', () async {
    final directory = await Directory.systemTemp.createTemp(
      'null-document-read-',
    );
    final source = File('${directory.path}/source.csv');
    const original =
        'name,url,username,password\nSynthetic,https://null.example,demo,synthetic-password\n';
    await source.writeAsString(original);
    final documents = VaultDocuments();
    try {
      final data = await documents.read(VaultDocument(source.path, 'csv'));
      expect(utf8.decode(data), original);
      data.fillRange(0, data.length, 0);
      expect(await source.readAsString(), original);
      expect((await directory.list().toList()).length, 1);
    } finally {
      documents.dispose();
      await directory.delete(recursive: true);
    }
  });
  test(
    'interrupted export preserves an existing destination and removes staging',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'null-document-abort-',
      );
      final destination = File('${directory.path}/existing.nullbackup');
      final previous = Uint8List.fromList([1, 2, 3, 4]);
      await destination.writeAsBytes(previous);
      try {
        await expectLater(
          VaultDocuments.writeEncryptedFile(
            destination.path,
            Uint8List.fromList([5, 6, 7]),
            stageWriter: (file, data) async {
              await file.writeAsBytes(data.sublist(0, 1), flush: true);
              throw StateError('synthetic interrupted ciphertext write');
            },
          ),
          throwsStateError,
        );
        expect(await destination.readAsBytes(), previous);
        expect((await directory.list().toList()).length, 1);
        await VaultDocuments.writeEncryptedFile(
          destination.path,
          Uint8List.fromList([5, 6, 7]),
        );
        expect(await destination.readAsBytes(), [5, 6, 7]);
        expect((await directory.list().toList()).length, 1);
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );
}
