part of 'vault_controller.dart';

extension VaultControllerSync on VaultController {
  bool get syncBusy => _syncBusy;
  bool get syncConnected =>
      _syncEngine != null &&
      _syncEngine!.issue?.issue != SyncIssue.authentication;
  SyncState? get syncState => isUnlocked ? _syncState : null;
  int get syncPending => isUnlocked ? _syncPending : 0;
  List<SyncConflict> get syncConflicts =>
      isUnlocked ? List.unmodifiable(_syncConflicts) : const [];
  List<Map<String, dynamic>> get syncDevices =>
      isUnlocked ? List.unmodifiable(_syncDevices) : const [];
  String? get syncMessage => _syncMessage;
  bool get credentialPending => _credentialPending;
  String? get syncVaultId => isUnlocked ? _session!.header.vaultId : null;
  void _endSync() {
    _syncTimer?.cancel();
    _syncTimer = null;
    unawaited(_syncSubscription?.cancel());
    _syncSubscription = null;
    _syncEngine?.close();
    _syncEngine = null;
    _syncClient?.close();
    _syncClient = null;
  }

  Future<void> loadSyncState() async {
    if (!isUnlocked) return;
    final epoch = _epoch, local = _session!;
    try {
      final state = await local.syncState(),
          pending = await _store!.pendingChanges(),
          conflicts = await local.syncConflicts(),
          intent = await local.syncCredentialIntent();
      if (epoch != _epoch || !isUnlocked) return;
      _syncState = state;
      _syncPending = pending.length;
      _syncConflicts = conflicts;
      _credentialPending = intent != null;
      _notify();
    } on VaultChangedException {
      if (epoch == _epoch) {
        lock(message: 'This vault changed in another window. Unlock it again.');
      }
    } catch (_) {
      if (epoch == _epoch && isUnlocked) {
        _syncMessage = 'Could not read sync status. Your local edits are safe.';
        _notify();
      }
    }
  }

  void _attachSync(SyncEngine engine, int epoch) {
    if (epoch != _epoch || _disposed || !isUnlocked) {
      engine.close();
      return;
    }
    _syncEngine = engine;
    _syncSubscription = engine.changes.listen((_) {
      if (epoch != _epoch || !isUnlocked) return;
      _syncMessage = engine.issue?.toString();
      unawaited(loadSyncState().catchError((Object _) {}));
    });
    _syncTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (epoch == _epoch && isUnlocked) unawaited(syncNow());
    });
  }

  String _syncError(Object error) => error is VaultSyncException
      ? error.toString()
      : error is VaultCryptoException
      ? 'The credentials did not open this vault. Your local edits are safe.'
      : 'Sync paused. Your local edits are safe.';

  Future<bool> connectSync(
    Uri origin,
    Uint8List password, {
    String? setupGrant,
    String? recoveryText,
  }) async {
    if (_disposed || !isUnlocked || _syncBusy) {
      password.fillRange(0, password.length, 0);
      return false;
    }
    try {
      validateSyncOrigin(origin);
    } catch (_) {
      password.fillRange(0, password.length, 0);
      _syncMessage = 'Enter a valid HTTPS server origin.';
      _notify();
      return false;
    }
    final epoch = _epoch;
    _endSync();
    _syncBusy = true;
    _syncMessage = null;
    _notify();
    touch();
    final client = SyncClient(
      origin,
      isActive: () => epoch == _epoch && isUnlocked,
    );
    _syncClient = client;
    try {
      final local = _session!;
      late SyncEngine engine;
      if (setupGrant != null) {
        final root = await SyncConnection.recoveryKey(recoveryText ?? '');
        try {
          engine = await SyncConnection.enroll(
            local,
            client,
            password,
            root,
            setupGrant,
            deviceName: Platform.isAndroid ? 'NULL Android' : 'NULL desktop',
          );
        } finally {
          root.dispose();
        }
      } else {
        engine = await SyncConnection.connect(
          local,
          client,
          password,
          deviceName: Platform.isAndroid ? 'NULL Android' : 'NULL desktop',
        );
      }
      if (epoch != _epoch || !isUnlocked) {
        engine.close();
        return false;
      }
      _attachSync(engine, epoch);
      await engine.run();
      await loadSyncState();
      return true;
    } catch (error) {
      client.close();
      if (epoch == _epoch) _syncMessage = _syncError(error);
      return false;
    } finally {
      password.fillRange(0, password.length, 0);
      if (epoch == _epoch) {
        _syncBusy = false;
        _notify();
      }
    }
  }

  Future<bool> joinSync(
    Uri origin,
    String vaultId,
    Uint8List password, {
    String? recoveryText,
  }) async {
    if (_disposed || _stage != VaultStage.setup || busy || _syncBusy) {
      password.fillRange(0, password.length, 0);
      return false;
    }
    try {
      validateSyncOrigin(origin);
    } catch (_) {
      password.fillRange(0, password.length, 0);
      _syncMessage = 'Enter a valid HTTPS server origin.';
      _notify();
      return false;
    }
    final epoch = ++_epoch;
    _syncBusy = true;
    _syncMessage = null;
    _notify();
    final client = SyncClient(
      origin,
      isActive: () => epoch == _epoch && !_disposed,
    );
    _syncClient = client;
    try {
      late SyncEngine engine;
      if (recoveryText == null) {
        final joined = await SyncConnection.join(
          _store!,
          client,
          vaultId,
          password,
          deviceName: Platform.isAndroid ? 'NULL Android' : 'NULL desktop',
        );
        if (epoch != _epoch || _disposed) {
          joined.engine.close();
          joined.local.lock();
          return false;
        }
        _session = joined.local;
        engine = joined.engine;
        _hasVault = true;
        _stage = VaultStage.unlocked;
        touch();
      } else {
        final root = await SyncConnection.recoveryKey(recoveryText);
        try {
          final local = await SyncConnection.prepareRecovery(
            _store!,
            client,
            vaultId,
            root,
            password,
          );
          if (epoch != _epoch || _disposed) {
            local.lock();
            return false;
          }
          _session = local;
          _hasVault = true;
          _stage = VaultStage.unlocked;
          touch();
          await SyncConnection.changeCredentials(
            local,
            client,
            password,
            recoveryRoot: root,
          );
          engine = await SyncConnection.connect(
            local,
            client,
            password,
            deviceName: Platform.isAndroid ? 'NULL Android' : 'NULL desktop',
          );
        } finally {
          root.dispose();
        }
      }
      if (epoch != _epoch || !isUnlocked) {
        engine.close();
        return false;
      }
      _attachSync(engine, epoch);
      await engine.run();
      await loadSyncState();
      return true;
    } catch (error) {
      client.close();
      if (epoch == _epoch) {
        _syncMessage = _syncError(error);
        if (isUnlocked) {
          await loadSyncState();
          _syncMessage = 'Recovered locally with your new password. Cloud update is pending; retry with the same recovery key and new password.';
        }
      }
      return false;
    } finally {
      password.fillRange(0, password.length, 0);
      if (epoch != _epoch && !_disposed && await _store!.exists) {
        _hasVault = true;
        if (_stage == VaultStage.setup) _stage = VaultStage.locked;
        _notify();
      }
      if (epoch == _epoch) {
        _syncBusy = false;
        _notify();
      }
    }
  }

  Future<void> syncNow() async {
    if (!isUnlocked || _syncBusy || _syncEngine == null) return;
    final epoch = _epoch;
    _syncBusy = true;
    _notify();
    try {
      await _syncEngine!.run();
      if (epoch == _epoch && isUnlocked) await loadSyncState();
    } finally {
      if (epoch == _epoch) {
        _syncBusy = false;
        _notify();
      }
    }
  }

  Future<void> manageSyncDevices({String? revoke}) async {
    if (!isUnlocked || _syncBusy || _syncEngine?.peer is! HttpSyncPeer) return;
    final epoch = _epoch, peer = _syncEngine!.peer as HttpSyncPeer;
    _syncBusy = true;
    _notify();
    try {
      if (revoke != null) {
        syncIdentifier(revoke);
        final result = await peer.request('DELETE', '/v1/devices/$revoke');
        if (result.status != 200 || result.data['version'] != 1) {
          throw const VaultSyncException(SyncIssue.protocol);
        }
        if (revoke == _syncState?.deviceId) {
          _endSync();
          _syncDevices = [];
          return;
        }
      }
      final response = await peer.request('GET', '/v1/devices');
      if (response.status != 200 ||
          response.data['version'] != 1 ||
          response.data['devices'] is! List ||
          (response.data['devices'] as List).length > 16) {
        throw const VaultSyncException(SyncIssue.protocol);
      }
      final devices = <Map<String, dynamic>>[];
      for (final raw in response.data['devices'] as List) {
        final item = syncObject(raw);
        syncIdentifier(item['device_id']);
        if (item['device_name'] is! String ||
            (item['device_name'] as String).length > 80) {
          throw const VaultSyncException(SyncIssue.protocol);
        }
        syncInteger(item['expires_at'], minimum: 1);
        syncInteger(item['created_at'], minimum: 1);
        devices.add(item);
      }
      if (epoch == _epoch && isUnlocked) _syncDevices = devices;
    } catch (error) {
      if (epoch == _epoch) _syncMessage = _syncError(error);
    } finally {
      if (epoch == _epoch) {
        _syncBusy = false;
        _notify();
      }
    }
  }

  Future<void> signOutSync() async {
    final id = _syncState?.deviceId;
    if (id != null) await manageSyncDevices(revoke: id);
    _endSync();
    _syncDevices = [];
    _syncMessage = 'Signed out on this device. Offline copies on other devices remain available.';
    _notify();
  }

  Future<void> resolveSync(String id, SyncResolution resolution) async {
    if (!isUnlocked || _syncBusy) return;
    await _mutate(() => _session!.resolveSyncConflict(id, resolution));
    await loadSyncState();
  }

  Future<void> reconcileSync() async {
    if (!isUnlocked || _syncBusy) return;
    _endSync();
    await _session!.requireSyncReconciliation();
    await loadSyncState();
    _syncMessage =
        'Sign in to reconcile cloud history. Local versions will be preserved.';
    _notify();
  }

  Future<bool> changeSyncPassword(
    Uint8List oldPassword,
    Uint8List newPassword, {
    String? recoveryText,
  }) async {
    if (!isUnlocked || _syncBusy || _syncState == null) {
      oldPassword.fillRange(0, oldPassword.length, 0);
      newPassword.fillRange(0, newPassword.length, 0);
      return false;
    }
    final epoch = _epoch, origin = _syncState!.origin;
    _endSync();
    _syncBusy = true;
    _syncMessage = null;
    touch();
    _notify();
    final client = SyncClient(
      origin,
      isActive: () => epoch == _epoch && isUnlocked,
    );
    _syncClient = client;
    try {
      if (recoveryText == null) {
        await SyncConnection.changeCredentials(
          _session!,
          client,
          newPassword,
          oldPassword: oldPassword,
        );
      } else {
        final root = await SyncConnection.recoveryKey(recoveryText);
        try {
          await SyncConnection.changeCredentials(
            _session!,
            client,
            newPassword,
            recoveryRoot: root,
          );
        } finally {
          root.dispose();
        }
      }
      final engine = await SyncConnection.connect(
        _session!,
        client,
        newPassword,
        deviceName: Platform.isAndroid ? 'NULL Android' : 'NULL desktop',
      );
      _attachSync(engine, epoch);
      if (epoch == _epoch && isUnlocked) {
        await engine.run();
        await loadSyncState();
      }
      return epoch == _epoch;
    } catch (error) {
      client.close();
      if (epoch == _epoch) {
        _syncMessage = _syncError(error);
        await loadSyncState();
      }
      return false;
    } finally {
      oldPassword.fillRange(0, oldPassword.length, 0);
      newPassword.fillRange(0, newPassword.length, 0);
      if (epoch == _epoch) {
        _syncBusy = false;
        _notify();
      }
    }
  }
}
