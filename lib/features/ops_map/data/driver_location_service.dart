import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Result of a one-shot GPS fix for maps / booking.
class LocationFix {
  const LocationFix._({this.point, this.error});

  const LocationFix.ok(LatLng point) : this._(point: point);

  const LocationFix.fail(String error) : this._(error: error);

  final LatLng? point;
  final String? error;

  bool get ok => point != null;
}

/// Best-effort live GPS (customer booking + driver navigation).
class DriverLocationService {
  /// Legacy helper — returns null if denied/unavailable.
  Future<LatLng?> currentPosition() async {
    final fix = await currentFix();
    return fix.point;
  }

  /// GPS fix with a user-facing error when unavailable.
  Future<LocationFix> currentFix() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        return const LocationFix.fail(
          'Location is turned off. Enable GPS, then try again.',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        return const LocationFix.fail(
          'Location permission denied. Allow location access to use your current position.',
        );
      }
      if (permission == LocationPermission.deniedForever) {
        return const LocationFix.fail(
          'Location permission is blocked. Open app settings and allow location access.',
        );
      }
      if (permission == LocationPermission.unableToDetermine) {
        return const LocationFix.fail(
          'Could not determine location permission. Try again.',
        );
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      return LocationFix.ok(LatLng(pos.latitude, pos.longitude));
    } on LocationServiceDisabledException {
      return const LocationFix.fail(
        'Location is turned off. Enable GPS, then try again.',
      );
    } on PermissionDeniedException {
      return const LocationFix.fail(
        'Location permission denied. Allow location access to use your current position.',
      );
    } catch (_) {
      return const LocationFix.fail(
        'Could not get your current location. Check GPS signal and try again.',
      );
    }
  }
}
