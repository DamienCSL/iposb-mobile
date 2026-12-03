import '../../../../core/constants/iposb_status_map.dart';
import '../../../../core/constants/demo_zones.dart';
import '../../../../shared/enums/shipment_status.dart';
import '../../domain/entities/shipment.dart';

/// Maps PHP `/customer/orders` JSON into app [Shipment] entities.
abstract final class CustomerOrderMapper {
  static Shipment fromApi(
    Map<String, dynamic> order, {
    String customerId = '',
  }) {
    final cn = (order['cnNo'] ?? '').toString();
    final headerStatus = (order['status'] ?? 'BDE').toString().toUpperCase();
    final last = (order['lastMobileStatus'] ?? '').toString().toUpperCase();
    // Prefer terminal header holds (cancelled / unpaid) over an older ACC/PKU track.
    final code = (IposbStatusMap.isCancelledCode(headerStatus) ||
            headerStatus == 'AWAITING_PAYMENT')
        ? headerStatus
        : (last.isNotEmpty ? last : headerStatus);
    final created =
        DateTime.tryParse((order['createdAt'] ?? '').toString()) ??
        DateTime.now();
    final address = (order['address'] ?? '').toString();
    final dest = (order['destination'] ?? 'BKI').toString();
    final origin = (order['origin'] ?? 'BKI').toString();
    final originZone = (order['originZone'] ?? origin).toString();
    final destinationZone = (order['destinationZone'] ?? dest).toString();
    final senderAddress = (order['senderAddress'] ?? '').toString();
    final assignedDriver = order['assignedDriverId'];
    final assignedDriverId =
        assignedDriver == null || '$assignedDriver' == 'null'
        ? null
        : '$assignedDriver';
    final status = statusFromCnCode(code);
    final cancelled = status == ShipmentStatus.cancelled;
    final codStatus = order['codStatus']?.toString();
    // Prefer explicit API isCod; never treat leftover payMode=COD after cancel as active COD.
    final isCod = !cancelled &&
        order['isCod'] == true &&
        (codStatus?.toUpperCase() != 'VOID');

    return Shipment(
      id: cn,
      trackingNumber: cn,
      customerId: customerId,
      originAddress: senderAddress.isNotEmpty ? senderAddress : origin,
      originCity: DemoZones.labelOf(originZone),
      originProvince: 'Sabah',
      originZone: originZone,
      originLat: _toDouble(order['originLat']),
      originLng: _toDouble(order['originLng']),
      destinationAddress: address.isNotEmpty ? address : dest,
      destinationCity: DemoZones.labelOf(destinationZone),
      destinationProvince: 'Sabah',
      destinationZone: destinationZone,
      destinationLat: _toDouble(order['destinationLat']),
      destinationLng: _toDouble(order['destinationLng']),
      weightKg: (order['weight'] as num?)?.toDouble() ?? 1,
      packageCount: (order['pieces'] as num?)?.toInt() ?? 1,
      packageDescription: null,
      status: status,
      createdAt: created,
      updatedAt:
          DateTime.tryParse((order['updatedAt'] ?? '').toString()) ?? created,
      deliveryDriverId: assignedDriverId,
      originDropPointId: order['originDropPointId']?.toString(),
      destinationDropPointId: order['destinationDropPointId']?.toString(),
      originHubId: order['plannedViaHub']?.toString(),
      destinationHubId: order['plannedDestHub']?.toString(),
      isCod: isCod,
      payMode: order['payMode']?.toString(),
      codStatus: codStatus,
      expectedCodAmt: isCod
          ? _toDouble(order['expectedAmt'] ?? order['cashAmt'])
          : null,
      collectedCodAmt: isCod ? _toDouble(order['collectedAmt']) : null,
      totalAmount: _toDouble(order['totalAmount']),
      invoiceNo: order['invoiceNo']?.toString(),
      invoicePaid: order['invoicePaid'] == true ||
          (order['invoiceStatus']?.toString().toUpperCase() == 'PAY'),
      customerLabel: order['customerLabel']?.toString(),
    );
  }

  static double? _toDouble(dynamic raw) {
    if (raw is num) return raw.toDouble();
    return double.tryParse('$raw');
  }

  static ShipmentStatus statusFromCnCode(String code) {
    final upper = code.toUpperCase();
    if (IposbStatusMap.isCancelledCode(upper)) return ShipmentStatus.cancelled;
    if (const {'POD', 'PCC', 'PFP', 'PCB', 'PAE'}.contains(upper)) {
      return ShipmentStatus.delivered;
    }
    if (const {
      'UND',
      'OVN',
      'N13',
      'N12',
      'N9',
      'UTL',
      'RDL',
      'ADR',
    }.contains(upper)) {
      return ShipmentStatus.failed;
    }
    if (const {
      'OFD',
      'DRS',
      'SHB',
      'SCF',
      'CPA',
      'CPI',
      'SCN',
      'RSC',
    }.contains(upper)) {
      return ShipmentStatus.outForDelivery;
    }
    if (upper == 'PKU') return ShipmentStatus.pickedUp;
    if (const {'ACC'}.contains(upper)) return ShipmentStatus.assigned;
    if (const {'BDE', ''}.contains(upper)) return ShipmentStatus.pending;
    // Prefer customer label semantics for everything else.
    final label = IposbStatusMap.customerLabelOf(upper);
    return switch (label) {
      'Order Confirmed' || 'Pending Pickup' => ShipmentStatus.pending,
      'Awaiting Pickup' ||
      'Courier Assigned' ||
      'Assigned — awaiting pickup' => ShipmentStatus.assigned,
      'Shipment Picked Up' || 'Collected' => ShipmentStatus.pickedUp,
      'Out for Delivery' ||
      'To Be Delivered' ||
      'Awaiting Collection at Station' ||
      'Ready for Self-Collection' ||
      'At Collection Point' ||
      'Self-Collection Notice Sent' ||
      'Arrived at Delivery Station' ||
      'Preparing for Delivery' ||
      'Customer Request Reschedule' => ShipmentStatus.outForDelivery,
      'Delivered' || 'Signed / Delivered' => ShipmentStatus.delivered,
      'Unsuccessful Delivery Attempt' ||
      'Awaiting Redelivery' ||
      'Address Issue' ||
      'Delivery Unsuccessful' ||
      'Delivery Delayed' ||
      'Damaged Parcel' ||
      'Lost Shipment' ||
      'Shipment Held' ||
      'Problematic / Delayed' => ShipmentStatus.failed,
      _ => ShipmentStatus.inTransit,
    };
  }

  static String branchFromZone(String zone) {
    final z = zone.toUpperCase();
    if (z.contains('SAND')) return 'SDK';
    if (z.contains('TAWAU')) return 'TWU';
    if (z.contains('INTERIOR') || z.contains('KK') || z.contains('WEST')) {
      return 'BKI';
    }
    if (z.length <= 10 && RegExp(r'^[A-Z0-9]+$').hasMatch(z)) return z;
    return 'BKI';
  }
}
