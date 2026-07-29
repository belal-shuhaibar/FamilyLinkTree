import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter/services.dart';
import 'theme/app_theme.dart';
import 'screens/splash_screen.dart';
import 'services/share_service.dart';
import 'app_state.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  runApp(const FamilyLinkApp());
}

class FamilyLinkApp extends StatefulWidget {
  const FamilyLinkApp({super.key});
  @override
  State<FamilyLinkApp> createState() => _FamilyLinkAppState();
}

class _FamilyLinkAppState extends State<FamilyLinkApp> {
  static const _channel = MethodChannel('com.familylink/file_import');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await appState.loadMembers();
      // Check for file opened at startup (cold start).
      _checkForPendingImport();
      // Listen for files received while app is already running
      // (e.g. user taps .familylink from WhatsApp while app is open).
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'onFileReceived') {
          final path = call.arguments as String?;
          if (path != null && mounted) {
            await _showImportDialog(path);
          }
        }
      });
    });
  }

  /// Asks MainActivity if there is a file waiting to be imported.
  Future<void> _checkForPendingImport() async {
    try {
      final path = await _channel.invokeMethod<String>('getPendingFile');
      if (path != null && mounted) {
        _showImportDialog(path);
      }
    } catch (_) {
      // No pending file or channel not ready yet.
    }
  }

  /// Shows a dialog asking the user whether to replace or merge
  /// their existing tree with the incoming file.
  Future<void> _showImportDialog(String filePath) async {
    final ctx = navigatorKey.currentContext;
    if (ctx == null) return;

    final mode = await showDialog<bool>(
      context: ctx,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Import Family Tree'),
        content: const Text(
          'A FamilyLink tree file was received.\n\n'
          'How would you like to import it?\n\n'
          '• Replace — clears your current tree\n'
          '• Merge — adds to your existing tree',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: const Text('Merge'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Replace'),
          ),
        ],
      ),
    );

    if (mode == null) return;

    try {
      final count = await ShareService.importFromPath(
          filePath, mergeMode: mode);
      if (ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
          content: Text('Imported $count members successfully!'),
          backgroundColor: Colors.green,
        ));
      }
    } catch (e) {
      if (ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
          content: Text(
            'Could not import file — '
            'make sure it is a valid FamilyLink Tree export.',
          ),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 4),
        ));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FamilyLink Tree',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      navigatorKey: navigatorKey,
      home: const SplashScreen(),
    );
  }
}

/// Global navigator key so we can show dialogs from outside widget tree.
final navigatorKey = GlobalKey<NavigatorState>();
