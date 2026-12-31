import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'models/hifz_models.dart';
import 'screens/home_dashboard_screen.dart';
import 'screens/notes_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/section_detail_screen.dart';
import 'services/app_state.dart';
import 'services/database_service.dart';
import 'services/notification_service.dart';
import 'services/quran_repository.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repo = await QuranRepository.loadFromBundle();
  final db = DatabaseService();
  final notifications = LocalNotificationGateway();
  final state = AppState(
    db: db,
    repo: repo,
    notifications: notifications,
  );
  await state.initialize();

  runApp(MurajaahApp(state: state));
}

class MurajaahApp extends StatelessWidget {
  final AppState state;

  const MurajaahApp({super.key, required this.state});

  ThemeMode _toThemeMode(AppThemePreference pref) {
    switch (pref) {
      case AppThemePreference.light:
        return ThemeMode.light;
      case AppThemePreference.dark:
        return ThemeMode.dark;
      case AppThemePreference.system:
        return ThemeMode.system;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        return MaterialApp(
          title: 'Muraja\'ah',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: _toThemeMode(state.themePreference),
          home: state.isLoading
              ? Builder(
                  builder: (ctx) => Scaffold(
                    body: Center(
                      child: CircularProgressIndicator(
                        color: AppColors.of(ctx).emerald,
                      ),
                    ),
                  ),
                )
              : (!state.hasOnboarded
                  ? OnboardingScreen(state: state)
                  : MainShell(state: state)),
        );
      },
    );
  }
}

class MainShell extends StatefulWidget {
  final AppState state;

  const MainShell({super.key, required this.state});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.state.requestNotificationPermissionsIfNeeded();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.state.refreshState();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      widget.state.flushPendingAutoBackup();
    }
  }

  Future<bool> _confirmExit() async {
    final c = AppColors.of(context);
    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: c.border),
        ),
        title: const Text('Exit Muraja\'ah?'),
        content: const Text('Your progress is saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Stay'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Exit'),
          ),
        ],
      ),
    );
    return shouldExit == true;
  }

  (IconData, IconData) _iconsForSection(HifzSection section) {
    switch (section) {
      case HifzSection.sabaq:
        return (Icons.auto_stories_outlined, Icons.auto_stories);
      case HifzSection.sabqi:
        return (Icons.repeat_outlined, Icons.repeat);
      case HifzSection.manzil:
        return (Icons.layers_outlined, Icons.layers);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final sections = widget.state.enabledSections;
    final pages = <Widget>[
      HomeDashboardScreen(
        state: widget.state,
        onSelectTab: (idx) {
          final maxIdx = sections.length + 1;
          setState(() => _selectedIndex = idx.clamp(0, maxIdx));
        },
      ),
      ...sections.map(
        (section) => SectionDetailScreen(
          state: widget.state,
          section: section,
        ),
      ),
      NotesScreen(state: widget.state),
    ];

    final safeIndex = _selectedIndex.clamp(0, pages.length - 1);

    final destinations = <NavigationDestination>[
      NavigationDestination(
        icon: const Icon(Icons.dashboard_outlined),
        selectedIcon: Icon(Icons.dashboard, color: c.emerald),
        label: 'Home',
      ),
      ...sections.map((section) {
        final (icon, selectedIcon) = _iconsForSection(section);
        return NavigationDestination(
          icon: Icon(icon),
          selectedIcon: Icon(selectedIcon, color: c.emerald),
          label: section.title,
        );
      }),
      NavigationDestination(
        icon: const Icon(Icons.note_alt_outlined),
        selectedIcon: Icon(Icons.note_alt, color: c.emerald),
        label: 'Notes',
      ),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (safeIndex != 0) {
          setState(() => _selectedIndex = 0);
          return;
        }
        final exit = await _confirmExit();
        if (exit) {
          await SystemNavigator.pop();
        }
      },
      child: Scaffold(
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: KeyedSubtree(
            key: ValueKey('tab_${safeIndex}_${sections.map((s) => s.id).join()}'),
            child: pages[safeIndex],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: safeIndex,
          backgroundColor: c.surface,
          indicatorColor: c.emeraldLight,
          onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
          destinations: destinations,
        ),
      ),
    );
  }
}
