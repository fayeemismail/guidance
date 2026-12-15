import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/tamam_theme.dart';
import '../../core/widgets/ornament.dart';
import '../../core/widgets/page_body.dart';
import '../auth/account_service.dart';
import '../prayer_times/prayer_time_controller.dart';
import '../prayers/data/prayer_history_store.dart';

/// Monthly totals, a day-by-day calendar and a count for each prayer.
class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen>
    with WidgetsBindingObserver {
  final _account = AccountService.instance;
  final _store = PrayerHistoryStore.instance;
  final _prayerTimes = PrayerTimeController.instance;
  StreamSubscription<void>? _accountSubscription;
  String _ownerId = '';

  /// Null follows the current month, including when a new month begins.
  DateTime? _selectedMonth;
  PrayerMonthHistory? _history;
  bool _failed = false;
  int _loadId = 0;

  DateTime get _today => _prayerTimes.locationNow;
  DateTime get _currentMonth => DateTime(_today.year, _today.month);
  DateTime get _month => _selectedMonth ?? _currentMonth;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ownerId = _account.user?.id ?? '';
    _accountSubscription = _account.changes.listen((_) {
      final id = _account.user?.id ?? '';
      if (id == _ownerId) return;
      _ownerId = id;
      _selectedMonth = null;
      _load();
    });
    _store.changes.addListener(_load);
    _prayerTimes.addListener(_onPrayerTimesChanged);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _accountSubscription?.cancel();
    _store.changes.removeListener(_load);
    _prayerTimes.removeListener(_onPrayerTimesChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  void _onPrayerTimesChanged() {
    // Another time zone can change which day, or month, it is.
    if (_history != null && _history!.month != _month) {
      _load();
    } else if (mounted) {
      setState(() {});
    }
  }

  Future<void> _load() async {
    final loadId = ++_loadId;
    try {
      final history = await _store.historyForMonth(_month, ownerId: _ownerId);
      if (!mounted || loadId != _loadId) return;
      setState(() {
        _history = history;
        _failed = false;
      });
    } catch (_) {
      if (!mounted || loadId != _loadId) return;
      setState(() => _failed = true);
    }
  }

  void _showMonth(int offset) {
    final month = DateTime(_month.year, _month.month + offset);
    setState(() => _selectedMonth = month == _currentMonth ? null : month);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final month = _month;
    final history = _history?.month == month ? _history : null;
    return PageBody(
      title: 'Progress',
      headerDetail: _Totals(summary: _failed ? null : history?.summary),
      children: [
        Row(
          children: [
            IconButton(
              onPressed: history?.hasEarlier ?? false
                  ? () => _showMonth(-1)
                  : null,
              tooltip: 'Previous month',
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  MaterialLocalizations.of(context).formatMonthYear(month),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            ),
            IconButton(
              onPressed: month.isBefore(_currentMonth)
                  ? () => _showMonth(1)
                  : null,
              tooltip: 'Next month',
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_failed) ...[
          const Note('Your prayer history could not be opened.'),
          TextButton(
            onPressed: _load,
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            child: const Text('Retry'),
          ),
        ] else if (history != null) ...[
          _Calendar(history: history, today: _today),
          const SizedBox(height: 12),
          const Note('A star marks a day with all five prayers.'),
          const SectionTitle('Days prayed'),
          for (final (key, name) in const [
            ('fajr', 'Fajr'),
            ('dhuhr', 'Dhuhr'),
            ('asr', 'Asr'),
            ('maghrib', 'Maghrib'),
            ('isha', 'Isha'),
          ])
            _Count(name, history.daysWith(key), history.summary.daysInMonth),
        ],
      ],
    );
  }
}

/// The month's totals, shown in the header.
class _Totals extends StatelessWidget {
  const _Totals({required this.summary});

  /// Null while loading; the space is kept so the page does not jump.
  final PrayerMonthSummary? summary;

  @override
  Widget build(BuildContext context) {
    Widget total(String label, int? value) => Expanded(
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${value ?? ''}',
              style: TextStyle(
                color: context.tamam.gold,
                fontSize: 40,
                fontWeight: FontWeight.w300,
                height: 1.15,
              ),
            ),
            Text(
              label,
              style: const TextStyle(
                color: TamamColors.onHeroMuted,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        total('Complete days', summary?.completeDays),
        const SizedBox(width: 16),
        total('Prayers', summary?.checkedPrayers),
      ],
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.label, this.value, this.total);

  final String label;
  final int value;
  final int total;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(label, style: const TextStyle(fontSize: 16)),
              ),
              Text(
                '$value',
                style: TextStyle(color: context.tamam.muted, fontSize: 16),
              ),
            ],
          ),
        ),
        ExcludeSemantics(
          child: LinearProgressIndicator(
            value: value / total,
            minHeight: 3,
            borderRadius: BorderRadius.circular(2),
            color: context.tamam.gold,
            backgroundColor: context.tamam.line,
          ),
        ),
      ],
    ),
  );
}

class _Calendar extends StatelessWidget {
  const _Calendar({required this.history, required this.today});

  final PrayerMonthHistory history;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final firstWeekday = localizations.firstDayOfWeekIndex;
    final month = history.month;
    // DateTime counts Monday as 1; the localizations count Sunday as 0.
    final leading = (month.weekday % 7 - firstWeekday + 7) % 7;
    final todayDate = DateTime(today.year, today.month, today.day);
    final cells = <Widget>[
      for (var i = 0; i < leading; i++) const SizedBox.shrink(),
      for (var day = 1; day <= history.summary.daysInMonth; day++)
        _DayCell(
          date: DateTime(month.year, month.month, day),
          count: history.countFor(day),
          today: todayDate,
        ),
    ];
    while (cells.length % 7 != 0) {
      cells.add(const SizedBox.shrink());
    }
    return Column(
      children: [
        ExcludeSemantics(
          child: Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      localizations.narrowWeekdays[(firstWeekday + i) % 7],
                      style: TextStyle(
                        color: context.tamam.muted,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        for (var start = 0; start < cells.length; start += 7)
          Row(
            children: [
              for (final cell in cells.skip(start).take(7))
                Expanded(child: AspectRatio(aspectRatio: 1, child: cell)),
            ],
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.count,
    required this.today,
  });

  final DateTime date;
  final int count;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final colors = context.tamam;
    final isToday = date == today;
    final isFuture = date.isAfter(today);
    final isComplete = count == 5;
    final dayName = MaterialLocalizations.of(context).formatFullDate(date);
    return Semantics(
      label: isFuture && count == 0
          ? '$dayName, upcoming'
          : '$dayName${isToday ? ', today' : ''}, $count of 5 prayers',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (isComplete)
              CustomPaint(painter: StarPainter(fill: colors.accent))
            else if (count > 0)
              // The ring shows how many of the five were prayed.
              CircularProgressIndicator(
                value: count / 5,
                strokeWidth: 2,
                strokeAlign: BorderSide.strokeAlignInside,
                color: colors.gold,
                backgroundColor: colors.line,
              ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${date.day}',
                  style: TextStyle(
                    color: isComplete
                        ? colors.onAccent
                        : isFuture
                        ? colors.muted
                        : colors.text,
                    fontSize: 15,
                    fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
