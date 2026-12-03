import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'common.dart';

const tripStatusLabels = {
  'LOADING': 'Loading',
  'READY_FOR_PICKUP': 'Ready for pickup',
  'IN_TRANSIT': 'In transit',
  'HANDED_OVER': 'Handed over',
  'RECEIVED': 'Received',
};

const issueTypes = [
  'DELAY',
  'BREAKDOWN',
  'ACCIDENT',
  'SEAL_DAMAGED',
  'SHORTAGE',
  'OTHER',
];

Color tripStatusColor(BuildContext context, String status) {
  switch (status) {
    case 'READY_FOR_PICKUP':
      return Colors.lightBlue.shade100;
    case 'IN_TRANSIT':
      return Colors.indigo.shade100;
    case 'HANDED_OVER':
      return Colors.amber.shade200;
    case 'RECEIVED':
      return Colors.green.shade200;
    default:
      return Theme.of(context).colorScheme.surfaceContainerHighest;
  }
}

Future<void> openMap(double lat, double lng) async {
  await launchUrl(
    Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng'),
    mode: LaunchMode.externalApplication,
  );
}

/// Header card for a linehaul trip payload (LinehaulService::trip).
class TripSummaryCard extends StatelessWidget {
  const TripSummaryCard({
    super.key,
    required this.trip,
    this.showEvents = true,
  });

  final Map<String, dynamic> trip;
  final bool showEvents;

  @override
  Widget build(BuildContext context) {
    final status = str(trip['status'], 'LOADING');
    final origin = asMap(trip['origin']);
    final dest = asMap(trip['destination']);
    final driver = asMap(trip['driver']);
    final loc = asMap(trip['lastLocation']);
    final events = asList(trip['events']).map(asMap).toList();
    final destLat = double.tryParse('${dest['lat']}');
    final destLng = double.tryParse('${dest['lng']}');
    final text = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${str(origin['code'], '—')} → ${str(dest['code'], '—')}',
                    style: text.titleMedium,
                  ),
                ),
                StatusChip(
                  tripStatusLabels[status] ?? status,
                  color: tripStatusColor(context, status),
                ),
              ],
            ),
            if (str(dest['name']).isNotEmpty)
              Text('To ${dest['name']}', style: text.bodySmall),
            const SizedBox(height: 8),
            Text(
              'Driver: ${str(driver['fullName'], 'Not assigned')}'
              '${str(driver['phone']).isNotEmpty ? ' · ${driver['phone']}' : ''}',
            ),
            Text(
              'Vehicle: ${str(trip['vehicleNo'], '—')} · ETA: ${fmtDateTime(trip['etaAt'])}',
            ),
            Text(
              'Picked up: ${fmtDateTime(trip['pickedUpAt'])} · Handed over: ${fmtDateTime(trip['handedOverAt'])}',
            ),
            if (loc['lat'] != null && loc['lng'] != null)
              TextButton.icon(
                onPressed: () => openMap(
                  (loc['lat'] as num).toDouble(),
                  (loc['lng'] as num).toDouble(),
                ),
                icon: const Icon(Icons.my_location, size: 18),
                label: Text('Last GPS ${fmtDateTime(loc['recordedAt'])}'),
              ),
            if (destLat != null && destLng != null)
              TextButton.icon(
                onPressed: () => openMap(destLat, destLng),
                icon: const Icon(Icons.navigation, size: 18),
                label: const Text('Navigate to destination'),
              ),
            if (showEvents && events.isNotEmpty) ...[
              const Divider(),
              Text('Trip log', style: text.labelLarge),
              ...events.reversed.map(
                (e) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    issueTypes.contains(e['type'])
                        ? Icons.warning_amber
                        : Icons.check_circle_outline,
                    color: issueTypes.contains(e['type'])
                        ? Colors.orange
                        : null,
                  ),
                  title: Text('${e['type']}: ${str(e['note'])}'),
                  subtitle: Text(
                    [
                      fmtDateTime(e['at']),
                      str(e['driverName']),
                      str(e['actor']),
                    ].where((s) => s.isNotEmpty && s != '—').join(' · '),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
