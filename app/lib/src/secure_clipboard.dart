import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

class SecureClipboard {
  SecureClipboard({
    Future<void> Function(String)? write,
    Future<String?> Function()? read,
    Timer Function(Duration, void Function())? timerFactory,
  }) : _write = write ?? _platformWrite,
       _read = read ?? _platformRead,
       _timerFactory = timerFactory ?? Timer.new;
  static const channel = MethodChannel('null/vault_security');
  final Future<void> Function(String) _write;
  final Future<String?> Function() _read;
  final Timer Function(Duration, void Function()) _timerFactory;
  Timer? _timer;
  String? _owned;
  int _epoch = 0;
  bool _disposed = false;

  static Future<void> _platformWrite(String value) async {
    if (Platform.isAndroid) {
      await channel.invokeMethod<void>('copySensitive', {'text': value});
    } else {
      await Clipboard.setData(ClipboardData(text: value));
    }
  }

  static Future<String?> _platformRead() async =>
      (await Clipboard.getData(Clipboard.kTextPlain))?.text;

  Future<bool> copy(String value) async {
    if (_disposed || value.length > 65536) return false;
    final epoch = ++_epoch;
    _timer?.cancel();
    try {
      await _write(value);
      if (_disposed || epoch != _epoch) {
        await _clearExpected(value);
        return false;
      }
      _owned = value;
      _timer = _timerFactory(
        const Duration(seconds: 30),
        () => unawaited(clearOwned()),
      );
      return true;
    } catch (_) {
      await _clearExpected(value);
      final previous = _owned;
      _owned = null;
      if (previous != null && previous != value) await _clearExpected(previous);
      return false;
    }
  }

  Future<void> _clearExpected(String value) async {
    try {
      if (await _read() == value) await _write('');
    } catch (_) {
      /* OS clipboard access can be unavailable in the background. */
    }
  }

  Future<void> clearOwned() async {
    _epoch++;
    _timer?.cancel();
    final expected = _owned;
    _owned = null;
    if (expected != null) await _clearExpected(expected);
  }

  void dispose() {
    _disposed = true;
    unawaited(clearOwned());
  }
}
