import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/tamam_theme.dart';
import '../../core/widgets/page_body.dart';
import '../auth/account_service.dart';
import '../prayer_times/prayer_time_controller.dart';
import '../prayers/data/prayer_history_store.dart';
import '../prayers/data/prayer_sync_service.dart';
import '../reminders/prayer_reminder_service.dart';

const _prayers = {
  'fajr': 'Fajr',
  'dhuhr': 'Dhuhr',
  'asr': 'Asr',
  'maghrib': 'Maghrib',
  'isha': 'Isha',
};

/// For example "in 2 h 5 min". Rounds up so it never reads zero early.
String countdownLabel(Duration remaining) {
  final minutes = (remaining.inSeconds / 60).ceil().clamp(1, 2880);
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  if (hours == 0) return 'in $rest min';
  return rest == 0 ? 'in $hours h' : 'in $hours h $rest min';
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final _account = AccountService.instance;
  final _store = PrayerHistoryStore.instance;
  final _prayerTimes = PrayerTimeController.instance;
  final Set<String> _completed = {};
  final Set<String> _saving = {};
  late DateTime _loadedDate;
  bool _isLoading = true;
  bool _failed = false;
  String _ownerId = '';
  int _loadId = 0;
  StreamSubscription<void>? _accountSubscription;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ownerId = _account.user?.id ?? '';
    _accountSubscription = _account.changes.listen((_) => _onAccountChanged());
    if (_ownerId.isNotEmpty) _claimAndSync(_ownerId);
    _loadedDate = _prayerTimes.locationNow;
    _store.changes.addListener(_load);
    _prayerTimes.addListener(_onPrayerTimesChanged);
    // Keeps the countdown, the next prayer and the calendar day current.
    _ticker = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _onPrayerTimesChanged(),
    );
    _prayerTimes.initialize();
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    _accountSubscription?.cancel();
    _store.changes.removeListener(_load);
    _prayerTimes.removeListener(_onPrayerTimesChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _prayerTimes.refreshIfNeeded();
    if (_ownerId.isNotEmpty) {
      PrayerSyncService.instance.syncCurrentUser().catchError((_) {});
    }
    _load();
  }

  Future<void> _onAccountChanged() async {
    final id = _account.user?.id ?? '';
    if (id == _ownerId) {
      if (mounted) setState(() {}); // The name may have changed.
      return;
    }
    _ownerId = id;
    await _load();
    if (id.isNotEmpty) await _claimAndSync(id);
  }

  /// Moves check-ins made before signing in to the account, then syncs. Both
  /// report through the store's changes, which reloads this screen.
  Future<void> _claimAndSync(String id) async {
    try {
      await _store.claimGuestRows(id);
      await PrayerSyncService.instance.syncCurrentUser();
    } catch (_) {
      // Offline: the next check-in or resume tries again.
    }
    try {
      await PrayerReminderService.instance.refreshSchedule(ownerId: id);
    } catch (_) {}
  }

  void _onPrayerTimesChanged() {
    if (!mounted) return;
    if (PrayerHistoryStore.dateKey(_prayerTimes.locationNow) !=
        PrayerHistoryStore.dateKey(_loadedDate)) {
      _load();
    }
    setState(() {});
  }

  Future<void> _load() async {
    final loadId = ++_loadId;
    try {
      final today = _prayerTimes.locationNow;
      final completed = await _store.completedPrayersForDay(
        today,
        ownerId: _ownerId,
      );
      if (!mounted || loadId != _loadId) return;
      setState(() {
        _loadedDate = today;
        for (final prayer in _prayers.keys) {
          // A check-in still being saved is newer than what was read.
          if (_saving.contains(prayer)) continue;
          completed.contains(prayer)
              ? _completed.add(prayer)
              : _completed.remove(prayer);
        }
        _failed = false;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted || loadId != _loadId) return;
      setState(() {
        _failed = true;
        _isLoading = false;
      });
    }
  }

  Future<void> _toggle(String prayer) async {
    if (PrayerHistoryStore.dateKey(_prayerTimes.locationNow) !=
        PrayerHistoryStore.dateKey(_loadedDate)) {
      await _load();
    }
    if (!mounted || _isLoading || _saving.contains(prayer)) return;
    final today = _prayerTimes.locationNow;
    final ownerId = _ownerId;
    final completed = !_completed.contains(prayer);
    void show(bool value) =>
        value ? _completed.add(prayer) : _completed.remove(prayer);
    setState(() {
      show(completed);
      _saving.add(prayer);
    });
    try {
      await _store.setPrayerCompleted(
        date: today,
        prayerKey: prayer,
        completed: completed,
        ownerId: ownerId,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        show(!completed);
        _saving.remove(prayer);
      });
      showMessage(context, 'Could not save. Please try again.');
      return;
    }
    if (mounted) setState(() => _saving.remove(prayer));
    try {
      await PrayerReminderService.instance.onPrayerCheckinChanged(
        date: today,
        prayerKey: prayer,
        completed: completed,
        ownerId: ownerId,
      );
    } catch (_) {}
    if (ownerId.isNotEmpty) {
      PrayerSyncService.instance.syncCurrentUser().catchError((_) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tamam;
    final name = _account.user?.name.trim() ?? '';
    final upcoming = _prayerTimes.nextPrayer;
    final date = MaterialLocalizations.of(context)
        .formatMediumDate(_prayerTimes.locationNow);
    return PageBody(
      children: [
        PageTitle(
          name.isEmpty ? 'Assalamu alaykum' : 'Assalamu alaykum, $name',
        ),
        const SizedBox(height: 4),
        Note('$date · ${_prayerTimes.location.name}'),
        const SizedBox(height: 28),
        if (upcoming != null)
          Text(
            '${_prayers[upcoming.key]} ${countdownLabel(upcoming.at.difference(_prayerTimes.locationNow))}',
            style: TextStyle(
              color: colors.accent,
              fontSize: 18,
              fontWeight: FontWeight.w500,
            ),
          )
        else if (_prayerTimes.isLoading)
          const Note('Getting prayer times…'),
        if (_prayerTimes.errorMessage != null) ...[
          const SizedBox(height: 8),
          Note(_prayerTimes.errorMessage!),
          TextButton(
            onPressed: _prayerTimes.isLoading ? null : _prayerTimes.refresh,
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            child: const Text('Try again'),
          ),
        ],
        const SizedBox(height: 12),
        if (_failed) ...[
          const Note('Your prayer history could not be opened.'),
          TextButton(
            onPressed: _load,
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            child: const Text('Retry'),
          ),
        ],
        for (final MapEntry(:key, value: label) in _prayers.entries) ...[
          _PrayerRow(
            name: label,
            time: _prayerTimes.timeFor(key),
            completed: _completed.contains(key),
            onTap: _isLoading ? null : () => _toggle(key),
          ),
          const Divider(),
        ],
        const SizedBox(height: 16),
        Note('${_completed.length} of 5 done today'),
      ],
    );
  }
}

class _PrayerRow extends StatelessWidget {
  const _PrayerRow({
    required this.name,
    required this.time,
    required this.completed,
    required this.onTap,
  });

  final String name;
  final String? time;
  final bool completed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.tamam;
    return Semantics(
      checked: completed,
      enabled: onTap != null,
      label: time == null ? name : '$name, $time',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Row(
            children: [
              Icon(
                completed ? Icons.check_circle : Icons.circle_outlined,
                color: completed ? colors.accent : colors.muted,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 12,
                  children: [
                    Text(
                      name,
                      style: TextStyle(color: colors.text, fontSize: 17),
                    ),
                    Text(
                      time ?? '--',
                      style: TextStyle(color: colors.muted, fontSize: 17),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
