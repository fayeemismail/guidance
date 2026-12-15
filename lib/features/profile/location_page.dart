import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/theme/tamam_theme.dart';
import '../../core/widgets/page_body.dart';
import '../prayer_times/prayer_time_controller.dart';

class LocationPage extends StatefulWidget {
  const LocationPage({super.key});

  @override
  State<LocationPage> createState() => _LocationPageState();
}

class _LocationPageState extends State<LocationPage> {
  final _controller = PrayerTimeController.instance;
  String _query = '';
  bool _locating = false;

  Future<void> _useCurrentLocation() async {
    setState(() => _locating = true);
    try {
      await _controller.useCurrentLocation();
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      final text = error.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(text),
          action: text.contains('blocked')
              ? SnackBarAction(
                  label: 'Settings',
                  onPressed: Geolocator.openAppSettings,
                )
              : null,
        ),
      );
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _choose(PrayerLocation city) {
    _controller.setLocation(city).catchError((_) {});
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final cities = PrayerTimeController.availableCities.where(
      (city) =>
          city.name.toLowerCase().contains(query) ||
          city.country.toLowerCase().contains(query),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Location')),
      body: PageBody(
        children: [
          ListTile(
            enabled: !_locating,
            leading: const Icon(Icons.my_location),
            title: Text(_locating ? 'Finding you…' : 'Use my location'),
            onTap: _useCurrentLocation,
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (value) => setState(() => _query = value),
            decoration: const InputDecoration(
              labelText: 'Search cities',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 8),
          if (cities.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Note('No match. Use your location for other places.'),
            ),
          for (final city in cities) ...[
            ListTile(
              title: Text(city.name),
              subtitle: Text(city.country),
              selected: city.key == _controller.location.key,
              trailing: city.key == _controller.location.key
                  ? Icon(Icons.check, color: context.tamam.accent)
                  : null,
              onTap: () => _choose(city),
            ),
            const Divider(),
          ],
        ],
      ),
    );
  }
}
