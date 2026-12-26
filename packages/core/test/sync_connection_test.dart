import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:null_core/null_core.dart';
import 'package:test/test.dart';

import 'sync_transport_test.dart' show Wire, reply;

class JoinWire extends Wire {
  @override
  Future<SyncWireResponse> send(
    String method,
    Uri uri,
    Map<String, String> headers,
    Uint8List? body,
  ) async {
    if (uri.path == '/v1/sessions') {
      final device = (jsonDecode(utf8.decode(body!)) as Map)['device_id'];
      replies[0] = reply(201, {
        'version': 1,
        'generation': 'GGGGGGGGGGGGGGGGGGGGGG',
        'credential_generation': 1,
        'device_id': device,
        'token': base64UrlEncode(List.filled(32, 39)).replaceAll('=', ''),
        'expires_at':
            DateTime.now()
                .add(const Duration(days: 1))
                .millisecondsSinceEpoch ~/
            1000,
      });
    }
    return super.send(method, uri, headers, body);
  }
}

void main() {
  test(
    'a server header for a different vault key cannot replace the local header',
    () async {
      final dir = await Directory.systemTemp.createTemp('null-key-mismatch-');
      final store = await LocalVault.open(File('${dir.path}/vault.sqlite'));
      final crypto = await VaultCrypto.initialize(),
          password = Uint8List.fromList(
            utf8.encode('NULL synthetic sync password'),
          );
      final original = await crypto.createVault(
            'VVVVVVVVVVVVVVVVVVVVVV',
            password,
          ),
          unrelated = await crypto.createVault(
            'VVVVVVVVVVVVVVVVVVVVVV',
            password,
          );
      final wire = Wire()
        ..replies.add(
          reply(200, {
            'version': 1,
            'generation': 'GGGGGGGGGGGGGGGGGGGGGG',
            'credential_generation': 1,
            'header_revision': 1,
            'header': jsonDecode(unrelated.header.encode()),
            'transport': {
              'mode': 'free-chunks-v1',
              'direct_ciphertext_bytes': 12288,
              'chunk_characters': 16384,
              'maximum_ciphertext_bytes': 1048592,
              'page_bytes': 32768,
            },
          }),
        );
      final client = SyncClient(
        Uri.parse('https://sync.null.example'),
        wire: wire,
        wait: (_) async {},
      );
      try {
        await store.initialize(original.header);
        final local = await store.unlock(password);
        await expectLater(
          SyncConnection.connect(
            local,
            client,
            password,
            deviceName: 'Synthetic device',
          ),
          throwsA(isA<VaultSyncException>()),
        );
        expect(wire.calls.length, 1);
        expect(local.header.encode() == original.header.encode(), isTrue);
        expect(local.hasSyncKey(unrelated.unlocked), isFalse);
      } finally {
        client.close();
        password.fillRange(0, password.length, 0);
        await store.close();
        for (final created in [original, unrelated]) {
          created.unlocked.dispose();
          created.recoveryKey.dispose();
        }
        await dir.delete(recursive: true);
      }
    },
  );
  test('uncertain credential update survives restart and retries without replacing pending edits', () async {
    final dir = await Directory.systemTemp.createTemp('null-credential-retry-');
    var store = await LocalVault.open(File('${dir.path}/vault.sqlite'));
    final password = Uint8List.fromList(
          utf8.encode('NULL synthetic original master'),
        ),
        next = Uint8List.fromList(utf8.encode('NULL synthetic updated master'));
    final created = await (await VaultCrypto.initialize()).createVault(
      'VVVVVVVVVVVVVVVVVVVVVV',
      password,
    );
    try {
      await store.initialize(created.header);
      var local = await store.unlock(password);
      await local.configureSync(Uri.parse('https://sync.null.example'));
      await local.observeSyncServer('GGGGGGGGGGGGGGGGGGGGGG', 1, 1);
      final failed = SyncClient(
        Uri.parse('https://sync.null.example'),
        wire: Wire()..replies.add(reply(503, {})),
      );
      await expectLater(
        SyncConnection.changeCredentials(
          local,
          failed,
          next,
          oldPassword: password,
        ),
        throwsA(isA<VaultSyncException>()),
      );
      failed.close();
      final before = await local.syncCredentialIntent();
      expect(before, isNotNull);
      expect(local.header.encode() == created.header.encode(), isTrue);
      await local.put(
        VaultItem(
          id: local.newRecordId(),
          type: 'note',
          title: 'Synthetic pending edit',
        ),
      );
      await store.close();
      store = await LocalVault.open(File('${dir.path}/vault.sqlite'));
      local = await store.unlock(password);
      expect(
        (await local.syncCredentialIntent())!['operation_id'] ==
            before!['operation_id'],
        isTrue,
      );
      final retry = SyncClient(
        Uri.parse('https://sync.null.example'),
        wire: Wire()
          ..replies.add(
            reply(200, {
              'version': 1,
              'status': 'accepted',
              'applied_generation': 2,
              'header_revision': 2,
            }),
          ),
      );
      await SyncConnection.changeCredentials(
        local,
        retry,
        next,
        oldPassword: password,
      );
      retry.close();
      expect(await local.syncCredentialIntent(), isNull);
      expect((await store.pendingChanges()).length, 1);
      store.lock();
      local = await store.unlock(next);
      expect(local.items.length, 1);
    } finally {
      password.fillRange(0, password.length, 0);
      next.fillRange(0, next.length, 0);
      await store.close();
      created.unlocked.dispose();
      created.recoveryKey.dispose();
      await dir.delete(recursive: true);
    }
  });
  test('remote join authenticates before initialization and never persists a session token', () async {
    final dir = await Directory.systemTemp.createTemp('null-join-'),
        store = await LocalVault.open(File('${dir.path}/vault.sqlite'));
    final password = Uint8List.fromList(
      utf8.encode('NULL synthetic sync password'),
    );
    final created = await (await VaultCrypto.initialize()).createVault(
      'VVVVVVVVVVVVVVVVVVVVVV',
      password,
    );
    final wire = JoinWire()
      ..replies.addAll([
        reply(200, {
          'version': 1,
          'generation': 'GGGGGGGGGGGGGGGGGGGGGG',
          'credential_generation': 1,
          'header_revision': 1,
          'header': jsonDecode(created.header.encode()),
          'transport': {
            'mode': 'free-chunks-v1',
            'direct_ciphertext_bytes': 12288,
            'chunk_characters': 16384,
            'maximum_ciphertext_bytes': 1048592,
            'page_bytes': 32768,
          },
        }),
        reply(201, {
          'version': 1,
          'generation': 'GGGGGGGGGGGGGGGGGGGGGG',
          'credential_generation': 1,
          'device_id': 'unused',
          'token': base64UrlEncode(List.filled(32, 39)).replaceAll('=', ''),
          'expires_at':
              DateTime.now()
                  .add(const Duration(days: 1))
                  .millisecondsSinceEpoch ~/
              1000,
        }),
      ]);
    try {
      final joined = await SyncConnection.join(
        store,
        SyncClient(
          Uri.parse('https://sync.null.example'),
          wire: wire,
          wait: (_) async {},
        ),
        created.header.vaultId,
        password,
        deviceName: 'Synthetic desktop',
      );
      expect(await store.exists, isTrue);
      expect(joined.local.items, isEmpty);
      expect((await joined.local.syncState())!.fullReconcile, isTrue);
      joined.engine.close();
      await store.close();
      final database = await File('${dir.path}/vault.sqlite').readAsBytes();
      expect(
        utf8.decode(database, allowMalformed: true),
        isNot(
          contains(base64UrlEncode(List.filled(32, 39)).replaceAll('=', '')),
        ),
      );
    } finally {
      password.fillRange(0, password.length, 0);
      await store.close();
      created.unlocked.dispose();
      created.recoveryKey.dispose();
      await dir.delete(recursive: true);
    }
  });
  test('failed authentication leaves an empty destination untouched', () async {
    final dir = await Directory.systemTemp.createTemp('null-join-reject-'),
        store = await LocalVault.open(File('${dir.path}/vault.sqlite'));
    final wire = Wire()..replies.add(reply(401, {}));
    try {
      await expectLater(
        SyncConnection.join(
          store,
          SyncClient(Uri.parse('https://sync.null.example'), wire: wire),
          'VVVVVVVVVVVVVVVVVVVVVV',
          Uint8List.fromList([1]),
          deviceName: 'Synthetic desktop',
        ),
        throwsA(isA<VaultSyncException>()),
      );
      expect(await store.exists, isFalse);
    } finally {
      await store.close();
      await dir.delete(recursive: true);
    }
  });
}
