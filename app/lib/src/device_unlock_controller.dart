part of 'vault_controller.dart';

extension VaultControllerDeviceUnlock on VaultController {
  bool get androidIntegrationSupported => _deviceUnlock.supported;
  bool get biometricAvailable => _biometricAvailable;
  bool get biometricEnrolled => _biometricEnrolled;
  Future<void> refreshBiometrics() async {
    if (!_deviceUnlock.supported || _store == null || !_hasVault) return;
    final epoch = _epoch;
    try {
      final status = await _deviceUnlock.status(
        await _store!.deviceUnlockHeader(),
      );
      if (epoch == _epoch && !_disposed) {
        _biometricAvailable = status['available'] == true;
        _biometricEnrolled = status['enrolled'] == true;
        _notify();
      }
    } catch (_) {
      if (epoch == _epoch && !_disposed) {
        _biometricAvailable = false;
        _biometricEnrolled = false;
        _notify();
      }
    }
  }

  Future<bool> enableBiometrics() async {
    if (!isUnlocked || busy || !_passwordUnlocked) {
      _error = 'Unlock with your master password before enabling biometrics.';
      _notify();
      return false;
    }
    final epoch = _epoch;
    _busy = true;
    _error = null;
    _notify();
    Uint8List? capsule;
    try {
      capsule = _session!.createDeviceCapsule();
      await _deviceUnlock.enroll(_session!.header, capsule);
      if (epoch != _epoch || !isUnlocked) return false;
      await refreshBiometrics();
      return _biometricEnrolled;
    } catch (_) {
      if (epoch == _epoch) {
        _error = 'Biometrics were not enabled. You can keep using your master password.';
      }
      return false;
    } finally {
      capsule?.fillRange(0, capsule.length, 0);
      if (epoch == _epoch) {
        _busy = false;
        _notify();
      }
    }
  }

  Future<void> disableBiometrics() async {
    if (!isUnlocked || busy) return;
    final epoch = _epoch;
    _busy = true;
    _error = null;
    _notify();
    try {
      await _deviceUnlock.disable(_session!.header);
      if (epoch == _epoch) await refreshBiometrics();
    } catch (_) {
      if (epoch == _epoch) {
        _error = 'Biometrics could not be disabled. Try again.';
      }
    } finally {
      if (epoch == _epoch) {
        _busy = false;
        _notify();
      }
    }
  }

  Future<bool> unlockBiometrics() async {
    if (_disposed ||
        busy ||
        _stage != VaultStage.locked ||
        !_biometricEnrolled) {
      return false;
    }
    final epoch = ++_epoch;
    _busy = true;
    _stage = VaultStage.unlocking;
    _error = null;
    _notify();
    Uint8List? capsule;
    try {
      capsule = await _deviceUnlock.unlock(await _store!.deviceUnlockHeader());
      if (epoch != _epoch || _disposed) return false;
      final session = await _store!.unlockDeviceCapsule(capsule);
      if (epoch != _epoch || _disposed) {
        session.lock();
        return false;
      }
      _session = session;
      _passwordUnlocked = false;
      _stage = VaultStage.unlocked;
      touch();
      return true;
    } catch (_) {
      if (epoch == _epoch) {
        _stage = VaultStage.locked;
        _error = 'Biometric unlock was cancelled or unavailable. Use your master password.';
      }
      return false;
    } finally {
      capsule?.fillRange(0, capsule.length, 0);
      if (epoch == _epoch) {
        _busy = false;
        _notify();
      }
    }
  }
}
