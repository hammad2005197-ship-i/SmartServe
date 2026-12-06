import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/theme.dart';
import '../../services/location_service.dart';
import '../../widgets/loading_button.dart';
import '../../widgets/osm_map.dart';

/// Customer picks the service location on a free OpenStreetMap map.
/// Returns a LatLng via Navigator.pop.
class LocationPickerScreen extends StatefulWidget {
  final LatLng? initial;
  const LocationPickerScreen({super.key, this.initial});
  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  static const _lahore = LatLng(31.5204, 74.3587);
  final _map = MapController();
  LatLng? _picked;

  @override
  void initState() {
    super.initState();
    _picked = widget.initial;
  }

  Future<void> _useMyLocation() async {
    final p = await LocationService.current();
    final ll = LatLng(p.latitude, p.longitude);
    setState(() => _picked = ll);
    _map.move(ll, 16);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Service location')),
      body: Column(children: [
        Expanded(
          child: OsmMap(
            controller: _map,
            center: _picked ?? _lahore,
            zoom: _picked == null ? 11 : 16,
            marker: _picked,
            onTap: (ll) => setState(() => _picked = ll),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              Text(
                _picked == null
                    ? 'Tap on the map to drop the pin at your service address.'
                    : 'Selected: ${_picked!.latitude.toStringAsFixed(5)}, ${_picked!.longitude.toStringAsFixed(5)}',
                style: const TextStyle(color: AppColors.textMuted),
              ),
              const SizedBox(height: 10),
              LoadingButton(label: 'Use my current location', icon: Icons.my_location, variant: ButtonVariant.outlined, onPressed: _useMyLocation),
              if (_picked != null) ...[
                const SizedBox(height: 10),
                LoadingButton(
                  label: 'Check on Google Maps',
                  icon: Icons.map_outlined,
                  variant: ButtonVariant.text,
                  height: 44,
                  onPressed: () => LocationService.openInGoogleMaps(_picked!.latitude, _picked!.longitude),
                ),
              ],
              const SizedBox(height: 10),
              ElevatedButton(
                onPressed: _picked == null ? null : () => Navigator.pop(context, _picked),
                child: const Text('Confirm location'),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
