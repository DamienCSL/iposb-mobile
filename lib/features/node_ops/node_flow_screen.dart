import 'package:flutter/material.dart';

import 'api_client.dart';
import 'node_session.dart';
import 'widgets/common.dart';
import 'widgets/scanner_page.dart';

/// Delivery node types served by `/node/flow`.
enum FlowNode {
  hub('hub', 'Hub'),
  station('station', 'Delivery point'),
  dropPoint('drop_point', 'Drop point'),
  linehaul('linehaul', 'Linehaul'),
  cargo('cargo', 'Cargo');

  const FlowNode(this.api, this.label);

  final String api;
  final String label;
}

/// Opens the staff Inbound / Outbound screen for [node].
Future<void> openNodeFlow(
  BuildContext context,
  NodeSession session,
  FlowNode node,
) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => NodeFlowScreen(session: session, node: node),
    ),
  );
}

/// AppBar action that opens the Inbound / Outbound screen.
class NodeFlowAction extends StatelessWidget {
  const NodeFlowAction({super.key, required this.session, required this.node});

  final NodeSession session;
  final FlowNode node;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Inbound / Outbound',
      onPressed: () => openNodeFlow(context, session, node),
      icon: const Icon(Icons.swap_vert),
    );
  }
}

/// Staff-only: consignments coming into this node (Inbound) and leaving it (Outbound).
/// Scanning in a tab moves the parcel; the server picks the status for the node.
class NodeFlowScreen extends StatefulWidget {
  const NodeFlowScreen({super.key, required this.session, required this.node});

  final NodeSession session;
  final FlowNode node;

  @override
  State<NodeFlowScreen> createState() => _NodeFlowScreenState();
}

class _NodeFlowScreenState extends State<NodeFlowScreen>
    with SingleTickerProviderStateMixin {
  late final ApiClient _api = ApiClient(widget.session);
  late final TabController _tabs = TabController(length: 2, vsync: this)
    ..addListener(_onTab);
  final _search = TextEditingController();

  static const _directions = ['inbound', 'outbound'];

  final Map<String, List<Map<String, dynamic>>> _items = {
    'inbound': const [],
    'outbound': const [],
  };
  final Map<String, String> _hints = {'inbound': '', 'outbound': ''};
  Map<String, dynamic> _counts = const {};
  String _nodeTitle = '';
  bool _loading = true;
  String? _error;

  String get _dir => _directions[_tabs.index];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  void _onTab() {
    if (_tabs.indexIsChanging) return;
    if (_items[_dir]!.isEmpty) _load();
    setState(() {});
  }

  Future<void> _load() async {
    final dir = _dir;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final body = asMap(
        await _api.get(
          '/node/flow',
          query: {
            'node': widget.node.api,
            'direction': dir,
            if (_search.text.trim().isNotEmpty) 'q': _search.text.trim(),
          },
        ),
      );
      _items[dir] = asList(body['items']).map(asMap).toList();
      _hints[dir] = str(body['scanHint']);
      _counts = asMap(body['counts']);
      final code = str(body['nodeCode']);
      final name = str(body['nodeName']);
      _nodeTitle = name.isNotEmpty && name != code ? '$name ($code)' : code;
    } catch (e) {
      _error = errorText(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<int?> _pickCourier() async {
    List<Map<String, dynamic>> couriers;
    try {
      couriers = asList(
        asMap(await _api.get('/delivery-point/couriers'))['items'],
      ).map(asMap).toList();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
      return null;
    }
    if (!mounted) return null;
    if (couriers.isEmpty) {
      showSnack(
        context,
        'No couriers linked to this delivery point.',
        error: true,
      );
      return null;
    }
    final picked = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Courier taking parcels out'),
        children: couriers
            .map(
              (c) => SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, c),
                child: Text(str(c['fullName'], 'Courier #${c['driverId']}')),
              ),
            )
            .toList(),
      ),
    );
    return (picked?['driverId'] as num?)?.toInt();
  }

  Future<void> _scan() async {
    final dir = _dir;
    int? driverId;
    if (widget.node == FlowNode.station && dir == 'outbound') {
      driverId = await _pickCourier();
      if (driverId == null || !mounted) return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ScannerPage(
          title: dir == 'inbound' ? 'Inbound scan' : 'Outbound scan',
          hint: _hints[dir]!.isNotEmpty
              ? _hints[dir]!
              : 'Scan CN, bag or manifest',
          onCode: (code) => _submit(code, dir, driverId),
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<ScanFeedback> _submit(String code, String dir, int? driverId) async {
    try {
      final body = asMap(
        await _api.post('/node/flow/scan', {
          'node': widget.node.api,
          'direction': dir,
          'barcode': code,
          if (driverId != null) 'driverId': driverId,
        }),
      );
      final done = asList(body['done']).map(asMap).toList();
      final failed = asList(body['failed']).map(asMap).toList();
      if (done.isEmpty) {
        final first = failed.isEmpty ? <String, dynamic>{} : failed.first;
        return ScanFeedback(
          '$code: ${str(first['error'], 'nothing scanned')}',
          ok: false,
        );
      }
      final what = done.length == 1
          ? '${str(done.first['cnNo'], code)} → ${str(done.first['status'])}'
          : '$code: ${done.length} parcels';
      return ScanFeedback(
        '$what${failed.isEmpty ? '' : ' · ${failed.length} failed'}',
      );
    } catch (e) {
      return ScanFeedback('$code: ${errorText(e)}', ok: false);
    }
  }

  Widget _row(Map<String, dynamic> i) {
    final scheme = Theme.of(context).colorScheme;
    final origin = str(i['origin']);
    final dest = str(i['dest']);
    final route = origin.isNotEmpty || dest.isNotEmpty
        ? '${origin.isEmpty ? '—' : origin} → ${dest.isEmpty ? '—' : dest}'
        : '';
    final pcs = (i['pcs'] as num?)?.toInt() ?? 0;
    final cod = i['isCod'] == true;
    return Card(
      child: ListTile(
        title: Row(
          children: [
            Expanded(
              child: Text(
                str(i['cnNo']),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            StatusChip(str(i['statusLabel'], str(i['status']))),
          ],
        ),
        subtitle: Text(
          [
            str(i['note']),
            [
              if (route.isNotEmpty) route,
              if (pcs > 0) '$pcs pcs',
              str(i['consignee']),
            ].where((s) => s.isNotEmpty).join(' · '),
            if (cod) 'COD ${money(i['codAmount'])}',
          ].where((s) => s.isNotEmpty).join('\n'),
        ),
        isThreeLine: cod,
        leading: Icon(
          _dir == 'inbound' ? Icons.south_west : Icons.north_east,
          color: _dir == 'inbound' ? scheme.tertiary : scheme.primary,
        ),
      ),
    );
  }

  Widget _list(String dir) {
    final items = _items[dir]!;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
        children: [
          if (_error != null && dir == _dir) ErrorBanner(_error!),
          if (_hints[dir]!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Scanning here records: ${_hints[dir]}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          if (_loading && dir == _dir && items.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                dir == 'inbound'
                    ? 'Nothing on the way in.'
                    : 'Nothing waiting to go out.',
                textAlign: TextAlign.center,
              ),
            )
          else
            ...items.map(_row),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inCount = _counts['inbound'] ?? _items['inbound']!.length;
    final outCount = _counts['outbound'] ?? _items['outbound']!.length;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _nodeTitle.isEmpty ? '${widget.node.label} flow' : _nodeTitle,
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(112),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _load(),
                  decoration: InputDecoration(
                    hintText: 'Search CN or consignee',
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _search.clear();
                        _load();
                      },
                    ),
                  ),
                ),
              ),
              TabBar(
                controller: _tabs,
                tabs: [
                  Tab(text: 'Inbound ($inCount)'),
                  Tab(text: 'Outbound ($outCount)'),
                ],
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _scan,
        icon: const Icon(Icons.qr_code_scanner),
        label: Text(_dir == 'inbound' ? 'Scan in' : 'Scan out'),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [_list('inbound'), _list('outbound')],
      ),
    );
  }
}
