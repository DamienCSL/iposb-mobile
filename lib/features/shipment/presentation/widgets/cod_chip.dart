import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/entities/shipment.dart';

final _rm = NumberFormat.currency(symbol: 'RM ', decimalDigits: 2);

String formatRm(num? value) {
  if (value == null) return 'RM 0.00';
  return _rm.format(value);
}

/// Compact COD badge used on customer + driver list tiles.
class CodChip extends StatelessWidget {
  const CodChip({
    super.key,
    required this.isCod,
    this.status,
    this.expectedAmt,
    this.collected = false,
  });

  factory CodChip.fromShipment(Shipment shipment) {
    return CodChip(
      isCod: shipment.isCod,
      status: shipment.codStatus,
      expectedAmt: shipment.expectedCodAmt,
      collected: shipment.isCodCollected,
    );
  }

  final bool isCod;
  final String? status;
  final double? expectedAmt;
  final bool collected;

  @override
  Widget build(BuildContext context) {
    if (!isCod) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final paid =
        collected ||
        const {
          'COLLECTED',
          'REMITTED',
          'SETTLED',
        }.contains((status ?? '').toUpperCase());
    final label = paid
        ? 'COD paid'
        : expectedAmt != null && expectedAmt! > 0
        ? 'COD · ${formatRm(expectedAmt)}'
        : 'COD';

    return Chip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: EdgeInsets.zero,
      labelPadding: const EdgeInsets.symmetric(horizontal: 8),
      backgroundColor: paid
          ? theme.colorScheme.tertiaryContainer
          : theme.colorScheme.secondaryContainer,
      label: Text(
        label,
        style: TextStyle(
          color: paid
              ? theme.colorScheme.onTertiaryContainer
              : theme.colorScheme.onSecondaryContainer,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }
}
