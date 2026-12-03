/// Shopee-style order tabs on the customer Orders page.
enum OrderTab {
  all('All'),
  toPay('To pay'),
  toShip('To ship'),
  shipping('Shipping'),
  delivered('Delivered'),
  closed('Cancelled / Returns');

  const OrderTab(this.label);
  final String label;
}

/// One row of `GET /customer/orders`, kept close to the API so tabs can use raw codes.
class CustomerOrder {
  const CustomerOrder({
    required this.cnNo,
    required this.cnStatus,
    required this.stageCode,
    required this.label,
    required this.recipientName,
    required this.originZone,
    required this.destinationZone,
    required this.pieces,
    required this.weight,
    required this.payMode,
    required this.transportMode,
    required this.transportLabel,
    this.totalAmount,
    this.createdAt,
    this.estimatedDeliveryAt,
    this.isCodFlag,
    this.invoiceNo,
    this.invoicePaid = false,
  });

  final String cnNo;

  /// `t_consignment.cn_status` (AWAITING_PAYMENT, BDE, CAN, POD…).
  final String cnStatus;

  /// Latest scan code, falling back to [cnStatus].
  final String stageCode;
  final String label;
  final String recipientName;
  final String originZone;
  final String destinationZone;
  final int pieces;
  final double weight;
  final String payMode;
  final String transportMode;
  final String transportLabel;
  final double? totalAmount;
  final DateTime? createdAt;
  final DateTime? estimatedDeliveryAt;
  final bool? isCodFlag;
  final String? invoiceNo;
  final bool invoicePaid;

  static const _delivered = {'POD', 'PCC', 'PFP', 'PCB', 'PAE'};
  static const _closed = {'CAN', 'CNX', 'CXL', 'RTS', 'RTN', 'RTC'};
  static const _notShipped = {'', 'BDE', 'ACC', 'PKA'};

  bool get isCancelled =>
      _closed.contains(cnStatus) ||
      const {'CAN', 'CNX', 'CXL'}.contains(stageCode);

  /// Active COD only — cancelled / voided COD must not show as COD.
  bool get isCod =>
      !isCancelled && (isCodFlag == true || (isCodFlag == null && payMode == 'COD'));
  bool get needsPayment =>
      !isCancelled && (cnStatus == 'AWAITING_PAYMENT' || cnStatus == 'D4');
  bool get canCancel => needsPayment || _notShipped.contains(stageCode);

  OrderTab get tab {
    if (needsPayment) return OrderTab.toPay;
    if (_closed.contains(cnStatus) || _closed.contains(stageCode)) {
      return OrderTab.closed;
    }
    if (_delivered.contains(cnStatus) || _delivered.contains(stageCode)) {
      return OrderTab.delivered;
    }
    if (_notShipped.contains(stageCode)) return OrderTab.toShip;
    return OrderTab.shipping;
  }

  factory CustomerOrder.fromApi(Map<String, dynamic> o) {
    String s(String k) => (o[k] ?? '').toString().trim();
    double? d(String k) {
      final v = o[k];
      if (v is num) return v.toDouble();
      return double.tryParse('${v ?? ''}');
    }

    final status = s('status').toUpperCase();
    final last = s('lastMobileStatus').toUpperCase();
    final stage = last.isNotEmpty ? last : status;
    final cancelled = const {'CAN', 'CNX', 'CXL'}.contains(status) ||
        const {'CAN', 'CNX', 'CXL'}.contains(stage);
    final apiLabel = s('customerLabel');
    final label = cancelled
        ? 'Cancelled'
        : (apiLabel.isNotEmpty
            ? apiLabel
            : (status.isNotEmpty ? status : stage));
    return CustomerOrder(
      cnNo: s('cnNo'),
      cnStatus: status,
      stageCode: stage,
      label: label,
      recipientName: s('recipientName'),
      originZone: s('originZone').isNotEmpty ? s('originZone') : s('origin'),
      destinationZone: s('destinationZone').isNotEmpty
          ? s('destinationZone')
          : s('destination'),
      pieces: (o['pieces'] as num?)?.toInt() ?? 1,
      weight: d('weight') ?? 0,
      payMode: s('payMode').toUpperCase() == 'COD' ? 'COD' : 'PPD',
      transportMode: s('transportMode').isEmpty ? 'road' : s('transportMode'),
      transportLabel: s('transportModeLabel'),
      totalAmount: d('totalAmount'),
      createdAt: DateTime.tryParse(s('createdAt')),
      estimatedDeliveryAt: DateTime.tryParse(s('estimatedDeliveryAt')),
      isCodFlag: o.containsKey('isCod') ? o['isCod'] == true : null,
      invoiceNo: s('invoiceNo').isEmpty ? null : s('invoiceNo'),
      invoicePaid: o['invoicePaid'] == true ||
          s('invoiceStatus').toUpperCase() == 'PAY',
    );
  }
}
