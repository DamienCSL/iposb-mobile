import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/route_paths.dart';
import '../../../node_ops/api_client.dart';
import '../../../node_ops/node_flow_screen.dart';
import '../../../node_ops/node_session.dart';
import '../../../node_ops/trip_tracker.dart';
import '../../../node_ops/widgets/common.dart';
import '../../../node_ops/widgets/gps_status.dart';
import '../../../node_ops/widgets/trip_summary.dart';
import 'linehaul_trip_screen.dart';

class LinehaulHomeScreen extends StatefulWidget {
  const LinehaulHomeScreen({super.key, required this.session});

  final NodeSession session;

  @override
  State<LinehaulHomeScreen> createState() => _LinehaulHomeScreenState();
}

class _LinehaulHomeScreenState extends State<LinehaulHomeScreen> {
  late final ApiClient _api = ApiClient(widget.session);
  late final TripTracker _tracker = TripTracker(_api);
  String _scope = 'active';
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _trips = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tracker.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final body = asMap(
        await _api.get('/linehaul/manifests', query: {'scope': _scope}),
      );
      _trips = asList(body['items']).map(asMap).toList();
      if (_scope == 'active') {
        _tracker.setActive(_trips.any((t) => t['status'] == 'IN_TRANSIT'));
      }
    } catch (e) {
      _error = errorText(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(String mfgNo) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LinehaulTripScreen(
          session: widget.session,
          mfgNo: mfgNo,
          tracker: _tracker,
        ),
      ),
    );
    if (mounted) _load();
  }

  Widget _tripCard(Map<String, dynamic> t) {
    final status = str(t['status'], 'LOADING');
    final counts = asMap(t['counts']);
    return Card(
      child: ListTile(
        onTap: () => _open(str(t['mfgNo'])),
        title: Row(
          children: [
            Expanded(
              child: Text(
                str(t['mfgNo']),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            StatusChip(
              tripStatusLabels[status] ?? status,
              color: tripStatusColor(context, status),
            ),
          ],
        ),
        subtitle: Text(
          '${str(asMap(t['origin'])['code'], '—')} → ${str(asMap(t['destination'])['code'], '—')}\n'
          'ETA ${fmtDateTime(t['etaAt'])} · ${counts['seals'] ?? 0} seal(s), ${counts['looseCns'] ?? 0} loose CN · '
          '${counts['leafCns'] ?? 0} parcels',
        ),
        isThreeLine: true,
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Linehaul trips'),
        actions: [
          IconButton(
            tooltip: 'Courier jobs',
            icon: const Icon(Icons.local_shipping_outlined),
            onPressed: () => context.push(RoutePaths.hubWorkerHome),
          ),
          NodeFlowAction(session: widget.session, node: FlowNode.linehaul),
          IconButton(
            onPressed: () => logout(context, widget.session),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(widget.session.name ?? widget.session.email),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'active', label: Text('Active')),
                ButtonSegment(value: 'history', label: Text('History')),
              ],
              selected: {_scope},
              onSelectionChanged: (s) {
                setState(() => _scope = s.first);
                _load();
              },
            ),
            const SizedBox(height: 12),
            GpsStatus(tracker: _tracker),
            if (_error != null) ErrorBanner(_error!),
            if (_loading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_trips.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _scope == 'active'
                      ? 'No trips assigned. The hub assigns manifests to you.'
                      : 'No completed trips yet.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              ..._trips.map(_tripCard),
          ],
        ),
      ),
    );
  }
}
