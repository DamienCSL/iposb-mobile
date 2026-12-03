import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/network/driver_api_providers.dart';
import '../../../ops_map/data/driver_location_service.dart';
import '../../domain/entities/drop_point.dart';

class NearbyDropPoints {
  const NearbyDropPoints({required this.points, required this.from});

  /// Drop-off counters, nearest first when [from] is known.
  final List<DropPoint> points;

  /// Customer GPS; null when location is off or denied.
  final LatLng? from;
}

final nearbyDropPointsProvider = FutureProvider.autoDispose<NearbyDropPoints>((
  ref,
) async {
  final api = ref.watch(driverApiClientProvider);
  final results = await Future.wait([
    api.getPublicJson('/drop-points'),
    DriverLocationService().currentPosition(),
  ]);
  final json = results[0] as Map<String, dynamic>;
  final from = results[1] as LatLng?;

  final rows = json['dropPoints'];
  final points =
      (rows is List ? rows : const [])
          .whereType<Map>()
          .map((e) => DropPoint.fromApi(Map<String, dynamic>.from(e)))
          .where((p) => p.acceptsDropOff)
          .map((p) => p.withDistanceFrom(from))
          .toList()
        ..sort((a, b) {
          final da = a.distanceKm, db = b.distanceKm;
          if (da == null && db == null) return a.name.compareTo(b.name);
          if (da == null) return 1;
          if (db == null) return -1;
          return da.compareTo(db);
        });

  return NearbyDropPoints(points: points, from: from);
});
