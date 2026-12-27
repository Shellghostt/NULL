import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:null_core/null_core.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import 'device_unlock.dart';

part 'vault_sync_controller.dart';
part 'device_unlock_controller.dart';

enum VaultStage {
  loading,
  setup,
  recovery,
  locked,
  unlocking,
  unlocked,
  failure,
}

typedef VaultTimerFactory = Timer Function(Duration, void Function());

Future<LocalVault> _openDefaultVault() async {
  final directory = await getApplicationSupportDirectory();
  return LocalVault.open(File(path.join(directory.path, 'vault.sqlite')));
}

/// UI state only; encryption and transactions remain in null_core.
class VaultController extends ChangeNotifier {
  VaultController({
    Future<LocalVault> Function()? openVault,
    VaultTimerFactory? timerFactory,
    DeviceUnlockBridge? deviceUnlock,
  }) : _openVault = openVault ?? _openDefaultVault,
       _timerFactory = timerFactory ?? Timer.new,
       _deviceUnlock = deviceUnlock ?? DeviceUnlockBridge();
  final DeviceUnlockBridge _deviceUnlock;
  bool _biometricAvailable = false,
      _biometricEnrolled = false,
      _passwordUnlocked = false;
  final Future<LocalVault> Function() _openVault;
  final VaultTimerFactory _timerFactory;
  LocalVault? _store;
  LocalVaultSession? _session;
  CreatedVault? _prepared;
  List<VaultItem>? _restoreItems;
  List<VaultItem>? _exportItems;
  String? _recovery;
  Timer? _idle;
  bool _disposed = false;
  bool _started = false;
  bool _hasVault = false;
  bool _busy = false;
  bool _pendingCommit = false;
  int _epoch = 0;
  Future<void>? _closing;
  VaultStage _stage = VaultStage.loading;
  String? _error;
  bool? _platformLockAvailable;
  SyncEngine? _syncEngine;
  SyncClient? _syncClient;
  StreamSubscription<void>? _syncSubscription;
  Timer? _syncTimer;
  bool _syncBusy = false;
  SyncState? _syncState;
  int _syncPending = 0;
  List<SyncConflict> _syncConflicts = [];
  List<Map<String, dynamic>> _syncDevices = [];
  String? _syncMessage;
  bool _credentialPending = false;

  VaultStage get stage => _stage;
  String? get error => _error;
  bool? get platformLockAvailable => _platformLockAvailable;
  void setPlatformLockAvailability(bool available) {
    _platformLockAvailable = available;
    _notify();
  }

  bool get busy => _busy || _pendingCommit;
  bool get restoring => _restoreItems != null;
  int get restoreCount => _restoreItems?.length ?? 0;
  bool get isUnlocked => _stage == VaultStage.unlocked;
  int get viewGeneration => _epoch;
  String? get recoveryKey => _stage == VaultStage.recovery ? _recovery : null;
  List<VaultItem> get items => isUnlocked ? _session!.items : const [];
  List<VaultItem> search(String query) =>
      isUnlocked ? _session!.search(query) : const [];
  String newItemId() => _session!.newRecordId();
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> start() async {
    if (_disposed || (_started && _stage != VaultStage.failure)) return;
    _started = true;
    _stage = VaultStage.loading;
    _error = null;
    _notify();
    try {
      await _store?.close();
      final store = await _openVault();
      if (_disposed) {
        await store.close();
        return;
      }
      _store = store;
      _hasVault = await store.exists;
      if (_disposed) return;
      _stage = _hasVault ? VaultStage.locked : VaultStage.setup;
      if (_hasVault) unawaited(refreshBiometrics());
    } catch (_) {
      _stage = VaultStage.failure;
      _error = 'Could not open local storage. Close NULL and try again.';
    }
    _notify();
  }

  /// Consumes/clears the supplied password bytes, including failure paths.
  Future<bool> prepareVault(Uint8List password) async {
    if (_disposed || busy || _stage != VaultStage.setup) {
      password.fillRange(0, password.length, 0);
      return false;
    }
    final epoch = ++_epoch;
    _busy = true;
    _error = null;
    _notify();
    CreatedVault? created;
    try {
      final random = Random.secure();
      final id = base64UrlEncode(List.generate(16, (_) => random.nextInt(256)))
          .replaceAll('=', '');
      final crypto = await VaultCrypto.initialize();
      created = await crypto.createVault(id, password);
      if (_disposed || epoch != _epoch) return false;
      final recoveryBytes = created.recoveryKey.extractBytes();
      try {
        _recovery = base64UrlEncode(recoveryBytes);
      } finally {
        recoveryBytes.fillRange(0, recoveryBytes.length, 0);
      }
      _prepared = created;
      created = null;
      _stage = VaultStage.recovery;
      touch();
      return true;
    } catch (_) {
      if (!_disposed && epoch == _epoch) {
        _error = 'Could not create the vault. Try again.';
      }
      return false;
    } finally {
      password.fillRange(0, password.length, 0);
      created?.unlocked.dispose();
      created?.recoveryKey.dispose();
      if (epoch == _epoch) {
        _busy = false;
        _notify();
      }
    }
  }

  Future<bool> confirmRecovery() async {
    if (_disposed ||
        busy ||
        _stage != VaultStage.recovery ||
        _prepared == null) {
      return false;
    }
    final epoch = _epoch;
    final header = _prepared!.header;
    _pendingCommit = true;
    _busy = true;
    _error = null;
    _notify();
    try {
      if (_restoreItems case final items?) {
        await _store!.initializeCreated(_prepared!, items);
      } else {
        await _store!.initialize(header);
      }
      _hasVault = true;
      _discardRecovery();
      if (_disposed) return false;
      _stage = VaultStage.locked;
      return epoch == _epoch;
    } catch (_) {
      if (!_disposed && epoch == _epoch) {
        _error =
            'Could not save the vault. Keep your recovery key and try again.';
      }
      return false;
    } finally {
      _pendingCommit = false;
      _busy = false;
      _notify();
    }
  }

  Future<bool> unlock(Uint8List password) async {
    if (_disposed || busy || _stage != VaultStage.locked) {
      password.fillRange(0, password.length, 0);
      return false;
    }
    final epoch = ++_epoch;
    _stage = VaultStage.unlocking;
    _busy = true;
    _error = null;
    _notify();
    try {
      final session = await _store!.unlock(password);
      if (_disposed || epoch != _epoch) {
        session.lock();
        return false;
      }
      _session = session;
      _passwordUnlocked = true;
      _stage = VaultStage.unlocked;
      touch();
      return true;
    } catch (_) {
      if (!_disposed && epoch == _epoch) {
        _stage = VaultStage.locked;
        _error =
            'Could not open this vault. Check your password and try again.';
      }
      return false;
    } finally {
      password.fillRange(0, password.length, 0);
      if (epoch == _epoch) {
        _busy = false;
        _notify();
      }
    }
  }

  Future<bool> save(VaultItem item) => _mutate(() => _session!.put(item));
  Future<bool> importCsv(VaultCsvPreview preview) =>
      _mutate(() => _session!.putAll(preview.materialize(_session!)));

  Future<Uint8List?> exportBackup(Uint8List password) async {
    if (_disposed || !isUnlocked || busy) {
      password.fillRange(0, password.length, 0);
      return null;
    }
    final epoch = _epoch;
    final items = _exportItems = this.items.toList();
    _busy = true;
    _error = null;
    touch();
    _notify();
    try {
      return await VaultBackup.encode(
        items,
        password,
        isActive: () => !_disposed && epoch == _epoch && isUnlocked,
      );
    } catch (_) {
      if (!_disposed && epoch == _epoch) {
        _error = 'Could not create the encrypted backup. Try again.';
      }
      return null;
    } finally {
      password.fillRange(0, password.length, 0);
      items.clear();
      if (identical(_exportItems, items)) _exportItems = null;
      if (epoch == _epoch) {
        _busy = false;
        _notify();
      }
    }
  }

  Future<bool> prepareRestore(
    Uint8List archive,
    Uint8List backupPassword,
    Uint8List newPassword,
  ) async {
    if (_disposed || busy || _stage != VaultStage.setup) {
      backupPassword.fillRange(0, backupPassword.length, 0);
      newPassword.fillRange(0, newPassword.length, 0);
      return false;
    }
    final epoch = ++_epoch;
    _busy = true;
    _error = null;
    _notify();
    VaultBackupSnapshot? snapshot;
    try {
      snapshot = await VaultBackup.decode(
        archive,
        backupPassword,
        isActive: () =>
            !_disposed && epoch == _epoch && _stage == VaultStage.setup,
      );
      if (_disposed || epoch != _epoch) return false;
      _busy = false;
      final prepared = await prepareVault(newPassword);
      if (!prepared ||
          _disposed ||
          _epoch != epoch + 1 ||
          _stage != VaultStage.recovery) {
        return false;
      }
      _restoreItems = snapshot.items.toList();
      _notify();
      return true;
    } catch (_) {
      if (!_disposed && epoch == _epoch) _error = 'Could not authenticate this backup. Check its password and format.';
      return false;
    } finally {
      snapshot?.dispose();
      backupPassword.fillRange(0, backupPassword.length, 0);
      newPassword.fillRange(0, newPassword.length, 0);
      if (_epoch == epoch) {
        _busy = false;
        _notify();
      }
    }
  }

  Future<bool> remove(String id) => _mutate(() => _session!.remove(id));
  Future<bool> _mutate(Future<void> Function() action) async {
    if (_disposed || !isUnlocked || busy) return false;
    final epoch = _epoch;
    _busy = true;
    _error = null;
    touch();
    _notify();
    try {
      await action();
      return epoch == _epoch && isUnlocked;
    } on VaultChangedException {
      if (epoch == _epoch) {
        lock(message: 'This vault changed in another window. Unlock it again.');
      }
      return false;
    } on VaultLockedException {
      if (epoch == _epoch) lock();
      return false;
    } on VaultDataException {
      if (epoch == _epoch) {
        _error = 'Check the item fields and folder selection.';
      }
      return false;
    } catch (_) {
      if (epoch == _epoch) _error = 'Could not save your change. Try again.';
      return false;
    } finally {
      if (epoch == _epoch) {
        _busy = false;
        _notify();
      }
    }
  }

  void touch() {
    if ((!isUnlocked && _stage != VaultStage.recovery) || _disposed) return;
    _idle?.cancel();
    _idle = _timerFactory(const Duration(minutes: 5), lock);
  }

  void _discardRecovery() {
    _idle?.cancel();
    _restoreItems?.clear();
    _restoreItems = null;
    _prepared?.unlocked.dispose();
    _prepared?.recoveryKey.dispose();
    _prepared = null;
    _recovery = null;
  }

  void lock({String? message}) {
    if (_disposed) return;
    _epoch++;
    _passwordUnlocked = false;
    unawaited(_deviceUnlock.cancel());
    _endSync();
    _syncState = null;
    _syncPending = 0;
    _syncConflicts = [];
    _syncDevices = [];
    _syncMessage = null;
    _credentialPending = false;
    _syncBusy = false;
    _exportItems?.clear();
    _exportItems = null;
    _idle?.cancel();
    _session = null;
    _store?.lock();
    _discardRecovery();
    _busy = false;
    _error = message;
    if (_stage != VaultStage.loading) {
      _stage = _hasVault ? VaultStage.locked : VaultStage.setup;
    }
    _notify();
  }

  @override
  void dispose() {
    if (_disposed) return;
    lock();
    _disposed = true;
    _closing = _store?.close();
    unawaited(_closing?.catchError((Object _) {}));
    super.dispose();
  }

  Future<void> shutdown() async {
    dispose();
    await _closing;
  }
}
