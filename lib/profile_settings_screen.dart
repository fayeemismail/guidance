import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import 'features/auth/account_section.dart';
import 'features/prayer_times/prayer_time_controller.dart';
import 'features/reminders/reminder_settings_section.dart';

const _green = Color(0xFF163D32);
const _ink = Color(0xFF102A24);
const _muted = Color(0xFF69736E);
const _gold = Color(0xFFB69A5A);
const _paper = Color(0xFFF8F6F0);
const _line = Color(0xFFE8E3D7);

class ProfileSettingsScreen extends StatefulWidget {
  const ProfileSettingsScreen({super.key, required this.controller});

  final PrayerTimeController controller;

  @override
  State<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends State<ProfileSettingsScreen> {
  PrayerTimeController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_refresh);
    _controller.initialize();
  }

  @override
  void dispose() {
    _controller.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _chooseCity() async {
    final selected = await showModalBottomSheet<PrayerLocation>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _paper,
      showDragHandle: true,
      builder: (_) =>
          _CityPickerSheet(cities: PrayerTimeController.availableCities),
    );
    if (selected == null) return;
    await _runSettingAction(() => _controller.setLocation(selected));
  }

  Future<void> _useCurrentLocation() async {
    try {
      await _controller.useCurrentLocation();
    } catch (error) {
      if (!mounted) return;
      final blocked = error.toString().contains('blocked');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
          action: blocked
              ? SnackBarAction(
                  label: 'Settings',
                  onPressed: Geolocator.openAppSettings,
                )
              : null,
        ),
      );
    }
  }

  Future<void> _runSettingAction(Future<void> Function() action) async {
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

  @override
  Widget build(BuildContext context) {
    final preferences = _controller.preferences;
    final selectedMethod = PrayerCalculationMethod.values.firstWhere(
      (method) => method.id == preferences.methodId,
      orElse: () => PrayerCalculationMethod.values.first,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 36),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SettingsBrand(),
              const SizedBox(height: 34),
              const AccountSection(),
              const SizedBox(height: 24),
              Text(
                'Your prayer settings',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: _ink,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                'Set the place and timing method that feel right for you.',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: _muted, height: 1.45),
              ),
              const SizedBox(height: 24),
              _SectionLabel(title: 'LOCATION'),
              const SizedBox(height: 10),
              _SettingsCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: const Color(0x1FB69A5A),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.location_on_outlined,
                            color: _green,
                            size: 21,
                          ),
                        ),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                preferences.location.name,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(
                                      color: _ink,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${preferences.location.country} · ${_controller.timeZoneId ?? preferences.location.timeZoneId}',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: _muted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _chooseCity,
                            icon: const Icon(Icons.search_rounded, size: 18),
                            label: const Text('Choose city'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: _controller.isLoading
                                ? null
                                : _useCurrentLocation,
                            icon: const Icon(
                              Icons.my_location_rounded,
                              size: 17,
                            ),
                            label: const Text('Use location'),
                            style: FilledButton.styleFrom(
                              foregroundColor: _green,
                              backgroundColor: const Color(0x1FB69A5A),
                              visualDensity: VisualDensity.standard,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              _SectionLabel(title: 'PRAYER TIMES'),
              const SizedBox(height: 10),
              _SettingsCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Calculation method',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: _ink,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                        if (_controller.isLoading)
                          const SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int>(
                      initialValue: selectedMethod.id,
                      decoration: const InputDecoration(
                        filled: true,
                        fillColor: Color(0xFFFAF8F5),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.all(Radius.circular(14)),
                          borderSide: BorderSide(color: _line),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.all(Radius.circular(14)),
                          borderSide: BorderSide(color: _line),
                        ),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ),
                      items: [
                        for (final method in PrayerCalculationMethod.values)
                          DropdownMenuItem(
                            value: method.id,
                            child: Text(
                              method.note == null
                                  ? method.name
                                  : '${method.name} · ${method.note}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _controller.isLoading
                          ? null
                          : (value) {
                              if (value != null) {
                                _runSettingAction(
                                  () => _controller.setMethod(value),
                                );
                              }
                            },
                    ),
                    const SizedBox(height: 15),
                    Text(
                      'Asr calculation',
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(color: _ink, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(
                          value: 0,
                          label: Text('Shafi / standard'),
                        ),
                        ButtonSegment(value: 1, label: Text('Hanafi')),
                      ],
                      selected: {preferences.school},
                      onSelectionChanged: _controller.isLoading
                          ? null
                          : (selection) => _runSettingAction(
                              () => _controller.setSchool(selection.first),
                            ),
                      style: SegmentedButton.styleFrom(
                        selectedBackgroundColor: const Color(0x1FB69A5A),
                        selectedForegroundColor: _green,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              _SectionLabel(title: 'MINUTE ADJUSTMENTS'),
              const SizedBox(height: 10),
              _SettingsCard(
                child: Column(
                  children: [
                    for (final prayer in const [
                      ('fajr', 'Fajr'),
                      ('dhuhr', 'Dhuhr'),
                      ('asr', 'Asr'),
                      ('maghrib', 'Maghrib'),
                      ('isha', 'Isha'),
                    ])
                      _AdjustmentRow(
                        name: prayer.$2,
                        minutes: preferences.minuteAdjustments[prayer.$1] ?? 0,
                        onDecrease: () => _runSettingAction(
                          () => _controller.setMinuteAdjustment(
                            prayer.$1,
                            (preferences.minuteAdjustments[prayer.$1] ?? 0) - 1,
                          ),
                        ),
                        onIncrease: () => _runSettingAction(
                          () => _controller.setMinuteAdjustment(
                            prayer.$1,
                            (preferences.minuteAdjustments[prayer.$1] ?? 0) + 1,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const ReminderSettingsSection(),
              const SizedBox(height: 22),
              _InfoNote(
                icon: Icons.info_outline_rounded,
                text: selectedMethod.id == 16
                    ? 'Dubai is an experimental calculation method. AlAdhan timings may differ from your local mosque or official timetable. You can adjust each prayer by minutes.'
                    : 'AlAdhan calculates times from your selected location and method. Local mosque or authority timetables can differ; adjust minutes to match your preference.',
              ),
              const SizedBox(height: 10),
              _InfoNote(
                icon: Icons.cloud_download_outlined,
                text:
                    _controller.errorMessage ??
                    [
                      ?_controller.lastUpdatedLabel,
                      'This month and next are downloaded when online and kept on this device for offline use.',
                    ].join('. '),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _controller.isLoading
                      ? null
                      : () => _runSettingAction(_controller.refresh),
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(
                    _controller.isLoading
                        ? 'Updating times…'
                        : 'Refresh prayer times',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: _green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: const StadiumBorder(
                      side: BorderSide(color: _gold, width: 0.8),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CityPickerSheet extends StatefulWidget {
  const _CityPickerSheet({required this.cities});
  final List<PrayerLocation> cities;

  @override
  State<_CityPickerSheet> createState() => _CityPickerSheetState();
}

class _CityPickerSheetState extends State<_CityPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final cities = widget.cities.where((city) {
      final search = _query.trim().toLowerCase();
      return search.isEmpty ||
          city.name.toLowerCase().contains(search) ||
          city.country.toLowerCase().contains(search);
    }).toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.72,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Choose a city',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(color: _ink, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              TextField(
                autofocus: true,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  hintText: 'Search UAE or Kerala cities',
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: _line),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: _line),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: cities.isEmpty
                    ? const Center(
                        child: Text(
                          'No saved city matches. Use current location for another place.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: _muted),
                        ),
                      )
                    : ListView.separated(
                        itemCount: cities.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1, color: _line),
                        itemBuilder: (context, index) {
                          final city = cities[index];
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 4,
                            ),
                            leading: const Icon(
                              Icons.location_city_outlined,
                              color: _green,
                            ),
                            title: Text(city.name),
                            subtitle: Text(city.country),
                            trailing: const Icon(
                              Icons.arrow_forward_ios_rounded,
                              color: _gold,
                              size: 15,
                            ),
                            onTap: () => Navigator.pop(context, city),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsBrand extends StatelessWidget {
  const _SettingsBrand();

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: _green,
          shape: BoxShape.circle,
          border: Border.all(color: _gold),
        ),
        child: const Icon(
          Icons.spa_rounded,
          color: Color(0xFFD9C58D),
          size: 19,
        ),
      ),
      const SizedBox(width: 10),
      Text(
        'TAMAM',
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: _ink,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.4,
        ),
      ),
    ],
  );
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) => Text(
    title,
    style: Theme.of(context).textTheme.labelMedium?.copyWith(
      color: _gold,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.25,
    ),
  );
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: _line),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0D102A24),
          blurRadius: 12,
          offset: Offset(0, 4),
        ),
      ],
    ),
    child: child,
  );
}

class _AdjustmentRow extends StatelessWidget {
  const _AdjustmentRow({
    required this.name,
    required this.minutes,
    required this.onDecrease,
    required this.onIncrease,
  });

  final String name;
  final int minutes;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            name,
            style: Theme.of(context).textTheme.bodyLarge
                ?.copyWith(color: _ink, fontWeight: FontWeight.w600),
          ),
        ),
        IconButton.filledTonal(
          onPressed: onDecrease,
          visualDensity: VisualDensity.compact,
          style: IconButton.styleFrom(
            foregroundColor: _green,
            backgroundColor: const Color(0x1FB69A5A),
          ),
          icon: const Icon(Icons.remove_rounded),
          tooltip: 'Subtract one minute from $name',
        ),
        SizedBox(
          width: 72,
          child: Text(
            '${minutes > 0 ? '+' : ''}$minutes min',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelLarge
                ?.copyWith(color: _green, fontWeight: FontWeight.w700),
          ),
        ),
        IconButton.filledTonal(
          onPressed: onIncrease,
          visualDensity: VisualDensity.compact,
          style: IconButton.styleFrom(
            foregroundColor: _green,
            backgroundColor: const Color(0x1FB69A5A),
          ),
          icon: const Icon(Icons.add_rounded),
          tooltip: 'Add one minute to $name',
        ),
      ],
    ),
  );
}

class _InfoNote extends StatelessWidget {
  const _InfoNote({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFFFAF8F5),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: _line),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: _gold),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: _muted, height: 1.45),
          ),
        ),
      ],
    ),
  );
}
