import 'package:latlong2/latlong.dart';

/// A public drop point from `GET /drop-points` (counter / locker / partner shop).
class DropPoint {
  const DropPoint({
    required this.id,
    required this.code,
    required this.name,
    required this.address,
    required this.dropType,
    this.phone,
    this.notes,
    this.lat,
    this.lng,
    this.distanceKm,
  });

  factory DropPoint.fromApi(Map<String, dynamic> j) {
    double? d(Object? v) => v is num ? v.toDouble() : double.tryParse('$v');
    String? s(Object? v) {
      final t = v?.toString().trim() ?? '';
      return t.isEmpty ? null : t;
    }

    return DropPoint(
      id: (j['id'] as num?)?.toInt() ?? 0,
      code: '${j['code'] ?? ''}',
      name: '${j['name'] ?? j['code'] ?? 'Drop point'}',
      address: '${j['address'] ?? ''}',
      dropType: '${j['dropType'] ?? 'both'}'.toLowerCase(),
      phone: s(j['phone']),
      notes: s(j['notes']),
      lat: d(j['lat']),
      lng: d(j['lng']),
    );
  }

  final int id;
  final String code;
  final String name;
  final String address;

  /// pickup = takes parcels in, delivery = self-collect only, both.
  final String dropType;
  final String? phone;
  final String? notes;
  final double? lat;
  final double? lng;
  final double? distanceKm;

  bool get acceptsDropOff => dropType != 'delivery';
  bool get allowsSelfCollect => dropType != 'pickup';
  LatLng? get point => lat != null && lng != null ? LatLng(lat!, lng!) : null;

  DropPoint withDistanceFrom(LatLng? from) {
    final p = point;
    if (from == null || p == null) return this;
    return DropPoint(
      id: id,
      code: code,
      name: name,
      address: address,
      dropType: dropType,
      phone: phone,
      notes: notes,
      lat: lat,
      lng: lng,
      distanceKm: const Distance().as(LengthUnit.Meter, from, p) / 1000,
    );
  }
}
