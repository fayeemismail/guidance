import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/theme/tamam_theme.dart';
import '../../core/widgets/page_body.dart';
import '../auth/account_page.dart';
import '../auth/account_service.dart';
import '../auth/auth_screen.dart';
import '../prayer_times/prayer_time_controller.dart';
import '../reminders/prayer_reminder_service.dart';
import '../reminders/reminders_page.dart';
import 'location_page.dart';

const _schools = [(0, 'Standard'), (1, 'Hanafi')];

void _open(BuildContext context, Widget page) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final account = AccountService.instance;
    final times = PrayerTimeController.instance;
    final reminders = PrayerReminderService.instance;
    return StreamBuilder<void>(
      stream: account.changes,
      builder: (context, _) => ListenableBuilder(
        listenable: Listenable.merge([times, reminders]),
        builder: (context, _) {
          final user = account.user;
          final preferences = times.preferences;
          final method = PrayerCalculationMethod.values.firstWhere(
            (method) => method.id == preferences.methodId,
            orElse: () => PrayerCalculationMethod.values.first,
          );
          final adjusted = preferences.minuteAdjustments.values
              .where((minutes) => minutes != 0)
              .length;
          return PageBody(
            children: [
              const PageTitle('Settings'),
              const SectionTitle('Account'),
              if (user != null)
                _Setting(
                  title: user.name.isEmpty ? user.email : user.name,
                  value: user.name.isEmpty ? null : user.email,
                  onTap: () => _open(context, const AccountPage()),
                )
              else if (account.isConfigured || !kReleaseMode)
                _Setting(
                  title: 'Sign in or create an account',
                  value: 'Keep your prayers safe across phones',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (context) =>
                          AuthScreen(onDone: () => Navigator.pop(context)),
                    ),
                  ),
                )
              else
                const _Setting(title: 'Saved on this phone'),
              const SectionTitle('Prayer times'),
              _Setting(
                title: 'Location',
                value: [
                  times.location.name,
                  if (times.location.country.isNotEmpty) times.location.country,
                ].join(', '),
                onTap: () => _open(context, const LocationPage()),
              ),
              _Setting(
                title: 'Calculation method',
                value: method.name,
                onTap: () => _open(
                  context,
                  _ChoicePage(
                    title: 'Calculation method',
                    options: [
                      for (final method in PrayerCalculationMethod.values)
                        (method.id, method.name),
                    ],
                    selected: preferences.methodId,
                    onSelected: times.setMethod,
                    note: 'Times are calculated by AlAdhan and may differ from your mosque. The Dubai method is experimental.',
                  ),
                ),
              ),
              _Setting(
                title: 'Asr time',
                value: _schools[preferences.school == 1 ? 1 : 0].$2,
                onTap: () => _open(
                  context,
                  _ChoicePage(
                    title: 'Asr time',
                    options: _schools,
                    selected: preferences.school,
                    onSelected: times.setSchool,
                  ),
                ),
              ),
              _Setting(
                title: 'Adjust times',
                value: adjusted == 0 ? 'None' : '$adjusted changed',
                onTap: () => _open(context, const AdjustmentsPage()),
              ),
              _Setting(
                title: times.isLoading ? 'Updating…' : 'Update prayer times',
                value: times.errorMessage ?? times.lastUpdatedLabel,
                showArrow: false,
                onTap: times.isLoading ? null : times.refresh,
              ),
              const SectionTitle('Notifications'),
              _Setting(
                title: 'Reminders',
                value: reminders.preferences.enabled ? 'On' : 'Off',
                onTap: () => _open(context, const RemindersPage()),
              ),
              const SectionTitle('About'),
              _Setting(
                title: 'Privacy',
                onTap: () => _open(context, const PrivacyPage()),
              ),
              _Setting(
                title: 'Open-source licences',
                onTap: () =>
                    showLicensePage(context: context, applicationName: 'Tamam'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Setting extends StatelessWidget {
  const _Setting({
    required this.title,
    this.value,
    this.onTap,
    this.showArrow = true,
  });

  final String title;
  final String? value;
  final VoidCallback? onTap;
  final bool showArrow;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ListTile(
        title: Text(title),
        subtitle: value == null
            ? null
            : Text(value!, style: TextStyle(color: context.tamam.muted)),
        trailing: onTap != null && showArrow
            ? const Icon(Icons.chevron_right)
            : null,
        onTap: onTap,
      ),
      const Divider(),
    ],
  );
}

class _ChoicePage extends StatelessWidget {
  const _ChoicePage({
    required this.title,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.note,
  });

  final String title;
  final List<(int, String)> options;
  final int selected;
  final Future<void> Function(int value) onSelected;
  final String? note;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: PageBody(
      children: [
        for (final (value, label) in options) ...[
          ListTile(
            title: Text(label),
            selected: value == selected,
            trailing: value == selected
                ? Icon(Icons.check, color: context.tamam.accent)
                : null,
            onTap: () {
              onSelected(value).catchError((_) {});
              Navigator.pop(context);
            },
          ),
          const Divider(),
        ],
        if (note != null) ...[const SizedBox(height: 16), Note(note!)],
      ],
    ),
  );
}

/// Adds or removes minutes from each prayer to match a local mosque.
class AdjustmentsPage extends StatelessWidget {
  const AdjustmentsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final times = PrayerTimeController.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('Adjust times')),
      body: ListenableBuilder(
        listenable: times,
        builder: (context, _) => PageBody(
          children: [
            const Note('Match your mosque by up to 30 minutes.'),
            const SizedBox(height: 12),
            for (final (key, name) in const [
              ('fajr', 'Fajr'),
              ('dhuhr', 'Dhuhr'),
              ('asr', 'Asr'),
              ('maghrib', 'Maghrib'),
              ('isha', 'Isha'),
            ]) ...[
              _AdjustmentRow(
                name: name,
                time: times.timeFor(key),
                minutes: times.preferences.minuteAdjustments[key] ?? 0,
                onChanged: (minutes) =>
                    times.setMinuteAdjustment(key, minutes).catchError((_) {}),
              ),
              const Divider(),
            ],
          ],
        ),
      ),
    );
  }
}

class _AdjustmentRow extends StatelessWidget {
  const _AdjustmentRow({
    required this.name,
    required this.time,
    required this.minutes,
    required this.onChanged,
  });

  final String name;
  final String? time;
  final int minutes;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: const TextStyle(fontSize: 16)),
              if (time != null) Note(time!),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                onPressed: minutes > -30 ? () => onChanged(minutes - 1) : null,
                tooltip: 'One minute earlier for $name',
                icon: const Icon(Icons.remove),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 60),
                child: Text(
                  '${minutes > 0 ? '+' : ''}$minutes min',
                  textAlign: TextAlign.center,
                ),
              ),
              IconButton(
                onPressed: minutes < 30 ? () => onChanged(minutes + 1) : null,
                tooltip: 'One minute later for $name',
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Privacy')),
    body: const PageBody(
      children: [
        Text(
          'Your prayers and settings are saved on this phone. If you sign in, your prayer history, name and email are also stored with your account so they can sync. You can delete them from the Account page.\n\n'
          'Location is read only when you tap "Use my location". Your phone\'s map service may look up the place name. Coordinates rounded to about 1 km are sent to AlAdhan to calculate prayer times.\n\n'
          'Tamam has no ads or analytics.',
          style: TextStyle(fontSize: 16, height: 1.5),
        ),
      ],
    ),
  );
}
