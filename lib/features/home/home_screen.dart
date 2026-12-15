import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/tamam_theme.dart';
import '../../core/widgets/ornament.dart';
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

const _arabicNames = {
  'fajr': 'الفجر',
  'dhuhr': 'الظهر',
  'asr': 'العصر',
  'maghrib': 'المغرب',
  'isha': 'العشاء',
};

/// Minutes after midnight for a time such as "5:34 AM".
int? minutesOfDay(String? time) {
  final match = RegExp(r'^(\d{1,2}):(\d{2})\s*([AP])M$').firstMatch(time ?? '');
  if (match == null) return null;
  final hour = int.parse(match[1]!) % 12 + (match[3] == 'P' ? 12 : 0);
  return hour * 60 + int.parse(match[2]!);
}

/// How far through the five prayers the day is: 0 at Fajr, 4 at Isha. Null
/// before Fajr or without a schedule.
double? dayProgress(List<int?> starts, int now) {
  if (starts.contains(null) || now < starts.first!) return null;
  for (var i = 0; i < starts.length - 1; i++) {
    final from = starts[i]!;
    final to = starts[i + 1]!;
    if (now < to) return to <= from ? i + 0.0 : i + (now - from) / (to - from);
  }
  return starts.length - 1;
}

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

  Widget _hero(BuildContext context) {
    final colors = context.tamam;
    final name = _account.user?.name.trim() ?? '';
    final now = _prayerTimes.locationNow;
    final upcoming = _prayerTimes.nextPrayer;
    final keys = _prayers.keys.toList();
    final date = MaterialLocalizations.of(context).formatMediumDate(now);
    final String title;
    final String detail;
    if (upcoming != null) {
      title = _prayers[upcoming.key]!;
      detail = countdownLabel(upcoming.at.difference(now));
    } else {
      title = 'Prayer times';
      detail = _prayerTimes.isLoading ? 'Getting prayer times…' : 'Not ready';
    }
    return HeroPanel(
      child: Column(
        children: [
          Semantics(
            header: true,
            child: Text(
              name.isEmpty ? 'Assalamu alaykum' : 'Assalamu alaykum, $name',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: TamamColors.onHero,
                fontSize: 22,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$date · ${_prayerTimes.location.name}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: TamamColors.onHeroMuted,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 22),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: CustomPaint(
              painter: ArchPainter(
                gold: colors.gold,
                stops: keys.length,
                completed: {
                  for (final (index, key) in keys.indexed)
                    if (_completed.contains(key)) index,
                },
                next: upcoming == null ? null : keys.indexOf(upcoming.key),
                progress: dayProgress([
                  for (final key in keys)
                    minutesOfDay(_prayerTimes.timeFor(key)),
                ], now.hour * 60 + now.minute),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(44, 76, 44, 20),
                child: SizedBox(
                  width: double.infinity,
                  child: MergeSemantics(
                    child: Column(
                      children: [
                        if (upcoming != null)
                          ArabicText(_arabicNames[upcoming.key]!, size: 38),
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: TamamColors.onHero,
                            fontSize: 24,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          detail,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: TamamColors.onHeroMuted,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nextKey = _prayerTimes.nextPrayer?.key;
    return PageBody(
      header: _hero(context),
      children: [
        Note('${_completed.length} of 5 done today'),
        const SizedBox(height: 4),
        if (_prayerTimes.errorMessage != null) ...[
          const SizedBox(height: 8),
          Note(_prayerTimes.errorMessage!),
          TextButton(
            onPressed: _prayerTimes.isLoading ? null : _prayerTimes.refresh,
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            child: const Text('Try again'),
          ),
        ],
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
            isNext: key == nextKey,
            time: _prayerTimes.timeFor(key),
            completed: _completed.contains(key),
            onTap: _isLoading ? null : () => _toggle(key),
          ),
          if (key != _prayers.keys.last) const Divider(),
        ],
      ],
    );
  }
}

class _PrayerRow extends StatelessWidget {
  const _PrayerRow({
    required this.name,
    required this.isNext,
    required this.time,
    required this.completed,
    required this.onTap,
  });

  final String name;
  final bool isNext;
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
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              CustomPaint(
                painter: completed
                    ? StarPainter(fill: colors.accent)
                    : StarPainter(stroke: colors.gold),
                child: SizedBox.square(
                  dimension: 30,
                  child: completed
                      ? Icon(Icons.check, size: 16, color: colors.onAccent)
                      : null,
                ),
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
                      style: TextStyle(
                        color: isNext ? colors.accent : colors.muted,
                        fontSize: 17,
                        fontWeight: isNext ? FontWeight.w600 : null,
                      ),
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
