import 'package:flutter/material.dart';

import '../../../node_ops/api_client.dart';
import '../../../node_ops/node_flow_screen.dart';
import '../../../node_ops/node_session.dart';
import '../../../node_ops/widgets/common.dart';
import '../../../node_ops/widgets/scanner_page.dart';

/// Cargo team (airport / seaport): scan air & sea manifests, bags or CNs.
/// The API decides per consignment whether it is the origin lodge or the destination collect.
class CargoHomeScreen extends StatefulWidget {
  const CargoHomeScreen({super.key, required this.session});

  final NodeSession session;

  @override
  State<CargoHomeScreen> createState() => _CargoHomeScreenState();
}

class _CargoHomeScreenState extends State<CargoHomeScreen> {
  late final ApiClient _api = ApiClient(widget.session);
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _me = const {};
  List<Map<String, dynamic>> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final body = asMap(
        await _api.get('/ops/cargo/handovers', query: {'limit': '50'}),
      );
      _me = asMap(body['me']);
      _items = asList(body['items']).map(asMap).toList();
    } catch (e) {
      _error = errorText(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<ScanFeedback> _onCode(String code) async {
    try {
      final body = asMap(await _api.post('/ops/cargo/scan', {'barcode': code}));
      final done = (body['doneCount'] as num?)?.toInt() ?? 0;
      final failed = asList(body['failed']);
      final stage = str(body['stageLabel'], 'recorded');
      final earned = asList(body['done'])
          .map(asMap)
          .fold<double>(
            0,
            (sum, d) => sum + ((d['commission'] as num?)?.toDouble() ?? 0),
          );
      final type = str(body['type']);
      final what = type == 'cn'
          ? code
          : '$code ($done parcel${done == 1 ? '' : 's'})';
      final earnedText = earned > 0
          ? ' · +RM ${earned.toStringAsFixed(2)}'
          : '';
      if (done == 0) {
        final first = failed.isEmpty
            ? <String, dynamic>{}
            : asMap(failed.first);
        return ScanFeedback(
          '$code: ${str(first['error'], 'nothing recorded')}',
          ok: false,
        );
      }
      final skipped = failed.isEmpty ? '' : ' · ${failed.length} skipped';
      return ScanFeedback('$what — $stage$earnedText$skipped');
    } catch (e) {
      return ScanFeedback('$code: ${errorText(e)}', ok: false);
    }
  }

  Future<void> _scan() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ScannerPage(
          title: 'Airport / port handover',
          hint: 'Scan manifest, bag or CN',
          onCode: _onCode,
        ),
      ),
    );
    if (mounted) _load();
  }

  Widget _item(Map<String, dynamic> h) {
    final origin = str(h['stage']) == 'origin';
    final scheme = Theme.of(context).colorScheme;
    final commission = asMap(h['commission']);
    return Card(
      child: ListTile(
        leading: Icon(
          origin ? Icons.flight_takeoff : Icons.flight_land,
          color: origin ? scheme.primary : scheme.tertiary,
        ),
        title: Text(
          str(h['cnNo']),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          '${str(h['stageLabel'])} · ${str(h['transportMode']).toUpperCase()}\n'
          '${fmtDateTime(h['scannedAt'])}${str(h['scannedCode']).isNotEmpty && h['scannedCode'] != h['cnNo'] ? ' · via ${str(h['scannedCode'])}' : ''}',
        ),
        isThreeLine: true,
        trailing: commission.isEmpty ? null : Text(money(commission['amount'])),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cargo team'),
        actions: [
          NodeFlowAction(session: widget.session, node: FlowNode.cargo),
          IconButton(
            onPressed: () => logout(context, widget.session),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _scan,
        icon: const Icon(Icons.qr_code_scanner),
        label: const Text('Scan handover'),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            Text(widget.session.name ?? widget.session.email),
            const SizedBox(height: 4),
            Text(
              'Air & sea only. Scan when you lodge parcels at the origin airport / port, or collect them at the '
              'destination. The system works out which one from the consignment.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 72,
              child: Row(
                children: [
                  Expanded(
                    child: CountTile(
                      label: 'Lodged today',
                      value: '${_me['lodgedToday'] ?? 0}',
                    ),
                  ),
                  Expanded(
                    child: CountTile(
                      label: 'Collected today',
                      value: '${_me['collectedToday'] ?? 0}',
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 72,
              child: Row(
                children: [
                  Expanded(
                    child: CountTile(
                      label: 'Pending commission',
                      value: money(_me['pendingBalance'] ?? 0),
                    ),
                  ),
                  Expanded(
                    child: CountTile(
                      label: 'Wallet balance',
                      value: money(_me['balance'] ?? 0),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_error != null) ErrorBanner(_error!),
            Text(
              'Recent handovers',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            if (_loading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No handovers yet. Tap "Scan handover" to start.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              ..._items.map(_item),
          ],
        ),
      ),
    );
  }
}
