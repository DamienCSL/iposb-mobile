import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/config/env.dart';
import '../../../../core/network/driver_api_providers.dart';
import '../../../../core/network/driver_api_session.dart';
import '../../../../shared/enums/shipment_status.dart';
import '../../../shipment/domain/entities/create_shipment_request.dart';
import '../../../shipment/domain/entities/shipment.dart';
import '../../../shipment/presentation/providers/shipment_providers.dart';
import '../../../shipment/presentation/viewmodels/create_shipment_viewmodel.dart';
import '../../domain/entities/customer_order.dart';

bool get _apiMode => Env.useDriverApi && !Env.isSupabaseConfigured;

/// Changes whenever a different customer signs in, so per-user UI state resets.
final _sessionUidProvider = Provider<String?>(
  (ref) => ref.watch(driverApiSessionProvider.select((s) => s?.uid)),
);

/// Bottom tab of the customer shell: 0 Home, 1 Orders, 2 Ship, 3 Rewards, 4 Me.
final customerTabProvider = StateProvider<int>((ref) {
  ref.watch(_sessionUidProvider);
  return 0;
});

/// Selected status tab on the Orders page (Home shortcuts set it before switching tabs).
final orderTabFilterProvider = StateProvider<OrderTab>((ref) {
  ref.watch(_sessionUidProvider);
  return OrderTab.all;
});

final customerOrdersProvider = FutureProvider.autoDispose<List<CustomerOrder>>((
  ref,
) async {
  if (_apiMode) {
    final api = ref.watch(driverApiClientProvider);
    final rows = await api.listCustomerOrders(limit: 100);
    return rows.map(CustomerOrder.fromApi).toList();
  }
  final shipments = await ref.watch(customerShipmentsProvider.future);
  return shipments.map(_fromShipment).toList();
});

CustomerOrder _fromShipment(Shipment s) {
  final code = switch (s.status) {
    ShipmentStatus.pending => 'BDE',
    ShipmentStatus.assigned || ShipmentStatus.pickupScheduled => 'ACC',
    ShipmentStatus.delivered => 'POD',
    ShipmentStatus.cancelled => 'CAN',
    _ => 'TRN',
  };
  return CustomerOrder(
    cnNo: s.trackingNumber,
    cnStatus: code,
    stageCode: code,
    label: s.status.label,
    recipientName: '',
    originZone: s.originZone,
    destinationZone: s.destinationZone,
    pieces: s.packageCount,
    weight: s.weightKg,
    payMode: s.isCod ? 'COD' : 'PPD',
    transportMode: 'road',
    transportLabel: '',
    totalAmount: s.totalAmount,
    createdAt: s.createdAt,
    estimatedDeliveryAt: s.eta,
  );
}

/// A parcel waiting in the Ship tab basket until checkout.
class CartItem {
  CartItem({
    required this.request,
    required this.serviceTitle,
    this.quoteTotal,
    String? id,
  }) : id = id ?? const Uuid().v4();

  /// Doubles as the booking Idempotency-Key so a retried checkout never books twice.
  final String id;
  final CreateShipmentRequest request;
  final String serviceTitle;
  final double? quoteTotal;
}

class CheckoutResult {
  const CheckoutResult({required this.booked, required this.failed});

  final List<Shipment> booked;
  final Map<String, String> failed;

  bool get allOk => failed.isEmpty;
}

class CartNotifier extends StateNotifier<List<CartItem>> {
  CartNotifier(this._ref) : super(const []);

  final Ref _ref;

  void add(CartItem item) => state = [...state, item];

  void remove(String id) => state = state.where((i) => i.id != id).toList();

  void clear() => state = const [];

  double get total => state.fold(0, (sum, i) => sum + (i.quoteTotal ?? 0));

  /// Books every parcel; booked ones leave the cart, failures stay for retry.
  Future<CheckoutResult> checkout() async {
    final booked = <Shipment>[];
    final failed = <String, String>{};
    for (final item in [...state]) {
      try {
        final shipment = await createApiOrder(
          _ref,
          item.request,
          idempotencyKey: item.id,
        );
        booked.add(shipment);
        remove(item.id);
      } catch (e) {
        failed[item.id] = '$e';
      }
    }
    if (booked.isNotEmpty) {
      _ref.invalidate(customerOrdersProvider);
      _ref.invalidate(customerShipmentsProvider);
    }
    return CheckoutResult(booked: booked, failed: failed);
  }
}

final cartProvider = StateNotifierProvider<CartNotifier, List<CartItem>>((ref) {
  ref.watch(_sessionUidProvider);
  return CartNotifier(ref);
});
