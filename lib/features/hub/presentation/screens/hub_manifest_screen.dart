import 'package:flutter/material.dart';

import '../../../node_ops/api_client.dart';
import '../../../node_ops/node_session.dart';
import '../../../node_ops/widgets/common.dart';
import '../../../node_ops/widgets/scanner_page.dart';
import '../../../node_ops/widgets/trip_summary.dart';

class HubManifestScreen extends StatefulWidget {
  const HubManifestScreen({
    super.key,
    required this.session,
    required this.mfgNo,
    required this.hubCode,
  });

  final NodeSession session;
  final String mfgNo;
  final String hubCode;

  @override
  State<HubManifestScreen> createState() => _HubManifestScreenState();
}

class _HubManifestScreenState extends State<HubManifestScreen> {
  late final ApiClient _api = ApiClient(widget.session);
  bool _loading = true;
  bool _busy = false;
  String? _error;
  Map<String, dynamic> _mfg = const {};
  Map<String, dynamic> _trip = const {};
  String? _tripError;

  String get _path => '/hub/manifests/${Uri.encodeComponent(widget.mfgNo)}';
  String get _status => str(_mfg['mfgStatus'], 'OPEN').toUpperCase();
  bool get _isOpen => const ['OPEN', 'APR', ''].contains(_status);
  bool get _outbound => str(_mfg['locId']).toUpperCase() == widget.hubCode;
  bool get _inbound => str(_mfg['destLoc']).toUpperCase() == widget.hubCode;
  List<Map<String, dynamic>> get _members =>
      asList(_mfg['members']).map(asMap).toList();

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
      _mfg = asMap(asMap(await _api.get(_path))['manifest']);
      try {
        _trip = asMap(await _api.get('$_path/trip'));
        _tripError = null;
      } catch (e) {
        _trip = const {};
        _tripError = errorText(e);
      }
    } catch (e) {
      _error = errorText(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _scanIn() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ScannerPage(
          title: 'Load ${widget.mfgNo}',
          hint: 'Scan sealed bags or loose CNs onto the truck',
          onCode: (code) async {
            try {
              final res = asMap(
                await _api.post('$_path/scan', {'barcode': code}),
              );
              return ScanFeedback(str(res['message'], 'Added $code'));
            } on ApiException catch (e) {
              return ScanFeedback('$code: ${e.message}', ok: false);
            }
          },
        ),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _remove(String key) async {
    if (!await confirmDialog(
      context,
      'Remove $key?',
      'Take it off ${widget.mfgNo}.',
      ok: 'Remove',
    )) {
      return;
    }
    try {
      await _api.delete('$_path/members/${Uri.encodeComponent(key)}');
      await _load();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    }
  }

  Future<void> _close() async {
    if (!await confirmDialog(
      context,
      'Close / depart ${widget.mfgNo}?',
      'All CNs become MNF and seals go in transit. The linehaul driver can pick up after this.',
      ok: 'Close',
    )) {
      return;
    }
    await _post('$_path/close', {});
  }

  Future<void> _receive({required bool scan}) async {
    List<String>? scanned;
    if (scan) {
      final keys = _members
          .map((m) => str(m['memberKey']).toUpperCase())
          .toSet();
      final got = <String>{};
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ScannerPage(
            title: 'Receive ${widget.mfgNo}',
            hint: 'Scan each bag / CN off the truck',
            onCode: (code) async {
              if (!keys.contains(code)) {
                return ScanFeedback('$code is not on this manifest', ok: false);
              }
              got.add(code);
              return ScanFeedback('Got $code (${got.length}/${keys.length})');
            },
          ),
        ),
      );
      if (!mounted || got.isEmpty) return;
      scanned = got.toList();
    } else if (!await confirmDialog(
      context,
      'Receive everything?',
      'Every bag and CN on ${widget.mfgNo} is scanned HUB.',
    )) {
      return;
    }

    setState(() => _busy = true);
    try {
      final res = asMap(
        await _api.post('$_path/arrive', {
          if (scanned != null) 'scanned': scanned,
        }),
      );
      if (!mounted) return;
      final pending = asList(res['pending']);
      final failed = asList(res['failed']);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text(
            pending.isEmpty && failed.isEmpty
                ? 'Manifest received'
                : 'Partly received',
          ),
          content: Text(
            [
              str(res['message']),
              if (pending.isNotEmpty) '\nStill missing: ${pending.join(', ')}',
              if (failed.isNotEmpty)
                '\nFailed: ${failed.map((f) => '${str(asMap(f)['memberKey'])} (${str(asMap(f)['error'])})').join(', ')}',
            ].join('\n'),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      await _load();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _assignDriver() async {
    List<Map<String, dynamic>> drivers;
    try {
      drivers = asList(
        asMap(await _api.get('/hub/linehaul-drivers'))['items'],
      ).map(asMap).toList();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
      return;
    }
    if (!mounted) return;
    if (drivers.isEmpty) {
      showSnack(
        context,
        'No linehaul drivers. Set Driver type = Linehaul in FMS Driver Management.',
        error: true,
      );
      return;
    }
    final current = asMap(_trip['driver'])['driverId'];
    int? driverId = drivers.any((d) => d['driverId'] == current)
        ? current as int?
        : null;
    final vehicle = TextEditingController(text: str(_trip['vehicleNo']));
    final eta = TextEditingController(
      text: str(_trip['etaAt']).length >= 16
          ? str(_trip['etaAt']).substring(0, 16)
          : '',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Assign linehaul driver'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  value: driverId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Driver',
                    border: OutlineInputBorder(),
                  ),
                  items: drivers.map((d) {
                    final busy = str(d['activeManifest']);
                    return DropdownMenuItem<int>(
                      value: d['driverId'] as int,
                      child: Text(
                        '${d['fullName']}${busy.isNotEmpty && busy != widget.mfgNo ? ' (on $busy)' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (v) => setLocal(() => driverId = v),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: vehicle,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Vehicle no.',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: eta,
                  decoration: const InputDecoration(
                    labelText: 'ETA (optional)',
                    hintText: 'YYYY-MM-DD HH:MM',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, driverId != null),
              child: const Text('Assign'),
            ),
          ],
        ),
      ),
    );
    final payload = {
      'driverId': driverId,
      if (vehicle.text.trim().isNotEmpty)
        'vehicleNo': vehicle.text.trim().toUpperCase(),
      if (eta.text.trim().isNotEmpty) 'etaAt': eta.text.trim(),
    };
    vehicle.dispose();
    eta.dispose();
    if (ok == true) await _post('$_path/assign-driver', payload);
  }

  Future<void> _post(String path, Map<String, dynamic> payload) async {
    setState(() => _busy = true);
    try {
      final res = asMap(await _api.post(path, payload));
      if (!mounted) return;
      showSnack(context, str(res['message'], 'Done'));
      await _load();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<Widget> _buttons() {
    final out = <Widget>[];
    void add(Widget w) => out.addAll([w, const SizedBox(height: 8)]);
    final tripStatus = str(_trip['status']);

    if (_outbound && _isOpen) {
      add(
        FilledButton.icon(
          onPressed: _busy ? null : _scanIn,
          icon: const Icon(Icons.qr_code_scanner),
          label: const Text('Scan onto truck'),
        ),
      );
      add(
        OutlinedButton(
          onPressed: _busy || _members.isEmpty ? null : _close,
          child: const Text('Close / depart'),
        ),
      );
    }
    if (_outbound &&
        _trip.isNotEmpty &&
        (tripStatus == 'LOADING' || tripStatus == 'READY_FOR_PICKUP')) {
      add(
        OutlinedButton.icon(
          onPressed: _busy ? null : _assignDriver,
          icon: const Icon(Icons.person_pin_circle_outlined),
          label: Text(
            asMap(_trip['driver']).isEmpty
                ? 'Assign linehaul driver'
                : 'Change driver / vehicle',
          ),
        ),
      );
    }
    if (_inbound && (_status == 'CLOSED' || _status == 'ARRIVED')) {
      add(
        FilledButton.icon(
          onPressed: _busy ? null : () => _receive(scan: true),
          icon: const Icon(Icons.qr_code_scanner),
          label: const Text('Scan to receive'),
        ),
      );
      add(
        OutlinedButton(
          onPressed: _busy ? null : () => _receive(scan: false),
          child: const Text('Receive everything'),
        ),
      );
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final members = _members;
    return Scaffold(
      appBar: AppBar(title: Text(widget.mfgNo)),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_error != null) ErrorBanner(_error!),
            if (_loading && _mfg.isEmpty)
              const Center(child: CircularProgressIndicator())
            else if (_mfg.isNotEmpty) ...[
              Card(
                child: ListTile(
                  title: Text(
                    '${str(_mfg['locId'], '—')} → ${str(_mfg['destLoc'], '—')}',
                  ),
                  subtitle: Text(
                    '${_outbound ? 'Outbound' : 'Inbound'} · ${str(_mfg['mfgDt'])} · '
                    '${_mfg['memberCount'] ?? members.length} item(s), ${_mfg['leafCnCount'] ?? 0} CN',
                  ),
                  trailing: StatusChip(_status.isEmpty ? 'OPEN' : _status),
                ),
              ),
              if (_trip.isNotEmpty) TripSummaryCard(trip: _trip),
              if (_tripError != null)
                Text(
                  'Trip info unavailable: $_tripError',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              const SizedBox(height: 12),
              ..._buttons(),
              Text(
                'On this manifest',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              if (members.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('Nothing loaded yet.'),
                ),
              ...members.map((m) {
                final seal = asMap(m['seal']);
                final cn = asMap(m['cn']);
                final key = str(m['memberKey']);
                final isSeal = str(m['memberType']) == 'seal';
                return ListTile(
                  dense: true,
                  leading: Icon(
                    isSeal
                        ? Icons.inventory_2_outlined
                        : Icons.local_post_office_outlined,
                  ),
                  title: Text(key),
                  subtitle: Text(
                    isSeal
                        ? '${str(seal['tier'])} · ${str(seal['lifecycle'])} · ${m['leafCnCount'] ?? seal['cnCount'] ?? 0} CN'
                        : '${str(cn['status'])} · ${str(cn['dest'])}',
                  ),
                  trailing: _outbound && _isOpen
                      ? IconButton(
                          icon: const Icon(Icons.remove_circle_outline),
                          onPressed: () => _remove(key),
                        )
                      : null,
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}
