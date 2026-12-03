import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/config/env.dart';
import '../../../../core/constants/demo_zones.dart';
import '../../../../core/constants/route_paths.dart';
import '../../../../core/network/driver_api_providers.dart';
import '../../../../core/network/driver_api_session.dart';
import '../../../ops_map/domain/entities/picked_location.dart';
import '../../../ops_map/presentation/screens/role_ops_map_screens.dart';
import '../../../shipment/data/mappers/customer_order_mapper.dart';
import '../../../shipment/domain/entities/create_shipment_request.dart';
import '../../../shipment/presentation/viewmodels/create_shipment_viewmodel.dart';
import '../../../shipment/presentation/widgets/cod_chip.dart';
import '../../domain/entities/saved_address.dart';
import '../../domain/entities/shipping_service.dart';
import '../providers/customer_shop_providers.dart';
import '../widgets/address_book_sheet.dart';

class _ParcelEditors {
  _ParcelEditors({
    String weight = '1.0',
    String length = '',
    String width = '',
    String height = '',
  })  : weight = TextEditingController(text: weight),
        length = TextEditingController(text: length),
        width = TextEditingController(text: width),
        height = TextEditingController(text: height);

  final TextEditingController weight;
  final TextEditingController length;
  final TextEditingController width;
  final TextEditingController height;

  void dispose() {
    weight.dispose();
    length.dispose();
    width.dispose();
    height.dispose();
  }
}

class CreateShipmentScreen extends ConsumerStatefulWidget {
  const CreateShipmentScreen({super.key, this.serviceId, this.replaceCn});

  /// [ShippingService.id] picked on the home catalogue.
  final String? serviceId;

  /// When set, prefill from this CN and cancel it after the new booking succeeds.
  final String? replaceCn;

  @override
  ConsumerState<CreateShipmentScreen> createState() =>
      _CreateShipmentScreenState();
}

class _CreateShipmentScreenState extends ConsumerState<CreateShipmentScreen> {
  final _formKey = GlobalKey<FormState>();

  final _description = TextEditingController();
  final _recipientName = TextEditingController();
  final _recipientPhone = TextEditingController();
  final List<_ParcelEditors> _parcels = [_ParcelEditors()];

  PickedLocation? _origin;
  PickedLocation? _destination;
  String? _locationError;
  String _transportMode = 'road';
  String _linehaulMode = 'sea';
  final _vesselName = TextEditingController();
  final _voyageRef = TextEditingController();
  final _portOrigin = TextEditingController();
  final _portDestination = TextEditingController();
  DateTime? _sailingDate;
  String _payMode = 'PPD';
  String _serviceType = 'STD';
  final _cashAmt = TextEditingController();
  Map<String, dynamic>? _quote;
  String? _quoteError;
  String? _replaceNotice;
  bool _quoting = false;
  bool _prefilling = false;
  Timer? _quoteTimer;
  int _quoteSeq = 0;

  String get _replaceCn => (widget.replaceCn ?? '').trim().toUpperCase();

  bool get _showSeaFields =>
      _transportMode == 'sea' ||
      (_transportMode == 'multi' && _linehaulMode == 'sea');

  bool get _apiMode => Env.useDriverApi && !Env.isSupabaseConfigured;

  String get _serviceTitle {
    final mode = switch (_transportMode) {
      'air' => 'Air',
      'sea' => 'Sea',
      'multi' => 'Multimodal',
      _ => 'Road',
    };
    return _serviceType == 'EXP' ? '$mode · Express' : '$mode · Standard';
  }

  @override
  void initState() {
    super.initState();
    final service = ShippingService.byId(widget.serviceId);
    if (service != null) {
      _transportMode = service.transportMode;
      _serviceType = service.serviceType;
      if (service.linehaulMode != null) _linehaulMode = service.linehaulMode!;
    }
    if (_replaceCn.isNotEmpty) {
      _replaceNotice =
          'Changing address for $_replaceCn. Confirming creates a new consignment; the current CN will be cancelled.';
      WidgetsBinding.instance.addPostFrameCallback((_) => _prefillFromReplaceCn());
    }
  }

  @override
  void dispose() {
    _quoteTimer?.cancel();
    _description.dispose();
    for (final p in _parcels) {
      p.dispose();
    }
    _recipientName.dispose();
    _recipientPhone.dispose();
    _vesselName.dispose();
    _voyageRef.dispose();
    _portOrigin.dispose();
    _portDestination.dispose();
    _cashAmt.dispose();
    super.dispose();
  }

  Future<void> _prefillFromReplaceCn() async {
    if (!_apiMode || _replaceCn.isEmpty) return;
    setState(() => _prefilling = true);
    try {
      final api = ref.read(driverApiClientProvider);
      final order = await api.getCustomerOrder(_replaceCn);
      if (!mounted) return;
      final pcs = ((order['pieces'] as num?)?.toInt() ?? 1).clamp(1, 50);
      final totalWt = (order['weight'] as num?)?.toDouble() ?? 1.0;
      final perWt = (totalWt / pcs * 1000).round() / 1000.0;
      setState(() {
        _recipientName.text = (order['recipientName'] ?? '').toString();
        final phone = (order['phone'] ?? order['senderPhone'] ?? '').toString();
        if (phone.isNotEmpty) _recipientPhone.text = phone;
        _payMode = (order['payMode']?.toString().toUpperCase() == 'COD')
            ? 'COD'
            : 'PPD';
        for (final p in _parcels) {
          p.dispose();
        }
        _parcels
          ..clear()
          ..addAll(List.generate(pcs, (_) => _ParcelEditors(weight: '$perWt')));
      });
    } catch (e) {
      if (mounted) {
        setState(() => _quoteError = 'Could not load $_replaceCn: $e');
      }
    } finally {
      if (mounted) setState(() => _prefilling = false);
    }
  }

  void _addParcel() {
    setState(() {
      _parcels.add(_ParcelEditors());
      _quote = null;
    });
    _scheduleQuote();
  }

  void _removeParcel(int index) {
    if (_parcels.length <= 1) return;
    setState(() {
      _parcels.removeAt(index).dispose();
      _quote = null;
    });
    _scheduleQuote();
  }

  List<ParcelLine>? _readParcels() {
    final out = <ParcelLine>[];
    for (var i = 0; i < _parcels.length; i++) {
      final p = _parcels[i];
      final weight = double.tryParse(p.weight.text.trim());
      final length = _cm(p.length);
      final width = _cm(p.width);
      final height = _cm(p.height);
      if (weight == null || weight <= 0) return null;
      if (length == null || width == null || height == null) return null;
      out.add(
        ParcelLine(
          weightKg: weight,
          lengthCm: length,
          widthCm: width,
          heightCm: height,
        ),
      );
    }
    return out;
  }

  Future<void> _pickLocation({required bool isOrigin}) async {
    final current = isOrigin ? _origin : _destination;
    final result = await context.push<PickedLocation>(
      RoutePaths.customerPickLocation,
      extra: AddressPickArgs(
        title: isOrigin ? 'Pickup location' : 'Delivery location',
        initialZone: isOrigin
            ? (current?.zoneCode ?? DemoZones.demoOrigin)
            : (current?.zoneCode ?? DemoZones.demoDestination),
        initialQuery: current?.label,
        initialLat: current?.point.latitude,
        initialLng: current?.point.longitude,
      ),
    );

    if (!mounted || result == null) return;

    setState(() {
      _locationError = null;
      if (isOrigin) {
        _origin = result;
      } else {
        _destination = result;
      }
      _quote = null;
    });

    if (Env.useDriverApi && !Env.isSupabaseConfigured && mounted) {
      await promptSaveToAddressBook(
        context: context,
        ref: ref,
        location: result,
        kind: isOrigin ? AddressBookKind.pickup : AddressBookKind.delivery,
      );
    }
    if (_origin != null && _destination != null) {
      await _refreshQuote(auto: true);
    }
  }

  Future<void> _pickFromAddressBook({required bool isOrigin}) async {
    final picked = await showAddressBookPicker(
      context: context,
      ref: ref,
      kind: isOrigin ? AddressBookKind.pickup : AddressBookKind.delivery,
    );
    if (!mounted || picked == null) return;
    setState(() {
      _locationError = null;
      _quote = null;
      if (isOrigin) {
        _origin = picked;
      } else {
        _destination = picked;
        _recipientName.text = picked.contactName ?? _recipientName.text;
        _recipientPhone.text = picked.phone ?? _recipientPhone.text;
      }
    });
    if (_origin != null && _destination != null) {
      await _refreshQuote(auto: true);
    }
  }

  /// Re-quotes shortly after the last price-affecting edit, like the web entry form.
  void _scheduleQuote() {
    _quoteTimer?.cancel();
    if (!_apiMode) return;
    _quoteTimer = Timer(
      const Duration(milliseconds: 600),
      () => _refreshQuote(auto: true),
    );
  }

  /// [auto] quotes stay silent while the form is still incomplete.
  Future<void> _refreshQuote({bool auto = false}) async {
    if (!Env.useDriverApi || Env.isSupabaseConfigured) return;
    _quoteTimer?.cancel();
    final seq = ++_quoteSeq;

    void notReady(String message) {
      setState(() {
        _quote = null;
        _quoting = false;
        _quoteError = auto ? null : message;
      });
    }

    if (_origin == null || _destination == null) {
      notReady('Pick pickup and delivery first to quote freight.');
      return;
    }
    final parcels = _readParcels();
    if (parcels == null || parcels.isEmpty) {
      notReady('Enter weight and L×W×H for each parcel to quote.');
      return;
    }
    if (ref.read(driverApiSessionProvider) == null) {
      notReady('Sign in as a customer to get a freight quote.');
      return;
    }

    setState(() {
      _quoting = true;
      _quoteError = null;
    });
    try {
      final api = ref.read(driverApiClientProvider);
      final origin = _origin!;
      final destination = _destination!;
      final cash = double.tryParse(_cashAmt.text.trim());
      final totalWeight =
          parcels.fold<double>(0, (s, p) => s + p.weightKg);
      final quote = await api.quoteCustomerOrder(
        origin: CustomerOrderMapper.branchFromZone(origin.zoneCode),
        dest: CustomerOrderMapper.branchFromZone(destination.zoneCode),
        originZone: origin.zoneCode,
        destinationZone: destination.zoneCode,
        senderAddress: origin.label,
        address: destination.label,
        weight: totalWeight,
        pieces: parcels.length,
        parcels: parcels.map((p) => p.toApi()).toList(),
        payMode: _payMode,
        cashAmt: _payMode == 'COD' ? cash : null,
        srvTyp: _serviceType,
        transportMode: _transportMode,
        linehaulMode: _transportMode == 'multi' ? _linehaulMode : null,
      );
      if (!mounted || seq != _quoteSeq) return;
      setState(() {
        _quote = quote;
        _quoting = false;
        if (_payMode == 'COD' &&
            (cash == null || cash <= 0) &&
            quote['cashAmt'] != null) {
          _cashAmt.text = '${quote['cashAmt']}';
        }
      });
    } catch (e) {
      if (!mounted || seq != _quoteSeq) return;
      setState(() {
        _quote = null;
        _quoting = false;
        _quoteError = e.toString();
      });
    }
  }

  static String _chargedWeightLine(Map<String, dynamic> quote) {
    String kg(Object? v) =>
        '${((v as num?) ?? 0).toDouble().toStringAsFixed(2)} kg';
    final byVolume =
        ((quote['volumetricWeight'] as num?) ?? 0) >
        ((quote['actualWeight'] as num?) ?? 0);
    return 'Charged on ${kg(quote['chargeableWeight'])} '
        '(${byVolume ? 'volumetric' : 'actual'}) · '
        'actual ${kg(quote['actualWeight'])}, '
        'volumetric ${kg(quote['volumetricWeight'])}';
  }

  static String _sstLabel(Map<String, dynamic> quote) {
    final rate = ((quote['taxRate'] as num?) ?? 0).toDouble();
    if (rate <= 0) return 'SST';
    final pct = rate == rate.roundToDouble()
        ? rate.toStringAsFixed(0)
        : rate.toStringAsFixed(2);
    return 'SST ($pct%)';
  }

  static double? _cm(TextEditingController c) {
    final n = double.tryParse(c.text.trim());
    return n == null || n <= 0 || n > 1000 ? null : n;
  }

  Widget _numberField(
    TextEditingController controller,
    String label, {
    required String? Function(String?) validator,
    bool decimal = true,
  }) {
    return TextFormField(
      controller: controller,
      decoration: InputDecoration(labelText: label),
      keyboardType: decimal
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.number,
      onChanged: (_) => _scheduleQuote(),
      validator: validator,
    );
  }

  String? _validateCm(String? v) {
    if (v == null || v.trim().isEmpty) return 'Required';
    final n = double.tryParse(v.trim());
    if (n == null || n <= 0) return 'Invalid';
    if (n > 1000) return 'Max 1000';
    return null;
  }

  /// Validates the form; null when something is missing.
  CreateShipmentRequest? _buildRequest() {
    setState(() => _locationError = null);

    if (_origin == null || _destination == null) {
      setState(() {
        _locationError =
            'Choose both pickup and delivery (map or address book) before creating.';
      });
      return null;
    }

    if (!_formKey.currentState!.validate()) return null;

    final parcels = _readParcels();
    if (parcels == null || parcels.isEmpty) {
      setState(() {
        _locationError =
            'Enter weight and L×W×H for each parcel before creating.';
      });
      return null;
    }

    final origin = _origin!;
    final destination = _destination!;
    final totalWeight = parcels.fold<double>(0, (s, p) => s + p.weightKg);

    return CreateShipmentRequest(
      originAddress: origin.label,
      originCity: origin.city?.trim().isNotEmpty == true
          ? origin.city!.trim()
          : DemoZones.labelOf(origin.zoneCode),
      originProvince: origin.state,
      originZone: origin.zoneCode,
      originLat: origin.point.latitude,
      originLng: origin.point.longitude,
      destinationAddress: destination.label,
      destinationCity: destination.city?.trim().isNotEmpty == true
          ? destination.city!.trim()
          : DemoZones.labelOf(destination.zoneCode),
      destinationProvince: destination.state,
      destinationZone: destination.zoneCode,
      destinationLat: destination.point.latitude,
      destinationLng: destination.point.longitude,
      packageDescription: _description.text.trim().isEmpty
          ? null
          : _description.text.trim(),
      weightKg: totalWeight,
      packageCount: parcels.length,
      parcels: parcels,
      lengthCm: parcels.first.lengthCm,
      widthCm: parcels.first.widthCm,
      heightCm: parcels.first.heightCm,
      recipientName: _recipientName.text.trim(),
      recipientPhone: _recipientPhone.text.trim().isEmpty
          ? null
          : _recipientPhone.text.trim(),
      senderName: origin.contactName,
      transportMode: _transportMode,
      linehaulMode: _transportMode == 'multi' ? _linehaulMode : null,
      vesselName: _showSeaFields && _vesselName.text.trim().isNotEmpty
          ? _vesselName.text.trim()
          : null,
      voyageRef: _showSeaFields && _voyageRef.text.trim().isNotEmpty
          ? _voyageRef.text.trim()
          : null,
      sailingDate: _showSeaFields && _sailingDate != null
          ? '${_sailingDate!.year.toString().padLeft(4, '0')}-'
                '${_sailingDate!.month.toString().padLeft(2, '0')}-'
                '${_sailingDate!.day.toString().padLeft(2, '0')}'
          : null,
      portOrigin: _showSeaFields && _portOrigin.text.trim().isNotEmpty
          ? _portOrigin.text.trim()
          : null,
      portDestination: _showSeaFields && _portDestination.text.trim().isNotEmpty
          ? _portDestination.text.trim()
          : null,
      payMode: _payMode,
      cashAmt: _payMode == 'COD' ? double.tryParse(_cashAmt.text.trim()) : null,
      serviceType: _serviceType,
    );
  }

  void _addToCart() {
    final request = _buildRequest();
    if (request == null) return;
    ref
        .read(cartProvider.notifier)
        .add(
          CartItem(
            request: request,
            serviceTitle: _serviceTitle,
            quoteTotal: (_quote?['total'] as num?)?.toDouble(),
          ),
        );
    ref.read(customerTabProvider.notifier).state = 2;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Added to cart · ${ref.read(cartProvider).length} parcel(s) waiting',
        ),
      ),
    );
    context.go(RoutePaths.customerHome);
  }

  Future<void> _submit() async {
    final request = _buildRequest();
    if (request == null) return;

    final shipment = await ref
        .read(createShipmentViewModelProvider.notifier)
        .submit(request);

    if (!mounted) return;

    if (shipment != null) {
      if (_replaceCn.isNotEmpty &&
          shipment.trackingNumber.toUpperCase() != _replaceCn) {
        try {
          await ref.read(driverApiClientProvider).cancelCustomerOrder(
            _replaceCn,
            reason: 'Address change — replaced by ${shipment.trackingNumber}',
            confirmNotAddressChange: true,
            refundToWallet: true,
          );
          ref.invalidate(customerOrdersProvider);
        } catch (_) {
          // New CN already created; old cancel can be retried from detail.
        }
      }
      final total = _quote?['total'];
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _replaceCn.isNotEmpty
                ? 'Created ${shipment.trackingNumber} (replaced $_replaceCn)'
                : (shipment.isAssigned
                      ? 'Assigned ${shipment.trackingNumber}'
                            '${total != null ? ' · RM $total' : ''} · ETA ready'
                      : 'Created ${shipment.trackingNumber}'
                            '${total != null ? ' · RM $total' : ''}'),
          ),
        ),
      );
      context.go(RoutePaths.customerShipmentDetail(shipment.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(createShipmentViewModelProvider);
    final theme = Theme.of(context);
    final showBook = Env.useDriverApi && !Env.isSupabaseConfigured;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _replaceCn.isNotEmpty
              ? 'Change address'
              : (ShippingService.byId(widget.serviceId)?.title ??
                    'New Shipment'),
        ),
      ),
      body: _prefilling
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_replaceNotice != null) ...[
                Card(
                  color: theme.colorScheme.primaryContainer.withValues(
                    alpha: 0.45,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(_replaceNotice!),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (state.errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    state.errorMessage!,
                    style: TextStyle(color: theme.colorScheme.onErrorContainer),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              if (_locationError != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _locationError!,
                    style: TextStyle(color: theme.colorScheme.onErrorContainer),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Text(
                'From (Pickup)',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                showBook
                    ? 'Choose a saved pickup address, or pin a new place on the map '
                          '(you can use your current GPS location). '
                          'To drop off at a counter instead, visit a nearby drop point — staff will book it there.'
                    : 'Use current location, search a place, then refine the pin for accuracy.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              if (showBook) ...[
                OutlinedButton.icon(
                  onPressed: state.isLoading
                      ? null
                      : () => _pickFromAddressBook(isOrigin: true),
                  icon: const Icon(Icons.menu_book_outlined),
                  label: const Text('From address book'),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: state.isLoading
                      ? null
                      : () => context.push(RoutePaths.customerAddressBook),
                  icon: const Icon(Icons.edit_note_outlined),
                  label: const Text('Manage address book'),
                ),
                const SizedBox(height: 8),
              ],
              _LocationPickCard(
                title: 'Pickup on map',
                emptyHint: 'Tap to search & pin pickup in Sabah',
                location: _origin,
                enabled: !state.isLoading,
                onPick: () => _pickLocation(isOrigin: true),
              ),
              const SizedBox(height: 24),
              Text(
                'To (Delivery)',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                showBook
                    ? 'Choose a saved delivery address, or pin a new place on the map '
                          '(including current GPS location).'
                    : 'Same flow for the delivery stop — current location, search, or pin.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              if (showBook) ...[
                OutlinedButton.icon(
                  onPressed: state.isLoading
                      ? null
                      : () => _pickFromAddressBook(isOrigin: false),
                  icon: const Icon(Icons.menu_book_outlined),
                  label: const Text('From address book'),
                ),
                const SizedBox(height: 8),
              ],
              _LocationPickCard(
                title: 'Delivery on map',
                emptyHint: 'Tap to search & pin delivery in Sabah',
                location: _destination,
                enabled: !state.isLoading,
                onPick: () => _pickLocation(isOrigin: false),
              ),
              const SizedBox(height: 24),
              Text(
                'Recipient',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _recipientName,
                decoration: const InputDecoration(
                  labelText: 'Recipient name',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                textCapitalization: TextCapitalization.words,
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Recipient name is required'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _recipientPhone,
                decoration: const InputDecoration(
                  labelText: 'Recipient phone (optional)',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 24),
              Text(
                'Transport',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'One shipment — choose how freight moves (road, sea, air, or combined).',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _transportMode,
                decoration: const InputDecoration(
                  labelText: 'Transport mode',
                  prefixIcon: Icon(Icons.local_shipping_outlined),
                ),
                items: const [
                  DropdownMenuItem(value: 'road', child: Text('Road / Land')),
                  DropdownMenuItem(value: 'sea', child: Text('Sea / Ferry')),
                  DropdownMenuItem(value: 'air', child: Text('Air')),
                  DropdownMenuItem(
                    value: 'multi',
                    child: Text('Multimodal (combined)'),
                  ),
                ],
                onChanged: state.isLoading
                    ? null
                    : (v) {
                        if (v == null) return;
                        setState(() => _transportMode = v);
                        _scheduleQuote();
                      },
              ),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'STD',
                    label: Text('Standard'),
                    icon: Icon(Icons.local_shipping_outlined),
                  ),
                  ButtonSegment(
                    value: 'EXP',
                    label: Text('Express'),
                    icon: Icon(Icons.bolt_outlined),
                  ),
                ],
                selected: {_serviceType},
                onSelectionChanged: state.isLoading
                    ? null
                    : (v) {
                        setState(() => _serviceType = v.first);
                        _refreshQuote(auto: true);
                      },
              ),
              if (_transportMode == 'multi') ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _linehaulMode,
                  decoration: const InputDecoration(
                    labelText: 'Linehaul (trunk) mode',
                    prefixIcon: Icon(Icons.route_outlined),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'road', child: Text('Road / Land')),
                    DropdownMenuItem(value: 'sea', child: Text('Sea / Ferry')),
                    DropdownMenuItem(value: 'air', child: Text('Air')),
                  ],
                  onChanged: state.isLoading
                      ? null
                      : (v) {
                          if (v == null) return;
                          setState(() => _linehaulMode = v);
                          _scheduleQuote();
                        },
                ),
              ],
              if (_showSeaFields) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _vesselName,
                  decoration: const InputDecoration(
                    labelText: 'Vessel name (optional)',
                    prefixIcon: Icon(Icons.directions_boat_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _voyageRef,
                  decoration: const InputDecoration(
                    labelText: 'Voyage / sailing ref (optional)',
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    _sailingDate == null
                        ? 'Sailing date (optional)'
                        : 'Sailing date: ${_sailingDate!.year}-'
                              '${_sailingDate!.month.toString().padLeft(2, '0')}-'
                              '${_sailingDate!.day.toString().padLeft(2, '0')}',
                  ),
                  trailing: const Icon(Icons.calendar_today_outlined),
                  onTap: state.isLoading
                      ? null
                      : () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _sailingDate ?? DateTime.now(),
                            firstDate: DateTime.now().subtract(
                              const Duration(days: 30),
                            ),
                            lastDate: DateTime.now().add(
                              const Duration(days: 365),
                            ),
                          );
                          if (picked != null && mounted) {
                            setState(() => _sailingDate = picked);
                          }
                        },
                ),
                TextFormField(
                  controller: _portOrigin,
                  decoration: const InputDecoration(
                    labelText: 'Port origin (optional)',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _portDestination,
                  decoration: const InputDecoration(
                    labelText: 'Port destination (optional)',
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Text(
                'Package',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _description,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  prefixIcon: Icon(Icons.description_outlined),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 16),
              Text(
                'Parcels',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Add each parcel with its own weight and size. '
                'Chargeable weight uses the higher of actual vs volumetric '
                '(L × W × H ÷ 6000) per parcel.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < _parcels.length; i++) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Parcel ${i + 1}',
                              style: theme.textTheme.titleSmall,
                            ),
                            const Spacer(),
                            if (_parcels.length > 1)
                              IconButton(
                                tooltip: 'Remove parcel',
                                onPressed: state.isLoading
                                    ? null
                                    : () => _removeParcel(i),
                                icon: const Icon(Icons.delete_outline),
                              ),
                          ],
                        ),
                        _numberField(
                          _parcels[i].weight,
                          'Weight (kg)',
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) {
                              return 'Required';
                            }
                            final n = double.tryParse(v.trim());
                            if (n == null || n <= 0) return 'Invalid weight';
                            return null;
                          },
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: _numberField(
                                _parcels[i].length,
                                'L (cm)',
                                validator: _validateCm,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _numberField(
                                _parcels[i].width,
                                'W (cm)',
                                validator: _validateCm,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _numberField(
                                _parcels[i].height,
                                'H (cm)',
                                validator: _validateCm,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton.icon(
                onPressed: state.isLoading ? null : _addParcel,
                icon: const Icon(Icons.add),
                label: const Text('Add another parcel'),
              ),
              if (Env.useDriverApi && !Env.isSupabaseConfigured) ...[
                const SizedBox(height: 24),
                Text(
                  'Payment',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Prepaid = billed to your account / pay later. '
                  'Cash on delivery = receiver pays the courier.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _payMode,
                  decoration: const InputDecoration(
                    labelText: 'Payment mode',
                    prefixIcon: Icon(Icons.payments_outlined),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'PPD', child: Text('Prepaid')),
                    DropdownMenuItem(
                      value: 'COD',
                      child: Text('Cash on delivery (COD)'),
                    ),
                  ],
                  onChanged: state.isLoading
                      ? null
                      : (v) {
                          if (v == null) return;
                          setState(() {
                            _payMode = v;
                            if (v != 'COD') _cashAmt.clear();
                          });
                          _refreshQuote(auto: true);
                        },
                ),
                if (_payMode == 'COD') ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _cashAmt,
                    decoration: const InputDecoration(
                      labelText: 'COD amount (RM, optional)',
                      helperText: 'Leave blank to use quoted freight total',
                      prefixIcon: Icon(Icons.attach_money),
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) {
                      // Keep quote; amount is only for collect target.
                    },
                  ),
                ],
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: (state.isLoading || _quoting)
                      ? null
                      : _refreshQuote,
                  icon: _quoting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.request_quote_outlined),
                  label: Text(
                    _quoting
                        ? 'Quoting…'
                        : _quote != null
                        ? 'Refresh quote'
                        : 'Get freight quote',
                  ),
                ),
                if (_quoteError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _quoteError!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
                if (_quote != null) ...[
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Freight quote',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${_quote!['rateLabel'] ?? _quote!['source'] ?? 'Rate'}'
                            ' · ${_quote!['payModeLabel'] ?? (_payMode == 'COD' ? 'Cash on delivery' : 'Prepaid')}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (_quote!['chargeableWeight'] is num) ...[
                            const SizedBox(height: 4),
                            Text(
                              _chargedWeightLine(_quote!),
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                          const SizedBox(height: 8),
                          if ((_quote!['charges'] as List?) != null)
                            ...((_quote!['charges'] as List).whereType<Map>().map(
                              (c) => Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${c['chargeDesc'] ?? c['chargeCode']}',
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ),
                                    Text(
                                      formatRm(
                                        (c['amount'] as num?)?.toDouble(),
                                      ),
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            )),
                          Row(
                            children: [
                              const Expanded(child: Text('Subtotal')),
                              Text(
                                formatRm(
                                  (_quote!['subtotal'] as num?)?.toDouble(),
                                ),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              Expanded(child: Text(_sstLabel(_quote!))),
                              Text(
                                ((_quote!['taxRate'] as num?) ?? 0) > 0
                                    ? formatRm(
                                        (_quote!['taxAmount'] as num?)
                                            ?.toDouble(),
                                      )
                                    : 'Not charged',
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  ((_quote!['taxRate'] as num?) ?? 0) > 0
                                      ? 'Total (incl. SST)'
                                      : 'Total',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                formatRm(
                                  (_quote!['total'] as num?)?.toDouble(),
                                ),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          if (_payMode == 'COD') ...[
                            const SizedBox(height: 6),
                            Text(
                              'Courier collects ${formatRm(((_quote!['cashAmt'] as num?) ?? (_quote!['total'] as num?))?.toDouble())} at delivery',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 12),
              Text(
                Env.useDriverApi
                    ? 'Creates an IPOSB consignment with a freight quote. '
                          'COD asks the courier to collect cash at delivery.'
                    : 'Tip: pin Kota Kinabalu Metro → Sandakan so the Assignment '
                          'Engine can match the Sabah demo routing rule and staff seed.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  if (_apiMode) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: state.isLoading ? null : _addToCart,
                        icon: const Icon(Icons.add_shopping_cart),
                        label: const Text('Add to cart'),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: FilledButton(
                      onPressed: state.isLoading ? null : _submit,
                      child: state.isLoading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              _replaceCn.isNotEmpty
                                  ? (_quote != null
                                        ? 'Create new CN · ${formatRm((_quote!['total'] as num?)?.toDouble())}'
                                        : 'Create new CN')
                                  : (_quote != null
                                        ? 'Book now · ${formatRm((_quote!['total'] as num?)?.toDouble())}'
                                        : 'Book now'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LocationPickCard extends StatelessWidget {
  const _LocationPickCard({
    required this.title,
    required this.emptyHint,
    required this.location,
    required this.enabled,
    required this.onPick,
  });

  final String title;
  final String emptyHint;
  final PickedLocation? location;
  final bool enabled;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final picked = location != null;

    return Material(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: enabled ? onPick : null,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                picked ? Icons.place : Icons.add_location_alt_outlined,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: picked
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: theme.textTheme.labelLarge),
                          const SizedBox(height: 4),
                          Text(
                            location!.shortSummary,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (location!.contactName != null &&
                              location!.contactName!.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              location!.contactName!,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  DemoZones.labelOf(location!.zoneCode),
                                ),
                              ),
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  '${location!.point.latitude.toStringAsFixed(4)}, '
                                  '${location!.point.longitude.toStringAsFixed(4)}',
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Tap to adjust on map',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            emptyHint,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
              ),
              Icon(
                Icons.chevron_right,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
