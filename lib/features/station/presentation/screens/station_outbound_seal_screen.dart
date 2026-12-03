import 'package:flutter/material.dart';

import '../../../node_ops/api_client.dart';
import '../../../node_ops/node_session.dart';
import '../../../node_ops/widgets/common.dart';
import '../../../node_ops/widgets/scanner_page.dart';

/// Outbound baby seal at the origin delivery point: scan parcels in, then close the bag.
class StationOutboundSealScreen extends StatefulWidget {
  const StationOutboundSealScreen({
    super.key,
    required this.session,
    required this.sealNo,
  });

  final NodeSession session;
  final String sealNo;

  @override
  State<StationOutboundSealScreen> createState() =>
      _StationOutboundSealScreenState();
}

class _StationOutboundSealScreenState extends State<StationOutboundSealScreen> {
  late final ApiClient _api = ApiClient(widget.session);
  bool _loading = true;
  bool _busy = false;
  String? _error;
  Map<String, dynamic> _seal = const {};

  String get _path =>
      '/delivery-point/outbound/seals/${Uri.encodeComponent(widget.sealNo)}';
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
      _seal = asMap(asMap(await _api.get(_path))['seal']);
    } catch (e) {
      _error = errorText(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pack() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ScannerPage(
          title: 'Pack ${widget.sealNo}',
          hint: 'Scan each parcel going into this bag',
          onCode: (code) async {
            try {
              final res = asMap(
                await _api.post('$_path/pack-scan', {'barcode': code}),
              );
              final onList = res['onExpectedList'] != false;
              return ScanFeedback(
                str(res['message'], 'Added $code'),
                ok: onList || res['action'] != 'added',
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

  Future<void> _close() async {
    if (!await confirmDialog(
      context,
      widget.sealNo,
      'Seal this bag? Parcels are locked in after sealing.',
      ok: 'Seal bag',
    )) {
      return;
    }
    setState(() => _busy = true);
    try {
      await _api.post('$_path/close', {});
      if (mounted) {
        showSnack(context, '${widget.sealNo} sealed — generate manifesto next');
      }
      await _load();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _generateManifest() async {
    setState(() => _busy = true);
    try {
      final res = asMap(await _api.post('$_path/local-manifest', {}));
      final mfgNo = str(res['mfgNo']);
      final mfg = asMap(asMap(res['manifest'])['manifest']);
      final members = asList(mfg['members']).map(asMap).toList();
      final leaf = mfg['leafCnCount'] ?? members.length;
      if (!mounted) return;
      showSnack(
        context,
        res['reused'] == true
            ? 'Opened existing manifesto $mfgNo'
            : 'Manifesto $mfgNo created',
      );
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  mfgNo,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 20,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${str(mfg['locId'], '—')} → ${str(mfg['destLoc'], '—')} · '
                  '${str(mfg['mfgStatus'], 'OPEN')} · $leaf CN(s)',
                ),
                const SizedBox(height: 12),
                Text(
                  'Seal ${widget.sealNo} is on this manifesto. '
                  'Print from FMS → Reports → Print Manifest if needed.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                ...members.take(12).map(
                  (m) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      str(m['memberType']) == 'seal'
                          ? Icons.inventory_2_outlined
                          : Icons.local_post_office_outlined,
                    ),
                    title: Text(str(m['memberKey'])),
                    subtitle: Text(str(m['memberType'])),
                  ),
                ),
                if (members.length > 12)
                  Text('+ ${members.length - 12} more…'),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Done'),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final members = asList(_seal['members']).map(asMap).toList();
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
                    'Baby seal → area ${str(_seal['destAreaCode'], '—')}',
                  ),
                  subtitle: Text(
                    'Station ${str(_seal['destDeliveryPoint'], '—')} · hub ${str(_seal['destHubCode'], '—')}\n'
                    '${_seal['memberCount'] ?? members.length} parcel(s)',
                  ),
                  isThreeLine: true,
                  trailing: StatusChip(_life),
                ),
              ),
              const SizedBox(height: 12),
              if (_life == 'open') ...[
                FilledButton.icon(
                  onPressed: _busy ? null : _pack,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scan parcels into bag'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _busy || members.isEmpty ? null : _close,
                  child: const Text('Close / seal bag'),
                ),
              ] else ...[
                Text(
                  _life == 'sealed'
                      ? 'Sealed. Generate a local manifesto for handoff, or transfer via hub.'
                      : 'This bag has left the station.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                if (_life == 'sealed' || _life == 'arrived') ...[
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _busy ? null : _generateManifest,
                    icon: const Icon(Icons.description_outlined),
                    label: const Text('Generate manifesto'),
                  ),
                ],
              ],
              const SizedBox(height: 16),
              Text('Contents', style: Theme.of(context).textTheme.titleSmall),
              if (members.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('Empty bag.'),
                ),
              ...members.map(
                (m) => ListTile(
                  dense: true,
                  leading: const Icon(Icons.local_post_office_outlined),
                  title: Text(str(m['memberKey'])),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
