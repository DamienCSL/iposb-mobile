import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/entities/shipment.dart';
import 'cod_chip.dart';
import 'shipment_status_chip.dart';

class ShipmentListTile extends StatelessWidget {
  const ShipmentListTile({
    super.key,
    required this.shipment,
    required this.onTap,
    this.trailing,
  });

  final Shipment shipment;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final date = DateFormat.yMMMd().add_jm().format(
      shipment.createdAt.toLocal(),
    );

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                shipment.trackingNumber,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ShipmentStatusChip(status: shipment.status),
                  CodChip.fromShipment(shipment),
                  if (trailing != null) trailing!,
                ],
              ),
              const SizedBox(height: 8),
              Text(
                shipment.routeLabel,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${shipment.originCity} → ${shipment.destinationCity}',
                style: theme.textTheme.bodySmall,
              ),
              if (shipment.totalAmount != null) ...[
                const SizedBox(height: 4),
                Text(
                  [
                    formatRm(shipment.totalAmount),
                    if (shipment.payMode != null) shipment.payMode!,
                  ].join(' · '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                date,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
