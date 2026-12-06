import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/theme.dart';

/// Free OpenStreetMap map (no API key, no billing).
/// Tiles: © OpenStreetMap contributors — attribution is shown in the corner as required.
class OsmMap extends StatelessWidget {
  final LatLng center;
  final double zoom;
  final LatLng? marker;
  final void Function(LatLng point)? onTap;
  final MapController? controller;
  final bool interactive;

  const OsmMap({
    super.key,
    required this.center,
    this.zoom = 15,
    this.marker,
    this.onTap,
    this.controller,
    this.interactive = true,
  });

  @override
  Widget build(BuildContext context) {
    return FlutterMap(
      mapController: controller,
      options: MapOptions(
        initialCenter: center,
        initialZoom: zoom,
        onTap: onTap == null ? null : (_, point) => onTap!(point),
        interactionOptions: InteractionOptions(
          flags: interactive ? InteractiveFlag.all & ~InteractiveFlag.rotate : InteractiveFlag.none,
        ),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.smartserve.smart_serve',
        ),
        if (marker != null)
          MarkerLayer(markers: [
            Marker(
              point: marker!,
              width: 48,
              height: 48,
              alignment: Alignment.topCenter,
              child: const Icon(Icons.location_on, color: AppColors.danger, size: 48),
            ),
          ]),
        const Align(
          alignment: Alignment.bottomRight,
          child: Padding(
            padding: EdgeInsets.all(4),
            child: DecoratedBox(
              decoration: BoxDecoration(color: Color(0xCCFFFFFF)),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text('© OpenStreetMap contributors', style: TextStyle(fontSize: 10, color: Colors.black87)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
