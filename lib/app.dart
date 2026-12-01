import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/platform_features.dart';
import 'core/theme.dart';
import 'features/budget/budget_screen.dart';
import 'features/holdings/holdings_screen.dart';
import 'features/home/home_screen.dart';
import 'features/install/install_guide_screen.dart';
import 'features/onboarding/app_tour_screen.dart';
import 'features/owed/owed_screen.dart';
import 'features/settings/settings_screen.dart';
import 'state/navigation.dart';
import 'state/providers.dart';

class FinHealthApp extends ConsumerWidget {
  const FinHealthApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider).value ?? ThemeMode.system;

    return MaterialApp(
      title: 'FinHealth',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      home: const _AppEntry(),
    );
  }
}

class _AppEntry extends ConsumerStatefulWidget {
  const _AppEntry();

  @override
  ConsumerState<_AppEntry> createState() => _AppEntryState();
}

class _AppEntryState extends ConsumerState<_AppEntry> {
  bool _guideDismissed = false;

  Future<void> _completeTour() async {
    await ref.read(settingsRepositoryProvider).set('tour_completed', true);
    if (!mounted) return;
    ref.invalidate(tourCompletedProvider);
  }

  @override
  Widget build(BuildContext context) {
    if (!_guideDismissed && shouldShowIosInstallGuide) {
      return InstallGuideScreen(
        onContinue: () {
          dismissIosInstallGuide();
          setState(() => _guideDismissed = true);
        },
      );
    }

    final tour = ref.watch(tourCompletedProvider);
    return tour.when(
      loading: () => const _AppViewport(
        child: Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      error: (_, _) => const _AppViewport(child: AppShell()),
      data: (completed) => completed
          ? const _AppViewport(child: AppShell())
          : _AppViewport(child: AppTourScreen(onDone: _completeTour)),
    );
  }
}

/// The phone layout is the target. On a wide web window, keep the app in a
/// centred 480 px column with the theme background around it.
class _AppViewport extends StatelessWidget {
  const _AppViewport({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (!isWebPlatform || size.width < 600) return child;
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Center(
        child: SizedBox(
          width: 480,
          height: size.height,
          child: ClipRect(child: child),
        ),
      ),
    );
  }
}

class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  Color _tabColor(ColorScheme scheme, AppTab tab) {
    return switch (tab) {
      AppTab.home => scheme.primary,
      AppTab.budget => const Color(0xFF2F6FED),
      AppTab.owed => const Color(0xFFC08A2E),
      AppTab.holdings => const Color(0xFF0E8F6E),
      AppTab.settings => scheme.onSurfaceVariant,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(selectedTabProvider);
    final theme = Theme.of(context);
    final activeColor = _tabColor(theme.colorScheme, tab);

    return Scaffold(
      body: IndexedStack(
        index: tab.index,
        children: const [
          HomeScreen(),
          BudgetScreen(),
          OwedScreen(),
          HoldingsScreen(),
          SettingsScreen(),
        ],
      ),
      bottomNavigationBar: Theme(
        data: theme.copyWith(
          navigationBarTheme: theme.navigationBarTheme.copyWith(
            indicatorColor: activeColor.withValues(alpha: 0.16),
          ),
        ),
        child: NavigationBar(
          selectedIndex: tab.index,
          onDestinationSelected: (value) {
            ref.read(selectedTabProvider.notifier).select(AppTab.values[value]);
          },
          destinations: [
            _destination(
              color: _tabColor(theme.colorScheme, AppTab.home),
              icon: Icons.home_outlined,
              selectedIcon: Icons.home_rounded,
              label: 'Home',
              selected: tab == AppTab.home,
            ),
            _destination(
              color: _tabColor(theme.colorScheme, AppTab.budget),
              icon: Icons.calendar_month_outlined,
              selectedIcon: Icons.calendar_month_rounded,
              label: 'Budget',
              selected: tab == AppTab.budget,
            ),
            _destination(
              color: _tabColor(theme.colorScheme, AppTab.owed),
              icon: Icons.handshake_outlined,
              selectedIcon: Icons.handshake_rounded,
              label: 'Owed',
              selected: tab == AppTab.owed,
            ),
            _destination(
              color: _tabColor(theme.colorScheme, AppTab.holdings),
              icon: Icons.account_balance_wallet_outlined,
              selectedIcon: Icons.account_balance_wallet_rounded,
              label: 'Holdings',
              selected: tab == AppTab.holdings,
            ),
            _destination(
              color: _tabColor(theme.colorScheme, AppTab.settings),
              icon: Icons.settings_outlined,
              selectedIcon: Icons.settings_rounded,
              label: 'Settings',
              selected: tab == AppTab.settings,
            ),
          ],
        ),
      ),
    );
  }

  NavigationDestination _destination({
    required Color color,
    required IconData icon,
    required IconData selectedIcon,
    required String label,
    required bool selected,
  }) {
    return NavigationDestination(
      icon: Icon(icon, color: color.withValues(alpha: 0.6)),
      selectedIcon: Icon(selectedIcon, color: color),
      label: label,
    );
  }
}
