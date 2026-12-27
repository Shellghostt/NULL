import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:null_core/null_core.dart';

import '../design/vault_theme.dart';
import 'auth_screen.dart';
import 'secure_clipboard.dart';
import 'vault_controller.dart';
import 'vault_documents.dart';

/// Separate authenticated activity/isolate. No unlocked main-window cache,
/// plaintext intent extra or persistent credential snapshot is reused.
class AutofillApp extends StatefulWidget {
  const AutofillApp({super.key, this.controller});
  final VaultController? controller;
  @override
  State<AutofillApp> createState() => _AutofillAppState();
}

class _AutofillAppState extends State<AutofillApp> with WidgetsBindingObserver {
  static const _channel = MethodChannel('null/autofill_request');
  late final _controller = widget.controller ?? VaultController();
  final _clipboard = SecureClipboard(), _documents = VaultDocuments();
  final _navigatorKey = GlobalKey<NavigatorState>();
  DialogRoute<bool>? _approvalRoute;
  AutofillTarget? _target;
  bool _privacy = false, _approve = false, _working = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_changed);
    SecureClipboard.channel.setMethodCallHandler((call) async {
      if (call.method == 'lock') _controller.lock();
    });
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      final privacy = await SecureClipboard.channel
          .invokeMapMethod<String, dynamic>('getPrivacyStatus');
      if (privacy?['screenshotsBlocked'] != true) {
        throw const VaultDataException();
      }
      final data = await _channel.invokeMapMethod<String, dynamic>(
        'getRequest',
      );
      if (data == null || data.length != 5) throw const VaultDataException();
      final target = AutofillTarget(
        package: data['package'] as String,
        certificate: data['certificate'] as String,
        browser: data['browser'] as bool,
        host: data['host'] as String?,
        websiteVerified: data['websiteVerified'] == true,
      );
      if (!mounted) return;
      setState(() {
        _privacy = true;
        _target = target;
      });
      await _controller.start();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'This request expired or its identity could not be checked. Return to the app and retry.',
        );
      }
    }
  }

  void _changed() {
    if (!_controller.isUnlocked) {
      final route = _approvalRoute;
      _approvalRoute = null;
      if (route != null && route.isActive) {
        _navigatorKey.currentState?.removeRoute(route, false);
      }
    }
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _controller.lock();
    }
  }

  Future<void> _cancel() async {
    _controller.lock();
    try {
      await _channel.invokeMethod<void>('cancel');
    } catch (_) {}
  }

  Future<void> _fill(BuildContext dialogContext, VaultItem selected) async {
    if (!_controller.isUnlocked || _working) return;
    final epoch = _controller.viewGeneration, target = _target!;
    setState(() => _working = true);
    try {
      if (!AutofillMatcher.matches(selected, target)) {
        if (!AutofillMatcher.canAssociate(selected, target)) {
          throw const VaultDataException();
        }
        final approval = DialogRoute<bool>(
          context: dialogContext,
          builder: (context) => AlertDialog(
            title: const Text('Approve this signed application?'),
            content: SingleChildScrollView(
              child: Text(
                'Allow ${target.package} to receive the username and password from “${selected.title}”?\n\n${target.browser ? 'This approves this browser for this login’s exact website.' : 'Only approve an application you trust.'}\n\nSigning certificate SHA-256:\n${target.certificate}\n\nA changed signing certificate will require approval again.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Approve and fill'),
              ),
            ],
          ),
        );
        _approvalRoute = approval;
        final allowed =
            await Navigator.of(dialogContext).push<bool>(approval) ?? false;
        if (identical(_approvalRoute, approval)) _approvalRoute = null;
        if (!allowed ||
            epoch != _controller.viewGeneration ||
            !_controller.isUnlocked) {
          return;
        }
        final old = selected.autofill;
        final updated = selected.copyWith(
          autofill: AutofillPolicy(
            associations: [
              ...old?.associations.where(
                    (v) =>
                        v.package != target.package ||
                        v.browser != target.browser,
                  ) ??
                  [],
              target.association,
            ],
            additionalHosts: old?.additionalHosts ?? [],
          ),
        );
        if (!await _controller.save(updated)) throw const VaultDataException();
      }
      if (epoch != _controller.viewGeneration || !_controller.isUnlocked) {
        return;
      }
      final item = _controller.items.where((v) => v.id == selected.id).first;
      if (!AutofillMatcher.matches(item, target)) {
        throw const VaultDataException();
      }
      final username = item.fields['username'] ?? '',
          password = item.fields['password']!;
      _controller
          .lock(); // Dispose vault keys before handing the dataset to Android.
      await _channel.invokeMethod<bool>('complete', {
        'username': username,
        'password': password,
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Nothing was filled. The request changed or expired; return to the app and retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_changed);
    _controller.dispose();
    _clipboard.dispose();
    _documents.dispose();
    SecureClipboard.channel.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    navigatorKey: _navigatorKey,
    title: 'NULL autofill',
    debugShowCheckedModeBanner: false,
    theme: vaultTheme(dark: true, phone: true),
    home: Builder(
      builder: (context) {
        if (_error != null || !_privacy || _target == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('NULL autofill')),
            body: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Text(_error ?? 'Checking the application identity…'),
                  TextButton(onPressed: _cancel, child: const Text('Cancel')),
                ],
              ),
            ),
          );
        }
        if (!_controller.isUnlocked) {
          if (_controller.stage == VaultStage.setup ||
              _controller.stage == VaultStage.recovery ||
              _controller.stage == VaultStage.failure) {
            return Scaffold(
              appBar: AppBar(title: const Text('NULL autofill')),
              body: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const Text(
                      'Open NULL normally and create or connect a vault before using autofill.',
                    ),
                    TextButton(onPressed: _cancel, child: const Text('Cancel')),
                  ],
                ),
              ),
            );
          }
          return PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, result) {
              if (!didPop) unawaited(_cancel());
            },
            child: AuthScreen(
              controller: _controller,
              clipboard: _clipboard,
              documents: _documents,
              onTheme: () {},
            ),
          );
        }
        final target = _target!,
            items = _controller.items
                .where(
                  (item) => _approve
                      ? AutofillMatcher.canAssociate(item, target)
                      : AutofillMatcher.matches(item, target),
                )
                .toList();
        return Scaffold(
          appBar: AppBar(
            title: const Text('Choose a login'),
            leading: IconButton(
              onPressed: _cancel,
              tooltip: 'Cancel autofill',
              icon: const Icon(Icons.close),
            ),
          ),
          body: ListView.builder(
            padding: const EdgeInsets.all(24),
            itemCount: items.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      target.host ?? target.package,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text('Application: ${target.package}'),
                    const SizedBox(height: 12),
                    const Text(
                      'Only the selected username and password will be sent. Nothing is copied to the clipboard.',
                    ),
                    if (!target.browser &&
                        target.host != null &&
                        !target.websiteVerified)
                      const Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: Text(
                          'This application’s website association could not be verified. Autofill is unavailable for this request.',
                        ),
                      ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _approve,
                      onChanged: _working
                          ? null
                          : (value) =>
                                setState(() => _approve = value ?? false),
                      title: const Text(
                        'Choose a login to approve for this application',
                      ),
                    ),
                    if (items.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'No approved login matches this request. Add the exact website in NULL or explicitly approve an eligible login.',
                        ),
                      ),
                    if (_working && _approvalRoute == null)
                      const LinearProgressIndicator(),
                  ],
                );
              }
              final item = items[index - 1];
              return Card(
                child: ListTile(
                  title: Text(item.title),
                  subtitle: Text(item.fields['username'] ?? ''),
                  trailing: const Icon(Icons.arrow_forward),
                  onTap: _working ? null : () => _fill(context, item),
                ),
              );
            },
          ),
        );
      },
    ),
  );
}
