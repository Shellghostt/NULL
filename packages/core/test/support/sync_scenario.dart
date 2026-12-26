import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:null_core/null_core.dart';

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));
void _check(bool condition) {
  if (!condition) throw StateError('Synthetic sync scenario failed.');
}

/// Shared native/HTTPS acceptance fixture. No user database or credentials.
Future<void> liveSyncScenario(Uri bootstrap) async {
  if (bootstrap.scheme != 'http' || bootstrap.host != '127.0.0.1')
    throw StateError('Expected local fixture bootstrap.');
  final http = HttpClient();
  late Map<String, dynamic> fixture;
  try {
    final response = await (await http.getUrl(bootstrap)).close();
    final data = <int>[];
    await for (final chunk in response) {
      data.addAll(chunk);
      if (data.length > 4096) throw StateError('Invalid fixture bootstrap.');
    }
    fixture = jsonDecode(utf8.decode(data)) as Map<String, dynamic>;
  } finally {
    http.close(force: true);
  }
  final origin = validateSyncOrigin(Uri.parse(fixture['origin'] as String));
  final dir = await Directory.systemTemp.createTemp('null-native-sync-');
  final a = await LocalVault.open(File('${dir.path}/a.sqlite')),
      b = await LocalVault.open(File('${dir.path}/b.sqlite')),
      recoveredStore = await LocalVault.open(
        File('${dir.path}/recovered.sqlite'),
      );
  final created = await (await VaultCrypto.initialize()).createVault(
    'VVVVVVVVVVVVVVVVVVVVVV',
    _bytes('NULL synthetic sync master'),
  );
  final engines = <SyncEngine>[];
  final clients = <SyncClient>[];
  SyncClient client() {
    final c = SyncClient(origin);
    clients.add(c);
    return c;
  }

  Future<void> run(SyncEngine engine) async {
    for (var attempt = 0; attempt < 3; attempt++) {
      final cooldown = (await engine.local.syncState())!.retryAt.difference(
        DateTime.now().toUtc(),
      );
      if (cooldown > Duration.zero)
        await Future<void>.delayed(
          cooldown + const Duration(milliseconds: 100),
        );
      await engine.run();
      if (engine.issue == null) return;
      if (engine.issue!.issue != SyncIssue.offline &&
          engine.issue!.issue != SyncIssue.rateLimited)
        throw StateError(
          'Synthetic HTTPS sync failed (${engine.issue!.issue.name}).',
        );
      final until = (await engine.local.syncState())!.retryAt;
      final wait = until.difference(DateTime.now().toUtc());
      if (wait > Duration.zero)
        await Future<void>.delayed(wait + const Duration(milliseconds: 100));
    }
    throw StateError('Synthetic HTTPS sync did not complete.');
  }

  try {
    await a.initialize(created.header);
    final sa = await a.unlock(_bytes('NULL synthetic sync master'));
    final id = sa.newRecordId();
    await sa.put(
      VaultItem(
        id: id,
        type: 'note',
        title: 'Synthetic shared note',
        fields: {'note': 'x' * 40000},
      ),
    );
    final ea = await SyncConnection.enroll(
      sa,
      client(),
      _bytes('NULL synthetic sync master'),
      created.recoveryKey,
      fixture.remove('grant') as String,
      deviceName: 'NULL synthetic device A',
    );
    engines.add(ea);
    await run(ea);
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    final joined = await SyncConnection.join(
      b,
      client(),
      created.header.vaultId,
      _bytes('NULL synthetic sync master'),
      deviceName: 'NULL synthetic device B',
    );
    engines.add(joined.engine);
    await run(joined.engine);
    final sb = joined.local;
    _check(sb.items.single.fields['note']!.length == 40000);
    await sa.put(
      sa.items.single.copyWith(fields: {'note': 'Synthetic offline edit A'}),
    );
    await sb.put(
      sb.items.single.copyWith(fields: {'note': 'Synthetic offline edit B'}),
    );
    await run(ea);
    await run(joined.engine);
    await run(ea);
    _check(
      sa.items.map((v) => v.fields['note']).toSet().containsAll({
        'Synthetic offline edit A',
        'Synthetic offline edit B',
      }),
    );
    _check(sb.items.length == 2);
    await sb.resolveSyncConflict(
      (await sb.syncConflicts()).single.id,
      SyncResolution.keepBoth,
    );
    await run(joined.engine);
    await run(ea);
    _check((await sa.syncConflicts()).isEmpty);
    final peer = ea.peer as HttpSyncPeer,
        devices = await peer.request('GET', '/v1/devices');
    _check((devices.data['devices'] as List).length == 2);
    final revoked = await peer.request(
      'DELETE',
      '/v1/devices/${(await sb.syncState())!.deviceId}',
    );
    _check(revoked.status == 200);
    await joined.engine.run();
    _check(joined.engine.issue?.issue == SyncIssue.authentication);
    _check(sb.items.length == 2);
    final extra = sb.newRecordId();
    await sb.put(
      VaultItem(
        id: extra,
        type: 'note',
        title: 'Synthetic pending edit',
        fields: {'note': 'Survives credential changes'},
      ),
    );
    ea.close();
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    final change = client();
    await SyncConnection.changeCredentials(
      sa,
      change,
      _bytes('NULL synthetic updated master'),
      oldPassword: _bytes('NULL synthetic sync master'),
    );
    change.close();
    final eb = await SyncConnection.connect(
      sb,
      client(),
      _bytes('NULL synthetic updated master'),
      deviceName: 'NULL synthetic device B',
    );
    engines.add(eb);
    await run(eb);
    _check(sb.items.any((v) => v.id == extra));
    eb.close();
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    final recoverClient = client();
    final recovered = await SyncConnection.prepareRecovery(
      recoveredStore,
      recoverClient,
      created.header.vaultId,
      created.recoveryKey,
      _bytes('NULL synthetic recovered master'),
    );
    await SyncConnection.changeCredentials(
      recovered,
      recoverClient,
      _bytes('NULL synthetic recovered master'),
      recoveryRoot: created.recoveryKey,
    );
    final er = await SyncConnection.connect(
      recovered,
      recoverClient,
      _bytes('NULL synthetic recovered master'),
      deviceName: 'NULL synthetic recovered device',
    );
    engines.add(er);
    await run(er);
    _check(recovered.items.length == 3);
    _check(recovered.items.any((v) => v.id == extra));
    recoveredStore.lock();
    er.close();
    _check(recoveredStore.isLocked);
  } finally {
    for (final engine in engines) {
      engine.close();
    }
    for (final c in clients) {
      c.close();
    }
    await a.close();
    await b.close();
    await recoveredStore.close();
    created.unlocked.dispose();
    created.recoveryKey.dispose();
    await dir.delete(recursive: true);
  }
}
