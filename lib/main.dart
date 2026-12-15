import 'dart:convert';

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
  await _startSupabase();
  runApp(const TamamApp());
}

/// Prayer tracking works without an account, so this never blocks startup.
Future<void> _startSupabase() async {
  try {
    // Git ignores this file, so a fresh checkout may not have it.
    final settings = jsonDecode(
      await rootBundle.loadString('config/supabase.json'),
    );
    await Supabase.initialize(
      url: settings['SUPABASE_URL'] as String,
      publishableKey: settings['SUPABASE_PUBLISHABLE_KEY'] as String,
    );
  } catch (error) {
    debugPrint('Accounts are off. Check config/supabase.json: $error');
  }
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
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: heroOverlayStyle,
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
      // Page headers paint behind the status bar themselves.
      body: SafeArea(
        top: false,
        child: IndexedStack(index: _selectedIndex, children: _pages),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: context.tamam.line)),
        ),
        position: DecorationPosition.foreground,
        child: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: (index) =>
              setState(() => _selectedIndex = index),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.calendar_month_outlined),
              selectedIcon: Icon(Icons.calendar_month),
              label: 'Progress',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}
