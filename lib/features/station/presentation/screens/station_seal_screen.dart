import 'package:flutter/material.dart';

import '../../../node_ops/api_client.dart';
import '../../../node_ops/node_session.dart';
import '../../../node_ops/widgets/common.dart';
import '../../../node_ops/widgets/scanner_page.dart';

/// Baby seal at the destination station: open it, then scan each CN out (→ SHB).
class StationSealScreen extends StatefulWidget {
  const StationSealScreen({
    super.key,
    required this.session,
    required this.sealNo,
  });

  final NodeSession session;
  final String sealNo;

  @override
  State<StationSealScreen> createState() => _StationSealScreenState();
}

class _StationSealScreenState extends State<StationSealScreen> {
  late final ApiClient _api = ApiClient(widget.session);
  bool _loading = true;
  bool _busy = false;
  String? _error;
  Map<String, dynamic> _seal = const {};
  Map<String, dynamic> _progress = const {};

  String get _path =>
      '/delivery-point/inbound/seals/${Uri.encodeComponent(widget.sealNo)}';
  String get _life => str(_seal['lifecycle']);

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
      final body = asMap(await _api.get(_path));
      _seal = asMap(body['seal']);
      _progress = asMap(body['progress']);
    } catch (e) {
      _error = errorText(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open() async {
    if (!await confirmDialog(
      context,
      'Open ${widget.sealNo}?',
      'Break the seal and start scanning parcels out.',
      ok: 'Open',
    )) {
      return;
    }
    setState(() => _busy = true);
    try {
      await _api.post('$_path/open', {});
      await _load();
      if (mounted) await _scanCns();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scanCns() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ScannerPage(
          title: 'Unpack ${widget.sealNo}',
          hint: 'Scan each parcel taken out of the bag',
          onCode: (code) async {
            try {
              final res = asMap(
                await _api.post('$_path/scan', {'barcode': code}),
              );
              final p = asMap(res['progress']);
              return ScanFeedback(
                '${str(res['message'], 'Arrived $code')} (${p['arrived'] ?? '?'}/${p['expected'] ?? '?'})',
              );
            } on ApiException catch (e) {
              return ScanFeedback('$code: ${e.message}', ok: false);
            }
          },
        ),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final pending = asList(_progress['pending']);
    final expected = _progress['expected'] ?? 0;
    final arrived = _progress['arrived'] ?? 0;
    return Scaffold(
      appBar: AppBar(title: Text(widget.sealNo)),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_error != null) ErrorBanner(_error!),
            if (_loading && _seal.isEmpty)
              const Center(child: CircularProgressIndicator())
            else if (_seal.isNotEmpty) ...[
              Card(
                child: ListTile(
                  title: Text(
                    'Baby seal · area ${str(_seal['destAreaCode'], '—')}',
                  ),
                  subtitle: Text('$arrived of $expected parcel(s) scanned in'),
                  trailing: StatusChip(_life),
                ),
              ),
              if (expected is num && expected > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: LinearProgressIndicator(
                    value: (arrived as num) / expected,
                  ),
                ),
              const SizedBox(height: 8),
              if (_life != 'opened')
                FilledButton.icon(
                  onPressed: _busy ? null : _open,
                  icon: const Icon(Icons.lock_open),
                  label: const Text('Open seal'),
                )
              else
                FilledButton.icon(
                  onPressed: _busy ? null : _scanCns,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scan parcels out'),
                ),
              const SizedBox(height: 16),
              Text(
                'Not scanned yet (${pending.length})',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              ...pending.map(
                (cn) => ListTile(
                  dense: true,
                  leading: const Icon(Icons.hourglass_empty),
                  title: Text('$cn'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
