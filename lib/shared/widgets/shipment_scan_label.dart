import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/utils/shipment_qr_payload.dart';

/// Scannable CN label: QR + Code128 barcode for driver / dispatcher cameras.
class ShipmentScanLabel extends StatelessWidget {
  const ShipmentScanLabel({
    super.key,
    required this.cnNo,
    this.compact = false,
    this.caption,
  });

  final String cnNo;
  final bool compact;
  final String? caption;

  String get _payload => ShipmentQrPayload.encode(cnNo);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qrSize = compact ? 120.0 : 160.0;
    final barcodeHeight = compact ? 56.0 : 72.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          compact ? 'Scan label' : 'Parcel scan label',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          caption ??
              'Show QR or barcode to driver / dispatcher to update status',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: QrImageView(
            data: _payload,
            size: qrSize,
            backgroundColor: Colors.white,
            semanticsLabel: 'Shipment $cnNo QR code',
          ),
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: Column(
            children: [
              BarcodeWidget(
                barcode: Barcode.code128(),
                data: _payload,
                width: double.infinity,
                height: barcodeHeight,
                drawText: false,
                backgroundColor: Colors.white,
                color: Colors.black,
              ),
              const SizedBox(height: 8),
              SelectableText(
                cnNo,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Code128 · same CN as QR',
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Full-screen (or bottom sheet) label for another phone to scan.
Future<void> showShipmentScanLabel(
  BuildContext context, {
  required String cnNo,
  String? title,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) {
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(ctx).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title ?? 'Scan to update status',
              style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 16),
            ShipmentScanLabel(cnNo: cnNo),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: cnNo));
                      if (!ctx.mounted) return;
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(content: Text('Copied CN $cnNo')),
                      );
                    },
                    icon: const Icon(Icons.copy),
                    label: const Text('Copy CN'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Done'),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
}
