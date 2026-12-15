import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:timezone/timezone.dart' as tz;

import '../prayers/data/prayer_history_store.dart';

class PrayerLocation {
  const PrayerLocation({
    required this.key,
    required this.name,
    required this.country,
    required this.latitude,
    required this.longitude,
    required this.timeZoneId,
    required this.recommendedMethodId,
  });

  final String key;
  final String name;
  final String country;
  final double latitude;
  final double longitude;
  final String timeZoneId;
  final int recommendedMethodId;

  PrayerLocation copyWith({String? timeZoneId}) => PrayerLocation(
    key: key,
    name: name,
    country: country,
    latitude: latitude,
    longitude: longitude,
    timeZoneId: timeZoneId ?? this.timeZoneId,
    recommendedMethodId: recommendedMethodId,
  );

  Map<String, Object?> toJson() => {
    'key': key,
    'name': name,
    'country': country,
    'latitude': latitude,
    'longitude': longitude,
    'timeZoneId': timeZoneId,
    'recommendedMethodId': recommendedMethodId,
  };

  factory PrayerLocation.fromJson(Map<String, dynamic> json) => PrayerLocation(
    key: json['key'] as String,
    name: json['name'] as String,
    country: json['country'] as String,
    latitude: (json['latitude'] as num).toDouble(),
    longitude: (json['longitude'] as num).toDouble(),
    timeZoneId: json['timeZoneId'] as String,
    recommendedMethodId: json['recommendedMethodId'] as int,
  );
}

class PrayerCalculationMethod {
  const PrayerCalculationMethod(this.id, this.name, {this.note});

  final int id;
  final String name;
  final String? note;

  static const values = <PrayerCalculationMethod>[
    PrayerCalculationMethod(16, 'Dubai', note: 'Experimental calculation'),
    PrayerCalculationMethod(8, 'Gulf Region'),
    PrayerCalculationMethod(1, 'Karachi'),
    PrayerCalculationMethod(3, 'Muslim World League'),
    PrayerCalculationMethod(4, 'Umm Al-Qura'),
    PrayerCalculationMethod(2, 'ISNA'),
    PrayerCalculationMethod(5, 'Egyptian General Authority'),
  ];
}

class PrayerTimePreferences {
  const PrayerTimePreferences({
    required this.location,
    required this.methodId,
    required this.school,
    required this.minuteAdjustments,
  });

  final PrayerLocation location;
  final int methodId;
  final int school;
  final Map<String, int> minuteAdjustments;

  static const dubai = PrayerLocation(
    key: 'city-dubai-uae',
    name: 'Dubai',
    country: 'United Arab Emirates',
    latitude: 25.2048,
    longitude: 55.2708,
    timeZoneId: 'Asia/Dubai',
    recommendedMethodId: 16,
  );

  static const defaults = PrayerTimePreferences(
    location: dubai,
    methodId: 16,
    school: 0,
    minuteAdjustments: {
      'fajr': 0,
      'dhuhr': 0,
      'asr': 0,
      'maghrib': 0,
      'isha': 0,
    },
  );

  PrayerTimePreferences copyWith({
    PrayerLocation? location,
    int? methodId,
    int? school,
    Map<String, int>? minuteAdjustments,
  }) => PrayerTimePreferences(
    location: location ?? this.location,
    methodId: methodId ?? this.methodId,
    school: school ?? this.school,
    minuteAdjustments: minuteAdjustments ?? this.minuteAdjustments,
  );

  Map<String, Object?> toJson() => {
    'location': location.toJson(),
    'methodId': methodId,
    'school': school,
    'minuteAdjustments': minuteAdjustments,
  };

  factory PrayerTimePreferences.fromJson(Map<String, dynamic> json) {
    final rawAdjustments = json['minuteAdjustments'];
    final adjustments = <String, int>{};
    if (rawAdjustments is Map) {
      for (final entry in rawAdjustments.entries) {
        if (entry.value is num) {
          adjustments[entry.key.toString()] = (entry.value as num).toInt();
        }
      }
    }
    return PrayerTimePreferences(
      location: PrayerLocation.fromJson(
        json['location'] as Map<String, dynamic>,
      ),
      methodId: json['methodId'] as int? ?? defaults.methodId,
      school: json['school'] as int? ?? defaults.school,
      minuteAdjustments: {...defaults.minuteAdjustments, ...adjustments},
    );
  }
}

/// The next upcoming prayer by clock time, in the selected location's zone.
class UpcomingPrayer {
  const UpcomingPrayer({required this.key, required this.at});

  final String key;
  final DateTime at;
}

class PrayerTimeController extends ChangeNotifier {
  PrayerTimeController._()
    : _store = PrayerHistoryStore.instance,
      _client = null,
      _clock = DateTime.now;

  @visibleForTesting
  PrayerTimeController.forTesting({
    required this._store,
    required http.Client this._client,
    required this._clock,
  });

  static final instance = PrayerTimeController._();
  static const _preferencesKey = 'prayer_time_preferences_v1';
  static const _prayerKeys = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'];
  static const _currentMonthMaxAge = Duration(hours: 24);
  static const _nextMonthMaxAge = Duration(days: 7);

  final PrayerHistoryStore _store;
  final http.Client? _client;
  final DateTime Function() _clock;
  PrayerTimePreferences _preferences = PrayerTimePreferences.defaults;
  List<PrayerTimeRecord> _monthRecords = [];
  List<PrayerTimeRecord> _nextMonthRecords = [];
  Future<void>? _initialization;
  bool _initialized = false;
  int _refreshId = 0;
  bool isLoading = false;
  String? errorMessage;

  PrayerTimePreferences get preferences => _preferences;
  PrayerLocation get location => _preferences.location;
  String? get timeZoneId => _monthRecords.isEmpty
      ? location.timeZoneId
      : _monthRecords.first.timeZoneId;
  DateTime get locationNow {
    try {
      return tz.TZDateTime.from(
        _clock().toUtc(),
        tz.getLocation(timeZoneId ?? location.timeZoneId),
      );
    } catch (_) {
      return _clock();
    }
  }

  PrayerTimeRecord? get currentDay => recordFor(locationNow);

  /// When the schedule for today was downloaded, in the phone's local time.
  DateTime? get lastUpdated {
    final record = currentDay;
    return record == null
        ? null
        : DateTime.tryParse(record.fetchedAtUtc)?.toLocal();
  }

  /// For example "Updated today at 2:05 PM", or null without a schedule.
  String? get lastUpdatedLabel {
    final updated = lastUpdated;
    if (updated == null) return null;
    final now = _clock().toLocal();
    final days = DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime.utc(updated.year, updated.month, updated.day)).inDays;
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final day = switch (days) {
      0 => 'today',
      1 => 'yesterday',
      _ => '${updated.day} ${months[updated.month - 1]}',
    };
    return 'Updated $day at ${_clockLabel(updated.hour * 60 + updated.minute)}';
  }

  /// The first prayer after now, rolling over to tomorrow's Fajr after Isha.
  UpcomingPrayer? get nextPrayer {
    final tz.Location zone;
    try {
      zone = tz.getLocation(timeZoneId ?? location.timeZoneId);
    } catch (_) {
      return null;
    }
    final now = tz.TZDateTime.from(_clock().toUtc(), zone);
    for (var offset = 0; offset < 2; offset++) {
      final date = DateTime(now.year, now.month, now.day + offset);
      final record = recordFor(date);
      if (record == null) return null;
      for (final prayer in _prayerKeys) {
        final parts = _rawTime(record, prayer).split(':');
        final at = tz.TZDateTime(
          zone,
          date.year,
          date.month,
          date.day,
          int.parse(parts[0]),
          int.parse(parts[1]) + (_preferences.minuteAdjustments[prayer] ?? 0),
        );
        if (at.isAfter(now)) return UpcomingPrayer(key: prayer, at: at);
      }
    }
    return null;
  }

  Future<void> initialize() => _initialization ??= _initialize();

  Future<void> refreshIfNeeded() async {
    if (!_initialized) {
      await initialize();
      return;
    }
    if (!_coversMonth(_monthRecords, locationNow)) {
      // The month changed while the app was open: use the copy saved ahead.
      await _loadCachedMonths();
      notifyListeners();
    }
    if (_isOlderThan(_monthRecords, _currentMonthMaxAge)) {
      await refresh();
    } else {
      await _ensureNextMonth();
    }
  }

  Future<void> _initialize() async {
    try {
      final saved = await _store.setting(_preferencesKey);
      if (saved != null) {
        _preferences = PrayerTimePreferences.fromJson(
          jsonDecode(saved) as Map<String, dynamic>,
        );
      }
    } catch (_) {
      _preferences = PrayerTimePreferences.defaults;
    }
    _initialized = true;
    try {
      await _loadCachedMonths();
    } catch (_) {
      // Storage is unavailable; a download can still show today's times.
    }
    notifyListeners();

    if (_isOlderThan(_monthRecords, _currentMonthMaxAge)) {
      await refresh();
    } else {
      unawaited(_ensureNextMonth());
    }
  }

  Future<void> _savePreferences() =>
      _store.saveSetting(_preferencesKey, jsonEncode(_preferences.toJson()));

  bool _coversMonth(List<PrayerTimeRecord> records, DateTime month) =>
      records.isNotEmpty &&
      records.first.localDate.startsWith(
        PrayerHistoryStore.dateKey(month).substring(0, 7),
      );

  /// True when [records] is empty or was downloaded more than [age] ago.
  bool _isOlderThan(List<PrayerTimeRecord> records, Duration age) {
    if (records.isEmpty) return true;
    final fetchedAt = DateTime.tryParse(records.first.fetchedAtUtc);
    return fetchedAt == null || _clock().toUtc().difference(fetchedAt) >= age;
  }

  /// Whether the schedule [request] asked for is still the selected one.
  bool _isSelected(PrayerTimePreferences request) =>
      request.location.key == location.key &&
      request.methodId == _preferences.methodId &&
      request.school == _preferences.school;

  DateTime _monthAfter(DateTime date) => DateTime(date.year, date.month + 1);

  Future<void> _loadCachedMonths() async {
    final request = _preferences;
    final now = locationNow;
    final current = await _cachedMonth(request, now);
    final next = await _cachedMonth(request, _monthAfter(now));
    if (!_isSelected(request)) return;
    _monthRecords = current;
    _nextMonthRecords = next;
  }

  Future<List<PrayerTimeRecord>> _cachedMonth(
    PrayerTimePreferences request,
    DateTime month,
  ) => _store.prayerTimesForMonth(
    locationKey: request.location.key,
    month: month,
    methodId: request.methodId,
    school: request.school,
  );

  Future<void> refresh() async {
    if (!_initialized) await initialize();
    final refreshId = ++_refreshId;
    final request = _preferences;
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    var succeeded = false;
    try {
      final month = locationNow;
      var records = await _downloadMonth(request, month.year, month.month);
      if (refreshId != _refreshId || !_isSelected(request)) return;
      _monthRecords = records;
      final afterZoneResolution = locationNow;
      if (!_coversMonth(records, afterZoneResolution)) {
        records = await _downloadMonth(
          request,
          afterZoneResolution.year,
          afterZoneResolution.month,
        );
        if (refreshId != _refreshId || !_isSelected(request)) return;
        _monthRecords = records;
      }
      succeeded = true;
    } catch (error) {
      if (refreshId == _refreshId) {
        errorMessage = currentDay == null
            ? 'Could not download prayer times for ${location.name}. Connect to the internet and refresh.'
            : 'Could not refresh prayer times. Cached times remain available.';
      }
    } finally {
      // A newer refresh owns the loading state once it has started.
      if (refreshId == _refreshId) {
        isLoading = false;
        notifyListeners();
      }
    }
    if (succeeded) unawaited(_ensureNextMonth());
  }

  /// Keeps next month saved so times and reminders survive an offline month end.
  /// A failure is silent: the current schedule still works, and the next resume
  /// or refresh tries again.
  Future<void> _ensureNextMonth() async {
    final request = _preferences;
    final month = _monthAfter(locationNow);
    if (_coversMonth(_nextMonthRecords, month) &&
        !_isOlderThan(_nextMonthRecords, _nextMonthMaxAge)) {
      return;
    }
    try {
      final records = await _downloadMonth(request, month.year, month.month);
      if (!_isSelected(request)) return;
      _nextMonthRecords = records;
      notifyListeners();
    } catch (_) {}
  }

  Future<List<PrayerTimeRecord>> _downloadMonth(
    PrayerTimePreferences request,
    int year,
    int month,
  ) async {
    final place = request.location;
    final uri = Uri.https('api.aladhan.com', '/v1/calendar/$year/$month', {
      // About 1 km: enough for prayer times without sharing an exact position.
      'latitude': place.latitude.toStringAsFixed(2),
      'longitude': place.longitude.toStringAsFixed(2),
      'method': request.methodId.toString(),
      'school': request.school.toString(),
    });
    final response = await (_client?.get(uri) ?? http.get(uri)).timeout(
      const Duration(seconds: 20),
    );
    if (response.statusCode != 200) {
      throw Exception('Prayer-time service returned ${response.statusCode}.');
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    if (body['code'] != 200 || body['data'] is! List) {
      throw Exception('Prayer-time response was not valid.');
    }
    final data = body['data'] as List<dynamic>;
    // Calendar endpoints return the metadata beside the calendar array.
    final timeZone = _responseTimeZone(body) ?? place.timeZoneId;
    if (location.key == place.key && timeZone != location.timeZoneId) {
      _preferences = _preferences.copyWith(
        location: location.copyWith(timeZoneId: timeZone),
      );
      await _savePreferences();
    }

    final fetchedAt = _clock().toUtc().toIso8601String();
    final records = <PrayerTimeRecord>[];
    for (var index = 0; index < data.length; index++) {
      final day = data[index] as Map<String, dynamic>;
      final timings = day['timings'] as Map<String, dynamic>;
      final date = _apiDate(day, year, month, index + 1);
      records.add(
        PrayerTimeRecord(
          locationKey: place.key,
          localDate: PrayerHistoryStore.dateKey(date),
          fajr: _timeValue(timings['Fajr']),
          dhuhr: _timeValue(timings['Dhuhr']),
          asr: _timeValue(timings['Asr']),
          maghrib: _timeValue(timings['Maghrib']),
          isha: _timeValue(timings['Isha']),
          timeZoneId: timeZone,
          methodId: request.methodId,
          school: request.school,
          fetchedAtUtc: fetchedAt,
        ),
      );
    }
    try {
      await _store.savePrayerTimes(records);
    } catch (_) {
      // Show the times now even if they cannot be kept for offline use.
    }
    return records;
  }

  String? _responseTimeZone(Map<String, dynamic> body) {
    final data = body['data'];
    if (data is List && data.isNotEmpty && data.first is Map) {
      final meta = (data.first as Map)['meta'];
      if (meta is Map && meta['timezone'] is String) {
        return meta['timezone'] as String;
      }
    }
    final meta = body['meta'];
    if (meta is Map && meta['timezone'] is String) {
      return meta['timezone'] as String;
    }
    return null;
  }

  DateTime _apiDate(
    Map<String, dynamic> day,
    int year,
    int month,
    int fallbackDay,
  ) {
    final raw = day['date']?['gregorian']?['date'];
    if (raw is String) {
      final parts = raw.split('-');
      if (parts.length == 3) {
        final parsed = DateTime.tryParse('${parts[2]}-${parts[1]}-${parts[0]}');
        if (parsed != null) return parsed;
      }
    }
    return DateTime(year, month, fallbackDay);
  }

  String _timeValue(Object? value) {
    final raw = value?.toString() ?? '';
    final match = RegExp(r'(\d{1,2}:\d{2})').firstMatch(raw);
    if (match == null) throw const FormatException('Prayer time is missing.');
    final parts = match.group(1)!.split(':');
    return '${parts[0].padLeft(2, '0')}:${parts[1]}';
  }

  PrayerTimeRecord? recordFor(DateTime date) {
    final key = PrayerHistoryStore.dateKey(date);
    for (final record in [..._monthRecords, ..._nextMonthRecords]) {
      if (record.localDate == key) return record;
    }
    return null;
  }

  String? timeFor(String prayerKey, {DateTime? date}) {
    final record = recordFor(date ?? locationNow);
    if (record == null) return null;
    final raw = switch (prayerKey) {
      'fajr' => record.fajr,
      'dhuhr' => record.dhuhr,
      'asr' => record.asr,
      'maghrib' => record.maghrib,
      'isha' => record.isha,
      _ => null,
    };
    if (raw == null) return null;
    final parts = raw.split(':');
    final rawMinutes = int.parse(parts[0]) * 60 + int.parse(parts[1]);
    final adjustedMinutes =
        (rawMinutes + (_preferences.minuteAdjustments[prayerKey] ?? 0)) % 1440;
    return _clockLabel(adjustedMinutes);
  }

  String _clockLabel(int minutes) {
    final hour24 = minutes ~/ 60;
    final minute = minutes % 60;
    final suffix = hour24 < 12 ? 'AM' : 'PM';
    final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
    return '$hour12:${minute.toString().padLeft(2, '0')} $suffix';
  }

  /// Returns cached local prayer times for the next [days] location-calendar days.
  /// Values use 24-hour HH:mm strings and include the user's minute adjustments.
  Future<Map<String, Map<String, String>>> reminderTimesForNextDays(
    int days,
  ) async {
    if (!_initialized) await initialize();
    final firstDay = locationNow;
    final recordsByMonth = <String, Map<String, PrayerTimeRecord>>{};
    final result = <String, Map<String, String>>{};
    for (var offset = 0; offset < days; offset++) {
      final date = DateTime(
        firstDay.year,
        firstDay.month,
        firstDay.day + offset,
      );
      final monthKey = '${date.year}-${date.month}';
      final monthRecords = recordsByMonth.putIfAbsent(monthKey, () => {});
      if (monthRecords.isEmpty) {
        final records = await _store.prayerTimesForMonth(
          locationKey: location.key,
          month: date,
          methodId: _preferences.methodId,
          school: _preferences.school,
        );
        monthRecords.addEntries(
          records.map((record) => MapEntry(record.localDate, record)),
        );
      }
      final record = monthRecords[PrayerHistoryStore.dateKey(date)];
      if (record == null) continue;
      result[PrayerHistoryStore.dateKey(date)] = {
        for (final prayer in _prayerKeys)
          prayer: _adjustedTime24(
            _rawTime(record, prayer),
            _preferences.minuteAdjustments[prayer] ?? 0,
          ),
      };
    }
    return result;
  }

  String _rawTime(PrayerTimeRecord record, String prayerKey) =>
      switch (prayerKey) {
        'fajr' => record.fajr,
        'dhuhr' => record.dhuhr,
        'asr' => record.asr,
        'maghrib' => record.maghrib,
        'isha' => record.isha,
        _ => throw ArgumentError.value(prayerKey, 'prayerKey'),
      };

  String _adjustedTime24(String value, int adjustment) {
    final parts = value.split(':');
    final totalMinutes =
        (int.parse(parts[0]) * 60 + int.parse(parts[1]) + adjustment) % 1440;
    return '${(totalMinutes ~/ 60).toString().padLeft(2, '0')}:${(totalMinutes % 60).toString().padLeft(2, '0')}';
  }

  Future<void> setLocation(PrayerLocation value) async {
    _preferences = _preferences.copyWith(
      location: value,
      methodId: value.recommendedMethodId,
    );
    _monthRecords = [];
    _nextMonthRecords = [];
    await _savePreferences();
    await _loadCachedMonths();
    notifyListeners();
    await refresh();
  }

  Future<void> setMethod(int methodId) async {
    _preferences = _preferences.copyWith(methodId: methodId);
    await _savePreferences();
    await _loadCachedMonths();
    notifyListeners();
    await refresh();
  }

  Future<void> setSchool(int school) async {
    _preferences = _preferences.copyWith(school: school);
    await _savePreferences();
    await _loadCachedMonths();
    notifyListeners();
    await refresh();
  }

  Future<void> setMinuteAdjustment(String prayerKey, int minutes) async {
    final updated = Map<String, int>.from(_preferences.minuteAdjustments)
      ..[prayerKey] = minutes.clamp(-30, 30).toInt();
    _preferences = _preferences.copyWith(minuteAdjustments: updated);
    await _savePreferences();
    notifyListeners();
  }

  Future<void> useCurrentLocation() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw Exception('Turn on Location Services or choose a city manually.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw Exception(
        'Location access is blocked. Choose a city or enable it in app settings.',
      );
    }
    if (permission == LocationPermission.denied) {
      throw Exception(
        'Location permission was not granted. Choose a city manually.',
      );
    }

    final Position position;
    try {
      position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 20),
        ),
      );
    } catch (_) {
      throw Exception(
        'Your location could not be found. Try again or choose a city.',
      );
    }
    var name = 'Current location';
    var country = '';
    try {
      final placemarks = await Geocoding().placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );
      if (placemarks.isNotEmpty) {
        final place = placemarks.first;
        name = place.locality ?? place.subAdministrativeArea ?? name;
        country = place.country ?? '';
      }
    } catch (_) {
      // Coordinates still work if reverse geocoding is unavailable.
    }
    final methodId = switch (country.toLowerCase()) {
      final value when value.contains('united arab emirates') => 16,
      final value when value.contains('india') => 1,
      _ => 3,
    };
    final latitude = position.latitude;
    final longitude = position.longitude;
    await setLocation(
      PrayerLocation(
        key:
            'gps-${latitude.toStringAsFixed(4)}-${longitude.toStringAsFixed(4)}',
        name: name,
        country: country,
        latitude: latitude,
        longitude: longitude,
        // The prayer-time API resolves the IANA zone from these coordinates
        // and persists it with the downloaded schedule.
        timeZoneId: 'UTC',
        recommendedMethodId: methodId,
      ),
    );
  }

  static const availableCities = <PrayerLocation>[
    PrayerTimePreferences.dubai,
    PrayerLocation(
      key: 'city-abu-dhabi-uae',
      name: 'Abu Dhabi',
      country: 'United Arab Emirates',
      latitude: 24.4539,
      longitude: 54.3773,
      timeZoneId: 'Asia/Dubai',
      recommendedMethodId: 16,
    ),
    PrayerLocation(
      key: 'city-sharjah-uae',
      name: 'Sharjah',
      country: 'United Arab Emirates',
      latitude: 25.3463,
      longitude: 55.4209,
      timeZoneId: 'Asia/Dubai',
      recommendedMethodId: 16,
    ),
    PrayerLocation(
      key: 'city-ajman-uae',
      name: 'Ajman',
      country: 'United Arab Emirates',
      latitude: 25.4052,
      longitude: 55.5136,
      timeZoneId: 'Asia/Dubai',
      recommendedMethodId: 16,
    ),
    PrayerLocation(
      key: 'city-umm-al-quwain-uae',
      name: 'Umm Al Quwain',
      country: 'United Arab Emirates',
      latitude: 25.5647,
      longitude: 55.5552,
      timeZoneId: 'Asia/Dubai',
      recommendedMethodId: 16,
    ),
    PrayerLocation(
      key: 'city-ras-al-khaimah-uae',
      name: 'Ras Al Khaimah',
      country: 'United Arab Emirates',
      latitude: 25.7895,
      longitude: 55.9432,
      timeZoneId: 'Asia/Dubai',
      recommendedMethodId: 16,
    ),
    PrayerLocation(
      key: 'city-fujairah-uae',
      name: 'Fujairah',
      country: 'United Arab Emirates',
      latitude: 25.1288,
      longitude: 56.3265,
      timeZoneId: 'Asia/Dubai',
      recommendedMethodId: 16,
    ),
    PrayerLocation(
      key: 'city-kochi-india',
      name: 'Kochi',
      country: 'India',
      latitude: 9.9312,
      longitude: 76.2673,
      timeZoneId: 'Asia/Kolkata',
      recommendedMethodId: 1,
    ),
    PrayerLocation(
      key: 'city-kozhikode-india',
      name: 'Kozhikode',
      country: 'India',
      latitude: 11.2588,
      longitude: 75.7804,
      timeZoneId: 'Asia/Kolkata',
      recommendedMethodId: 1,
    ),
    PrayerLocation(
      key: 'city-thiruvananthapuram-india',
      name: 'Thiruvananthapuram',
      country: 'India',
      latitude: 8.5241,
      longitude: 76.9366,
      timeZoneId: 'Asia/Kolkata',
      recommendedMethodId: 1,
    ),
    PrayerLocation(
      key: 'city-thrissur-india',
      name: 'Thrissur',
      country: 'India',
      latitude: 10.5276,
      longitude: 76.2144,
      timeZoneId: 'Asia/Kolkata',
      recommendedMethodId: 1,
    ),
    PrayerLocation(
      key: 'city-kannur-india',
      name: 'Kannur',
      country: 'India',
      latitude: 11.8745,
      longitude: 75.3704,
      timeZoneId: 'Asia/Kolkata',
      recommendedMethodId: 1,
    ),
  ];
}
