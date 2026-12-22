import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:null_core/null_core.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const NullApp());
}

Future<FoundationReport> _checkNativeSetup() async {
  final directory = await getApplicationSupportDirectory();
  return checkFoundation(File(path.join(directory.path, 'foundation.sqlite')));
}

class NullApp extends StatefulWidget {
  const NullApp({super.key, this.check = _checkNativeSetup});

  final Future<FoundationReport> Function() check;

  @override
  State<NullApp> createState() => _NullAppState();
}

class _NullAppState extends State<NullApp> {
  late final Future<FoundationReport> _report = widget.check();

  @override
  Widget build(BuildContext context) {
    // Temporary foundation shell. Final tokens and fonts await design approval.
    return WidgetsApp(
      title: 'NULL',
      color: const Color(0xFF202020),
      debugShowCheckedModeBanner: false,
      builder: (context, child) => ColoredBox(
        color: const Color(0xFF202020),
        child: DefaultTextStyle(
          style: const TextStyle(color: Color(0xFFF4F4F4), fontSize: 18),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('NULL', style: TextStyle(fontSize: 40)),
                      const SizedBox(height: 24),
                      FutureBuilder<FoundationReport>(
                        future: _report,
                        builder: (context, snapshot) => Semantics(
                          liveRegion: true,
                          child: Text(
                            snapshot.hasError
                                ? 'Setup could not finish. Close NULL and try again.'
                                : snapshot.hasData &&
                                      snapshot.data!.storageReady
                                ? 'Setup ready'
                                : 'Checking setup…',
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Password storage is not available in this preview.',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
