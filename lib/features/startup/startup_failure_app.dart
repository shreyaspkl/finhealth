import 'package:material_ui/material_ui.dart';

/// Shown when the local database cannot be opened, instead of a blank screen.
/// Web storage can fail or stall (iOS Home Screen web apps, private browsing,
/// evicted site data), and without this the app would sit on the loading dot.
class StartupFailureApp extends StatelessWidget {
  const StartupFailureApp({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F6B5C)),
        useMaterial3: true,
      ),
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 24),
                const Text(
                  'FinHealth could not open its local database',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Your saved data is untouched. Close this tab, reopen the app '
                  'and try again. If it keeps happening, export a backup from '
                  'the device that still opens and reinstall the app.',
                ),
                const SizedBox(height: 20),
                SelectableText(
                  message,
                  style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
