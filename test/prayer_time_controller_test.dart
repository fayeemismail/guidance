import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tamam/features/prayer_times/prayer_time_controller.dart';
import 'package:tamam/features/prayers/data/prayer_history_store.dart';
import 'package:tamam/features/home/home_screen.dart';
import 'package:timezone/data/latest.dart' as time_zone_data;

class _MemoryStore implements PrayerHistoryStore {
  final settings = <String, String>{};
  final records = <String, PrayerTimeRecord>{};

  @override
  Future<String?> setting(String key) async => settings[key];

  @override
  Future<void> saveSetting(String key, String value) async =>
      settings[key] = value;

  @override
  Future<void> savePrayerTimes(List<PrayerTimeRecord> values) async {
    for (final r in values) {
      records['${r.locationKey}|${r.localDate}|${r.methodId}|${r.school}'] = r;
    }
  }

  @override
  Future<List<PrayerTimeRecord>> prayerTimesForMonth({
    required String locationKey,
    required DateTime month,
    required int methodId,
    required int school,
  }) async {
    final prefix = PrayerHistoryStore.dateKey(month).substring(0, 7);
    return records.values
        .where(
          (r) =>
              r.locationKey == locationKey &&
              r.localDate.startsWith(prefix) &&
              r.methodId == methodId &&
              r.school == school,
        )
        .toList()
      ..sort((a, b) => a.localDate.compareTo(b.localDate));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

http.Response _calendar(http.Request request) {
  final segments = request.url.pathSegments;
  final year = int.parse(segments[segments.length - 2]);
  final month = int.parse(segments.last);
  final india = request.url.queryParameters['latitude']!.startsWith('9');
  String two(int value) => value.toString().padLeft(2, '0');
  return http.Response(
    jsonEncode({
      'code': 200,
      'data': [
        for (var day = 1; day <= DateTime(year, month + 1, 0).day; day++)
          {
            'timings': {
              'Fajr': '05:30 (+04)',
              'Dhuhr': '12:15 (+04)',
              'Asr': '15:15 (+04)',
              'Maghrib': '17:35 (+04)',
              'Isha': '18:55 (+04)',
            },
            'date': {
              'gregorian': {'date': '${two(day)}-${two(month)}-$year'},
            },
            'meta': {'timezone': india ? 'Asia/Kolkata' : 'Asia/Dubai'},
          },
      ],
    }),
    200,
  );
}

void main() {
  late _MemoryStore store;
  late DateTime now;
  late bool online;
  late List<String> requests;
  late PrayerTimeController controller;

  // Dubai is UTC+4 all year.
  DateTime dubai(int year, int month, int day, int hour, [int minute = 0]) =>
      DateTime.utc(year, month, day, hour - 4, minute);

  PrayerTimeController build() => PrayerTimeController.forTesting(
    store: store,
    clock: () => now,
    client: MockClient((request) async {
      requests.add(request.url.path);
      if (!online) throw http.ClientException('offline');
      return _calendar(request);
    }),
  );

  setUpAll(time_zone_data.initializeTimeZones);

  setUp(() {
    store = _MemoryStore();
    now = dubai(2026, 12, 28, 16);
    online = true;
    requests = [];
    controller = build();
  });

  test('downloads this month and the next one', () async {
    await controller.initialize();
    await pumpEventQueue();
    expect(requests, ['/v1/calendar/2026/12', '/v1/calendar/2027/1']);

    await controller.refreshIfNeeded();
    expect(requests, hasLength(2), reason: 'both months are still fresh');
  });

  test('reminder window crosses the month end', () async {
    await controller.initialize();
    await pumpEventQueue();
    final days = await controller.reminderTimesForNextDays(7);
    expect(days, hasLength(7));
    expect(days.keys.last, '2027-01-03');
  });

  test('offline rollover uses saved times, resumed or restarted', () async {
    await controller.initialize();
    await pumpEventQueue();
    online = false;
    now = dubai(2027, 1, 1, 10);

    await controller.refreshIfNeeded();
    expect(controller.timeFor('dhuhr'), '12:15 PM');
    expect(controller.errorMessage, contains('Cached times remain'));

    final restarted = build();
    await restarted.initialize();
    expect(restarted.timeFor('dhuhr'), '12:15 PM');
  });

  test('next month failure is silent and retried on resume', () async {
    await controller.initialize();
    await pumpEventQueue();
    store.records.removeWhere((_, r) => r.localDate.startsWith('2027'));
    online = false;
    controller = build();
    await controller.initialize();
    await pumpEventQueue();
    expect(controller.errorMessage, isNull);

    online = true;
    requests.clear();
    await controller.refreshIfNeeded();
    expect(requests, ['/v1/calendar/2027/1']);
  });

  test('offline without saved times does not claim a cache', () async {
    online = false;
    await controller.initialize();
    expect(controller.errorMessage, contains('Could not download'));
    expect(controller.errorMessage, isNot(contains('Cached')));
    expect(controller.lastUpdatedLabel, isNull);
    expect(controller.nextPrayer, isNull);
  });

  test('a late response for the old city is not applied', () async {
    await controller.initialize();
    await pumpEventQueue();
    final kochi = PrayerTimeController.availableCities.firstWhere(
      (city) => city.name == 'Kochi',
    );
    final old = controller.refresh();
    await controller.setLocation(kochi);
    await old;
    await pumpEventQueue();
    expect(controller.currentDay!.locationKey, kochi.key);
    expect(controller.timeZoneId, 'Asia/Kolkata');
    expect(controller.isLoading, isFalse);
  });

  test('next prayer follows the clock', () async {
    await controller.initialize();
    await pumpEventQueue();
    expect(controller.nextPrayer!.key, 'maghrib');

    now = dubai(2026, 12, 31, 20);
    final next = controller.nextPrayer!;
    expect(next.key, 'fajr');
    expect(next.at.toUtc(), dubai(2027, 1, 1, 5, 30));

    now = dubai(2026, 12, 28, 17, 40);
    await controller.setMinuteAdjustment('maghrib', 10);
    expect(controller.nextPrayer!.key, 'maghrib');
  });

  test('last updated label', () async {
    await controller.initialize();
    expect(controller.lastUpdatedLabel, startsWith('Updated today at '));
    now = now.add(const Duration(days: 1));
    expect(controller.lastUpdatedLabel, startsWith('Updated yesterday at '));
  });

  test('countdown label', () {
    expect(countdownLabel(const Duration(seconds: 10)), 'in 1 min');
    expect(countdownLabel(const Duration(minutes: 59, seconds: 30)), 'in 1 h');
    expect(
      countdownLabel(const Duration(hours: 2, minutes: 5)),
      'in 2 h 5 min',
    );
  });

  test('all seven emirates are offered', () {
    expect(
      PrayerTimeController.availableCities.where(
        (city) => city.country == 'United Arab Emirates',
      ),
      hasLength(7),
    );
  });
}
