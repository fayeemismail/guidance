import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:timezone/data/latest.dart' as time_zone_data;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/theme/tamam_theme.dart';
import 'features/auth/auth_gate.dart';
import 'features/home/home_screen.dart';
import 'features/prayer_times/prayer_time_controller.dart';
import 'features/profile/profile_screen.dart';
import 'features/progress/progress_screen.dart';
import 'features/reminders/prayer_reminder_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  time_zone_data.initializeTimeZones();
  const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  if (supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty) {
    try {
      await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
    } catch (error) {
      // Prayer tracking works without an account, so never block startup.
      debugPrint('Supabase could not start: $error');
    }
  }
  runApp(const TamamApp());
}

class TamamApp extends StatelessWidget {
  const TamamApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tamam',
      debugShowCheckedModeBanner: false,
      theme: buildTamamTheme(Brightness.light),
      darkTheme: buildTamamTheme(Brightness.dark),
      // There is no app bar to set status bar icon colors, so set them here.
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value:
            (Theme.of(context).brightness == Brightness.dark
                    ? SystemUiOverlayStyle.light
                    : SystemUiOverlayStyle.dark)
                .copyWith(statusBarColor: Colors.transparent),
        child: child!,
      ),
      home: const AuthGate(child: AppShell()),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int _selectedIndex = 0;

  final _prayerTimes = PrayerTimeController.instance;
  final _reminders = PrayerReminderService.instance;

  static const _pages = [HomeScreen(), ProgressScreen(), ProfileScreen()];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _prayerTimes.addListener(_onPrayerTimesChanged);
    _prayerTimes
        .initialize()
        .then((_) async {
          await _reminders.initialize();
          await _reminders.refreshSchedule();
        })
        .catchError((Object error) {
          debugPrint('Reminders could not start: $error');
        });
  }

  void _onPrayerTimesChanged() {
    if (_reminders.initialized && _reminders.preferences.enabled) {
      _reminders.refreshSchedule();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _reminders.initialized) {
      _refreshReminders();
    }
  }

  /// Extends the rolling reminder window and notices permission changes.
  Future<void> _refreshReminders() async {
    try {
      await _reminders.refreshPermissionStatus();
      if (_reminders.preferences.enabled) await _reminders.refreshSchedule();
    } catch (error) {
      debugPrint('Reminders could not refresh: $error');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _prayerTimes.removeListener(_onPrayerTimesChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: IndexedStack(index: _selectedIndex, children: _pages),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) =>
            setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          NavigationDestination(
            icon: Icon(Icons.calendar_today_outlined),
            label: 'Progress',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
