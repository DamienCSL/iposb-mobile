import 'package:equatable/equatable.dart';

/// One physical parcel with its own weight and dimensions.
class ParcelLine extends Equatable {
  const ParcelLine({
    required this.weightKg,
    required this.lengthCm,
    required this.widthCm,
    required this.heightCm,
  });

  final double weightKg;
  final double lengthCm;
  final double widthCm;
  final double heightCm;

  Map<String, dynamic> toApi() => {
    'weight': weightKg,
    'lengthCm': lengthCm,
    'widthCm': widthCm,
    'heightCm': heightCm,
  };

  @override
  List<Object?> get props => [weightKg, lengthCm, widthCm, heightCm];
}

/// Input for creating a new customer shipment.
class CreateShipmentRequest extends Equatable {
  const CreateShipmentRequest({
    required this.originAddress,
    required this.originCity,
    required this.originProvince,
    required this.originZone,
    required this.originLat,
    required this.originLng,
    required this.destinationAddress,
    required this.destinationCity,
    required this.destinationProvince,
    required this.destinationZone,
    required this.destinationLat,
    required this.destinationLng,
    required this.weightKg,
    required this.packageCount,
    this.lengthCm,
    this.widthCm,
    this.heightCm,
    this.parcels,
    this.packageDescription,
    this.recipientName,
    this.recipientPhone,
    this.senderName,
    this.transportMode = 'road',
    this.linehaulMode,
    this.vesselName,
    this.voyageRef,
    this.sailingDate,
    this.portOrigin,
    this.portDestination,
    this.payMode = 'PPD',
    this.cashAmt,
    this.serviceType = 'STD',
  });

  final String originAddress;
  final String originCity;
  final String originProvince;
  final String originZone;
  final double originLat;
  final double originLng;
  final String destinationAddress;
  final String destinationCity;
  final String destinationProvince;
  final String destinationZone;
  final double destinationLat;
  final double destinationLng;
  final String? packageDescription;

  /// Total weight of all parcels (sum when [parcels] is set).
  final double weightKg;
  final int packageCount;

  /// Shared size when [parcels] is empty (legacy single dim set).
  final double? lengthCm;
  final double? widthCm;
  final double? heightCm;

  /// Per-parcel weight + dims (preferred).
  final List<ParcelLine>? parcels;

  final String? recipientName;
  final String? recipientPhone;
  final String? senderName;

  /// road | sea | air | multi
  final String transportMode;
  final String? linehaulMode;
  final String? vesselName;
  final String? voyageRef;
  final String? sailingDate;
  final String? portOrigin;
  final String? portDestination;

  /// PPD (prepaid) or COD
  final String payMode;
  final double? cashAmt;

  /// STD (standard) or EXP (express) — `t_consignment.srv_typ`.
  final String serviceType;

  @override
  List<Object?> get props => [
    originAddress,
    originCity,
    originProvince,
    originZone,
    originLat,
    originLng,
    destinationAddress,
    destinationCity,
    destinationProvince,
    destinationZone,
    destinationLat,
    destinationLng,
    packageDescription,
    weightKg,
    packageCount,
    lengthCm,
    widthCm,
    heightCm,
    parcels,
    recipientName,
    recipientPhone,
    senderName,
    transportMode,
    linehaulMode,
    vesselName,
    voyageRef,
    sailingDate,
    portOrigin,
    portDestination,
    payMode,
    cashAmt,
    serviceType,
  ];
}
