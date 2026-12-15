import 'package:flutter/material.dart';

import '../../core/widgets/page_body.dart';
import 'prayer_reminder_service.dart';

class RemindersPage extends StatelessWidget {
  const RemindersPage({super.key});

  Future<void> _run(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } catch (error) {
      if (context.mounted) showMessage(context, error);
    }
  }

  Future<void> _enable(BuildContext context) => _run(context, () async {
    final enabled = await PrayerReminderService.instance.enableReminders();
    if (!enabled && context.mounted) {
      showMessage(
        context,
        'Allow notifications in your phone settings to turn on reminders.',
      );
    }
  });

  @override
  Widget build(BuildContext context) {
    final service = PrayerReminderService.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('Reminders')),
      body: ListenableBuilder(
        listenable: service,
        builder: (context, _) {
          final preferences = service.preferences;
          final on = preferences.enabled;
          return PageBody(
            children: [
              SwitchListTile(
                title: const Text('Prayer reminders'),
                subtitle: Text(service.permissionSummary),
                value: on,
                onChanged: (value) => value
                    ? _enable(context)
                    : _run(context, service.disableReminders),
              ),
              if (on) ...[
                const SectionTitle('Remind me for'),
                for (final (key, name) in const [
                  ('fajr', 'Fajr'),
                  ('dhuhr', 'Dhuhr'),
                  ('asr', 'Asr'),
                  ('maghrib', 'Maghrib'),
                  ('isha', 'Isha'),
                ])
                  SwitchListTile(
                    title: Text(name),
                    value: preferences.enabledPrayers[key] ?? true,
                    onChanged: (value) => _run(
                      context,
                      () => service.setPrayerEnabled(key, value),
                    ),
                  ),
                const SectionTitle('If a prayer is still unchecked'),
                DropdownButtonFormField<int>(
                  initialValue: preferences.followUpMinutes,
                  isExpanded: true,
                  items: [
                    for (final minutes in const [5, 10, 15, 20, 30, 45, 60])
                      DropdownMenuItem(
                        value: minutes,
                        child: Text('$minutes min before the next prayer'),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      _run(context, () => service.setFollowUpMinutes(value));
                    }
                  },
                ),
                const SizedBox(height: 16),
                ListTile(
                  title: const Text('Send a test notification'),
                  onTap: () => _run(context, service.sendTestNotification),
                ),
              ],
              ListTile(
                title: const Text('Phone notification settings'),
                onTap: () => _run(context, service.openNotificationSettings),
              ),
              const SizedBox(height: 12),
              const Note('Battery saving on your phone can delay reminders.'),
            ],
          );
        },
      ),
    );
  }
}
