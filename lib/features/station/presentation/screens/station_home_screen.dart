import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/route_paths.dart';
import '../../../../shared/widgets/ui_kit.dart';
import '../../../node_ops/api_client.dart';
import '../../../node_ops/node_flow_screen.dart';
import '../../../node_ops/node_session.dart';
import '../../../node_ops/widgets/app_order_confirm_sheet.dart';
import '../../../node_ops/widgets/common.dart';
import '../../../node_ops/widgets/scanner_page.dart';
import 'station_outbound_seal_screen.dart';
import 'station_seal_screen.dart';

const _buckets = <({String code, String label})>[
  (code: 'to_dispatch', label: 'To dispatch'),
  (code: 'out', label: 'Out'),
  (code: 'failed', label: 'Failed'),
  (code: 'self_collect', label: 'Self-collect'),
  (code: 'incoming', label: 'Incoming'),
];

const _returnStatuses = <({String code, String label})>[
  (code: 'OVN', label: 'Keep overnight, retry tomorrow'),
  (code: 'RDL', label: 'Redeliver'),
  (code: 'ADR', label: 'Address problem'),
  (code: 'HLD', label: 'Hold at station'),
  (code: 'RTN', label: 'Return to sender'),
];

/// Delivery Point (station) app: receive baby seals, dispatch couriers, take returns and COD cash.
/// Returns, unassign, self-collect transfer, COD cash-in and the day summary are for the
/// Storekeeper (delivery point manager) only.
class StationHomeScreen extends StatefulWidget {
  const StationHomeScreen({super.key, required this.session});

  final NodeSession session;

  @override
  State<StationHomeScreen> createState() => _StationHomeScreenState();
}

class _StationHomeScreenState extends State<StationHomeScreen> {
  late final ApiClient _api = ApiClient(widget.session);

  bool _loading = true;
  String? _error;
  Map<String, dynamic> _me = const {};
  List<Map<String, dynamic>> _seals = const [];
  List<Map<String, dynamic>> _outSeals = const [];
  List<Map<String, dynamic>> _outQueue = const [];
  List<Map<String, dynamic>> _appOrders = const [];
  String _bucket = 'to_dispatch';
  List<Map<String, dynamic>> _parcels = const [];
  Map<String, dynamic> _cod = const {};
  Map<String, dynamic> _summary = const {};

  bool get _isManager => asMap(_me['user'])['isManager'] == true;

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
      _me = asMap(await _api.get('/delivery-point/me'));
      await _loadAll();
    } catch (e) {
      _error = errorText(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadAll() => Future.wait([
    _loadSeals(),
    _loadOutbound(),
    _loadAppOrders(),
    _loadParcels(),
    if (_isManager) ...[_loadCod(), _loadSummary()],
  ]);

  Future<void> _loadAppOrders() async {
    try {
      _appOrders = asList(
        asMap(await _api.get('/delivery-point/app-orders'))['items'],
      ).map(asMap).toList();
    } catch (_) {
      _appOrders = const [];
    }
  }

  Future<void> _confirmAppOrder(Map<String, dynamic> o) async {
    final ok = await confirmAppOrderSheet(
      context: context,
      api: _api,
      basePath: '/delivery-point/app-orders',
      order: o,
    );
    if (ok) await _refresh();
  }

  Future<void> _loadSummary() async {
    try {
      _summary = asMap(await _api.get('/delivery-point/summary'));
    } catch (e) {
      _summary = {'error': errorText(e)};
    }
  }

  Future<void> _loadSeals() async {
    _seals = asList(
      asMap(await _api.get('/delivery-point/inbound/seals'))['items'],
    ).map(asMap).toList();
  }

  Future<void> _loadOutbound() async {
    try {
      final results = await Future.wait([
        _api.get('/delivery-point/outbound/seals'),
        _api.get('/delivery-point/outbound/queue'),
      ]);
      _outSeals = asList(asMap(results[0])['items']).map(asMap).toList();
      _outQueue = asList(asMap(results[1])['items']).map(asMap).toList();
    } catch (_) {
      _outSeals = const [];
      _outQueue = const [];
    }
  }

  Future<void> _newOutboundSeal() async {
    final fromQueue =
        _outQueue
            .map((p) => str(p['destinationAreaCode'], str(p['areaCode'])))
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
                '$a · ${_outQueue.where((p) => str(p['destinationAreaCode'], str(p['areaCode'])) == a).length} parcel(s)',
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
        await _api.post('/delivery-point/outbound/seals', {
          'destAreaCode': area,
        }),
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
        builder: (_) => StationOutboundSealScreen(
          session: widget.session,
          sealNo: sealNo,
        ),
      ),
    );
    await _refresh();
  }

  Future<void> _loadParcels() async {
    _parcels = asList(
      asMap(
        await _api.get('/delivery-point/parcels', query: {'bucket': _bucket}),
      )['items'],
    ).map(asMap).toList();
  }

  Future<void> _loadCod() async {
    try {
      _cod = asMap(await _api.get('/delivery-point/cod'));
    } catch (e) {
      _cod = {'error': errorText(e)};
    }
  }

  Future<void> _refresh() async {
    try {
      _me = asMap(await _api.get('/delivery-point/me'));
      await _loadAll();
    } catch (e) {
      _error = errorText(e);
    }
    if (mounted) setState(() {});
  }

  // ── Bulk scanners ─────────────────────────────────────────────────────

  Future<void> _bulkScan({
    required String title,
    required String hint,
    required String path,
    required Map<String, dynamic> extra,
    required String verb,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ScannerPage(
          title: title,
          hint: hint,
          onCode: (code) async {
            try {
              final res = asMap(
                await _api.post(path, {...extra, 'barcode': code}),
              );
              final failed = asList(res['failed']);
              if (failed.isNotEmpty) {
                return ScanFeedback(
                  '$code: ${str(asMap(failed.first)['error'])}',
                  ok: false,
                );
              }
              return ScanFeedback(str(res['message'], '$verb $code'));
            } on ApiException catch (e) {
              return ScanFeedback('$code: ${e.message}', ok: false);
            }
          },
        ),
      ),
    );
    await _refresh();
  }

  Future<void> _arriveLoose() => _bulkScan(
    title: 'Parcel arrival',
    hint: 'After PKU → ODP (origin) · inbound → SHB (dest)',
    path: '/delivery-point/inbound/arrive',
    extra: const {},
    verb: 'Arrived',
  );

  Future<void> _markSorting() => _bulkScan(
    title: 'Sorting / sealing',
    hint: 'Scan parcels being sorted, sealed or bagged',
    path: '/delivery-point/mark-sorting',
    extra: const {},
    verb: 'Sorting',
  );

  Future<void> _departToHub() => _bulkScan(
    title: 'Departure to hub',
    hint: 'Cross-region / West MY / international — ODP → DTH',
    path: '/delivery-point/depart-to-hub',
    extra: const {},
    verb: 'Departed to hub',
  );

  Future<Map<String, dynamic>?> _pickCourier(String title) async {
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
        'No couriers linked to this station (preferred zone, route code or home drop point).',
        error: true,
      );
      return null;
    }
    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(title),
        children: couriers
            .map(
              (c) => SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, c),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(str(c['fullName'])),
                  subtitle: Text(
                    '${c['onHand'] ?? 0} out · ${c['assignedWaiting'] ?? 0} waiting'
                    '${c['isAvailable'] == false ? ' · unavailable' : ''}',
                  ),
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  Future<void> _outScan() async {
    final c = await _pickCourier('Out for delivery with…');
    if (c == null || !mounted) return;
    await _bulkScan(
      title: 'Out-scan · ${str(c['fullName'])}',
      hint: 'Scan each parcel handed to the courier',
      path: '/delivery-point/out-scan',
      extra: {'driverId': c['driverId']},
      verb: 'Out for delivery',
    );
  }

  Future<void> _returnScan() async {
    final status = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Returned parcel goes to…'),
        children: _returnStatuses
            .map(
              (s) => SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, s.code),
                child: Text('${s.code} — ${s.label}'),
              ),
            )
            .toList(),
      ),
    );
    if (status == null || !mounted) return;
    await _bulkScan(
      title: 'Return scan · $status',
      hint: 'Scan parcels the courier brought back',
      path: '/delivery-point/returns/scan',
      extra: {'status': status},
      verb: 'Returned',
    );
  }

  Future<void> _transferSelfCollect() => _bulkScan(
    title: 'Send to drop point',
    hint: 'Scan self-collect parcels going to their drop point',
    path: '/delivery-point/self-collect/transfer',
    extra: const {},
    verb: 'Transferred',
  );

  /// Hub-light same-region: send loose CN to another DEP (SHB → GWD).
  Future<void> _transferDepart() => _bulkScan(
    title: 'Transfer to another DEP',
    hint: 'Same-region only — scan parcels leaving this station for another DEP',
    path: '/delivery-point/transfer-depart',
    extra: const {},
    verb: 'Departed for DEP',
  );

  Future<void> _parcelActions(Map<String, dynamic> p) async {
    final cn = str(p['cnNo']);
    final assigned = p['assignedDriverId'] != null;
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
                    str(p['consignee']),
                    str(p['address']),
                  ].where((s) => s.isNotEmpty).join('\n'),
                ),
              ),
              if (_bucket == 'to_dispatch')
                ListTile(
                  leading: const Icon(Icons.person_add_alt),
                  title: Text(assigned ? 'Reassign courier' : 'Assign courier'),
                  onTap: () => Navigator.pop(ctx, 'assign'),
                ),
              if (_bucket == 'to_dispatch' && assigned && _isManager)
                ListTile(
                  leading: const Icon(Icons.person_remove_alt_1_outlined),
                  title: const Text('Unassign'),
                  onTap: () => Navigator.pop(ctx, 'unassign'),
                ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    try {
      if (choice == 'assign') {
        final c = await _pickCourier('Assign $cn to…');
        if (c == null) return;
        final res = asMap(
          await _api.post('/delivery-point/assign', {
            'driverId': c['driverId'],
            'barcode': cn,
          }),
        );
        if (mounted) showSnack(context, bulkSummary(res, 'Assigned'));
      } else {
        await _api.post('/delivery-point/unassign', {'barcode': cn});
        if (mounted) showSnack(context, 'Unassigned $cn');
      }
      await _refresh();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    }
  }

  Future<void> _receiveCod(Map<String, dynamic> row) async {
    final ctrl = TextEditingController(
      text: (row['amount'] as num?)?.toStringAsFixed(2) ?? '',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Cash from ${str(row['driverName'], 'courier')}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${row['count']} COD parcel(s), expected ${money(row['amount'])}',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Cash counted (RM)',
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
            child: const Text('Receive'),
          ),
        ],
      ),
    );
    final amount = double.tryParse(ctrl.text.trim());
    ctrl.dispose();
    if (ok != true) return;
    try {
      final res = asMap(
        await _api.post('/delivery-point/cod/receive', {
          'driverId': row['driverId'],
          if (amount != null) 'amountReceived': amount,
        }),
      );
      if (!mounted) return;
      final variance = res['variance'];
      final v = variance is num && variance != 0
          ? ' · variance ${money(variance)}'
          : '';
      showSnack(
        context,
        '${str(res['message'])}$v',
        error: variance is num && variance < 0,
      );
      await _refresh();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    }
  }

  // ── Tabs ──────────────────────────────────────────────────────────────

  Widget _inboundTab() {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (_appOrders.isNotEmpty) ...[
            Text(
              'App orders — confirm wt/dims (${_appOrders.length})',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            ..._appOrders.map(
              (o) => Card(
                child: ListTile(
                  title: Text(
                    str(o['iposbCnNo'], str(o['cnNo'])),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    [
                      str(o['consignee'], str(o['receiverName'])),
                      if (o['weightKg'] != null || o['cnWt'] != null)
                        'Wt ${o['weightKg'] ?? o['cnWt']} kg',
                    ].where((s) => s.isNotEmpty).join(' · '),
                  ),
                  trailing: FilledButton(
                    onPressed: () => _confirmAppOrder(o),
                    child: const Text('Confirm'),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          ActionTile(
            icon: Icons.qr_code_scanner_rounded,
            title: 'Scan parcel arrival',
            subtitle: 'PKU → ODP (origin) · inbound → SHB (dest)',
            onTap: _arriveLoose,
            filled: true,
          ),
          const SizedBox(height: 10),
          ActionTile(
            icon: Icons.category_outlined,
            title: 'Sorting / sealing',
            subtitle: 'ODP → SRT while bagging or sealing',
            onTap: _markSorting,
          ),
          const SizedBox(height: 10),
          ActionTile(
            icon: Icons.flight_takeoff_outlined,
            title: 'Departure to hub',
            subtitle: 'Cross-region / West MY / intl · ODP → DTH',
            onTap: _departToHub,
          ),
          const SizedBox(height: 10),
          ActionTile(
            icon: Icons.local_shipping_outlined,
            title: 'Transfer to another DEP',
            subtitle: 'Same-region only · ODP/SRT → GWD',
            onTap: _transferDepart,
          ),
          const SizedBox(height: 10),
          ActionTile(
            icon: Icons.inventory_2_outlined,
            title: 'New baby seal',
            subtitle: 'Bag cross-city parcels for another area',
            onTap: _newOutboundSeal,
            filled: true,
          ),
          const SizedBox(height: 12),
          SoftCard(
            padding: const EdgeInsets.all(12),
            child: Text(
              'After PKU: intake here (ODP) → sort/seal (SRT). '
              'Same region → transfer or baby seal. '
              'West MY / international → Departure to hub (DTH) then hub ARR.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 16),
          const SectionLabel('Outbound baby seals'),
          if (_outSeals.isEmpty)
            const EmptyState(
              icon: Icons.inventory_2_outlined,
              title: 'No outbound bags',
              message: 'Create a baby seal to bag parcels for another area.',
            ),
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
          if (_outQueue.isNotEmpty) ...[
            const SizedBox(height: 12),
            SectionLabel('Waiting to bag (${_outQueue.length})'),
            ..._outQueue.take(20).map(
              (p) => ListTile(
                dense: true,
                title: Text(str(p['cnNo'])),
                subtitle: Text(
                  [
                    'Area ${str(p['destinationAreaCode'], str(p['areaCode'], '—'))} · ${str(p['status'])}',
                    if (str(p['nextStep']).isNotEmpty) str(p['nextStep']),
                  ].join('\n'),
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          const SectionLabel('Inbound baby seals'),
          if (_seals.isEmpty)
            const EmptyState(
              icon: Icons.inventory_2_outlined,
              title: 'No seals on the way',
              message: 'Inbound baby seals for this station will show here.',
            ),
          ..._seals.map((s) {
            final prog = asMap(s['progress']);
            return Card(
              child: ListTile(
                onTap: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => StationSealScreen(
                        session: widget.session,
                        sealNo: str(s['sealNo']),
                      ),
                    ),
                  );
                  await _refresh();
                },
                title: Text(
                  str(s['sealNo']),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'Area ${str(s['destAreaCode'], '—')} · ${prog['arrived'] ?? 0}/${prog['expected'] ?? s['cnCount'] ?? 0} arrived',
                ),
                trailing: StatusChip(str(s['lifecycle'])),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _dispatchTab() {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _buckets
                  .map(
                    (b) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(b.label),
                        selected: _bucket == b.code,
                        onSelected: (_) async {
                          setState(() => _bucket = b.code);
                          try {
                            await _loadParcels();
                          } catch (e) {
                            if (mounted) {
                              showSnack(context, errorText(e), error: true);
                            }
                          }
                          if (mounted) setState(() {});
                        },
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (_bucket == 'to_dispatch')
                FilledButton.icon(
                  onPressed: _outScan,
                  icon: const Icon(Icons.delivery_dining),
                  label: const Text('Out-scan to courier'),
                ),
              if (_isManager && (_bucket == 'out' || _bucket == 'failed'))
                FilledButton.icon(
                  onPressed: _returnScan,
                  icon: const Icon(Icons.assignment_return),
                  label: const Text('Return scan'),
                ),
              if (_isManager && _bucket == 'self_collect')
                FilledButton.icon(
                  onPressed: _transferSelfCollect,
                  icon: const Icon(Icons.storefront),
                  label: const Text('Send to drop point'),
                ),
              if (!_isManager &&
                  const {'out', 'failed', 'self_collect'}.contains(_bucket))
                Text(
                  'Returns and drop point transfers are done by the Storekeeper.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              if (_bucket == 'incoming')
                FilledButton.icon(
                  onPressed: _arriveLoose,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scan arrival'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${_parcels.length} parcel(s)',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (_parcels.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('Nothing here.'),
            ),
          ..._parcels.map(
            (p) => Card(
              child: ListTile(
                onTap: () => _parcelActions(p),
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        str(p['cnNo']),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (p['isCod'] == true)
                      StatusChip(
                        'COD ${money(p['codAmount'])}',
                        color: Colors.orange.shade100,
                      ),
                  ],
                ),
                subtitle: Text(
                  [
                    '${str(p['status'])} · route ${str(p['routeCd'], '—')}',
                    str(p['consignee']),
                    if (str(p['assignedDriverName']).isNotEmpty)
                      'Courier: ${p['assignedDriverName']}',
                    if (str(p['nextStep']).isNotEmpty) str(p['nextStep']),
                  ].where((s) => s.isNotEmpty).join('\n'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _codTab() {
    final byDriver = asList(_cod['byDriver']).map(asMap).toList();
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (_cod['error'] != null) ErrorBanner(str(_cod['error'])),
          Text(
            'Cash with couriers: ${money(_cod['total'] ?? 0)}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (byDriver.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('No COD cash waiting.'),
            ),
          ...byDriver.map(
            (d) => Card(
              child: ListTile(
                title: Text(str(d['driverName'], 'Courier #${d['driverId']}')),
                subtitle: Text('${d['count']} parcel(s)'),
                trailing: FilledButton(
                  onPressed: d['driverId'] == null
                      ? null
                      : () => _receiveCod(d),
                  child: Text(money(d['amount'])),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryTab() {
    final today = asMap(_summary['today']);
    final couriers = asList(_summary['couriers']).map(asMap).toList();
    final cod = asMap(_summary['codPending']);
    final theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (_summary['error'] != null) ErrorBanner(str(_summary['error'])),
          Text(
            'Today ${str(_summary['date'])}',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.3,
            children: [
              CountTile(label: 'Received', value: '${today['received'] ?? 0}'),
              CountTile(
                label: 'Out for delivery',
                value: '${today['outForDelivery'] ?? 0}',
              ),
              CountTile(
                label: 'Delivered',
                value: '${today['delivered'] ?? 0}',
              ),
              CountTile(label: 'Failed', value: '${today['failed'] ?? 0}'),
              CountTile(
                label: 'To drop point',
                value: '${today['toDropPoint'] ?? 0}',
              ),
              CountTile(
                label: 'COD to cash in',
                value: cod.isEmpty ? '—' : money(cod['total'] ?? 0),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Couriers (${couriers.length})',
            style: theme.textTheme.titleMedium,
          ),
          if (couriers.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('No couriers linked to this delivery point.'),
            ),
          ...couriers.map(
            (c) => Card(
              child: ListTile(
                leading: Icon(
                  Icons.delivery_dining,
                  color: c['available'] == true ? Colors.green : Colors.grey,
                ),
                title: Text(str(c['name'], 'Courier #${c['driverId']}')),
                subtitle: Text(
                  '${c['onHand'] ?? 0} out · ${c['assignedWaiting'] ?? 0} waiting'
                  '${c['available'] == true ? '' : ' · off duty'}',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dp = asMap(_me['deliveryPoint']);
    final counts = asMap(_me['counts']);
    final manager = _isManager;
    final tabs = <({String label, Widget Function() view})>[
      if (manager) (label: 'Summary', view: _summaryTab),
      (label: 'Inbound', view: _inboundTab),
      (label: 'Dispatch', view: _dispatchTab),
      if (manager) (label: 'COD', view: _codTab),
    ];
    return DefaultTabController(
      key: ValueKey(manager),
      length: tabs.length,
      child: _scaffold(dp, counts, tabs),
    );
  }

  Widget _scaffold(
    Map<String, dynamic> dp,
    Map<String, dynamic> counts,
    List<({String label, Widget Function() view})> tabs,
  ) {
    final code = str(dp['code']);
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(code.isEmpty ? 'Delivery Point' : code),
            Text(
              _isManager ? 'Storekeeper' : 'Station ops',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Assign desk',
            onPressed: () => context.push(RoutePaths.dispatcherHome),
            icon: const Icon(Icons.assignment_ind_outlined),
          ),
          NodeFlowAction(session: widget.session, node: FlowNode.station),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => logout(context, widget.session),
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
        bottom: TabBar(tabs: [for (final t in tabs) Tab(text: t.label)]),
      ),
      body: AppPageBackground(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: ErrorBanner(_error!),
                    ),
                  if (_me.isNotEmpty)
                    SizedBox(
                      height: 36 + MediaQuery.textScalerOf(context).scale(52),
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                        scrollDirection: Axis.horizontal,
                        children: [
                          _count('Seals coming', counts['sealsIncoming']),
                          _count('To dispatch', counts['toDispatch']),
                          _count('Out', counts['outForDelivery']),
                          _count('Failed', counts['failedToReceive']),
                          if (_isManager)
                            _count(
                              'COD cash',
                              counts['codCashPending'] == null
                                  ? '—'
                                  : money(counts['codCashPending']),
                            ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: TabBarView(
                      children: [for (final t in tabs) t.view()],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _count(String label, dynamic v) => SizedBox(
    width: 120,
    child: CountTile(label: label, value: '${v ?? 0}'),
  );
}
