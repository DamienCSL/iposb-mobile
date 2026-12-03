import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/env.dart';
import '../../../../core/network/driver_api_providers.dart';
import '../../../../core/network/driver_api_session.dart';
import '../../data/mappers/customer_order_mapper.dart';
import '../../domain/entities/create_shipment_request.dart';
import '../../domain/entities/shipment.dart';
import '../providers/shipment_providers.dart';

/// Books one consignment through `/customer/orders`.
/// Reuse the same [idempotencyKey] when retrying so a parcel is never booked twice.
Future<Shipment> createApiOrder(
  Ref ref,
  CreateShipmentRequest request, {
  String? idempotencyKey,
}) async {
  final api = ref.read(driverApiClientProvider);
  final session = ref.read(driverApiSessionProvider);
  final order = await api.createCustomerOrder(
    recipientName: (request.recipientName?.trim().isNotEmpty == true)
        ? request.recipientName!.trim()
        : (request.packageDescription?.trim().isNotEmpty == true
              ? request.packageDescription!.trim()
              : request.destinationCity),
    address: request.destinationAddress,
    senderAddress: request.originAddress,
    originLat: request.originLat,
    originLng: request.originLng,
    destinationLat: request.destinationLat,
    destinationLng: request.destinationLng,
    origin: CustomerOrderMapper.branchFromZone(request.originZone),
    dest: CustomerOrderMapper.branchFromZone(request.destinationZone),
    originZone: request.originZone,
    destinationZone: request.destinationZone,
    weight: request.weightKg,
    pieces: request.packageCount,
    lengthCm: request.lengthCm,
    widthCm: request.widthCm,
    heightCm: request.heightCm,
    parcels: request.parcels?.map((p) => p.toApi()).toList(),
    senderName: request.senderName ?? session?.displayName,
    phone: request.recipientPhone,
    transportMode: request.transportMode,
    linehaulMode: request.linehaulMode,
    vesselName: request.vesselName,
    voyageRef: request.voyageRef,
    sailingDate: request.sailingDate,
    portOrigin: request.portOrigin,
    portDestination: request.portDestination,
    payMode: request.payMode,
    cashAmt: request.cashAmt,
    srvTyp: request.serviceType,
    // Customer app map booking is always first-mile address pickup.
    originService: 'ADDRESS_PICKUP',
    idempotencyKey: idempotencyKey,
  );
  return CustomerOrderMapper.fromApi(order, customerId: session?.uid ?? '');
}

class CreateShipmentState {
  const CreateShipmentState({
    this.isLoading = false,
    this.errorMessage,
    this.createdShipment,
  });

  final bool isLoading;
  final String? errorMessage;
  final Shipment? createdShipment;

  CreateShipmentState copyWith({
    bool? isLoading,
    String? errorMessage,
    Shipment? createdShipment,
    bool clearError = false,
    bool clearCreated = false,
  }) {
    return CreateShipmentState(
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      createdShipment: clearCreated
          ? null
          : (createdShipment ?? this.createdShipment),
    );
  }
}

class CreateShipmentViewModel extends StateNotifier<CreateShipmentState> {
  CreateShipmentViewModel(this._ref) : super(const CreateShipmentState());

  final Ref _ref;

  Future<Shipment?> submit(CreateShipmentRequest request) async {
    if (state.isLoading) return null;

    state = state.copyWith(
      isLoading: true,
      clearError: true,
      clearCreated: true,
    );

    try {
      if (Env.useDriverApi && !Env.isSupabaseConfigured) {
        final shipment = await createApiOrder(_ref, request);
        state = state.copyWith(createdShipment: shipment);
        _ref.invalidate(customerShipmentsProvider);
        return shipment;
      }

      final result = await _ref
          .read(shipmentRepositoryProvider)
          .createShipment(request);

      return result.when(
        success: (shipment) {
          state = state.copyWith(createdShipment: shipment);
          _ref.invalidate(customerShipmentsProvider);
          return shipment;
        },
        failure: (message) {
          state = state.copyWith(errorMessage: message);
          return null;
        },
      );
    } catch (e) {
      state = state.copyWith(errorMessage: e.toString());
      return null;
    } finally {
      if (mounted) {
        state = state.copyWith(isLoading: false);
      }
    }
  }
}

final createShipmentViewModelProvider =
    StateNotifierProvider.autoDispose<
      CreateShipmentViewModel,
      CreateShipmentState
    >((ref) => CreateShipmentViewModel(ref));
