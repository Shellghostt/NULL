import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:null_core/null_core.dart';

import 'vault_controller.dart';

class AndroidIntegrationScreen extends StatefulWidget {
  const AndroidIntegrationScreen({super.key, required this.controller});
  final VaultController controller;
  @override
  State<AndroidIntegrationScreen> createState() =>
      _AndroidIntegrationScreenState();
}

class _AndroidIntegrationScreenState extends State<AndroidIntegrationScreen> {
  static const _channel = MethodChannel('null/autofill_settings');
  bool _enabled = false;
  String? _message;
  final _host = TextEditingController();
  DialogRoute<bool>? _aliasRoute;
  NavigatorState? _dialogNavigator;
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    unawaited(_load());
  }

  Future<void> _load() async {
    await widget.controller.refreshBiometrics();
    try {
      final enabled = await _channel.invokeMethod<bool>('status');
      if (mounted) setState(() => _enabled = enabled == true);
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _message = 'Android integration is unavailable on this platform.',
        );
      }
    }
  }

  void _changed() {
    if (!widget.controller.isUnlocked) {
      final route = _aliasRoute;
      _aliasRoute = null;
      if (route != null && route.isActive) {
        _dialogNavigator?.removeRoute(route, false);
      }
    }
    if (!widget.controller.isUnlocked) _host.clear();
    if (mounted) setState(() {});
  }

  Future<void> _enableAutofill() async {
    try {
      await _channel.invokeMethod<void>('enable');
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'Choose NULL under Android’s password and autofill settings.',
        );
      }
    }
  }

  Future<void> _chromeSettings() async {
    try {
      await _channel.invokeMethod<void>('chromeSettings');
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'Open Chrome settings and choose Autofill using another service.',
        );
      }
    }
  }

  Future<void> _alias(VaultItem item) async {
    _host.clear();
    final epoch = widget.controller.viewGeneration;
    final aliasDialog = DialogRoute<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Add a website for ${item.title}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'This grants approved browsers access to this login at one additional exact HTTPS host. Verify the address carefully.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _host,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(labelText: 'HTTPS host'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Approve host'),
          ),
        ],
      ),
    );
    _aliasRoute = aliasDialog;
    _dialogNavigator = Navigator.of(context, rootNavigator: true);
    final accepted = await _dialogNavigator!.push<bool>(aliasDialog) ?? false;
    if (identical(_aliasRoute, aliasDialog)) _aliasRoute = null;
    if (!mounted) return;
    final input = _host.text;
    _host.clear();
    if (!accepted ||
        epoch != widget.controller.viewGeneration ||
        !widget.controller.isUnlocked) {
      return;
    }
    try {
      final host = normalizeAutofillHost(input), old = item.autofill;
      await widget.controller.save(
        item.copyWith(
          autofill: AutofillPolicy(
            associations: old?.associations ?? [],
            additionalHosts: {...old?.additionalHosts ?? [], host}.toList(),
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(
          () => _message = 'Enter a valid exact HTTPS host without credentials, wildcards or a nonstandard port.',
        );
      }
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _host.clear();
    _host.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final items = c.items.where((v) => v.type == 'login').toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Android unlock and autofill')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView.builder(
            padding: const EdgeInsets.all(24),
            itemCount: items.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Biometric unlock',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Optional. Android protects a vault-key capsule with a biometric-only, per-use Keystore operation. Your master password is never saved. Changing the vault header or biometric enrollment requires password fallback and re-enabling.',
                    ),
                    const SizedBox(height: 16),
                    Text(
                      c.biometricEnrolled
                          ? 'Enabled for this vault'
                          : c.biometricAvailable
                          ? 'Available on this device'
                          : 'Strong biometrics are unavailable or not enrolled',
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      children: [
                        FilledButton.icon(
                          onPressed:
                              c.busy ||
                                  !c.biometricAvailable ||
                                  c.biometricEnrolled
                              ? null
                              : c.enableBiometrics,
                          icon: const Icon(Icons.fingerprint),
                          label: const Text('Enable biometrics'),
                        ),
                        OutlinedButton(
                          onPressed: c.busy || !c.biometricEnrolled
                              ? null
                              : c.disableBiometrics,
                          child: const Text('Disable'),
                        ),
                      ],
                    ),
                    if (c.error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(c.error!),
                      ),
                    const SizedBox(height: 32),
                    Text(
                      'Authenticated autofill',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _enabled
                          ? 'NULL is selected as an Android autofill service.'
                          : 'Choose NULL in Android’s autofill settings. Every fill requires unlocking and selecting a login.',
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _enableAutofill,
                      child: const Text('Open Android autofill settings'),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Chrome also requires “Autofill using another service” in its own settings. Restart Chrome if it asks.',
                    ),
                    TextButton(
                      onPressed: _chromeSettings,
                      child: const Text('Open Chrome autofill settings'),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Browsers and applications require explicit approval tied to their signing certificate. Website matching uses exact HTTPS hosts. A changed certificate requires fresh approval; unverified website claims are refused.',
                    ),
                    if (_message != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(_message!),
                      ),
                    const SizedBox(height: 28),
                    Text(
                      'Login permissions',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const Text(
                      'Approve an installed app from its system autofill prompt. You can revoke its saved permissions here.',
                    ),
                    const SizedBox(height: 16),
                  ],
                );
              }
              final item = items[index - 1], policy = item.autofill;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      for (final association in policy?.associations ?? [])
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            '${association.package}\nSHA-256 ${association.certificate}',
                          ),
                        ),
                      for (final host in policy?.additionalHosts ?? [])
                        Text('Additional host: $host'),
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton(
                            onPressed: c.busy ? null : () => _alias(item),
                            child: const Text('Approve additional host'),
                          ),
                          TextButton(
                            onPressed: c.busy || policy == null
                                ? null
                                : () => c.save(item.copyWith(autofill: null)),
                            child: const Text('Revoke all permissions'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
