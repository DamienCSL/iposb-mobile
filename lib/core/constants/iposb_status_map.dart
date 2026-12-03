/// Frozen SOP status codes (see integration/STATUS_MAP.md).
/// Includes Yoyi / drop-point self-collection path (CPA → SCN → CPI → POD).
abstract final class IposbStatusMap {
  static const accept = 'ACC';
  static const pickedUp = 'PKU';
  static const arrivedHub = 'ARR';
  static const sorted = 'SRT';
  static const storekeeper = 'SHB';
  static const atHub = 'HUB';
  static const outForDelivery = 'OFD';
  static const withCourier = 'DRS';
  static const delivered = 'POD';
  static const undelivered = 'UND';
  static const overnight = 'OVN';
  static const selfCollect = 'SCF';
  static const cpArrival = 'CPA';
  static const cpNotify = 'SCN';
  static const cpInbound = 'CPI';
  static const returnReg = 'RTN';

  /// Cargo team airport / port milestones (air & sea). Timeline-only; customers see "In Transit".
  static const cargoLodged = 'CGL';
  static const cargoCollected = 'CGC';

  static const pipelineActions = [
    accept,
    pickedUp,
    arrivedHub,
    sorted,
    storekeeper,
    outForDelivery,
    withCourier,
    delivered,
    undelivered,
  ];

  static const pickupActions = [accept, pickedUp, atHub, arrivedHub];
  static const deliveryActions = [
    withCourier,
    outForDelivery,
    delivered,
    undelivered,
    selfCollect,
    cpArrival,
  ];

  static const yoyiActions = [
    cpArrival,
    cpNotify,
    cpInbound,
    selfCollect,
    delivered,
  ];

  /// Yoyi abnormal outbound Y1–Y6 → suggested next IPOSB status.
  static const yoyiAbnormalNext = <String, String>{
    'Y1': returnReg, // reject / refuse pay
    'Y2': returnReg, // overdue self-collect
    'Y3': outForDelivery, // wants home delivery
    'Y4': undelivered, // other
    'Y5': 'N12', // damaged
    'Y6': 'N13', // lost
  };

  static bool isDeliveredPod(String code) {
    final upper = code.toUpperCase();
    return upper == delivered ||
        upper == 'PCC' ||
        upper == 'PFP' ||
        upper == 'PCB';
  }

  static String labelOf(String code) => switch (code.toUpperCase()) {
    accept => 'Accept / assign',
    pickedUp => 'Pickup from seller',
    arrivedHub => 'Arrive at hub (normal path)',
    sorted => 'Sort (SBH325/326)',
    storekeeper => 'Storekeeper receive',
    atHub => 'Hub handoff (skip sort)',
    outForDelivery => 'Out for delivery',
    withCourier => 'With courier (DRS)',
    delivered => 'Delivered (POD)',
    undelivered => 'Undelivered',
    overnight => 'Overnight scan',
    selfCollect => 'Self-collection (ready)',
    cpArrival => 'Yoyi CP arrival (consult)',
    cpNotify => 'Self-collect notice sent',
    cpInbound => 'Yoyi CP inbound (shelved)',
    returnReg => 'Return registration',
    cargoLodged => 'Lodged at airport / port',
    cargoCollected => 'Collected from airport / port',
    _ => code,
  };

  /// Customer-facing short labels (chips / summary) — SOP shipment flow.
  static String customerLabelOf(String code) => switch (code.toUpperCase()) {
    'BDE' => 'Order Confirmed',
    accept => 'Awaiting Pickup',
    pickedUp => 'Shipment Picked Up',
    arrivedHub => 'Arrived at Origin Hub',
    sorted => 'Sorting in Progress',
    atHub => 'Arrived at Destination Hub',
    'GWD' => 'Departed Hub',
    'INB' || 'MNF' || cargoLodged || cargoCollected => 'In Transit',
    storekeeper => 'Arrived at Delivery Station',
    outForDelivery || withCourier => 'Out for Delivery',
    selfCollect || cpInbound || cpNotify => 'Awaiting Collection at Station',
    cpArrival => 'At Collection Point',
    delivered || 'PCC' || 'PFP' || 'PCB' => 'Delivered',
    undelivered => 'Unsuccessful Delivery Attempt',
    overnight || 'RDL' => 'Awaiting Redelivery',
    'RSC' => 'Customer Request Reschedule',
    'ADR' => 'Address Issue',
    'HLD' => 'Shipment Held',
    'N12' || 'N9' => 'Damaged Parcel',
    'N13' || 'UTL' => 'Lost Shipment',
    returnReg || 'RTS' || 'RTT' || 'RTH' || 'RTF' || 'RTC' => 'Return to Sender',
    'CAN' || 'CNX' || 'CXL' => 'Cancelled',
    'AWAITING_PAYMENT' => 'Awaiting Payment',
    _ => 'In Transit',
  };

  static bool isCancelledCode(String code) {
    final upper = code.toUpperCase().trim();
    return upper == 'CAN' || upper == 'CNX' || upper == 'CXL';
  }

  /// Customer timeline sentence (no ops codes / internal notes).
  static String detailLabelOf(String code, {String? location, String? note}) {
    final key = code.toUpperCase().trim();
    final place = friendlyPlace(location);
    final at = place.isNotEmpty ? ' at our $place' : '';
    final from = place.isNotEmpty ? ' from $place' : '';
    final inPlace = place.isNotEmpty ? ' in $place' : '';

    return switch (key) {
      'BDE' => 'Your order has been confirmed and is awaiting pickup',
      'ACC' => 'A courier has been assigned — your parcel is awaiting pickup',
      'PKU' =>
        place.isNotEmpty
            ? 'Your parcel has been picked up from the sender$inPlace'
            : 'Your parcel has been picked up from the sender',
      'ARR' =>
        place.isNotEmpty
            ? 'Your parcel has arrived at the origin hub$inPlace'
            : 'Your parcel has arrived at the origin hub',
      'SRT' || 'MNF' =>
        place.isNotEmpty
            ? 'Your parcel is being sorted$at'
            : 'Your parcel is being sorted at our hub',
      'GWD' =>
        place.isNotEmpty
            ? 'Your parcel has departed from our $place'
            : 'Your parcel has departed from the hub',
      'INB' =>
        place.isNotEmpty
            ? 'Your parcel is in transit$from'
            : 'Your parcel is in transit',
      cargoLodged =>
        place.isNotEmpty
            ? 'Your parcel is in transit — handed to the airline / shipping line$inPlace'
            : 'Your parcel is in transit — handed to the airline / shipping line',
      cargoCollected =>
        place.isNotEmpty
            ? 'Your parcel is in transit — collected from the airport / port$inPlace and on its way to our hub'
            : 'Your parcel is in transit — collected from the airport / port and on its way to our hub',
      'HUB' =>
        place.isNotEmpty
            ? 'Your parcel has arrived at the destination hub$inPlace'
            : 'Your parcel has arrived at the destination hub',
      'SHB' =>
        place.isNotEmpty
            ? 'Your parcel has arrived at the delivery station$inPlace'
            : 'Your parcel has arrived at the delivery station',
      'OFD' =>
        place.isNotEmpty
            ? 'Your parcel is out for delivery$from'
            : 'Your parcel is out for delivery',
      'DRS' => 'Your parcel is with the courier for delivery',
      'SCF' =>
        place.isNotEmpty
            ? 'Please collect your parcel at the station$inPlace'
            : 'Please collect your parcel at the station',
      'CPA' =>
        place.isNotEmpty
            ? 'Your parcel has arrived at the collection point$inPlace — we are confirming with you'
            : 'Your parcel has arrived at the collection point — we are confirming with you',
      'SCN' =>
        'We have sent you a notice to collect your parcel at the station',
      'CPI' =>
        place.isNotEmpty
            ? 'Your parcel is ready for pickup at the collection point$inPlace'
            : 'Your parcel is ready for pickup at the collection point',
      'POD' ||
      'PCC' ||
      'PFP' ||
      'PCB' => 'Your parcel has been delivered successfully',
      'UND' =>
        place.isNotEmpty
            ? 'Delivery was attempted$inPlace but was unsuccessful — we will try again'
            : 'Delivery was attempted but was unsuccessful — we will try again',
      'OVN' || 'RDL' =>
        place.isNotEmpty
            ? 'A second delivery is being scheduled$inPlace'
            : 'A second delivery is being scheduled',
      'RSC' =>
        'The delivery time has been rescheduled at the customer’s request',
      'ADR' =>
        place.isNotEmpty
            ? 'The delivery address needs to be confirmed$inPlace'
            : 'The delivery address needs to be confirmed',
      'HLD' =>
        place.isNotEmpty
            ? 'Your parcel is temporarily on hold$inPlace'
            : 'Your parcel is temporarily on hold',
      'RTN' || 'RTS' => 'Your parcel is being returned to the sender',
      'N13' ||
      'UTL' => 'Your parcel is recorded as lost — our team is following up',
      'N12' ||
      'N9' => 'Your parcel was reported damaged — our team is following up',
      'CAN' || 'CNX' || 'CXL' => 'This order has been cancelled',
      _ => customerLabelOf(key),
    };
  }

  static String friendlyPlace(String? location) {
    final loc = (location ?? '').toUpperCase().trim();
    if (loc.isEmpty) return '';
    return switch (loc) {
      'BKI' || 'KUL' => 'Kota Kinabalu',
      'SDK' => 'Sandakan',
      'TWU' => 'Tawau',
      'SBH325' => 'Kota Kinabalu receiving hub',
      'SBH326' => 'Kota Kinabalu delivery station',
      '805' => 'Kota Kinabalu sorting centre',
      'SDK-ST1' => 'Sandakan station',
      'TWU-ST1' => 'Tawau station',
      _ => loc,
    };
  }

  /// Default hub when scan omits location (SOP KK demo flow).
  static String defaultLocForStatus(
    String code, {
    String? origin,
    String? dest,
  }) {
    final key = code.toUpperCase().trim();
    final from = (origin ?? 'BKI').toUpperCase().trim();
    final to = (dest ?? from).toUpperCase().trim();
    return switch (key) {
      'ARR' ||
      'SHB' ||
      'HUB' ||
      'SCF' ||
      'CPA' ||
      'CPI' ||
      'SCN' => key == 'ARR' ? 'SBH325' : 'SBH326',
      'SRT' || 'MNF' => '805',
      'PKU' || 'ACC' || 'BDE' || 'GWD' => from.isNotEmpty ? from : 'BKI',
      'OFD' ||
      'DRS' ||
      'POD' ||
      'UND' ||
      'OVN' ||
      'RTN' => to.isNotEmpty ? to : 'BKI',
      _ => to.isNotEmpty ? to : 'BKI',
    };
  }
}
