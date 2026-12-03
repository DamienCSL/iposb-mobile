import 'package:flutter/material.dart';

import '../trip_tracker.dart';

/// "GPS on · last sent hh:mm" chip, or a fix-it banner when location is unavailable.
class GpsStatus extends StatelessWidget {
  const GpsStatus({super.key, required this.tracker});

  final TripTracker tracker;

  String _time(DateTime? t) => t == null
      ? 'not yet'
      : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: tracker,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        switch (tracker.state) {
          case TrackerState.off:
            return const SizedBox.shrink();
          case TrackerState.permissionDenied:
          case TrackerState.serviceOff:
            return Card(
              color: scheme.errorContainer,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  ListTile(
                    leading: Icon(
                      Icons.location_off,
                      color: scheme.onErrorContainer,
                    ),
                    title: Text(
                      tracker.state == TrackerState.serviceOff
                          ? 'Location is turned off'
                          : 'Location permission is off',
                      style: TextStyle(color: scheme.onErrorContainer),
                    ),
                    subtitle: Text(
                      'The hub cannot see the truck. Turn it on, then tap Retry.',
                      style: TextStyle(color: scheme.onErrorContainer),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                    child: Wrap(
                      spacing: 4,
                      children: [
                        TextButton(
                          onPressed: tracker.openSettings,
                          child: const Text('Settings'),
                        ),
                        TextButton(
                          onPressed: tracker.retry,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          case TrackerState.starting:
          case TrackerState.paused:
          case TrackerState.on:
            final on = tracker.state == TrackerState.on;
            return Align(
              alignment: Alignment.centerLeft,
              child: Chip(
                avatar: Icon(
                  on ? Icons.gps_fixed : Icons.gps_not_fixed,
                  size: 18,
                  color: on ? Colors.green : null,
                ),
                label: Text(
                  on
                      ? 'GPS on · last sent ${_time(tracker.lastSentAt)}'
                      : 'GPS starting…',
                ),
                visualDensity: VisualDensity.compact,
              ),
            );
        }
      },
    );
  }
}
