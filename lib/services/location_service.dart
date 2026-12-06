import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api_client.dart';

class LocationService {
  LocationService._();

  /// Asks for permission (only when the user taps "Use my location") and returns the position.
  static Future<Position> current() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw ApiException('Location is turned off. Please enable GPS.');
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied) throw ApiException('Location permission denied');
    if (perm == LocationPermission.deniedForever) {
      throw ApiException('Location permission is permanently denied. Enable it in phone Settings.');
    }
    // 1) Fast path: last known position (instant, no GPS wait).
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) return last;
    } catch (_) {}
    // 2) Fresh fix with medium accuracy and a short timeout so the app never hangs.
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 10)),
      );
    } catch (_) {}
    // 3) Fallback: read the GPS chip directly (also works on emulators / phones without Play Services).
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: AndroidSettings(
          accuracy: LocationAccuracy.high,
          forceLocationManager: true,
          timeLimit: const Duration(seconds: 15),
        ),
      );
    } catch (_) {
      throw ApiException('Could not get your location. Make sure GPS is on and try again.');
    }
  }

  /// Opens Google Maps turn-by-turn directions (works even without a Maps API key).
  static Future<void> openDirections(double lat, double lng) async {
    final uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw ApiException('Could not open Google Maps');
    }
  }

  /// Shows a point in the Google Maps app (official URL, no API key, no billing).
  static Future<void> openInGoogleMaps(double lat, double lng) async {
    final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw ApiException('Could not open Google Maps');
    }
  }
}
