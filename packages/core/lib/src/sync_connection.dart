import 'dart:convert';
import 'dart:typed_data';

import 'package:sodium/sodium_sumo.dart';

import 'local_vault.dart';
import 'sync_engine.dart';
import 'sync_transport.dart';
import 'vault_crypto.dart';

final class SyncConfiguration {
  SyncConfiguration._(
    this.header,
    this.generation,
    this.credentials,
    this.headerRevision,
  );
  final VaultHeader header;
  final String generation;
  final int credentials, headerRevision;
  static Future<SyncConfiguration> fetch(
    SyncClient client,
    String vaultId,
  ) async {
    syncIdentifier(vaultId);
    final response = await client.request(
      'GET',
      '/v1/accounts/$vaultId/config',
    );
    final data = response.data,
        transport = syncObject(response.data['transport']);
    if (response.status != 200 ||
        data['version'] != 1 ||
        transport['mode'] != 'free-chunks-v1' ||
        transport['direct_ciphertext_bytes'] != 12288 ||
        transport['chunk_characters'] != 16384 ||
        transport['maximum_ciphertext_bytes'] != 1048592 ||
        transport['page_bytes'] != 32768)
      throw const VaultSyncException(SyncIssue.protocol);
    final header = VaultHeader.decode(jsonEncode(data['header']));
    if (header.vaultId != vaultId)
      throw const VaultSyncException(SyncIssue.protocol);
    return SyncConfiguration._(
      header,
      syncIdentifier(data['generation']),
      syncInteger(data['credential_generation'], minimum: 1),
      syncInteger(data['header_revision'], minimum: 1),
    );
  }
}

String _credential(SecureKey key) {
  final bytes = key.extractBytes();
  try {
    return base64Encode(bytes);
  } finally {
    bytes.fillRange(0, bytes.length, 0);
  }
}

String _basic(String id, SecureKey key) =>
    'Basic ${base64Encode(utf8.encode('$id:${_credential(key)}'))}';

final class JoinedSync {
  JoinedSync(this.local, this.engine);
  final LocalVaultSession local;
  final SyncEngine engine;
}

abstract final class SyncConnection {
  static Future<SecureKey> recoveryKey(String text) async {
    Uint8List? bytes;
    try {
      bytes = base64Url.decode(base64Url.normalize(text));
      if (bytes.length != 32 ||
          base64Url.encode(bytes).replaceAll('=', '') !=
              text.replaceAll('=', ''))
        throw const VaultSyncException(SyncIssue.authentication);
      return (await SodiumSumoInit.init()).secureCopy(bytes);
    } finally {
      bytes?.fillRange(0, bytes.length, 0);
    }
  }

  /// Initialize an empty device with the recovered key and an encrypted pending
  /// request. The new password works locally even if the server is interrupted.
  static Future<LocalVaultSession> prepareRecovery(
    LocalVault store,
    SyncClient client,
    String vaultId,
    SecureKey root,
    Uint8List newPassword,
  ) async {
    final crypto = await VaultCrypto.initialize(),
        config = await SyncConfiguration.fetch(client, vaultId);
    UnlockedVault? candidate = crypto.recover(config.header, root);
    SecureKey? auth;
    try {
      final proposed = await candidate.changePassword(
        config.header,
        newPassword,
      );
      auth = await crypto.passwordAuthentication(proposed, newPassword);
      final sodium = await SodiumSumoInit.init();
      final operation = base64Url
          .encode(sodium.randombytes.buf(16))
          .replaceAll('=', '');
      final intent = <String, Object?>{
        'version': 1,
        'generation': config.generation,
        'operation_id': operation,
        'expected_generation': config.credentials,
        'expected_header_revision': config.headerRevision,
        'header': jsonDecode(proposed.encode()),
        'password_credential': _credential(auth),
        'previous_header': jsonDecode(config.header.encode()),
        'realm': 'recovery',
      };
      final local = await store.initializeRemote(
        candidate,
        client.origin,
        generation: config.generation,
        credentialGeneration: config.credentials,
        headerRevision: config.headerRevision,
        credentialIntent: intent,
      );
      candidate = null;
      return local;
    } finally {
      candidate?.dispose();
      auth?.dispose();
    }
  }

  static Future<MemorySyncSession> _login(
    SyncClient client,
    VaultCrypto crypto,
    SyncConfiguration config,
    Uint8List password,
    String deviceId,
    String name,
  ) async {
    if (name.trim().isEmpty || name.length > 80)
      throw const VaultSyncException(SyncIssue.protocol);
    final auth = await crypto.passwordAuthentication(config.header, password);
    try {
      final response = await client.request(
        'POST',
        '/v1/sessions',
        authorization: _basic(config.header.vaultId, auth),
        payload: {'version': 1, 'device_id': deviceId, 'device_name': name},
      );
      final data = response.data;
      if (response.status != 201 ||
          data['version'] != 1 ||
          data['generation'] != config.generation ||
          data['credential_generation'] != config.credentials ||
          data['device_id'] != deviceId ||
          data['token'] is! String)
        throw const VaultSyncException(SyncIssue.changed);
      return MemorySyncSession(
        token: data['token'] as String,
        expiresAt: DateTime.fromMillisecondsSinceEpoch(
          syncInteger(data['expires_at'], minimum: 1) * 1000,
          isUtc: true,
        ),
        generation: config.generation,
      );
    } finally {
      auth.dispose();
    }
  }

  /// The caller clears password buffers; session tokens remain owned by the peer.
  static Future<SyncEngine> connect(
    LocalVaultSession local,
    SyncClient client,
    Uint8List password, {
    required String deviceName,
  }) async {
    final crypto = await VaultCrypto.initialize();
    UnlockedVault? candidate;
    MemorySyncSession? session;
    try {
      final config = await SyncConfiguration.fetch(
        client,
        local.header.vaultId,
      );
      candidate = await crypto.unlock(config.header, password);
      if (!local.hasSyncKey(candidate))
        throw const VaultSyncException(SyncIssue.authentication);
      final state = await local.configureSync(client.origin);
      session = await _login(
        client,
        crypto,
        config,
        password,
        state.deviceId,
        deviceName,
      );
      final intent = await local.syncCredentialIntent();
      // A lost credential-update reply is reconciled only after key verification.
      final reconciled =
          intent != null &&
          (jsonEncode(intent['header']) == config.header.encode() ||
              config.credentials > (intent['expected_generation'] as int));
      await local.adoptSyncHeader(
        candidate,
        operationId: reconciled ? intent['operation_id'] as String : null,
        credentials: reconciled ? config.credentials : null,
        revision: reconciled ? config.headerRevision : null,
      );
      candidate = null;
      await local.observeSyncServer(
        config.generation,
        config.credentials,
        config.headerRevision,
      );
      final engine = SyncEngine(local, HttpSyncPeer(client, session, local));
      session = null;
      return engine;
    } catch (_) {
      client.close();
      rethrow;
    } finally {
      candidate?.dispose();
      session?.dispose();
    }
  }

  static Future<JoinedSync> join(
    LocalVault store,
    SyncClient client,
    String vaultId,
    Uint8List password, {
    required String deviceName,
  }) async {
    UnlockedVault? candidate;
    MemorySyncSession? session;
    try {
      if (await store.exists) throw const VaultSyncException(SyncIssue.changed);
      final config = await SyncConfiguration.fetch(client, vaultId),
          crypto = await VaultCrypto.initialize();
      candidate = await crypto.unlock(config.header, password);
      session = await _login(
        client,
        crypto,
        config,
        password,
        await store.syncDeviceId(),
        deviceName,
      );
      final local = await store.initializeRemote(
        candidate,
        client.origin,
        generation: config.generation,
        credentialGeneration: config.credentials,
        headerRevision: config.headerRevision,
      );
      candidate = null;
      final engine = SyncEngine(local, HttpSyncPeer(client, session, local));
      session = null;
      return JoinedSync(local, engine);
    } catch (_) {
      client.close();
      rethrow;
    } finally {
      candidate?.dispose();
      session?.dispose();
    }
  }

  static Future<SyncEngine> enroll(
    LocalVaultSession local,
    SyncClient client,
    Uint8List password,
    SecureKey recoveryRoot,
    String setupGrant, {
    required String deviceName,
  }) async {
    final crypto = await VaultCrypto.initialize();
    final candidate = await crypto.unlock(local.header, password);
    UnlockedVault? recovered;
    SecureKey? passwordAuth, recoveryAuth;
    try {
      recovered = crypto.recover(local.header, recoveryRoot);
      if (!local.hasSyncKey(candidate) ||
          !local.hasSyncKey(recovered) ||
          !RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(setupGrant))
        throw const VaultSyncException(SyncIssue.authentication);
      passwordAuth = await crypto.passwordAuthentication(
        local.header,
        password,
      );
      recoveryAuth = crypto.recoveryAuthentication(recoveryRoot);
      final response = await client.request(
        'POST',
        '/v1/register',
        authorization: 'Bearer $setupGrant',
        payload: {
          'version': 1,
          'vault_id': local.header.vaultId,
          'header': jsonDecode(local.header.encode()),
          'password_credential': _credential(passwordAuth),
          'recovery_credential': _credential(recoveryAuth),
        },
      );
      if (response.status != 201)
        throw const VaultSyncException(SyncIssue.authentication);
    } finally {
      candidate.dispose();
      recovered?.dispose();
      passwordAuth?.dispose();
      recoveryAuth?.dispose();
    }
    return connect(local, client, password, deviceName: deviceName);
  }

  /// Freeze and encrypt the exact request before network I/O. Retries must use
  /// the same new password to open the proposed header after process restart.
  static Future<void> changeCredentials(
    LocalVaultSession local,
    SyncClient client,
    Uint8List newPassword, {
    Uint8List? oldPassword,
    SecureKey? recoveryRoot,
  }) async {
    if ((oldPassword == null) == (recoveryRoot == null))
      throw const VaultSyncException(SyncIssue.protocol);
    final crypto = await VaultCrypto.initialize();
    UnlockedVault? candidate;
    SecureKey? auth, newAuth;
    try {
      var intent = await local.syncCredentialIntent();
      if (intent == null) {
        final state = await local.syncState();
        if (state == null || state.generation.isEmpty)
          throw const VaultSyncException(SyncIssue.changed);
        final current = local.header;
        candidate = recoveryRoot == null
            ? await crypto.unlock(current, oldPassword!)
            : crypto.recover(current, recoveryRoot);
        if (!local.hasSyncKey(candidate))
          throw const VaultSyncException(SyncIssue.authentication);
        final proposed = await candidate.changePassword(current, newPassword);
        newAuth = await crypto.passwordAuthentication(proposed, newPassword);
        final operation = local.newRecordId();
        intent = <String, dynamic>{
          'version': 1,
          'generation': state.generation,
          'operation_id': operation,
          'expected_generation': state.credentialGeneration,
          'expected_header_revision': state.headerRevision,
          'header': jsonDecode(proposed.encode()),
          'password_credential': _credential(newAuth),
          'previous_header': jsonDecode(current.encode()),
          'realm': recoveryRoot == null ? 'password' : 'recovery',
        };
        await local.saveSyncCredentialIntent(operation, intent);
      } else {
        if (intent['realm'] != (recoveryRoot == null ? 'password' : 'recovery'))
          throw const VaultSyncException(SyncIssue.changed);
        candidate = await crypto.unlock(
          VaultHeader.decode(jsonEncode(intent['header'])),
          newPassword,
        );
        if (!local.hasSyncKey(candidate))
          throw const VaultSyncException(SyncIssue.authentication);
      }
      final previous = VaultHeader.decode(
        jsonEncode(intent['previous_header']),
      );
      auth = recoveryRoot == null
          ? await crypto.passwordAuthentication(previous, oldPassword!)
          : crypto.recoveryAuthentication(recoveryRoot);
      final body = Map<String, Object?>.from(intent)
        ..remove('previous_header')
        ..remove('realm');
      final response = await client.request(
        'POST',
        '/v1/credentials/${intent['realm']}',
        authorization: _basic(previous.vaultId, auth),
        payload: body,
      );
      if (response.status != 200 ||
          response.data['version'] != 1 ||
          response.data['status'] != 'accepted')
        throw const VaultSyncException(SyncIssue.changed);
      final generation = syncInteger(
            response.data['applied_generation'],
            minimum: 1,
          ),
          revision = syncInteger(response.data['header_revision'], minimum: 1);
      if (generation != (intent['expected_generation'] as int) + 1 ||
          revision != (intent['expected_header_revision'] as int) + 1)
        throw const VaultSyncException(SyncIssue.protocol);
      await local.completeSyncCredentials(
        candidate,
        intent['operation_id'] as String,
        generation,
        revision,
      );
      candidate = null;
    } finally {
      candidate?.dispose();
      auth?.dispose();
      newAuth?.dispose();
    }
  }
}
