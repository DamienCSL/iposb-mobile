import 'package:flutter/material.dart';

import '../../../node_ops/api_client.dart';
import '../../../node_ops/node_session.dart';
import '../../../node_ops/widgets/common.dart';

/// Walk-in counter booking: origin is locked to this drop point, destination auto-routed from the address.
class DropPointBookingScreen extends StatefulWidget {
  const DropPointBookingScreen({super.key, required this.session});

  final NodeSession session;

  @override
  State<DropPointBookingScreen> createState() => _DropPointBookingScreenState();
}

class _DropPointBookingScreenState extends State<DropPointBookingScreen> {
  late final ApiClient _api = ApiClient(widget.session);

  final _senderName = TextEditingController();
  final _senderPhone = TextEditingController();
  final _receiverName = TextEditingController();
  final _receiverPhone = TextEditingController();
  final _address = TextEditingController();
  final _postcode = TextEditingController();
  final _city = TextEditingController();
  final _weight = TextEditingController(text: '1');
  final _pcs = TextEditingController(text: '1');

  String _destService = 'DOORSTEP';
  String _payMode = 'PPD';
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _route;

  @override
  void dispose() {
    for (final c in [
      _senderName,
      _senderPhone,
      _receiverName,
      _receiverPhone,
      _address,
      _postcode,
      _city,
      _weight,
      _pcs,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> get _addressBody => {
    'address': _address.text.trim(),
    if (_postcode.text.trim().isNotEmpty) 'postcode': _postcode.text.trim(),
    if (_city.text.trim().isNotEmpty) 'city': _city.text.trim(),
    'destinationService': _destService,
  };

  Future<void> _preview() async {
    if (_address.text.trim().isEmpty) {
      setState(() => _error = 'Enter the destination address first');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = asMap(
        await _api.post('/drop-point/bookings/preview-route', _addressBody),
      );
      if (mounted) setState(() => _route = asMap(res['route']));
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (_address.text.trim().isEmpty || _receiverName.text.trim().isEmpty) {
      setState(
        () => _error = 'Receiver name and destination address are required',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = asMap(
        await _api.post('/drop-point/bookings', {
          ..._addressBody,
          'senderName': _senderName.text.trim(),
          'senderPhone': _senderPhone.text.trim(),
          'receiverName': _receiverName.text.trim(),
          'receiverPhone': _receiverPhone.text.trim(),
          'weight': double.tryParse(_weight.text.trim()) ?? 1,
          'cnPcs': int.tryParse(_pcs.text.trim()) ?? 1,
          'payMode': _payMode,
        }),
      );
      if (!mounted) return;
      final route = asMap(res['route']);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text(str(res['cnNo'], 'Booked')),
          content: Text(
            [
              str(res['message']),
              'Route: ${str(route['routePlanStatus'], '—')} · area ${str(route['destinationAreaCode'], '—')}',
              if (asMap(res['quote'])['total'] != null)
                'Charge: ${money(asMap(res['quote'])['total'])}',
              'Next: pack it into a baby seal on the Outbound tab.',
            ].where((s) => s.isNotEmpty).join('\n\n'),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(
    TextEditingController c,
    String label, {
    TextInputType? type,
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: c,
      keyboardType: type,
      maxLines: lines,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final route = _route;
    return Scaffold(
      appBar: AppBar(title: const Text('Counter booking')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_error != null) ErrorBanner(_error!),
          Text('Sender', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          _field(_senderName, 'Sender name'),
          _field(_senderPhone, 'Sender phone', type: TextInputType.phone),
          Text('Receiver', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          _field(_receiverName, 'Receiver name *'),
          _field(_receiverPhone, 'Receiver phone', type: TextInputType.phone),
          _field(_address, 'Destination address *', lines: 3),
          Row(
            children: [
              Expanded(
                child: _field(
                  _postcode,
                  'Postcode',
                  type: TextInputType.number,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: _field(_city, 'City')),
            ],
          ),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'DOORSTEP',
                label: Text('Doorstep'),
                icon: Icon(Icons.home_outlined),
              ),
              ButtonSegment(
                value: 'SELF_COLLECT',
                label: Text('Self-collect'),
                icon: Icon(Icons.storefront),
              ),
            ],
            selected: {_destService},
            onSelectionChanged: (s) => setState(() {
              _destService = s.first;
              _route = null;
            }),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : _preview,
            icon: const Icon(Icons.alt_route),
            label: const Text('Check route'),
          ),
          if (route != null)
            Card(
              child: ListTile(
                title: Text(
                  'Area ${str(route['destinationAreaCode'], '—')} · hub ${str(route['cnDstn'] ?? route['destHubCode'], '—')}',
                ),
                subtitle: Text(
                  '${str(route['routePlanStatus'])} · matched by ${str(route['matchedBy'], '—')}',
                ),
                trailing: StatusChip(
                  str(route['routePlanStatus'], '?'),
                  color: str(route['routePlanStatus']) == 'RESOLVED'
                      ? Colors.green.shade100
                      : Colors.orange.shade100,
                ),
              ),
            ),
          const SizedBox(height: 12),
          Text('Parcel', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _field(
                  _weight,
                  'Weight (kg)',
                  type: const TextInputType.numberWithOptions(decimal: true),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _field(_pcs, 'Pieces', type: TextInputType.number),
              ),
            ],
          ),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'PPD', label: Text('Paid at counter')),
              ButtonSegment(value: 'COD', label: Text('Receiver pays (COD)')),
            ],
            selected: {_payMode},
            onSelectionChanged: (s) => setState(() => _payMode = s.first),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(_busy ? 'Working…' : 'Create booking'),
          ),
        ],
      ),
    );
  }
}
