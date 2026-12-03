import 'package:flutter/material.dart';

import '../../../node_ops/api_client.dart';
import '../../../node_ops/node_session.dart';
import '../../../node_ops/widgets/common.dart';
import '../../../node_ops/widgets/scanner_page.dart';

class HubSealScreen extends StatefulWidget {
  const HubSealScreen({
    super.key,
    required this.session,
    required this.sealNo,
    required this.hubCode,
  });

  final NodeSession session;
  final String sealNo;
  final String hubCode;

  @override
  State<HubSealScreen> createState() => _HubSealScreenState();
}

class _HubSealScreenState extends State<HubSealScreen> {
  late final ApiClient _api = ApiClient(widget.session);
  bool _loading = true;
  bool _busy = false;
  String? _error;
  Map<String, dynamic> _seal = const {};

  String get _path => '/hub/seals/${Uri.encodeComponent(widget.sealNo)}';
  String get _life => str(_seal['lifecycle']);
  bool get _isOwn =>
      str(_seal['originHubCode']).toUpperCase() == widget.hubCode;
  bool get _isDest => str(_seal['destHubCode']).toUpperCase() == widget.hubCode;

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
          hint: 'Scan CNs (or baby / mother seals) into this bag',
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

  Future<void> _action(String action, {String? confirm}) async {
    if (confirm != null &&
        !await confirmDialog(context, widget.sealNo, confirm)) {
      return;
    }
    setState(() => _busy = true);
    try {
      final res = asMap(await _api.post('$_path/$action', {}));
      if (!mounted) return;
      showSnack(context, str(res['message'], '${widget.sealNo}: $action done'));
      await _load();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(String key) async {
    if (!await confirmDialog(
      context,
      'Remove $key?',
      'Take it out of ${widget.sealNo}.',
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

  List<Widget> _buttons() {
    final tier = str(_seal['tier']);
    final out = <Widget>[];
    void add(Widget w) => out.addAll([w, const SizedBox(height: 8)]);

    if (_life == 'open' && _isOwn) {
      add(
        FilledButton.icon(
          onPressed: _busy ? null : _pack,
          icon: const Icon(Icons.qr_code_scanner),
          label: const Text('Scan items into seal'),
        ),
      );
      add(
        OutlinedButton(
          onPressed: _busy || (_seal['memberCount'] ?? 0) == 0
              ? null
              : () => _action(
                  'close',
                  confirm: 'Seal this bag? Members are locked after sealing.',
                ),
          child: const Text('Close / seal bag'),
        ),
      );
    }
    if (_life == 'sealed' || _life == 'in_transit') {
      add(
        FilledButton(
          onPressed: _busy ? null : () => _action('arrive'),
          child: Text(
            _isDest ? 'Arrive at destination hub (HUB)' : 'Arrive at hub (ARR)',
          ),
        ),
      );
    }
    if (_life == 'arrived' && _isDest && tier != 'baby') {
      add(
        FilledButton.tonal(
          onPressed: _busy
              ? null
              : () => _action(
                  'open',
                  confirm:
                      'Open this seal? Child seals / CNs become individually scannable.',
                ),
          child: const Text('Open seal'),
        ),
      );
    }
    if (_life == 'arrived' || _life == 'sealed') {
      add(
        OutlinedButton(
          onPressed: _busy ? null : () => _action('depart'),
          child: const Text('Depart (GWD)'),
        ),
      );
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final members = asList(_seal['members']).map(asMap).toList();
    final leaf = asList(_seal['leafConsignments']);
    final editable = _life == 'open' && _isOwn;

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
                  title: Text('${str(_seal['tier']).toUpperCase()} seal'),
                  subtitle: Text(
                    'From ${str(_seal['originHubCode'], str(_seal['originDeliveryPoint'], '—'))} → '
                    '${str(_seal['destHubCode'], str(_seal['destDeliveryPoint'], str(_seal['destAreaCode'], '—')))}\n'
                    '${_seal['memberCount'] ?? 0} item(s) · ${_seal['cnCount'] ?? leaf.length} CN',
                  ),
                  isThreeLine: true,
                  trailing: StatusChip(_life),
                ),
              ),
              const SizedBox(height: 12),
              ..._buttons(),
              const SizedBox(height: 8),
              Text('Contents', style: Theme.of(context).textTheme.titleSmall),
              if (members.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('Empty bag.'),
                ),
              ...members.map((m) {
                final child = asMap(m['seal']);
                final key = str(m['memberKey']);
                return ListTile(
                  dense: true,
                  leading: Icon(
                    str(m['memberType']) == 'seal'
                        ? Icons.inventory_2_outlined
                        : Icons.local_post_office_outlined,
                  ),
                  title: Text(key),
                  subtitle: child.isEmpty
                      ? null
                      : Text(
                          '${str(child['tier'])} · ${child['cnCount'] ?? 0} CN · ${str(child['lifecycle'])}',
                        ),
                  trailing: editable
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
