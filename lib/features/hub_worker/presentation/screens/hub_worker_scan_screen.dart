import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../../core/constants/iposb_status_map.dart';
import '../../../../core/constants/route_paths.dart';
import '../../../../core/network/driver_api_providers.dart';
import '../../../../core/network/driver_api_session.dart';
import '../../../../core/utils/provider_refresh.dart';
import '../../../../core/utils/shipment_qr_payload.dart';
import '../../../../shared/enums/user_role.dart';
import '../../domain/entities/scan_session_entry.dart';
import '../../../dispatcher/presentation/providers/dispatcher_providers.dart';
import '../../../driver/presentation/widgets/pod_capture_sheet.dart';
import '../../../driver/presentation/widgets/pod_delivery_flow.dart';
import '../providers/hub_worker_providers.dart';

/// Continuous batch scan — camera stays live; each CN is applied and logged.
class HubWorkerScanScreen extends ConsumerStatefulWidget {
  const HubWorkerScanScreen({super.key});

  @override
  ConsumerState<HubWorkerScanScreen> createState() =>
      _HubWorkerScanScreenState();
}

class _HubWorkerScanScreenState extends ConsumerState<HubWorkerScanScreen> {
  final _manualController = TextEditingController();
  MobileScannerController? _scannerController;

  final List<ScanSessionEntry> _session = [];
  String? _lastRawCode;
  DateTime? _lastRawAt;
  String? _preferredStatus;
  String? _flashMessage;
  bool _flashSuccess = true;

  bool _batchMode = true;
  bool _busy = false;

  static const _scanCooldown = Duration(milliseconds: 900);
  static const _duplicateWindow = Duration(milliseconds: 1500);

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _scannerController = MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
        facing: CameraFacing.back,
        formats: const [
          BarcodeFormat.qrCode,
          BarcodeFormat.code128,
          BarcodeFormat.code39,
          BarcodeFormat.ean13,
          BarcodeFormat.ean8,
        ],
      );
    }
  }

  @override
  void dispose() {
    _manualController.dispose();
    _scannerController?.dispose();
    super.dispose();
  }

  bool get _usesOpsScan {
    final role = ref.read(driverApiSessionProvider)?.role;
    return role == UserRole.dispatcher ||
        role == UserRole.storekeeper ||
        role == UserRole.admin;
  }

  String get _roleTitle {
    final role = ref.watch(driverApiSessionProvider)?.role;
    return switch (role) {
      UserRole.dispatcher => 'Dispatcher scan',
      UserRole.storekeeper => 'Storekeeper scan',
      UserRole.driver || UserRole.hubWorker => 'Driver scan',
      _ => 'Batch scan',
    };
  }

  void _showFlash(String message, {required bool success}) {
    setState(() {
      _flashMessage = message;
      _flashSuccess = success;
    });
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted && _flashMessage == message) {
        setState(() => _flashMessage = null);
      }
    });
  }

  bool _isDuplicateRead(String raw) {
    final now = DateTime.now();
    if (_lastRawCode == raw &&
        _lastRawAt != null &&
        now.difference(_lastRawAt!) < _duplicateWindow) {
      return true;
    }
    _lastRawCode = raw;
    _lastRawAt = now;
    return false;
  }

  Future<Map<String, dynamic>> _fetchJob(String cn) async {
    final api = ref.read(driverApiClientProvider);
    if (_usesOpsScan) {
      return api.getPublicJson('/tracking/$cn');
    }
    final json = await api.getJson('/driver/jobs/$cn');
    return json['job'] is Map
        ? Map<String, dynamic>.from(json['job'] as Map)
        : <String, dynamic>{};
  }

  List<String> _parseNextScans(Map<String, dynamic> data) {
    return (data['nextScans'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  String? _routeLabel(Map<String, dynamic> data) {
    final origin = (data['originLoc'] ?? data['origin'])?.toString();
    final dest = (data['destLoc'] ?? data['destination'])?.toString();
    if (origin == null && dest == null) return null;
    return '${origin ?? '—'} → ${dest ?? '—'}';
  }

  Future<String?> _resolveStatus(List<String> nextScans) async {
    if (nextScans.isEmpty) return null;
    if (nextScans.length == 1) return nextScans.single;

    if (_batchMode &&
        _preferredStatus != null &&
        nextScans.contains(_preferredStatus)) {
      return _preferredStatus;
    }

    if (_batchMode && !mounted) return null;

    if (_batchMode) {
      return _pickStatusInline(nextScans);
    }

    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Text(
                  'Choose next status',
                  style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              for (final status in nextScans)
                ListTile(
                  leading: const Icon(Icons.check_circle_outline),
                  title: Text(IposbStatusMap.labelOf(status)),
                  onTap: () => Navigator.pop(sheetContext, status),
                ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  Future<String?> _pickStatusInline(List<String> nextScans) async {
    return showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Next status for this parcel'),
          content: SingleChildScrollView(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: nextScans
                  .map(
                    (code) => ActionChip(
                      label: Text(IposbStatusMap.labelOf(code)),
                      onPressed: () => Navigator.pop(ctx, code),
                    ),
                  )
                  .toList(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Skip'),
            ),
          ],
        );
      },
    ).then((picked) {
      if (picked != null) _preferredStatus = picked;
      return picked;
    });
  }

  Future<void> _postScan({
    required String cn,
    required String status,
    required String? originLoc,
    required String? destinationLoc,
  }) async {
    final api = ref.read(driverApiClientProvider);
    final locId = IposbStatusMap.defaultLocForStatus(
      status,
      origin: originLoc,
      dest: destinationLoc,
    );
    if (_usesOpsScan) {
      await api.postJson(
        '/ops/scan',
        body: {
          'cnNo': cn,
          'status': status,
          'note': 'Batch scan via mobile app',
          'locId': locId,
        },
      );
      ref.invalidate(zoneShipmentsProvider);
      ref.invalidate(zoneDriversProvider);
    } else {
      await api.postJson(
        '/driver/jobs/$cn/scan',
        body: {'status': status, 'note': 'Batch scan via app', 'locId': locId},
      );
      await Future.wait([
        refreshAndWait(ref, hubPickupTasksProvider.future),
        refreshAndWait(ref, hubDeliveryTasksProvider.future),
      ]);
    }
  }

  void _prependSession(ScanSessionEntry entry) {
    setState(() => _session.insert(0, entry));
  }

  Future<void> _processScan(String raw) async {
    final cn = ShipmentQrPayload.decode(raw);
    if (cn.isEmpty) return;
    if (_busy) return;
    if (_isDuplicateRead(raw)) return;

    setState(() => _busy = true);
    HapticFeedback.mediumImpact();

    Map<String, dynamic> data = {};
    try {
      data = await _fetchJob(cn);
    } catch (e) {
      if (!mounted) return;
      final entry = ScanSessionEntry(
        cnNo: cn,
        scannedAt: DateTime.now(),
        success: false,
        errorMessage: e.toString(),
      );
      _prependSession(entry);
      _showFlash('CN $cn — not found or not assigned', success: false);
      setState(() => _busy = false);
      return;
    }

    final nextScans = _parseNextScans(data);
    final recipient = data['recipientName']?.toString();
    final route = _routeLabel(data);
    final originLoc = (data['originLoc'] ?? data['origin'])?.toString();
    final destinationLoc = (data['destLoc'] ?? data['destination'])?.toString();

    if (nextScans.isEmpty) {
      if (!mounted) return;
      _prependSession(
        ScanSessionEntry(
          cnNo: cn,
          scannedAt: DateTime.now(),
          recipientName: recipient,
          routeLabel: route,
          customerLabel: data['customerLabel']?.toString(),
          success: false,
          errorMessage: 'No further status updates allowed',
        ),
      );
      _showFlash('CN $cn — already complete', success: false);
      setState(() => _busy = false);
      return;
    }

    final status = await _resolveStatus(nextScans);
    if (status == null || !mounted) {
      setState(() => _busy = false);
      return;
    }

    if (IposbStatusMap.isDeliveredPod(status)) {
      final capture = await showPodCaptureSheet(
        context,
        cnNo: cn,
        defaultRecipientName: recipient,
        requireCodAmount: jobRequiresCodAtPod(data),
        expectedCodAmt: jobExpectedCodAmt(data),
      );
      if (capture == null || !mounted) {
        setState(() => _busy = false);
        return;
      }
      try {
        final api = ref.read(hubWorkerApiDataSourceProvider);
        final ok = await completePodDeliveryWithApi(
          context: context,
          api: api,
          cnNo: cn,
          capture: capture,
          useOpsScan: _usesOpsScan,
          originLoc: originLoc,
          destinationLoc: destinationLoc,
        );
        if (!mounted) return;
        if (ok) {
          final label = IposbStatusMap.labelOf(status);
          _prependSession(
            ScanSessionEntry(
              cnNo: cn,
              scannedAt: DateTime.now(),
              recipientName: recipient,
              routeLabel: route,
              statusCode: status,
              statusLabel: label,
              customerLabel: IposbStatusMap.customerLabelOf(status),
              success: true,
            ),
          );
          HapticFeedback.lightImpact();
          _showFlash('$label · CN $cn', success: true);
        }
      } catch (e) {
        if (!mounted) return;
        _prependSession(
          ScanSessionEntry(
            cnNo: cn,
            scannedAt: DateTime.now(),
            recipientName: recipient,
            routeLabel: route,
            success: false,
            errorMessage: e.toString(),
          ),
        );
        _showFlash('CN $cn POD failed', success: false);
      } finally {
        Future.delayed(_scanCooldown, () {
          if (mounted) setState(() => _busy = false);
        });
      }
      return;
    }

    try {
      await _postScan(
        cn: cn,
        status: status,
        originLoc: originLoc,
        destinationLoc: destinationLoc,
      );
      if (!mounted) return;

      final label = IposbStatusMap.labelOf(status);
      _prependSession(
        ScanSessionEntry(
          cnNo: cn,
          scannedAt: DateTime.now(),
          recipientName: recipient,
          routeLabel: route,
          statusCode: status,
          statusLabel: label,
          customerLabel: IposbStatusMap.customerLabelOf(status),
          success: true,
        ),
      );
      HapticFeedback.lightImpact();
      _showFlash('$label · CN $cn', success: true);

      Future.delayed(_scanCooldown, () {
        if (mounted) setState(() => _busy = false);
      });
      return;
    } catch (e) {
      if (!mounted) return;
      _prependSession(
        ScanSessionEntry(
          cnNo: cn,
          scannedAt: DateTime.now(),
          recipientName: recipient,
          routeLabel: route,
          success: false,
          errorMessage: e.toString(),
        ),
      );
      _showFlash('CN $cn failed', success: false);
      setState(() => _busy = false);
    }
  }

  Future<void> _submitManual() async {
    final raw = _manualController.text.trim();
    if (raw.isEmpty) return;
    _manualController.clear();
    await _processScan(raw);
  }

  void _clearSession() {
    setState(() {
      _session.clear();
      _preferredStatus = null;
      _flashMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final scanner = _scannerController;
    final successCount = _session.where((e) => e.success).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(_roleTitle),
        actions: [
          if (_session.isNotEmpty)
            TextButton(
              onPressed: _clearSession,
              child: Text('Clear (${_session.length})'),
            ),
          if (!_usesOpsScan)
            IconButton(
              tooltip: 'Open last job',
              onPressed: _session.isEmpty
                  ? null
                  : () => context.push(
                        RoutePaths.hubWorkerTaskDetail(_session.first.cnNo),
                      ),
              icon: const Icon(Icons.open_in_new),
            ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (scanner != null)
                  SizedBox(
                    height: 200,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRRect(
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(16),
                          ),
                          child: MobileScanner(
                            controller: scanner,
                            onDetect: (capture) {
                              if (_busy) return;
                              final barcodes = capture.barcodes;
                              if (barcodes.isEmpty) return;
                              final value = barcodes.first.rawValue;
                              if (value == null || value.isEmpty) return;
                              _processScan(value);
                            },
                          ),
                        ),
                        if (_busy)
                          Container(
                            color: Colors.black26,
                            alignment: Alignment.center,
                            child: const CircularProgressIndicator(),
                          ),
                        Positioned(
                          left: 12,
                          right: 12,
                          bottom: 12,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              child: Text(
                                _busy
                                    ? 'Updating status…'
                                    : 'Point at QR or barcode — scan the next parcel when ready',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: Colors.white,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'Camera scan works on Android/iOS. Enter CN manually below.',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    ),
                  ),
                if (_flashMessage != null)
                  Material(
                    color: _flashSuccess
                        ? scheme.primaryContainer
                        : scheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      child: Row(
                        children: [
                          Icon(
                            _flashSuccess ? Icons.check_circle : Icons.error_outline,
                            color: _flashSuccess
                                ? scheme.onPrimaryContainer
                                : scheme.onErrorContainer,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _flashMessage!,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: _flashSuccess
                                    ? scheme.onPrimaryContainer
                                    : scheme.onErrorContainer,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Scanned this session',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              '$successCount ok · ${_session.length} total',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      FilterChip(
                        label: const Text('Batch mode'),
                        selected: _batchMode,
                        onSelected: (v) => setState(() => _batchMode = v),
                      ),
                    ],
                  ),
                ),
                if (_preferredStatus != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: InputChip(
                        label: Text(
                          'Next status: ${IposbStatusMap.labelOf(_preferredStatus!)}',
                        ),
                        onDeleted: () => setState(() => _preferredStatus = null),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _manualController,
                          decoration: const InputDecoration(
                            hintText: 'Enter CN / AWB',
                            border: OutlineInputBorder(),
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                          ),
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submitManual(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(72, 44),
                        ),
                        onPressed: _busy ? null : _submitManual,
                        child: const Text('Add'),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Text(
                    _batchMode
                        ? 'Arrange parcels in order, then scan each label in a row. '
                            'When a step has only one next status it applies instantly. '
                            'For branching steps, pick once — the same status is reused.'
                        : 'Each scan prompts for the next status when the workflow branches.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const Divider(height: 1),
              ],
            ),
          ),
          if (_session.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.inventory_2_outlined,
                        size: 48,
                        color: scheme.outline,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'No parcels scanned yet',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Your scanned shipments will appear here with CN, '
                        'recipient, and the status applied.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              sliver: SliverList.separated(
                itemCount: _session.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final entry = _session[index];
                  return _ScanSessionTile(entry: entry);
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _ScanSessionTile extends StatelessWidget {
  const _ScanSessionTile({required this.entry});

  final ScanSessionEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final time = DateFormat.Hms().format(entry.scannedAt.toLocal());

    return Card(
      elevation: 0,
      color: entry.success
          ? scheme.surfaceContainerHighest
          : scheme.errorContainer.withValues(alpha: 0.35),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              entry.success ? Icons.check_circle : Icons.error_outline,
              color: entry.success ? scheme.primary : scheme.error,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          entry.cnNo,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        time,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  if (entry.recipientName != null &&
                      entry.recipientName!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      entry.recipientName!,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                  if (entry.routeLabel != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      entry.routeLabel!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  if (entry.success && entry.statusLabel != null)
                    Text(
                      entry.statusLabel!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: scheme.primary,
                      ),
                    )
                  else if (!entry.success)
                    Text(
                      entry.errorMessage ?? 'Scan failed',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.error,
                      ),
                    ),
                  if (entry.customerLabel != null &&
                      entry.customerLabel!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Customer sees: ${entry.customerLabel}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
