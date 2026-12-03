import 'package:flutter/material.dart';

import '../../../node_ops/api_client.dart';
import '../../../node_ops/node_flow_screen.dart';
import '../../../node_ops/node_session.dart';
import '../../../node_ops/widgets/app_order_confirm_sheet.dart';
import '../../../node_ops/widgets/common.dart';
import '../../../node_ops/widgets/scanner_page.dart';
import 'drop_point_booking_screen.dart';
import 'drop_point_seal_screen.dart';

/// Next shelf steps the API allows from each status (StatusMap transitions).
const _shelfNext = <String, List<({String code, String label})>>{
  'SHB': [(code: 'SCF', label: 'Put on shelf (SCF)')],
  'CPA': [
    (code: 'CPI', label: 'Ready for pickup (CPI)'),
    (code: 'SCN', label: 'Customer notified (SCN)'),
  ],
  'SCN': [(code: 'CPI', label: 'Ready for pickup (CPI)')],
  'SCF': [(code: 'CPI', label: 'Ready for pickup (CPI)')],
};

const _handoverFrom = {'SCF', 'CPI'};

/// Drop point app: counter bookings, outbound baby seals, inbound shelf / self-collect handover.
class DropPointHomeScreen extends StatefulWidget {
  const DropPointHomeScreen({super.key, required this.session});

  final NodeSession session;

  @override
  State<DropPointHomeScreen> createState() => _DropPointHomeScreenState();
}

class _DropPointHomeScreenState extends State<DropPointHomeScreen>
    with SingleTickerProviderStateMixin {
  late final ApiClient _api = ApiClient(widget.session);
  late final TabController _tabs = TabController(length: 3, vsync: this);

  bool _loading = true;
  String? _error;
  Map<String, dynamic> _me = const {};
  Map<String, dynamic> _counts = const {};
  List<Map<String, dynamic>> _appOrders = const [];
  List<Map<String, dynamic>> _bookings = const [];
  List<Map<String, dynamic>> _queue = const [];
  List<Map<String, dynamic>> _outSeals = const [];
  List<Map<String, dynamic>> _inSeals = const [];
  List<Map<String, dynamic>> _shelf = const [];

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
    await _refresh();
    if (mounted) setState(() => _loading = false);
  }

  List<Map<String, dynamic>> _items(dynamic body) =>
      asList(asMap(body)['items']).map(asMap).toList();

  Future<void> _refresh() async {
    final errors = <String>[];
    Future<dynamic> safe(String path, [Map<String, String>? query]) async {
      try {
        return await _api.get(path, query: query);
      } catch (e) {
        errors.add(errorText(e));
        return null;
      }
    }

    final me = await safe('/drop-point/me');
    if (me != null) _me = asMap(me);
    final res = await Future.wait([
      safe('/drop-point/dashboard'),
      safe('/drop-point/app-orders'),
      safe('/drop-point/bookings', {'limit': '20'}),
      safe('/drop-point/outbound/queue'),
      safe('/drop-point/outbound/seals'),
      safe('/drop-point/inbound/seals'),
      safe('/drop-point/inbound/shelf'),
    ]);
    if (res[0] != null) _counts = asMap(asMap(res[0])['counts']);
    if (res[1] != null) _appOrders = _items(res[1]);
    if (res[2] != null) _bookings = _items(res[2]);
    if (res[3] != null) _queue = _items(res[3]);
    if (res[4] != null) _outSeals = _items(res[4]);
    if (res[5] != null) _inSeals = _items(res[5]);
    if (res[6] != null) _shelf = _items(res[6]);
    _error = errors.isEmpty ? null : errors.toSet().join('\n');
    if (mounted) setState(() {});
  }

  // ── Counter ───────────────────────────────────────────────────────────

  Future<void> _newBooking() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DropPointBookingScreen(session: widget.session),
      ),
    );
    if (created == true) await _refresh();
  }

  Future<void> _confirmAppOrder(Map<String, dynamic> o) async {
    final ok = await confirmAppOrderSheet(
      context: context,
      api: _api,
      basePath: '/drop-point/app-orders',
      order: o,
    );
    if (ok) await _refresh();
  }

  // ── Outbound ──────────────────────────────────────────────────────────

  Future<void> _newSeal() async {
    final fromQueue =
        _queue
            .map((p) => str(p['destinationAreaCode']))
            .where((a) => a.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    List<Map<String, dynamic>> areas = const [];
    try {
      areas = asList(
        asMap(await _api.get('/areas'))['areas'],
      ).map(asMap).toList();
    } catch (_) {}
    if (!mounted) return;
    final area = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Bag for which area?'),
        children: [
          if (fromQueue.isNotEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 4),
              child: Text('Areas with parcels waiting'),
            ),
          ...fromQueue.map(
            (a) => SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, a),
              child: Text(
                '$a · ${_queue.where((p) => str(p['destinationAreaCode']) == a).length} parcel(s)',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
          if (areas.isNotEmpty) const Divider(),
          ...areas
              .where((a) => !fromQueue.contains(str(a['code'])))
              .map(
                (a) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, str(a['code'])),
                  child: Text('${str(a['code'])} — ${str(a['name'])}'),
                ),
              ),
        ],
      ),
    );
    if (area == null || !mounted) return;
    try {
      final res = asMap(
        await _api.post('/drop-point/outbound/seals', {'destAreaCode': area}),
      );
      final sealNo = str(asMap(res['seal'])['sealNo']);
      if (!mounted || sealNo.isEmpty) return;
      await _openOutSeal(sealNo);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    }
  }

  Future<void> _openOutSeal(String sealNo) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            DropPointSealScreen(session: widget.session, sealNo: sealNo),
      ),
    );
    await _refresh();
  }

  // ── Inbound ───────────────────────────────────────────────────────────

  Future<void> _inboundSeal(Map<String, dynamic> s) async {
    final sealNo = str(s['sealNo']);
    final path = '/drop-point/inbound/seals/${Uri.encodeComponent(sealNo)}';
    if (str(s['lifecycle']) != 'opened') {
      if (!await confirmDialog(
        context,
        'Open $sealNo?',
        'Break the seal and scan each parcel onto the shelf.',
        ok: 'Open',
      )) {
        return;
      }
      try {
        await _api.post('$path/open', {});
      } catch (e) {
        if (mounted) showSnack(context, errorText(e), error: true);
        return;
      }
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ScannerPage(
          title: 'Unpack $sealNo',
          hint: 'Scan each parcel taken out of the bag',
          onCode: (code) async {
            try {
              final res = asMap(
                await _api.post('$path/arrive-cn', {'cnNo': code}),
              );
              return ScanFeedback(str(res['message'], 'Arrived $code'));
            } on ApiException catch (e) {
              return ScanFeedback('$code: ${e.message}', ok: false);
            }
          },
        ),
      ),
    );
    await _refresh();
  }

  Future<void> _shelfActions(Map<String, dynamic> p) async {
    final cn = str(p['iposbCnNo'], str(p['cnNo']));
    final status = str(p['status']).toUpperCase();
    final next = _shelfNext[status] ?? const [];
    final cod = asMap(p['cod']);
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(cn),
                subtitle: Text(
                  [
                    if (str(p['nextStep']).isNotEmpty) str(p['nextStep']),
                    '${str(p['consignee'])} · $status',
                    if (str(cod['status']) == 'PENDING')
                      'COD due ${money(cod['expectedAmt'])}',
                  ].where((s) => s.isNotEmpty).join('\n'),
                ),
              ),
              ...next.map(
                (n) => ListTile(
                  leading: const Icon(Icons.inventory_outlined),
                  title: Text(n.label),
                  onTap: () => Navigator.pop(ctx, n.code),
                ),
              ),
              if (_handoverFrom.contains(status))
                ListTile(
                  leading: const Icon(Icons.how_to_reg),
                  title: const Text('Customer collected (POD)'),
                  onTap: () => Navigator.pop(ctx, 'POD'),
                ),
              if (next.isEmpty && !_handoverFrom.contains(status))
                const ListTile(
                  title: Text('No counter action for this status.'),
                ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    try {
      if (choice == 'POD') {
        await _handover(cn, cod);
      } else {
        await _api.post(
          '/drop-point/inbound/shelf/${Uri.encodeComponent(cn)}/scan',
          {'status': choice},
        );
        if (mounted) showSnack(context, '$cn → $choice');
      }
      await _refresh();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    }
  }

  Future<void> _handover(String cn, Map<String, dynamic> cod) async {
    final codDue = str(cod['status']) == 'PENDING';
    final name = TextEditingController();
    final amount = TextEditingController(
      text: codDue
          ? (cod['expectedAmt'] as num?)?.toStringAsFixed(2) ?? ''
          : '',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hand over $cn'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(
                  labelText: 'Collected by (name)',
                  border: OutlineInputBorder(),
                ),
              ),
              if (codDue) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: amount,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'COD cash collected (RM)',
                    helperText: 'Due ${money(cod['expectedAmt'])}',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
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
            child: const Text('Hand over'),
          ),
        ],
      ),
    );
    final recipient = name.text.trim();
    final amt = double.tryParse(amount.text.trim());
    name.dispose();
    amount.dispose();
    if (ok != true) return;
    await _api
        .post('/drop-point/inbound/shelf/${Uri.encodeComponent(cn)}/handover', {
          if (recipient.isNotEmpty) 'recipientName': recipient,
          if (codDue && amt != null) 'amount': amt,
        });
    if (mounted) showSnack(context, '$cn handed over');
  }

  // ── Tabs ──────────────────────────────────────────────────────────────

  Widget _cnTile(
    Map<String, dynamic> p, {
    Widget? trailing,
    VoidCallback? onTap,
  }) => Card(
    child: ListTile(
      onTap: onTap,
      title: Text(
        str(p['cnNo']),
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        [
          str(p['consignee']),
          [
            str(p['status']),
            if (str(p['destinationAreaCode']).isNotEmpty)
              'area ${p['destinationAreaCode']}',
          ].join(' · '),
          if (str(p['nextStep']).isNotEmpty) str(p['nextStep']),
        ].where((s) => s.isNotEmpty).join('\n'),
      ),
      trailing: trailing,
    ),
  );

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 4),
    child: Text(title, style: Theme.of(context).textTheme.titleSmall),
  );

  Widget _empty(String text) =>
      Padding(padding: const EdgeInsets.all(16), child: Text(text));

  Widget _counterTab() => RefreshIndicator(
    onRefresh: _refresh,
    child: ListView(
      padding: const EdgeInsets.all(12),
      children: [
        FilledButton.icon(
          onPressed: _newBooking,
          icon: const Icon(Icons.add_box_outlined),
          label: const Text('New counter booking'),
        ),
        _section('App orders to confirm (${_appOrders.length})'),
        if (_appOrders.isEmpty) _empty('No customer-app orders waiting.'),
        ..._appOrders.map(
          (o) => _cnTile(
            o,
            trailing: FilledButton.tonal(
              onPressed: () => _confirmAppOrder(o),
              child: const Text('Confirm'),
            ),
          ),
        ),
        _section('Recent bookings'),
        if (_bookings.isEmpty) _empty('No bookings yet.'),
        ..._bookings.map(
          (b) => _cnTile(
            b,
            trailing: StatusChip(
              str(b['routePlanStatus'], str(b['status'])),
              color: str(b['routePlanStatus']) == 'PENDING'
                  ? Colors.orange.shade100
                  : null,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _outboundTab() => RefreshIndicator(
    onRefresh: _refresh,
    child: ListView(
      padding: const EdgeInsets.all(12),
      children: [
        FilledButton.icon(
          onPressed: _newSeal,
          icon: const Icon(Icons.inventory_2_outlined),
          label: const Text('New baby seal'),
        ),
        _section('Baby seals'),
        if (_outSeals.isEmpty) _empty('No outbound seals.'),
        ..._outSeals.map(
          (s) => Card(
            child: ListTile(
              onTap: () => _openOutSeal(str(s['sealNo'])),
              title: Text(
                str(s['sealNo']),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                'Area ${str(s['destAreaCode'], '—')} · ${s['memberCount'] ?? s['cnCount'] ?? 0} parcel(s)',
              ),
              trailing: StatusChip(str(s['lifecycle'])),
            ),
          ),
        ),
        _section('Waiting to be bagged (${_queue.length})'),
        if (_queue.isEmpty) _empty('Nothing waiting.'),
        ..._queue.map((p) => _cnTile(p)),
      ],
    ),
  );

  Widget _inboundTab() => RefreshIndicator(
    onRefresh: _refresh,
    child: ListView(
      padding: const EdgeInsets.all(12),
      children: [
        _section('Baby seals for this drop point'),
        if (_inSeals.isEmpty) _empty('No seals on the way.'),
        ..._inSeals.map(
          (s) => Card(
            child: ListTile(
              onTap: () => _inboundSeal(s),
              title: Text(
                str(s['sealNo']),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                'From ${str(s['originDeliveryPoint'], '—')} · ${s['cnCount'] ?? 0} parcel(s)',
              ),
              trailing: StatusChip(str(s['lifecycle'])),
            ),
          ),
        ),
        _section('On shelf (${_shelf.length})'),
        if (_shelf.isEmpty) _empty('No parcels waiting for collection.'),
        ..._shelf.map((p) {
          final cod = asMap(p['cod']);
          return _cnTile(
            p,
            onTap: () => _shelfActions(p),
            trailing: str(cod['status']) == 'PENDING'
                ? StatusChip(
                    'COD ${money(cod['expectedAmt'])}',
                    color: Colors.orange.shade100,
                  )
                : null,
          );
        }),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final dp = asMap(_me['dropPoint']);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          str(dp['code']).isEmpty ? 'Drop point' : 'Drop point ${dp['code']}',
        ),
        actions: [
          NodeFlowAction(session: widget.session, node: FlowNode.dropPoint),
          IconButton(
            onPressed: () => logout(context, widget.session),
            icon: const Icon(Icons.logout),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Counter'),
            Tab(text: 'Outbound'),
            Tab(text: 'Inbound'),
          ],
        ),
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
                if (_counts.isNotEmpty)
                  SizedBox(
                    height: 36 + MediaQuery.textScalerOf(context).scale(48),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      scrollDirection: Axis.horizontal,
                      children: [
                        _count('To bag', _counts['outboundQueue']),
                        _count('Open seals', _counts['openSeals']),
                        _count('Sealed', _counts['readySeals']),
                        _count('Seals coming', _counts['inboundSeals']),
                        _count('On shelf', _counts['shelf']),
                        _count('COD pending', _counts['pendingCod']),
                      ],
                    ),
                  ),
                Expanded(
                  child: TabBarView(
                    controller: _tabs,
                    children: [_counterTab(), _outboundTab(), _inboundTab()],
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
