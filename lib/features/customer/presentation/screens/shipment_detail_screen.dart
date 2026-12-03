import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/config/env.dart';
import '../../../../core/constants/route_paths.dart';
import '../../../../core/network/driver_api_providers.dart';
import '../../../../core/utils/api_datetime.dart';
import '../../../../core/utils/provider_refresh.dart';
import '../../../../shared/enums/shipment_status.dart';
import '../../../../shared/widgets/loading_indicator.dart';
import '../../../../shared/widgets/shipment_scan_label.dart';
import '../../../shipment/presentation/providers/shipment_providers.dart';
import '../../../shipment/presentation/widgets/assignment_summary_card.dart';
import '../../../shipment/presentation/widgets/cod_chip.dart';
import '../../../shipment/presentation/widgets/shipment_status_chip.dart';
import '../../../shipment/presentation/widgets/shipment_timeline.dart';

class ShipmentDetailScreen extends ConsumerWidget {
  const ShipmentDetailScreen({super.key, required this.shipmentId});

  final String shipmentId;

  Future<void> _refresh(WidgetRef ref) async {
    await Future.wait([
      refreshAndWait(ref, shipmentDetailProvider(shipmentId).future),
      refreshAndWait(ref, shipmentHistoryProvider(shipmentId).future),
    ]);
  }

  Future<void> _cancel(
    BuildContext context,
    WidgetRef ref,
    String trackingNumber,
  ) async {
    final api = ref.read(driverApiClientProvider);
    Map<String, dynamic> preview;
    try {
      preview = await api.previewCancelCustomerOrder(trackingNumber);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load cancellation preview: $e')),
      );
      return;
    }

    if (preview['canCancel'] != true) {
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Cannot cancel'),
          content: Text(
            preview['blockReason']?.toString() ??
                'This parcel is in transit or with the courier. Cancellation is not permitted.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    final feePct = (preview['feePct'] as num?)?.toDouble() ?? 0;
    final feeAmt = (preview['feeAmt'] as num?)?.toDouble() ?? 0;
    final refundAmt = (preview['refundAmt'] as num?)?.toDouble() ?? 0;
    final tierLabel = preview['tierLabel']?.toString() ?? '';
    final policy = preview['policy'];
    final selfCollectHint = policy is Map
        ? policy['selfCollectHint']?.toString()
        : null;
    final addressNote = policy is Map
        ? (policy['addressChangeHint'] ?? policy['addressChangeGuidance'])
              ?.toString()
        : null;

    if (!context.mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => _CancelShipmentDialog(
        tierLabel: tierLabel,
        feePct: feePct,
        feeAmt: feeAmt,
        refundAmt: refundAmt,
        selfCollectHint: selfCollectHint,
        addressNote: addressNote,
      ),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      await api.cancelCustomerOrder(
        trackingNumber,
        confirmNotAddressChange: true,
        refundToWallet: true,
      );
      ref.invalidate(shipmentDetailProvider(shipmentId));
      ref.invalidate(shipmentHistoryProvider(shipmentId));
      ref.invalidate(customerShipmentsProvider);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            refundAmt > 0
                ? 'Shipment cancelled. RM ${refundAmt.toStringAsFixed(2)} refunded to wallet.'
                : 'Shipment cancelled.',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not cancel shipment: $e')));
    }
  }

  Future<void> _showReceipt(
    BuildContext context,
    WidgetRef ref,
    String trackingNumber,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Loading receipt…'),
        duration: Duration(seconds: 1),
      ),
    );
    final api = ref.read(driverApiClientProvider);
    try {
      final receipt = await api.getCustomerOrderReceipt(trackingNumber);
      if (!context.mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (ctx) => _OrderReceiptSheet(receipt: receipt),
      );
    } catch (e) {
      if (!context.mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Could not load receipt: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shipmentAsync = ref.watch(shipmentDetailProvider(shipmentId));
    final historyAsync = ref.watch(shipmentHistoryProvider(shipmentId));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Shipment Details'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () => _refresh(ref),
          ),
        ],
      ),
      body: shipmentAsync.when(
        loading: () => const AppLoadingIndicator(),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (shipment) {
          if (shipment == null) {
            return const Center(child: Text('Shipment not found'));
          }

          return RefreshIndicator(
            onRefresh: () => _refresh(ref),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: SelectableText(
                                shipment.trackingNumber,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Copy tracking number',
                              icon: const Icon(Icons.copy, size: 20),
                              onPressed: () async {
                                await Clipboard.setData(
                                  ClipboardData(text: shipment.trackingNumber),
                                );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Tracking number copied'),
                                    ),
                                  );
                                }
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            ShipmentStatusChip(
                              status: shipment.status,
                              labelOverride: shipment.status ==
                                      ShipmentStatus.cancelled
                                  ? 'Cancelled'
                                  : (shipment.customerLabel?.trim().isNotEmpty ==
                                          true
                                      ? shipment.customerLabel
                                      : null),
                            ),
                            if (shipment.isCod &&
                                shipment.status != ShipmentStatus.cancelled)
                              CodChip.fromShipment(shipment),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _InfoRow(label: 'Route', value: shipment.routeLabel),
                        _InfoRow(
                          label: 'From',
                          value:
                              '${shipment.originAddress}, ${shipment.originCity}',
                        ),
                        _InfoRow(
                          label: 'To',
                          value:
                              '${shipment.destinationAddress}, ${shipment.destinationCity}',
                        ),
                        _InfoRow(
                          label: 'Package',
                          value:
                              '${shipment.packageCount} pkg · ${shipment.weightKg} kg'
                              '${shipment.packageDescription != null ? ' · ${shipment.packageDescription}' : ''}',
                        ),
                        if (shipment.totalAmount != null)
                          _InfoRow(
                            label: shipment.invoicePaid
                                ? 'Amount paid'
                                : 'Delivery fee',
                            value:
                                '${formatRm(shipment.totalAmount)}'
                                '${shipment.isCod
                                    ? ' · Cash on delivery'
                                    : shipment.payMode == 'PPD'
                                    ? ' · Prepaid'
                                    : ''}',
                          ),
                        if (shipment.invoiceNo != null &&
                            shipment.invoiceNo!.trim().isNotEmpty)
                          _InfoRow(
                            label: 'Invoice',
                            value:
                                '${shipment.invoiceNo} · ${shipment.invoicePaid ? 'Paid' : 'Unpaid'}',
                          ),
                        if (shipment.isCod &&
                            shipment.status != ShipmentStatus.cancelled)
                          _InfoRow(
                            label: 'COD',
                            value: [
                              shipment.codStatusLabel,
                              if (shipment.expectedCodAmt != null)
                                'due ${formatRm(shipment.expectedCodAmt)}',
                              if (shipment.collectedCodAmt != null &&
                                  shipment.collectedCodAmt! > 0)
                                'paid ${formatRm(shipment.collectedCodAmt)}',
                            ].join(' · '),
                          ),
                        _InfoRow(
                          label: 'Created',
                          value: DateFormat.yMMMd().add_jm().format(
                            shipment.createdAt.toLocal(),
                          ),
                        ),
                        if (shipment.eta != null)
                          _InfoRow(
                            label: 'ETA',
                            value: DateFormat.yMMMd().add_jm().format(
                              shipment.eta!.toLocal(),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        ShipmentScanLabel(
                          cnNo: shipment.trackingNumber,
                          caption:
                              'Show this QR or barcode to authorized staff when '
                              'your parcel is handed over or processed.',
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: () => showShipmentScanLabel(
                            context,
                            cnNo: shipment.trackingNumber,
                          ),
                          icon: const Icon(Icons.fullscreen),
                          label: const Text('Enlarge for scanning'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (Env.useDriverApi && !Env.isSupabaseConfigured) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (shipment.status == ShipmentStatus.assigned)
                        OutlinedButton.icon(
                          onPressed: () => context.push(
                            RoutePaths.chatFor(
                              cnNo: shipment.trackingNumber,
                              threadType: 'pickup',
                            ),
                          ),
                          icon: const Icon(Icons.chat_outlined),
                          label: const Text('Pickup chat'),
                        ),
                      if (shipment.status == ShipmentStatus.outForDelivery)
                        OutlinedButton.icon(
                          onPressed: () => context.push(
                            RoutePaths.chatFor(
                              cnNo: shipment.trackingNumber,
                              threadType: 'delivery',
                            ),
                          ),
                          icon: const Icon(Icons.chat_outlined),
                          label: const Text('Delivery chat'),
                        ),
                      OutlinedButton.icon(
                        onPressed: () => context.push(
                          RoutePaths.chatFor(
                            cnNo: shipment.trackingNumber,
                            threadType: 'support',
                          ),
                        ),
                        icon: const Icon(Icons.confirmation_number_outlined),
                        label: const Text('Customer service ticket'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => context.push(
                          '${RoutePaths.trackOrder}?cn=${Uri.encodeQueryComponent(shipment.trackingNumber)}',
                        ),
                        icon: const Icon(Icons.travel_explore),
                        label: const Text('Track parcel'),
                      ),
                    ),
                    if (Env.useDriverApi && !Env.isSupabaseConfigured) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _showReceipt(
                            context,
                            ref,
                            shipment.trackingNumber,
                          ),
                          icon: const Icon(Icons.receipt_long_outlined),
                          label: const Text('Receipt'),
                        ),
                      ),
                    ],
                  ],
                ),
                if (Env.useDriverApi &&
                    !Env.isSupabaseConfigured &&
                    shipment.status != ShipmentStatus.cancelled &&
                    shipment.status != ShipmentStatus.delivered &&
                    shipment.status != ShipmentStatus.failed) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => context.push(
                      '${RoutePaths.customerCreateShipment}'
                      '?replaceCn=${Uri.encodeQueryComponent(shipment.trackingNumber)}',
                    ),
                    icon: const Icon(Icons.edit_location_alt_outlined),
                    label: const Text('Change address'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () =>
                        _cancel(context, ref, shipment.trackingNumber),
                    icon: const Icon(Icons.cancel_outlined),
                    label: const Text('Cancel shipment'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                AssignmentSummaryCard(shipment: shipment),
                const SizedBox(height: 24),
                Text(
                  'Timeline',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                historyAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(24),
                    child: AppLoadingIndicator(),
                  ),
                  error: (e, _) => Text('Failed to load history: $e'),
                  data: (entries) => ShipmentTimeline(entries: entries),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

class _OrderReceiptSheet extends StatelessWidget {
  const _OrderReceiptSheet({required this.receipt});

  final Map<String, dynamic> receipt;

  String _money(dynamic raw) {
    final n = raw is num ? raw.toDouble() : double.tryParse('$raw') ?? 0;
    return formatRm(n);
  }

  String _when(dynamic raw) {
    if (raw == null) return '—';
    final parsed = DateTime.tryParse(raw.toString());
    if (parsed == null) return raw.toString();
    return DateFormat.yMMMd().add_jm().format(parsed.toLocal());
  }

  String _codLabel(String? status) {
    return switch ((status ?? '').toUpperCase()) {
      'COLLECTED' => 'COD collected',
      'REMITTED' => 'COD remitted',
      'SETTLED' => 'COD settled',
      'PENDING' => 'COD pending',
      _ => status?.isNotEmpty == true ? status! : 'COD pending',
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = receipt['title']?.toString() ?? 'Order receipt';
    final cn = receipt['cnNo']?.toString() ?? '';
    final charges = (receipt['charges'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final cod = receipt['cod'] is Map
        ? Map<String, dynamic>.from(receipt['cod'] as Map)
        : <String, dynamic>{};
    final statusCode = (receipt['status'] ?? '').toString().toUpperCase();
    final cancelled =
        statusCode == 'CAN' || statusCode == 'CNX' || statusCode == 'CXL';
    final isCod = !cancelled && cod['isCod'] == true;
    final invoiceNo = receipt['invoiceNo']?.toString();
    final invoicePaid = receipt['invoicePaid'] == true;
    final note = receipt['note']?.toString();
    final statusLabel = cancelled
        ? 'Cancelled'
        : (receipt['customerLabel']?.toString() ??
              receipt['status']?.toString() ??
              '—');
    // Customer-facing: hide internal wholesale / partner / SYS lines.
    final safeCharges = charges.where((line) {
      final code = (line['chargeCode'] ?? '').toString().toUpperCase();
      final desc = (line['chargeDesc'] ?? line['desc'] ?? '')
          .toString()
          .toLowerCase();
      if (const {
        'SYS',
        'BUY',
        'COST',
        'WSL',
        'WHS',
        'PARTNER',
        'AGENT',
        'COMM',
        'MARGIN',
      }.contains(code)) {
        return false;
      }
      if (desc.contains('wholesale') ||
          desc.contains('buy rate') ||
          desc.contains('partner cost') ||
          desc.contains('iposb receivable') ||
          desc.contains('service fee (iposb)') ||
          desc.contains('margin')) {
        return false;
      }
      return true;
    }).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      builder: (context, scrollController) {
        return ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Text(
              title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'CN $cn',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            _InfoRow(label: 'Status', value: statusLabel),
            _InfoRow(
              label: 'Pay',
              value:
                  receipt['payModeLabel']?.toString() ??
                  receipt['payMode']?.toString() ??
                  '—',
            ),
            _InfoRow(
              label: 'To',
              value: [
                receipt['recipientName'],
                receipt['deliveryAddress'],
              ].where((e) => e != null && '$e'.trim().isNotEmpty).join(' · '),
            ),
            _InfoRow(
              label: 'Route',
              value:
                  '${receipt['origin'] ?? '—'} → ${receipt['destination'] ?? '—'}',
            ),
            if (receipt['createdAt'] != null)
              _InfoRow(label: 'Booked', value: _when(receipt['createdAt'])),
            if (receipt['delivered'] == true && receipt['deliveredAt'] != null)
              _InfoRow(label: 'POD', value: _when(receipt['deliveredAt'])),
            if (invoiceNo != null && invoiceNo.isNotEmpty) ...[
              const SizedBox(height: 8),
              _InfoRow(
                label: 'Invoice',
                value: '$invoiceNo · ${invoicePaid ? 'Paid' : 'Unpaid'}',
              ),
            ],
            const Divider(height: 28),
            Text(
              'Charges',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            if (safeCharges.isEmpty)
              Text(
                'No charge lines on file.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              ...safeCharges.map((line) {
                final desc =
                    (line['chargeDesc'] ?? line['desc'] ?? 'Charge').toString();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Expanded(child: Text(desc)),
                      Text(_money(line['amount'])),
                    ],
                  ),
                );
              }),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    invoicePaid ? 'Amount paid' : 'Amount due',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  _money(receipt['totalAmount']),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            if (isCod) ...[
              const Divider(height: 28),
              Text(
                'Collect on delivery',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              _InfoRow(
                label: 'Status',
                value: _codLabel(cod['status']?.toString()),
              ),
              if (cod['expectedAmt'] != null)
                _InfoRow(label: 'Due', value: _money(cod['expectedAmt'])),
              if (cod['collectedAmt'] != null)
                _InfoRow(label: 'Paid', value: _money(cod['collectedAmt'])),
            ],
            if (note != null && note.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                note,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }
}

class _CancelShipmentDialog extends StatefulWidget {
  const _CancelShipmentDialog({
    required this.tierLabel,
    required this.feePct,
    required this.feeAmt,
    required this.refundAmt,
    this.selfCollectHint,
    this.addressNote,
  });

  final String tierLabel;
  final double feePct;
  final double feeAmt;
  final double refundAmt;
  final String? selfCollectHint;
  final String? addressNote;

  @override
  State<_CancelShipmentDialog> createState() => _CancelShipmentDialogState();
}

class _CancelShipmentDialogState extends State<_CancelShipmentDialog> {
  bool _confirmedNotAddressChange = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Cancel shipment?'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.tierLabel),
            const SizedBox(height: 8),
            Text(
              widget.feeAmt > 0
                  ? 'Processing fee: RM ${widget.feeAmt.toStringAsFixed(2)} (${widget.feePct.toStringAsFixed(0)}%)'
                  : 'Processing fee: none (0%)',
            ),
            Text('Refund to wallet: RM ${widget.refundAmt.toStringAsFixed(2)}'),
            const SizedBox(height: 8),
            const Text(
              'Processed immediately — no approval required.',
              style: TextStyle(fontSize: 13),
            ),
            if (widget.selfCollectHint != null &&
                widget.selfCollectHint!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                widget.selfCollectHint!,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ],
            if (widget.addressNote != null &&
                widget.addressNote!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(widget.addressNote!, style: const TextStyle(fontSize: 12)),
            ],
            const SizedBox(height: 12),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _confirmedNotAddressChange,
              onChanged: (v) =>
                  setState(() => _confirmedNotAddressChange = v ?? false),
              title: const Text(
                'I confirm this is a cancellation, not an address change',
                style: TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Keep shipment'),
        ),
        FilledButton(
          onPressed: _confirmedNotAddressChange
              ? () => Navigator.pop(context, true)
              : null,
          child: const Text('Confirm cancel'),
        ),
      ],
    );
  }
}
