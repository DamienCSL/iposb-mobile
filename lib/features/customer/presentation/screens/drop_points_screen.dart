import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/utils/google_maps_launcher.dart';
import '../../domain/entities/drop_point.dart';
import '../providers/drop_point_providers.dart';

/// Nearby drop-off counters for discovery only.
/// Customers visit a counter in person; staff create the booking there.
class DropPointsScreen extends ConsumerWidget {
  const DropPointsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(nearbyDropPointsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Drop points near you')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(nearbyDropPointsProvider.future),
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                'Could not load drop points. Pull down to retry.\n$e',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
          ),
          data: (data) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              if (data.from == null)
                Card(
                  color: theme.colorScheme.secondaryContainer,
                  child: const ListTile(
                    leading: Icon(Icons.location_off_outlined),
                    title: Text('Location is off'),
                    subtitle: Text(
                      'Turn on location and allow access to sort by distance.',
                    ),
                  ),
                ),
              Text(
                'Bring your parcel to any of these counters. '
                'Staff will weigh it, book the consignment, and scan it in '
                'for the next pickup. Orders cannot be created as drop-off '
                'from this app.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              if (data.points.isEmpty)
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.store_mall_directory_outlined),
                    title: Text('No drop points available yet'),
                  ),
                ),
              for (final p in data.points) _DropPointCard(point: p),
            ],
          ),
        ),
      ),
    );
  }
}

class _DropPointCard extends StatelessWidget {
  const _DropPointCard({required this.point});

  final DropPoint point;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final km = point.distanceKm;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: Icon(
                    Icons.storefront_outlined,
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        point.name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (point.address.isNotEmpty)
                        Text(point.address, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                if (km != null)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      km < 1
                          ? '${(km * 1000).round()} m'
                          : '${km.toStringAsFixed(1)} km',
                    ),
                  ),
              ],
            ),
            if (point.notes != null || point.allowsSelfCollect) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (point.allowsSelfCollect)
                    const Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text('Self-collect too'),
                    ),
                  if (point.notes != null)
                    Text(
                      point.notes!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ],
            Row(
              children: [
                TextButton.icon(
                  onPressed: point.point == null && point.address.isEmpty
                      ? null
                      : () => GoogleMapsLauncher.openDirections(
                          lat: point.lat,
                          lng: point.lng,
                          address: point.address,
                        ),
                  icon: const Icon(Icons.directions_outlined),
                  label: const Text('Directions'),
                ),
                if (point.phone != null)
                  TextButton.icon(
                    onPressed: () =>
                        launchUrl(Uri(scheme: 'tel', path: point.phone)),
                    icon: const Icon(Icons.call_outlined),
                    label: const Text('Call'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
