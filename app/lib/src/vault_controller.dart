import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:null_core/null_core.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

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
  }) : _openVault = openVault ?? _openDefaultVault,
       _timerFactory = timerFactory ?? Timer.new;
  final Future<LocalVault> Function() _openVault;
  final VaultTimerFactory _timerFactory;
  LocalVault? _store;
  LocalVaultSession? _session;
  CreatedVault? _prepared;
  String? _recovery;
  Timer? _idle;
  bool _disposed = false;
  bool _started = false;
  bool _hasVault = false;
  bool _busy = false;
  int _epoch = 0;
  Future<void>? _closing;
  VaultStage _stage = VaultStage.loading;
  String? _error;
  bool? _platformLockAvailable;

  VaultStage get stage => _stage;
  String? get error => _error;
  bool? get platformLockAvailable => _platformLockAvailable;
  void setPlatformLockAvailability(bool available) {
    _platformLockAvailable = available;
    _notify();
  }

  bool get busy => _busy;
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
    } catch (_) {
      _stage = VaultStage.failure;
      _error = 'Could not open local storage. Close NULL and try again.';
    }
    _notify();
  }

  /// Consumes/clears the supplied password bytes, including failure paths.
  Future<bool> prepareVault(Uint8List password) async {
    if (_disposed || _busy || _stage != VaultStage.setup) {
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
        _busy ||
        _stage != VaultStage.recovery ||
        _prepared == null) {
      return false;
    }
    final epoch = _epoch;
    final header = _prepared!.header;
    _busy = true;
    _error = null;
    _notify();
    try {
      await _store!.initialize(header);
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
      _busy = false;
      _notify();
    }
  }

  Future<bool> unlock(Uint8List password) async {
    if (_disposed || _busy || _stage != VaultStage.locked) {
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
  Future<bool> remove(String id) => _mutate(() => _session!.remove(id));
  Future<bool> _mutate(Future<void> Function() action) async {
    if (_disposed || !isUnlocked || _busy) return false;
    _busy = true;
    _error = null;
    touch();
    _notify();
    try {
      await action();
      return isUnlocked;
    } on VaultChangedException {
      lock(message: 'This vault changed in another window. Unlock it again.');
      return false;
    } on VaultLockedException {
      lock();
      return false;
    } on VaultDataException {
      _error = 'Check the item fields and folder selection.';
      return false;
    } catch (_) {
      _error = 'Could not save your change. Try again.';
      return false;
    } finally {
      _busy = false;
      _notify();
    }
  }

  void touch() {
    if (!isUnlocked || _disposed) return;
    _idle?.cancel();
    _idle = _timerFactory(const Duration(minutes: 5), lock);
  }

  void _discardRecovery() {
    _prepared?.unlocked.dispose();
    _prepared?.recoveryKey.dispose();
    _prepared = null;
    _recovery = null;
  }

  void lock({String? message}) {
    if (_disposed) return;
    _epoch++;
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
