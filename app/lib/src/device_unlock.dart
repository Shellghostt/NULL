import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:null_core/null_core.dart';

class DeviceUnlockBridge {
  static const channel = MethodChannel('null/device_unlock');
  bool get supported => Platform.isAndroid;
  Map<String, Object> _binding(VaultHeader header) => {
    'vaultId': header.vaultId,
    'header': Uint8List.fromList(utf8.encode(header.encode())),
  };
  Future<Map<String, bool>> status(VaultHeader header) async {
    if (!supported) return {'available': false, 'enrolled': false};
    final data = await channel.invokeMapMethod<String, dynamic>(
      'status',
      _binding(header),
    );
    return {
      'available': data?['available'] == true,
      'enrolled': data?['enrolled'] == true,
    };
  }

  Future<void> enroll(VaultHeader header, Uint8List capsule) async {
    try {
      await channel.invokeMethod<bool>('enroll', {
        ..._binding(header),
        'capsule': capsule,
      });
    } finally {
      capsule.fillRange(0, capsule.length, 0);
    }
  }

  Future<Uint8List> unlock(VaultHeader header) async {
    final data = await channel.invokeMethod<Uint8List>(
      'unlock',
      _binding(header),
    );
    if (data == null || data.length < 34 || data.length > 4096) {
      data?.fillRange(0, data.length, 0);
      throw const VaultCryptoException();
    }
    // Recent platform codecs can return a read-only view. Own the buffer that
    // crosses into the key lifecycle; the VM's transport view is not erasable.
    final owned = Uint8List.fromList(data);
    try {
      data.fillRange(0, data.length, 0);
    } on UnsupportedError {
      /* VM-owned view. */
    }
    return owned;
  }

  Future<void> disable(VaultHeader header) =>
      channel.invokeMethod<void>('disable', _binding(header));
  Future<void> cancel() async {
    if (supported) {
      try {
        await channel.invokeMethod<void>('cancel');
      } catch (_) {}
    }
  }
}
