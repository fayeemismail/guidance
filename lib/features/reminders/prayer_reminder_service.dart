import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timezone/timezone.dart' as tz;

import '../prayers/data/prayer_history_store.dart';
import '../prayer_times/prayer_time_controller.dart';

class PrayerReminderPreferences {
  const PrayerReminderPreferences({
    required this.enabled,
    required this.followUpMinutes,
    required this.enabledPrayers,
  });

  final bool enabled;
  final int followUpMinutes;
  final Map<String, bool> enabledPrayers;

  static const defaults = PrayerReminderPreferences(
    enabled: false,
    followUpMinutes: 30,
    enabledPrayers: {
      'fajr': true,
      'dhuhr': true,
      'asr': true,
      'maghrib': true,
      'isha': true,
    },
  );

  PrayerReminderPreferences copyWith({
    bool? enabled,
    int? followUpMinutes,
    Map<String, bool>? enabledPrayers,
  }) => PrayerReminderPreferences(
    enabled: enabled ?? this.enabled,
    followUpMinutes: followUpMinutes ?? this.followUpMinutes,
    enabledPrayers: enabledPrayers ?? this.enabledPrayers,
  );

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'followUpMinutes': followUpMinutes,
    'enabledPrayers': enabledPrayers,
  };

  factory PrayerReminderPreferences.fromJson(Map<String, dynamic> json) {
    final raw = json['enabledPrayers'];
    final prayers = <String, bool>{...defaults.enabledPrayers};
    if (raw is Map) {
      for (final entry in raw.entries) {
        if (entry.value is bool && prayers.containsKey(entry.key.toString())) {
          prayers[entry.key.toString()] = entry.value as bool;
        }
      }
    }
    final lead = json['followUpMinutes'];
    return PrayerReminderPreferences(
      enabled: json['enabled'] == true,
      followUpMinutes: lead is num ? lead.toInt().clamp(5, 60) : 30,
      enabledPrayers: prayers,
    );
  }
}

class PrayerReminderService extends ChangeNotifier {
  PrayerReminderService._();
  static final instance = PrayerReminderService._();

  static const _settingsKey = 'prayer_reminder_preferences_v1';
  static const _prayers = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'];
  static const _names = ['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha'];
  static const _horizonDays = 6;

  final _plugin = FlutterLocalNotificationsPlugin();
  final _store = PrayerHistoryStore.instance;
  final _times = PrayerTimeController.instance;
  PrayerReminderPreferences preferences = PrayerReminderPreferences.defaults;
  bool initialized = false;
  bool notificationsAllowed = false;
  bool exactAlarmsAllowed = false;
  bool _scheduling = false;
  bool _scheduleAgain = false;
  Future<void>? _initializing;

  String get permissionSummary {
    if (!notificationsAllowed) return 'Notification permission is not enabled.';
    if (Platform.isAndroid && !exactAlarmsAllowed) {
      return 'Enabled; Android may delay reminders while the device is idle.';
    }
    return 'Notifications are allowed on this device.';
  }

  Future<void> initialize() => _initializing ??= _initialize();

  Future<void> _initialize() async {
    if (initialized) return;
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    final saved = await _store.setting(_settingsKey);
    if (saved != null) {
      try {
        preferences = PrayerReminderPreferences.fromJson(
          jsonDecode(saved) as Map<String, dynamic>,
        );
      } catch (_) {
        preferences = PrayerReminderPreferences.defaults;
      }
    }
    await refreshPermissionStatus();
    initialized = true;
    notifyListeners();
    if (preferences.enabled && notificationsAllowed) await refreshSchedule();
  }

  Future<void> refreshPermissionStatus() async {
    if (Platform.isAndroid) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      notificationsAllowed = await android?.areNotificationsEnabled() ?? false;
      exactAlarmsAllowed =
          await android?.canScheduleExactNotifications() ?? false;
    } else if (Platform.isIOS) {
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      final status = await ios?.checkPermissions();
      notificationsAllowed = status?.isEnabled ?? false;
      exactAlarmsAllowed = true;
    } else {
      notificationsAllowed = false;
      exactAlarmsAllowed = false;
    }
    notifyListeners();
  }

  Future<bool> enableReminders() async {
    await initialize();
    if (Platform.isAndroid) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      notificationsAllowed =
          await android?.requestNotificationsPermission() ?? false;
      if (notificationsAllowed) {
        exactAlarmsAllowed =
            await android?.requestExactAlarmsPermission() ?? false;
      }
    } else if (Platform.isIOS) {
      notificationsAllowed =
          await _plugin
              .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin
              >()
              ?.requestPermissions(alert: true, badge: true, sound: true) ??
          false;
      exactAlarmsAllowed = true;
    }
    if (notificationsAllowed) {
      preferences = preferences.copyWith(enabled: true);
      await _save();
      await refreshSchedule();
    }
    notifyListeners();
    return notificationsAllowed;
  }

  Future<void> disableReminders() async {
    preferences = preferences.copyWith(enabled: false);
    await _save();
    await _plugin.cancelAll();
    notifyListeners();
  }

  Future<void> setPrayerEnabled(String prayer, bool enabled) async {
    final updated = Map<String, bool>.from(preferences.enabledPrayers)
      ..[prayer] = enabled;
    preferences = preferences.copyWith(enabledPrayers: updated);
    await _save();
    await refreshSchedule();
    notifyListeners();
  }

  Future<void> setFollowUpMinutes(int minutes) async {
    preferences = preferences.copyWith(followUpMinutes: minutes);
    await _save();
    await refreshSchedule();
    notifyListeners();
  }

  Future<void> sendTestNotification() async {
    if (!notificationsAllowed) {
      final allowed = await enableReminders();
      if (!allowed) return;
    }
    await _plugin.show(
      id: 987654,
      title: 'Tamam reminders are ready',
      body: 'Prayer reminders will follow your saved prayer schedule.',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'tamam_prayer_reminders',
          'Prayer reminders',
          channelDescription: 'Prayer start and pending prayer reminders.',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
    );
  }

  Future<void> openNotificationSettings() async {
    if (Platform.isAndroid) {
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.openAppNotificationSettings();
    } else if (Platform.isIOS) {
      await _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.openAppNotificationSettings();
    }
  }

  Future<void> onPrayerCheckinChanged({
    required DateTime date,
    required String prayerKey,
    required bool completed,
    required String ownerId,
  }) async {
    if (!initialized) return;
    if (completed) {
      await _plugin.cancel(
        id: _notificationId(date, prayerKey, followUp: true),
      );
    } else if (preferences.enabled) {
      await refreshSchedule(ownerId: ownerId);
    }
  }

  Future<void> refreshSchedule({String? ownerId}) async {
    if (!initialized) return;
    _scheduleAgain = true;
    if (_scheduling) return;
    _scheduling = true;
    try {
      while (_scheduleAgain) {
        _scheduleAgain = false;
        await _replaceSchedule(ownerId: ownerId);
      }
    } finally {
      _scheduling = false;
    }
  }

  Future<void> _replaceSchedule({String? ownerId}) async {
    await _plugin.cancelAll();
    if (!preferences.enabled || !notificationsAllowed) return;

    final userId = ownerId ?? _currentUserId();
    final times = await _times.reminderTimesForNextDays(_horizonDays + 1);
    final zone = tz.getLocation(
      _times.timeZoneId ?? _times.location.timeZoneId,
    );
    final now = tz.TZDateTime.now(zone);
    for (var offset = 0; offset < _horizonDays; offset++) {
      final date = DateTime(now.year, now.month, now.day + offset);
      final dayKey = PrayerHistoryStore.dateKey(date);
      final dayTimes = times[dayKey];
      if (dayTimes == null) continue;
      final completed = await _store.completedPrayersForDay(
        date,
        ownerId: userId,
      );
      for (var index = 0; index < _prayers.length; index++) {
        final prayer = _prayers[index];
        if (preferences.enabledPrayers[prayer] != true) continue;
        final prayerTime = _atTime(zone, date, dayTimes[prayer]);
        if (prayerTime == null) continue;
        if (prayerTime.isAfter(now)) {
          await _schedule(
            id: _notificationId(date, prayer, followUp: false),
            at: prayerTime,
            title: '${_names[index]} time',
            body: 'It is time for ${_names[index]}.',
            payload: 'start|$dayKey|$prayer',
          );
        }
        if (completed.contains(prayer)) continue;
        final nextPrayerTime = index == _prayers.length - 1
            ? _atTime(
                zone,
                DateTime(date.year, date.month, date.day + 1),
                times[PrayerHistoryStore.dateKey(
                  DateTime(date.year, date.month, date.day + 1),
                )]?['fajr'],
              )
            : _atTime(zone, date, dayTimes[_prayers[index + 1]]);
        if (nextPrayerTime == null) continue;
        final followUpAt = nextPrayerTime.subtract(
          Duration(minutes: preferences.followUpMinutes),
        );
        if (followUpAt.isAfter(now) && followUpAt.isAfter(prayerTime)) {
          await _schedule(
            id: _notificationId(date, prayer, followUp: true),
            at: followUpAt,
            title: '${_names[index]} is still unchecked',
            body:
                'There is time to complete ${_names[index]} before the next prayer.',
            payload: 'followup|$dayKey|$prayer',
          );
        }
      }
    }
  }

  Future<void> _schedule({
    required int id,
    required tz.TZDateTime at,
    required String title,
    required String body,
    required String payload,
  }) => _plugin.zonedSchedule(
    id: id,
    title: title,
    body: body,
    scheduledDate: at,
    notificationDetails: const NotificationDetails(
      android: AndroidNotificationDetails(
        'tamam_prayer_reminders',
        'Prayer reminders',
        channelDescription: 'Prayer start and pending prayer reminders.',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    ),
    androidScheduleMode: exactAlarmsAllowed
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle,
    payload: payload,
  );

  tz.TZDateTime? _atTime(tz.Location zone, DateTime date, String? value) {
    if (value == null) return null;
    final parts = value.split(':');
    if (parts.length != 2) return null;
    return tz.TZDateTime(
      zone,
      date.year,
      date.month,
      date.day,
      int.parse(parts[0]),
      int.parse(parts[1]),
    );
  }

  int _notificationId(DateTime date, String prayer, {required bool followUp}) {
    final key = PrayerHistoryStore.dateKey(date).replaceAll('-', '');
    return int.parse(key) * 10 +
        _prayers.indexOf(prayer) * 2 +
        (followUp ? 1 : 0);
  }

  String _currentUserId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<void> _save() =>
      _store.saveSetting(_settingsKey, jsonEncode(preferences.toJson()));
}
