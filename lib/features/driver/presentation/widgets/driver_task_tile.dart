import 'package:flutter/material.dart';

import '../../../../core/utils/api_datetime.dart';
import '../../../shipment/presentation/widgets/cod_chip.dart';
import '../../../shipment/presentation/widgets/shipment_status_chip.dart';
import '../../domain/entities/driver_task.dart';

class DriverTaskTile extends StatelessWidget {
  const DriverTaskTile({
    super.key,
    required this.task,
    required this.onTap,
    this.onRoute,
    this.onToggleRoute,
    this.routeStopNumber,
  });

  final DriverTask task;
  final VoidCallback onTap;
  final VoidCallback? onRoute;
  final VoidCallback? onToggleRoute;
  final int? routeStopNumber;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shipment = task.shipment;
    final date = formatApiDateTime(shipment.createdAt);

    final address = task.type == DriverTaskType.pickup
        ? shipment.originAddress
        : shipment.destinationAddress;
    final city = task.type == DriverTaskType.pickup
        ? shipment.originCity
        : shipment.destinationCity;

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
              Row(
                children: [
                  Icon(
                    task.type == DriverTaskType.pickup
                        ? Icons.upload_outlined
                        : Icons.download_outlined,
                    size: 20,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      shipment.trackingNumber,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Chip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    avatar: Icon(
                      task.type == DriverTaskType.pickup
                          ? Icons.upload_outlined
                          : Icons.download_outlined,
                      size: 14,
                    ),
                    label: Text(task.type.label),
                  ),
                  ShipmentStatusChip(status: shipment.status),
                  CodChip.fromShipment(shipment),
                  if (routeStopNumber != null)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      avatar: const Icon(Icons.flag, size: 16),
                      label: Text('#$routeStopNumber'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '$city · ${task.type.label}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(address, style: theme.textTheme.bodySmall),
              if (date != null) ...[
                const SizedBox(height: 8),
                Text(
                  date,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.outline,
                  ),
                ),
              ],
              if (onRoute != null || onToggleRoute != null) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: [
                    if (onToggleRoute != null)
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 40),
                        ),
                        onPressed: onToggleRoute,
                        icon: Icon(
                          routeStopNumber != null
                              ? Icons.remove_circle_outline
                              : Icons.add_location_alt_outlined,
                          size: 18,
                        ),
                        label: Text(
                          routeStopNumber != null
                              ? 'Remove from route'
                              : 'Add to route',
                        ),
                      ),
                    if (onRoute != null)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 40),
                        ),
                        onPressed: onRoute,
                        icon: const Icon(Icons.alt_route, size: 18),
                        label: Text(
                          task.type == DriverTaskType.pickup
                              ? 'Route to pickup'
                              : 'Route to delivery',
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
