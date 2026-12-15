import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'features/prayers/data/prayer_history_store.dart';
import 'features/prayers/data/prayer_sync_service.dart';
import 'features/prayer_times/prayer_time_controller.dart';
import 'features/reminders/prayer_reminder_service.dart';

const _forest = Color(0xFF163D32);
const _ink = Color(0xFF102A24);
const _mutedInk = Color(0xFF69736E);
const _gold = Color(0xFFB69A5A);
const _goldWash = Color(0x1FB69A5A);

class HomePlaceholder extends StatefulWidget {
  const HomePlaceholder({super.key});

  @override
  State<HomePlaceholder> createState() => _HomePlaceholderState();
}

class _HomePlaceholderState extends State<HomePlaceholder>
    with WidgetsBindingObserver {
  final _prayers = <_PrayerSample>[
    _PrayerSample('fajr', 'Fajr', Icons.nightlight_outlined),
    _PrayerSample('dhuhr', 'Dhuhr', Icons.wb_sunny_outlined),
    _PrayerSample('asr', 'Asr', Icons.light_mode_outlined),
    _PrayerSample('maghrib', 'Maghrib', Icons.wb_twilight_rounded),
    _PrayerSample('isha', 'Isha', Icons.dark_mode_outlined),
  ];

  final _historyStore = PrayerHistoryStore.instance;
  final _prayerTimes = PrayerTimeController.instance;
  final Set<String> _savingPrayerKeys = {};
  late PrayerMonthSummary _monthSummary;
  late DateTime _loadedDate;
  bool _isLoading = true;
  String? _loadError;
  String _ownerId = '';
  StreamSubscription<AuthState>? _authSubscription;
  Timer? _ticker;

  int get _done => _prayers.where((prayer) => prayer.completed).length;

  String get _dateLabel {
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final now = _prayerTimes.locationNow;
    return '${weekdays[now.weekday - 1]}, ${months[now.month - 1]} ${now.day}';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    try {
      _ownerId = Supabase.instance.client.auth.currentUser?.id ?? '';
      _authSubscription = Supabase.instance.client.auth.onAuthStateChange
          .listen((state) async {
            final id = state.session?.user.id ?? '';
            if (id == _ownerId) return;
            if (id.isNotEmpty) await _historyStore.claimGuestRows(id);
            if (!mounted) return;
            setState(() => _ownerId = id);
            if (id.isNotEmpty) {
              try {
                await PrayerSyncService.instance.syncCurrentUser();
              } catch (_) {}
            }
            await PrayerReminderService.instance.refreshSchedule(ownerId: id);
            await _loadHistory();
          });
      if (_ownerId.isNotEmpty) {
        _historyStore
            .claimGuestRows(_ownerId)
            .then((_) => PrayerSyncService.instance.syncCurrentUser())
            .catchError((_) {});
      }
    } catch (_) {}
    _loadedDate = _prayerTimes.locationNow;
    _monthSummary = _emptyMonthSummary(_loadedDate);
    _prayerTimes.addListener(_onPrayerTimesChanged);
    // Keeps the countdown, the next prayer and the calendar day current.
    _ticker = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _onPrayerTimesChanged(),
    );
    _prayerTimes.initialize();
    _loadHistory();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    _authSubscription?.cancel();
    _prayerTimes.removeListener(_onPrayerTimesChanged);
    super.dispose();
  }

  void _onPrayerTimesChanged() {
    if (!mounted) return;
    final now = _prayerTimes.locationNow;
    if (PrayerHistoryStore.dateKey(now) !=
        PrayerHistoryStore.dateKey(_loadedDate)) {
      _loadHistory();
    }
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _prayerTimes.refreshIfNeeded();
      if (_ownerId.isNotEmpty) {
        PrayerSyncService.instance.syncCurrentUser().catchError((_) {});
      }
      _loadHistory();
    }
  }

  PrayerMonthSummary _emptyMonthSummary(DateTime date) {
    return PrayerMonthSummary(
      completeDays: 0,
      checkedPrayers: 0,
      daysInMonth: DateTime(date.year, date.month + 1, 0).day,
    );
  }

  Future<void> _loadHistory() async {
    if (mounted && !_isLoading) setState(() => _isLoading = true);
    try {
      final today = _prayerTimes.locationNow;
      final completed = await _historyStore.completedPrayersForDay(
        today,
        ownerId: _ownerId,
      );
      final summary = await _historyStore.summaryForMonth(
        today,
        ownerId: _ownerId,
      );
      if (!mounted) return;
      setState(() {
        _loadedDate = today;
        for (final prayer in _prayers) {
          prayer.completed = completed.contains(prayer.key);
        }
        _monthSummary = summary;
        _loadError = null;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadError = 'Your local prayer history could not be opened.';
        _isLoading = false;
      });
    }
  }

  Future<void> _togglePrayer(_PrayerSample prayer) async {
    var today = _prayerTimes.locationNow;
    if (PrayerHistoryStore.dateKey(today) !=
        PrayerHistoryStore.dateKey(_loadedDate)) {
      await _loadHistory();
      today = _prayerTimes.locationNow;
    }
    if (_isLoading || _savingPrayerKeys.contains(prayer.key)) return;

    final completed = !prayer.completed;
    setState(() {
      prayer.completed = completed;
      _savingPrayerKeys.add(prayer.key);
    });

    try {
      await _historyStore.setPrayerCompleted(
        date: today,
        prayerKey: prayer.key,
        completed: completed,
        ownerId: _ownerId,
      );
      await PrayerReminderService.instance.onPrayerCheckinChanged(
        date: today,
        prayerKey: prayer.key,
        completed: completed,
        ownerId: _ownerId,
      );
      final summary = await _historyStore.summaryForMonth(
        today,
        ownerId: _ownerId,
      );
      if (_ownerId.isNotEmpty) {
        try {
          await PrayerSyncService.instance.syncCurrentUser();
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() => _monthSummary = summary);
    } catch (_) {
      if (!mounted) return;
      setState(() => prayer.completed = !completed);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save that prayer check-in.')),
      );
    } finally {
      if (mounted) setState(() => _savingPrayerKeys.remove(prayer.key));
    }
  }

  @override
  Widget build(BuildContext context) {
    final upcoming = _prayerTimes.nextPrayer;
    final nextPrayer = upcoming == null
        ? null
        : _prayers.firstWhere((prayer) => prayer.key == upcoming.key);
    return Stack(
      children: [
        const Positioned.fill(
          child: IgnorePointer(child: CustomPaint(painter: _ParchmentDots())),
        ),
        SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _BrandMark(),
                  const SizedBox(height: 30),
                  Center(
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: _goldWash,
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(
                              color: _gold.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.wb_twilight_rounded,
                                size: 14,
                                color: _gold,
                              ),
                              const SizedBox(width: 7),
                              Text(
                                'A MOMENT OF PEACE',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: _forest,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.1,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Assalamu alaykum',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(
                                color: _ink,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.6,
                              ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          'A gentle rhythm for your day.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: _mutedInk),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _dateLabel.toUpperCase(),
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: _gold,
                                letterSpacing: 1.0,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (_loadError != null)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF8EC),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE8D7B2)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _loadError!,
                              style: const TextStyle(color: _ink, fontSize: 13),
                            ),
                          ),
                          TextButton(
                            onPressed: _loadHistory,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  _NextPrayerCard(
                    name: nextPrayer?.name ?? '--',
                    time: upcoming == null
                        ? '--'
                        : _prayerTimes.timeFor(
                                upcoming.key,
                                date: upcoming.at,
                              ) ??
                              '--',
                    countdown: upcoming == null
                        ? null
                        : countdownLabel(
                            upcoming.at.difference(_prayerTimes.locationNow),
                          ),
                    locationName: _prayerTimes.location.name,
                    timeZoneId:
                        _prayerTimes.timeZoneId ??
                        _prayerTimes.location.timeZoneId,
                    status:
                        _prayerTimes.errorMessage ??
                        _prayerTimes.lastUpdatedLabel ??
                        (_prayerTimes.isLoading
                            ? 'Downloading prayer times…'
                            : 'No prayer times saved yet.'),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          "Today's prayers",
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: _ink,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                      Text(
                        '$_done of 5',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: _forest,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      child: Column(
                        children: [
                          for (var i = 0; i < _prayers.length; i++) ...[
                            _PrayerRow(
                              prayer: _prayers[i],
                              time:
                                  _prayerTimes.timeFor(_prayers[i].key) ?? '--',
                              onTap: _isLoading
                                  ? null
                                  : () => _togglePrayer(_prayers[i]),
                            ),
                            if (i < _prayers.length - 1)
                              const Divider(
                                height: 1,
                                indent: 54,
                                color: Color(0xFFE8E3D7),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  _MonthlyProgressCard(summary: _monthSummary),
                  const SizedBox(height: 18),
                  const _QuietNote(),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ParchmentDots extends CustomPainter {
  const _ParchmentDots();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0x1BB69A5A);
    for (var y = 8.0; y < size.height; y += 26) {
      for (var x = 8.0; x < size.width; x += 26) {
        canvas.drawCircle(Offset(x, y), 0.65, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PrayerSample {
  _PrayerSample(this.key, this.name, this.icon) : completed = false;
  final String key;
  final String name;
  final IconData icon;
  bool completed;
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: _forest,
          shape: BoxShape.circle,
          border: Border.all(color: _gold.withValues(alpha: 0.75)),
        ),
        child: const Icon(
          Icons.spa_rounded,
          color: Color(0xFFD9C58D),
          size: 19,
        ),
      ),
      const SizedBox(width: 10),
      Text(
        'Tamam',
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: _ink,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.1,
        ),
      ),
    ],
  );
}

/// For example "in 2 h 5 min". Rounds up so it never reads zero early.
String countdownLabel(Duration remaining) {
  final minutes = (remaining.inSeconds / 60).ceil().clamp(1, 2880);
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  if (hours == 0) return 'in $rest min';
  return rest == 0 ? 'in $hours h' : 'in $hours h $rest min';
}

class _NextPrayerCard extends StatelessWidget {
  const _NextPrayerCard({
    required this.name,
    required this.time,
    required this.countdown,
    required this.locationName,
    required this.timeZoneId,
    required this.status,
  });

  final String name;
  final String time;
  final String? countdown;
  final String locationName;
  final String timeZoneId;
  final String status;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: _forest,
      borderRadius: BorderRadius.circular(26),
      border: Border.all(color: _gold.withValues(alpha: 0.5), width: 0.8),
      boxShadow: const [
        BoxShadow(
          color: Color(0x14102A24),
          blurRadius: 18,
          offset: Offset(0, 8),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.schedule_rounded,
              color: Color(0xFFD9C58D),
              size: 18,
            ),
            const SizedBox(width: 8),
            Text(
              'NEXT PRAYER',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: const Color(0xFFE6D8B3),
                letterSpacing: 1.2,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            Flexible(
              child: Text(
                '$locationName · $timeZoneId',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: Color(0xFFF4E9CA),
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Text(
                name,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            Text(
              time,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        if (countdown != null) ...[
          const SizedBox(height: 6),
          Text(
            countdown!,
            style: const TextStyle(
              color: Color(0xFFF4E9CA),
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 10),
        Text(
          status,
          style: const TextStyle(color: Color(0xFFE6D8B3), fontSize: 12),
        ),
      ],
    ),
  );
}

class _PrayerRow extends StatelessWidget {
  const _PrayerRow({
    required this.prayer,
    required this.time,
    required this.onTap,
  });
  final _PrayerSample prayer;
  final String time;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    enabled: onTap != null,
    label:
        '${prayer.name}, ${prayer.completed ? 'completed' : 'not completed'}',
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            Icon(
              prayer.icon,
              color: prayer.completed ? _forest : _mutedInk,
              size: 21,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    prayer.name,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(color: _ink, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    time,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: _mutedInk),
                  ),
                ],
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: prayer.completed ? _forest : Colors.transparent,
                shape: BoxShape.circle,
                border: Border.all(
                  color: prayer.completed
                      ? _forest
                      : _gold.withValues(alpha: 0.65),
                  width: 1.5,
                ),
              ),
              child: prayer.completed
                  ? const Icon(
                      Icons.check_rounded,
                      color: Color(0xFFF4E9CA),
                      size: 18,
                    )
                  : null,
            ),
          ],
        ),
      ),
    ),
  );
}

class _MonthlyProgressCard extends StatelessWidget {
  const _MonthlyProgressCard({required this.summary});

  final PrayerMonthSummary summary;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'This month',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(color: _ink, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${summary.completeDays}',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: _forest,
                    fontWeight: FontWeight.w700,
                    height: 1,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 5, bottom: 3),
                  child: Text(
                    '/ ${summary.daysInMonth} complete days',
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: _mutedInk),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: LinearProgressIndicator(
                value: summary.completion,
                minHeight: 8,
                backgroundColor: Color(0xFFE8E3D7),
                color: _gold,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              '${summary.checkedPrayers} of ${summary.prayerTarget} prayers checked',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: _mutedInk),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuietNote extends StatelessWidget {
  const _QuietNote();
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    decoration: BoxDecoration(
      color: const Color(0xFFFAF8F5),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFFE8E3D7)),
    ),
    child: Row(
      children: [
        const Icon(Icons.favorite_border_rounded, color: _gold, size: 19),
        const SizedBox(width: 11),
        Expanded(
          child: Text(
            'One prayer at a time. One day at a time.',
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: _forest, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    ),
  );
}
