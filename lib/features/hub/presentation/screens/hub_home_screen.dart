import 'package:flutter/material.dart';

import '../../../node_ops/api_client.dart';
import '../../../node_ops/node_flow_screen.dart';
import '../../../node_ops/node_session.dart';
import '../../../node_ops/widgets/common.dart';
import '../../../node_ops/widgets/scanner_page.dart';
import 'hub_manifest_screen.dart';
import 'hub_seal_screen.dart';

const _adminRoles = ['super admin', 'superadmin', 'admin'];

class HubHomeScreen extends StatefulWidget {
  const HubHomeScreen({super.key, required this.session});

  final NodeSession session;

  @override
  State<HubHomeScreen> createState() => _HubHomeScreenState();
}

class _HubHomeScreenState extends State<HubHomeScreen>
    with SingleTickerProviderStateMixin {
  late final ApiClient _api = ApiClient(widget.session);
  late final TabController _tabs = TabController(length: 2, vsync: this);

  bool _loading = true;
  String? _error;
  Map<String, dynamic> _me = const {};
  String _sealDir = 'inbound';
  String _mfgDir = 'outbound';
  List<Map<String, dynamic>> _seals = const [];
  List<Map<String, dynamic>> _manifests = const [];

  bool get _isAdmin => _adminRoles.contains(
    (widget.session.officeRole ?? '')
        .toLowerCase()
        .replaceAll(RegExp(r'[_-]'), ' ')
        .trim(),
  );
  String get _hubCode => str(asMap(_me['hub'])['code']);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _me = asMap(await _api.get('/hub/me'));
      await Future.wait([_loadSeals(), _loadManifests()]);
    } on ApiException catch (e) {
      _error = e.message;
      if (e.status == 400 && _isAdmin && mounted) {
        _loading = false;
        await _pickHub();
        return;
      }
    } catch (e) {
      _error = errorText(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadSeals() async {
    final body = asMap(
      await _api.get(
        '/hub/seals',
        query: {
          'direction': _sealDir,
          'lifecycle': _sealDir == 'inbound'
              ? 'sealed,in_transit,arrived'
              : 'open,sealed,arrived',
        },
      ),
    );
    _seals = asList(body['items']).map(asMap).toList();
  }

  Future<void> _loadManifests() async {
    final body = asMap(
      await _api.get(
        '/hub/manifests',
        query: {'direction': _mfgDir, 'limit': '40'},
      ),
    );
    _manifests = asList(body['items']).map(asMap).toList();
  }

  Future<void> _refreshLists() async {
    try {
      await Future.wait([_loadSeals(), _loadManifests()]);
      _me = asMap(await _api.get('/hub/me'));
    } catch (e) {
      _error = errorText(e);
    }
    if (mounted) setState(() {});
  }

  Future<void> _pickHub() async {
    final ctrl = TextEditingController(
      text: widget.session.hubOverride ?? widget.session.homeHubCode ?? '',
    );
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Work as hub'),
        content: TextField(
          controller: ctrl,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Hub code',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Use hub'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (code == null || code.trim().isEmpty) return;
    await widget.session.setHubOverride(code);
    await _load();
  }

  // ── Scan anything ─────────────────────────────────────────────────────

  Future<void> _scanAnything() async {
    final code = await scanOnce(context, title: 'Scan manifest, seal or CN');
    if (code == null || !mounted) return;
    try {
      final res = asMap(await _api.post('/hub/lookup', {'barcode': code}));
      if (!mounted) return;
      await _showLookup(res);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    }
  }

  Future<void> _showLookup(Map<String, dynamic> res) async {
    final type = str(res['type']);
    final key = str(res['key']);
    final actions = asList(res['suggestedActions']).map((a) => '$a').toList();
    final inScope = res['inScope'] == true;

    if (type == 'manifest' && inScope) {
      await _openManifest(key);
      return;
    }
    if (type == 'seal' &&
        inScope &&
        (actions.contains('pack_scan') || actions.isEmpty)) {
      await _openSeal(key);
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        final seal = asMap(res['seal']);
        final cn = asMap(res['cn']);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${type.toUpperCase()} $key',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              if (!inScope)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text(
                    'Not routed through this hub',
                    style: TextStyle(color: Colors.orange),
                  ),
                ),
              if (type == 'seal')
                Text(
                  '${str(seal['tier'])} · ${str(seal['lifecycle'])} · ${seal['cnCount'] ?? 0} CN'
                  '${str(seal['destHubCode']).isNotEmpty ? ' · to hub ${seal['destHubCode']}' : ''}'
                  '${str(seal['destDeliveryPoint']).isNotEmpty ? ' · to DP ${seal['destDeliveryPoint']}' : ''}',
                ),
              if (type == 'cn')
                Text(
                  '${str(cn['status'])} · ${str(cn['origin'])} → ${str(cn['dest'])} · ${cn['pcs'] ?? 0} pcs'
                  '${str(cn['mfgNo']).isNotEmpty ? ' · on ${cn['mfgNo']}' : ''}',
                ),
              const SizedBox(height: 16),
              if (actions.contains('arrive_seal'))
                FilledButton(
                  onPressed: () => _sealAction(ctx, key, 'arrive'),
                  child: const Text('Arrive at hub'),
                ),
              if (actions.contains('open_seal'))
                FilledButton.tonal(
                  onPressed: () => _sealAction(ctx, key, 'open'),
                  child: const Text('Open seal'),
                ),
              if (actions.contains('depart_seal'))
                OutlinedButton(
                  onPressed: () => _sealAction(ctx, key, 'depart'),
                  child: const Text('Depart (GWD)'),
                ),
              if (actions.contains('add_to_manifest'))
                OutlinedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _addToManifest(key);
                  },
                  child: const Text('Add to an outbound manifest'),
                ),
              if (type == 'seal' && inScope)
                TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _openSeal(key);
                  },
                  child: const Text('Seal details'),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _sealAction(
    BuildContext sheet,
    String sealNo,
    String action,
  ) async {
    Navigator.pop(sheet);
    try {
      final res = asMap(
        await _api.post(
          '/hub/seals/${Uri.encodeComponent(sealNo)}/$action',
          {},
        ),
      );
      if (!mounted) return;
      showSnack(context, str(res['message'], '$sealNo: $action done'));
      await _refreshLists();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    }
  }

  Future<void> _addToManifest(String key) async {
    List<Map<String, dynamic>> open;
    try {
      open = asList(
        asMap(
          await _api.get(
            '/hub/manifests',
            query: {'direction': 'outbound', 'status': 'OPEN'},
          ),
        )['items'],
      ).map(asMap).toList();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
      return;
    }
    if (!mounted) return;
    if (open.isEmpty) {
      showSnack(
        context,
        'No open outbound manifest. Create one first.',
        error: true,
      );
      return;
    }
    final mfg = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('Add $key to'),
        children: open
            .map(
              (m) => SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, str(m['mfgNo'])),
                child: Text('${m['mfgNo']} → ${str(m['destLoc'], '—')}'),
              ),
            )
            .toList(),
      ),
    );
    if (mfg == null) return;
    try {
      final res = asMap(
        await _api.post('/hub/manifests/${Uri.encodeComponent(mfg)}/scan', {
          'barcode': key,
        }),
      );
      if (mounted) showSnack(context, str(res['message'], 'Added $key'));
      await _refreshLists();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    }
  }

  // ── Navigation / create ───────────────────────────────────────────────

  Future<void> _openSeal(String sealNo) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => HubSealScreen(
          session: widget.session,
          sealNo: sealNo,
          hubCode: _hubCode,
        ),
      ),
    );
    await _refreshLists();
  }

  Future<void> _openManifest(String mfgNo) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => HubManifestScreen(
          session: widget.session,
          mfgNo: mfgNo,
          hubCode: _hubCode,
        ),
      ),
    );
    await _refreshLists();
  }

  Future<void> _createSeal() async {
    String tier = 'mother';
    bool seaLane = false;
    final dest = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('New seal'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 'baby', label: Text('Baby')),
                    ButtonSegment(value: 'mother', label: Text('Mother')),
                    ButtonSegment(value: 'father', label: Text('Father')),
                  ],
                  selected: {tier},
                  onSelectionChanged: (s) => setLocal(() => tier = s.first),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: dest,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: tier == 'baby'
                        ? 'Destination area code'
                        : tier == 'mother'
                        ? 'Destination delivery point'
                        : 'Destination hub',
                    border: const OutlineInputBorder(),
                  ),
                ),
                if (tier == 'father')
                  SwitchListTile(
                    value: seaLane,
                    onChanged: (v) => setLocal(() => seaLane = v),
                    title: const Text('Sea lane'),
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
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    final d = dest.text.trim().toUpperCase();
    dest.dispose();
    if (ok != true || d.isEmpty) return;
    try {
      final res = asMap(
        await _api.post('/hub/seals', {
          'tier': tier,
          if (tier == 'baby') 'destAreaCode': d,
          if (tier == 'mother') 'destDeliveryPoint': d,
          if (tier == 'father') 'destHubCode': d,
          if (tier == 'father') 'seaLane': seaLane,
        }),
      );
      final sealNo = str(asMap(res['seal'])['sealNo']);
      if (sealNo.isNotEmpty) await _openSeal(sealNo);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    }
  }

  Future<void> _createManifest() async {
    final dest = TextEditingController();
    final carrier = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New outbound manifest'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: dest,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Destination hub / DP',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: carrier,
                decoration: const InputDecoration(
                  labelText: 'Carrier (optional)',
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
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    final d = dest.text.trim().toUpperCase();
    final c = carrier.text.trim();
    dest.dispose();
    carrier.dispose();
    if (ok != true || d.isEmpty) return;
    try {
      final res = asMap(
        await _api.post('/hub/manifests', {
          'destLoc': d,
          if (c.isNotEmpty) 'carrier': c,
        }),
      );
      final mfg = str(res['mfgNo']);
      if (mfg.isNotEmpty) await _openManifest(mfg);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    }
  }

  // ── UI ────────────────────────────────────────────────────────────────

  Widget _sealsTab() {
    return RefreshIndicator(
      onRefresh: _refreshLists,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'inbound', label: Text('Inbound')),
              ButtonSegment(value: 'outbound', label: Text('Packed here')),
            ],
            selected: {_sealDir},
            onSelectionChanged: (s) {
              setState(() => _sealDir = s.first);
              _refreshLists();
            },
          ),
          const SizedBox(height: 8),
          if (_seals.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('No seals.'),
            ),
          ..._seals.map(
            (s) => Card(
              child: ListTile(
                onTap: () => _openSeal(str(s['sealNo'])),
                title: Text(
                  str(s['sealNo']),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${str(s['tier'])} · ${s['cnCount'] ?? 0} CN · '
                  '${str(s['originHubCode'], '—')} → ${str(s['destHubCode'], str(s['destDeliveryPoint'], str(s['destAreaCode'], '—')))}',
                ),
                trailing: StatusChip(str(s['lifecycle'])),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _manifestsTab() {
    return RefreshIndicator(
      onRefresh: _refreshLists,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'outbound', label: Text('Outbound')),
              ButtonSegment(value: 'inbound', label: Text('Inbound')),
            ],
            selected: {_mfgDir},
            onSelectionChanged: (s) {
              setState(() => _mfgDir = s.first);
              _refreshLists();
            },
          ),
          const SizedBox(height: 8),
          if (_manifests.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('No manifests.'),
            ),
          ..._manifests.map(
            (m) => Card(
              child: ListTile(
                onTap: () => _openManifest(str(m['mfgNo'])),
                title: Text(
                  str(m['mfgNo']),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${str(m['locId'], '—')} → ${str(m['destLoc'], '—')} · ${str(m['mfgDt'])}'
                  '${str(m['vehicleNo']).isNotEmpty ? ' · ${m['vehicleNo']}' : ''}',
                ),
                trailing: StatusChip(str(m['mfgStatus'], 'OPEN')),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hub = asMap(_me['hub']);
    final counts = asMap(_me['counts']);
    return Scaffold(
      appBar: AppBar(
        title: Text(_hubCode.isEmpty ? 'Hub' : 'Hub $_hubCode'),
        actions: [
          if (_isAdmin)
            IconButton(
              tooltip: 'Change hub',
              onPressed: _pickHub,
              icon: const Icon(Icons.swap_horiz),
            ),
          NodeFlowAction(session: widget.session, node: FlowNode.hub),
          IconButton(
            onPressed: () => logout(context, widget.session),
            icon: const Icon(Icons.logout),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Seals'),
            Tab(text: 'Manifests'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _hubCode.isEmpty ? null : _scanAnything,
        icon: const Icon(Icons.qr_code_scanner),
        label: const Text('Scan'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: ErrorBanner(_error!),
                  ),
                if (_hubCode.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          str(hub['name'], _hubCode),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        SizedBox(
                          height:
                              36 + MediaQuery.textScalerOf(context).scale(48),
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            children: [
                              _count('Seals incoming', counts['sealsIncoming']),
                              _count('Seals at hub', counts['sealsAtHub']),
                              _count('Packing', counts['sealsPacking']),
                              _count('Manifests open', counts['manifestsOpen']),
                              _count(
                                'Manifests incoming',
                                counts['manifestsIncoming'],
                              ),
                            ],
                          ),
                        ),
                        Wrap(
                          children: [
                            TextButton.icon(
                              onPressed: _createSeal,
                              icon: const Icon(Icons.add),
                              label: const Text('Seal'),
                            ),
                            TextButton.icon(
                              onPressed: _createManifest,
                              icon: const Icon(Icons.add),
                              label: const Text('Manifest'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: TabBarView(
                    controller: _tabs,
                    children: [_sealsTab(), _manifestsTab()],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _count(String label, dynamic v) => SizedBox(
    width: 120,
    child: CountTile(label: label, value: '${v ?? 0}'),
  );
}
