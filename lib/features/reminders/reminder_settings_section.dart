import 'package:flutter/material.dart';

import 'prayer_reminder_service.dart';

const _green = Color(0xFF163D32);
const _ink = Color(0xFF102A24);
const _muted = Color(0xFF69736E);
const _line = Color(0xFFE8E3D7);

class ReminderSettingsSection extends StatefulWidget {
  const ReminderSettingsSection({super.key});

  @override
  State<ReminderSettingsSection> createState() =>
      _ReminderSettingsSectionState();
}

class _ReminderSettingsSectionState extends State<ReminderSettingsSection>
    with WidgetsBindingObserver {
  final _service = PrayerReminderService.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _service.addListener(_refresh);
    _service.initialize();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _service.removeListener(_refresh);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _service.refreshPermissionStatus();
      if (_service.preferences.enabled) _service.refreshSchedule();
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }

  Future<void> _enable() async {
    try {
      final enabled = await _service.enableReminders();
      if (!enabled && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Allow notifications in your device settings to turn on prayer reminders.',
            ),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final preferences = _service.preferences;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'REMINDERS',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: const Color(0xFFB69A5A),
            fontWeight: FontWeight.w700,
            letterSpacing: 1.25,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: _line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Prayer reminders',
                  style: TextStyle(color: _ink, fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  _service.permissionSummary,
                  style: const TextStyle(color: _muted, height: 1.4),
                ),
                value: preferences.enabled,
                activeTrackColor: _green,
                onChanged: (enabled) {
                  if (enabled) {
                    _enable();
                  } else {
                    _run(_service.disableReminders);
                  }
                },
              ),
              if (!_service.notificationsAllowed)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _enable,
                    icon: const Icon(Icons.settings_outlined),
                    label: const Text('Open notification settings'),
                  ),
                ),
              const Divider(color: _line, height: 22),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Follow-up before next prayer',
                      style: TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  DropdownButton<int>(
                    value: preferences.followUpMinutes,
                    items: const [5, 10, 15, 20, 30, 45, 60]
                        .map(
                          (minutes) => DropdownMenuItem(
                            value: minutes,
                            child: Text('$minutes min'),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => value == null
                        ? null
                        : _run(() => _service.setFollowUpMinutes(value)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (final prayer in const [
                ('fajr', 'Fajr'),
                ('dhuhr', 'Dhuhr'),
                ('asr', 'Asr'),
                ('maghrib', 'Maghrib'),
                ('isha', 'Isha'),
              ])
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(prayer.$2, style: const TextStyle(color: _ink)),
                  value: preferences.enabledPrayers[prayer.$1] ?? true,
                  activeTrackColor: _green,
                  onChanged: (enabled) =>
                      _run(() => _service.setPrayerEnabled(prayer.$1, enabled)),
                ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _run(_service.sendTestNotification),
                  icon: const Icon(Icons.notifications_active_outlined),
                  label: const Text('Send test notification'),
                ),
              ),
              if (_service.notificationsAllowed)
                Align(
                  alignment: Alignment.center,
                  child: TextButton(
                    onPressed: () => _run(_service.openNotificationSettings),
                    child: const Text('Notification permission settings'),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          'Reminders use the downloaded prayer schedule on this device. Delivery can vary with device power settings and operating system behavior.',
          style: TextStyle(color: _muted, fontSize: 12, height: 1.45),
        ),
      ],
    );
  }
}
