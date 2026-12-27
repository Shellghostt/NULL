import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'design/vault_theme.dart';
import 'src/auth_screen.dart';
import 'src/item_editor.dart';
import 'src/secure_clipboard.dart';
import 'src/vault_controller.dart';
import 'src/vault_screen.dart';
import 'src/vault_documents.dart';
import 'src/data_tools_screen.dart';
import 'src/sync_screen.dart';
import 'src/android_integration_screen.dart';
import 'src/autofill_app.dart';

final vaultControllerProvider = Provider<VaultController>((ref) {
  final controller = VaultController();
  unawaited(controller.start());
  ref.onDispose(controller.dispose);
  return controller;
});

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: NullApp()));
}

@pragma('vm:entry-point')
void autofillMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AutofillApp());
}

class NullApp extends ConsumerStatefulWidget {
  const NullApp({
    super.key,
    this.initialTheme = ThemeMode.dark,
    this.documents,
  });
  final ThemeMode initialTheme;
  final VaultDocuments? documents;
  @override
  ConsumerState<NullApp> createState() => _NullAppState();
}

class _NullAppState extends ConsumerState<NullApp> with WidgetsBindingObserver {
  late final VaultController _controller;
  late final GoRouter _router;
  late ThemeMode _theme;
  final _clipboard = SecureClipboard();
  late final VaultDocuments _documents;
  final _vaultKey = GlobalKey<VaultScreenState>();
  bool _privacyReady = !Platform.isAndroid;
  bool _privacyFailed = false;
  @override
  void initState() {
    super.initState();
    _theme = widget.initialTheme;
    _documents = widget.documents ?? VaultDocuments();
    _controller = ref.read(vaultControllerProvider);
    _controller.addListener(_changed);
    WidgetsBinding.instance.addObserver(this);
    SecureClipboard.channel.setMethodCallHandler((call) async {
      if (call.method == 'lock') _controller.lock();
    });
    NoTransitionPage<void> page(GoRouterState state, Widget child) =>
        NoTransitionPage<void>(key: state.pageKey, child: child);
    _router = GoRouter(
      initialLocation: '/',
      refreshListenable: _controller,
      debugLogDiagnostics: false,
      redirect: (context, state) {
        final path = state.uri.path;
        switch (_controller.stage) {
          case VaultStage.loading:
          case VaultStage.failure:
            return path == '/' ? null : '/';
          case VaultStage.setup:
            return path == '/setup' || path == '/restore' || path == '/join'
                ? null
                : '/setup';
          case VaultStage.recovery:
            return path == '/setup' ? null : '/setup';
          case VaultStage.locked:
          case VaultStage.unlocking:
            return path == '/unlock' ? null : '/unlock';
          case VaultStage.unlocked:
            if (path == '/join') return '/sync';
            return path == '/' || path == '/unlock' || path == '/setup'
                ? '/vault'
                : null;
        }
      },
      routes: [
        GoRoute(
          path: '/android',
          pageBuilder: (context, state) =>
              page(state, AndroidIntegrationScreen(controller: _controller)),
        ),
        for (final path in ['/sync', '/join'])
          GoRoute(
            path: path,
            pageBuilder: (context, state) => page(
              state,
              SyncScreen(
                controller: _controller,
                clipboard: _clipboard,
                join: path == '/join',
              ),
            ),
          ),
        GoRoute(
          path: '/tools',
          pageBuilder: (context, state) => page(
            state,
            DataToolsScreen(
              controller: _controller,
              clipboard: _clipboard,
              documents: _documents,
            ),
          ),
        ),
        GoRoute(
          path: '/restore',
          pageBuilder: (context, state) => page(
            state,
            RestoreBackupScreen(
              controller: _controller,
              clipboard: _clipboard,
              documents: _documents,
            ),
          ),
        ),
        for (final path in ['/', '/setup', '/unlock'])
          GoRoute(
            path: path,
            pageBuilder: (context, state) => page(
              state,
              AuthScreen(
                controller: _controller,
                documents: _documents,
                clipboard: _clipboard,
                onTheme: _toggleTheme,
              ),
            ),
          ),
        GoRoute(
          path: '/vault',
          pageBuilder: (context, state) => page(
            state,
            VaultScreen(
              key: _vaultKey,
              initialItemId: state.uri.queryParameters['item'],
              controller: _controller,
              clipboard: _clipboard,
              onTheme: _toggleTheme,
            ),
          ),
        ),
        GoRoute(
          path: '/edit/:id',
          pageBuilder: (context, state) => page(
            state,
            ItemEditor(
              controller: _controller,
              clipboard: _clipboard,
              id: state.pathParameters['id']!,
              initialType: state.uri.queryParameters['type'] ?? 'login',
            ),
          ),
        ),
      ],
      errorBuilder: (context, state) => Scaffold(
        body: Center(
          child: FilledButton(
            onPressed: () => _router.go('/'),
            child: const Text('Return to NULL'),
          ),
        ),
      ),
    );
    unawaited(_checkPlatformPrivacy());
  }

  Future<void> _checkPlatformPrivacy() async {
    try {
      final status = await SecureClipboard.channel
          .invokeMapMethod<String, dynamic>('getPrivacyStatus');
      if (!mounted) return;
      if (Platform.isAndroid) {
        setState(() {
          _privacyReady = status?['screenshotsBlocked'] == true;
          _privacyFailed = !_privacyReady;
        });
      } else {
        _controller.setPlatformLockAvailability(
          status?['sessionLockNotifications'] == true,
        );
      }
    } catch (_) {
      if (!mounted) return;
      if (Platform.isAndroid) {
        setState(() => _privacyFailed = true);
      } else {
        _controller.setPlatformLockAvailability(false);
      }
    }
  }

  void _toggleTheme() => setState(
    () => _theme = _theme == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark,
  );
  void _changed() {
    if (!_controller.isUnlocked) unawaited(_clipboard.clearOwned());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _controller.lock();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_changed);
    SecureClipboard.channel.setMethodCallHandler(null);
    _clipboard.dispose();
    if (widget.documents == null) _documents.dispose();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    return MaterialApp.router(
      title: 'NULL',
      debugShowCheckedModeBanner: false,
      routerConfig: _router,
      theme: vaultTheme(dark: false, phone: false),
      darkTheme: vaultTheme(dark: true, phone: false),
      themeMode: _theme,
      themeAnimationDuration: reduce ? Duration.zero : VaultDesign.duration,
      builder: (context, child) => LayoutBuilder(
        builder: (context, box) {
          final dark = Theme.of(context).brightness == Brightness.dark;
          return Theme(
            data: vaultTheme(
              dark: dark,
              phone: box.maxWidth <= VaultDesign.phoneBreakpoint,
            ),
            child: !_privacyReady
                ? Scaffold(
                    body: SafeArea(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: _privacyFailed
                              ? const Text(
                                  'Screen protection is unavailable. Close NULL and try again.',
                                )
                              : const CircularProgressIndicator(),
                        ),
                      ),
                    ),
                  )
                : Listener(
                    onPointerDown: (_) => _controller.touch(),
                    onPointerSignal: (_) => _controller.touch(),
                    child: CallbackShortcuts(
                      bindings: {
                        const SingleActivator(
                          LogicalKeyboardKey.keyL,
                          control: true,
                        ): _controller.lock,
                        const SingleActivator(
                          LogicalKeyboardKey.keyL,
                          meta: true,
                        ): _controller.lock,
                        const SingleActivator(
                          LogicalKeyboardKey.keyK,
                          control: true,
                        ): () =>
                            _vaultKey.currentState?.focusSearch(),
                        const SingleActivator(
                          LogicalKeyboardKey.keyK,
                          meta: true,
                        ): () =>
                            _vaultKey.currentState?.focusSearch(),
                        const SingleActivator(
                          LogicalKeyboardKey.keyN,
                          control: true,
                        ): () =>
                            _vaultKey.currentState?.newItem(),
                        const SingleActivator(
                          LogicalKeyboardKey.keyN,
                          meta: true,
                        ): () =>
                            _vaultKey.currentState?.newItem(),
                      },
                      child: Focus(
                        onKeyEvent: (node, event) {
                          if (event is KeyDownEvent) _controller.touch();
                          return KeyEventResult.ignored;
                        },
                        child: child ?? const SizedBox.shrink(),
                      ),
                    ),
                  ),
          );
        },
      ),
    );
  }
}
