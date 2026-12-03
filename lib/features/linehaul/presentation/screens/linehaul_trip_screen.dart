import 'package:flutter/material.dart';

import '../../../node_ops/api_client.dart';
import '../../../node_ops/node_session.dart';
import '../../../node_ops/trip_tracker.dart';
import '../../../node_ops/widgets/common.dart';
import '../../../node_ops/widgets/gps_status.dart';
import '../../../node_ops/widgets/photo_picker.dart';
import '../../../node_ops/widgets/scanner_page.dart';
import '../../../node_ops/widgets/trip_summary.dart';

class LinehaulTripScreen extends StatefulWidget {
  const LinehaulTripScreen({
    super.key,
    required this.session,
    required this.mfgNo,
    required this.tracker,
  });

  final NodeSession session;
  final String mfgNo;
  final TripTracker tracker;

  @override
  State<LinehaulTripScreen> createState() => _LinehaulTripScreenState();
}

class _LinehaulTripScreenState extends State<LinehaulTripScreen> {
  late final ApiClient _api = ApiClient(widget.session);
  bool _loading = true;
  bool _busy = false;
  String? _error;
  Map<String, dynamic> _trip = const {};
  List<Map<String, dynamic>> _members = const [];

  String get _path =>
      '/linehaul/manifests/${Uri.encodeComponent(widget.mfgNo)}';
  String get _status => str(_trip['status'], 'LOADING');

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
      _trip = asMap(body['trip']);
      _members = asList(body['members']).map(asMap).toList();
      if (_status == 'IN_TRANSIT') widget.tracker.setActive(true);
    } catch (e) {
      _error = errorText(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Set<String> get _memberKeys =>
      _members.map((m) => str(m['memberKey']).toUpperCase()).toSet();

  // ── Pickup ────────────────────────────────────────────────────────────

  Future<void> _pickupWithScan() async {
    final scanned = <String>{};
    final keys = _memberKeys;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ScannerPage(
          title: 'Load check ${widget.mfgNo}',
          hint: 'Scan every seal / loose CN on the truck',
          onCode: (code) async {
            if (!keys.contains(code)) {
              return ScanFeedback('$code is not on this manifest', ok: false);
            }
            final isNew = scanned.add(code);
            return ScanFeedback(
              '${isNew ? 'Loaded' : 'Already scanned'} $code (${scanned.length}/${keys.length})',
            );
          },
        ),
      ),
    );
    if (!mounted || scanned.isEmpty) return;
    await _submitPickup(scanned.toList());
  }

  Future<void> _submitPickup(
    List<String>? scanned, {
    bool confirmShortage = false,
    String? vehicleNo,
  }) async {
    final vehicle = vehicleNo ?? await _askVehicle();
    if (vehicle == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final fix = await widget.tracker.currentFix();
      final body = asMap(
        await _api.post('$_path/pickup', {
          if (scanned != null) 'scanned': scanned,
          if (confirmShortage) 'confirmShortage': true,
          if (vehicle.isNotEmpty) 'vehicleNo': vehicle,
          ...?fix,
        }),
      );
      if (!mounted) return;
      showSnack(context, str(body['message'], 'Picked up'));
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      final missing = asList(
        asMap(e.body)['missing'],
      ).map((v) => '$v').toList();
      if (e.status == 409 && missing.isNotEmpty) {
        final ok = await confirmDialog(
          context,
          '${missing.length} item(s) not loaded',
          '${missing.join(', ')}\n\nFind them, or confirm the shortage to leave without them. The hub will see a SHORTAGE note.',
          ok: 'Confirm shortage',
        );
        if (ok && mounted) {
          setState(() => _busy = false);
          await _submitPickup(
            scanned,
            confirmShortage: true,
            vehicleNo: vehicle,
          );
          return;
        }
      } else {
        showSnack(context, e.message, error: true);
      }
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askVehicle() async {
    final ctrl = TextEditingController(text: str(_trip['vehicleNo']));
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm pickup'),
        content: TextField(
          controller: ctrl,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Vehicle no.',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim().toUpperCase()),
            child: const Text('Pick up'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    return res;
  }

  // ── Issues / handover ─────────────────────────────────────────────────

  Future<void> _reportIssue() async {
    String type = 'DELAY';
    final note = TextEditingController();
    final eta = TextEditingController();
    final photo = PhotoPickerController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Report issue'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: type,
                  decoration: const InputDecoration(
                    labelText: 'Type',
                    border: OutlineInputBorder(),
                  ),
                  items: issueTypes
                      .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                      .toList(),
                  onChanged: (v) => setLocal(() => type = v ?? type),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: note,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'What happened?',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: eta,
                  decoration: const InputDecoration(
                    labelText: 'New ETA (optional)',
                    hintText: 'YYYY-MM-DD HH:MM',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                PhotoPickerField(controller: photo),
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
              child: const Text('Send'),
            ),
          ],
        ),
      ),
    );
    final payload = {
      'type': type,
      if (note.text.trim().isNotEmpty) 'note': note.text.trim(),
      if (eta.text.trim().isNotEmpty) 'etaAt': eta.text.trim(),
      if (photo.dataUrl != null) 'photoBase64': photo.dataUrl,
    };
    note.dispose();
    eta.dispose();
    if (ok == true) await _post('$_path/issues', payload);
  }

  Future<void> _handover() async {
    final receiver = TextEditingController();
    final photo = PhotoPickerController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hand over ${widget.mfgNo}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: receiver,
                decoration: const InputDecoration(
                  labelText: 'Received by (hub staff name)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              PhotoPickerField(
                controller: photo,
                label: 'Photo of truck / seal (optional)',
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
            child: const Text('Hand over'),
          ),
        ],
      ),
    );
    final name = receiver.text.trim();
    receiver.dispose();
    if (ok == true) {
      await _post('$_path/handover', {
        if (name.isNotEmpty) 'receivedBy': name,
        if (photo.dataUrl != null) 'photoBase64': photo.dataUrl,
      });
    }
  }

  Future<void> _post(String path, Map<String, dynamic> payload) async {
    setState(() => _busy = true);
    try {
      final fix = await widget.tracker.currentFix();
      final body = asMap(await _api.post(path, {...payload, ...?fix}));
      if (!mounted) return;
      final warning = str(body['warning']);
      showSnack(
        context,
        warning.isNotEmpty ? warning : str(body['message'], 'Done'),
      );
      await _load();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── UI ────────────────────────────────────────────────────────────────

  List<Widget> _actions() {
    switch (_status) {
      case 'LOADING':
        return [
          const Text(
            'The hub is still loading this manifest. Pickup opens once they close it.',
          ),
        ];
      case 'READY_FOR_PICKUP':
        return [
          FilledButton.icon(
            onPressed: _busy ? null : _pickupWithScan,
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Scan load & pick up'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _busy ? null : () => _submitPickup(null),
            child: const Text('Pick up without scanning'),
          ),
        ];
      case 'IN_TRANSIT':
        return [
          FilledButton.icon(
            onPressed: _busy ? null : _handover,
            icon: const Icon(Icons.handshake),
            label: const Text('Hand over at destination'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy ? null : _reportIssue,
            icon: const Icon(Icons.report_problem_outlined),
            label: const Text('Report delay / issue'),
          ),
        ];
      default:
        return [const Text('Trip finished.')];
    }
  }

  Widget _memberTile(Map<String, dynamic> m) {
    final seal = asMap(m['seal']);
    final cn = asMap(m['cn']);
    final isSeal = str(m['memberType']) == 'seal';
    return ListTile(
      dense: true,
      leading: Icon(
        isSeal ? Icons.inventory_2_outlined : Icons.local_post_office_outlined,
      ),
      title: Text(str(m['memberKey'])),
      subtitle: Text(
        isSeal
            ? '${str(seal['tier'])} seal · ${m['leafCnCount'] ?? seal['cnCount'] ?? 0} CN'
            : [
                str(cn['dest']),
                cn['pcs'] != null ? '${cn['pcs']} pcs' : '',
              ].where((s) => s.isNotEmpty).join(' · '),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final counts = asMap(_trip['counts']);
    return Scaffold(
      appBar: AppBar(title: Text(widget.mfgNo)),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_error != null) ErrorBanner(_error!),
            if (_loading && _trip.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_trip.isNotEmpty) ...[
              if (_status == 'IN_TRANSIT') GpsStatus(tracker: widget.tracker),
              TripSummaryCard(trip: _trip),
              const SizedBox(height: 12),
              ..._actions(),
              const SizedBox(height: 16),
              Text(
                'On this manifest: ${counts['seals'] ?? 0} seal(s), ${counts['looseCns'] ?? 0} loose CN '
                '(${counts['leafCns'] ?? 0} parcels)',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              ..._members.map(_memberTile),
            ],
          ],
        ),
      ),
    );
  }
}
