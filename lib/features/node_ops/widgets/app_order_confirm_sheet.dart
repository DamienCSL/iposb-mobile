import 'package:flutter/material.dart';

import '../api_client.dart';
import 'common.dart';

/// Edit weight/dims → preview re-quote (pay missing) → confirm customer-app CN.
Future<bool> confirmAppOrderSheet({
  required BuildContext context,
  required ApiClient api,
  required String basePath,
  required Map<String, dynamic> order,
}) async {
  final cn = str(order['iposbCnNo'], str(order['cnNo']));
  if (cn.isEmpty) {
    showSnack(context, 'Missing consignment number', error: true);
    return false;
  }

  final weight = TextEditingController(
    text: _numText(order['weightKg'] ?? order['cnWt'] ?? order['weight']),
  );
  final length = TextEditingController(
    text: _numText(order['lengthCm'] ?? order['length']),
  );
  final width = TextEditingController(
    text: _numText(order['widthCm'] ?? order['width']),
  );
  final height = TextEditingController(
    text: _numText(order['heightCm'] ?? order['height']),
  );
  final pieces = TextEditingController(
    text: _numText(order['pieces'] ?? order['pcs'] ?? order['cnPcs'], fallback: '1'),
  );

  Map<String, dynamic>? preview;
  String? error;
  var busy = false;

  Map<String, dynamic> body() => {
        if (weight.text.trim().isNotEmpty)
          'weightKg': double.tryParse(weight.text.trim()),
        if (length.text.trim().isNotEmpty)
          'lengthCm': double.tryParse(length.text.trim()),
        if (width.text.trim().isNotEmpty)
          'widthCm': double.tryParse(width.text.trim()),
        if (height.text.trim().isNotEmpty)
          'heightCm': double.tryParse(height.text.trim()),
        if (pieces.text.trim().isNotEmpty)
          'pieces': int.tryParse(pieces.text.trim()),
      };

  final confirmed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setLocal) {
          Future<void> runPreview() async {
            setLocal(() {
              busy = true;
              error = null;
            });
            try {
              final res = asMap(
                await api.post(
                  '$basePath/${Uri.encodeComponent(cn)}/preview-confirm',
                  body(),
                ),
              );
              setLocal(() => preview = res);
            } catch (e) {
              setLocal(() => error = errorText(e));
            } finally {
              setLocal(() => busy = false);
            }
          }

          Future<void> runConfirm() async {
            setLocal(() {
              busy = true;
              error = null;
            });
            try {
              final res = asMap(
                await api.post(
                  '$basePath/${Uri.encodeComponent(cn)}/confirm',
                  body(),
                ),
              );
              if (ctx.mounted) {
                Navigator.pop(ctx, true);
                final pay = res['payMissingRm'];
                final msg = str(
                  res['message'],
                  pay is num && pay > 0.009
                      ? 'Confirmed $cn — pay missing ${money(pay)}'
                      : 'Confirmed $cn',
                );
                showSnack(context, msg);
              }
            } catch (e) {
              setLocal(() {
                error = errorText(e);
                busy = false;
              });
            }
          }

          final bottom = MediaQuery.viewInsetsOf(ctx).bottom;
          final payMissing = preview?['payMissingRm'];
          final newTotal = preview?['newTotalRm'];
          final prevTotal = preview?['previousTotalRm'];

          return Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottom),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Confirm $cn',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'After pickup: edit weight / dimensions, preview the fee, then confirm.',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: weight,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Weight (kg)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: pieces,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Pieces',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: length,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'L (cm)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: width,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'W (cm)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: height,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'H (cm)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 8),
                    Text(error!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                  ],
                  if (preview != null) ...[
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Previous ${money(prevTotal)} → New ${money(newTotal)}'),
                            if (payMissing is num && payMissing > 0.009)
                              Text(
                                'Pay missing ${money(payMissing)} before network entry',
                                style: TextStyle(
                                  color: Theme.of(ctx).colorScheme.error,
                                  fontWeight: FontWeight.w600,
                                ),
                              )
                            else
                              Text(str(preview!['note'], 'Ready to confirm')),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: busy ? null : runPreview,
                          child: Text(busy && preview == null ? '…' : 'Preview fee'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          onPressed: busy ? null : runConfirm,
                          child: Text(busy ? '…' : 'Confirm'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );

  weight.dispose();
  length.dispose();
  width.dispose();
  height.dispose();
  pieces.dispose();
  return confirmed == true;
}

String _numText(dynamic v, {String fallback = ''}) {
  if (v == null) return fallback;
  if (v is num) {
    if (v == 0 && fallback.isNotEmpty) return fallback;
    return v % 1 == 0 ? v.toInt().toString() : v.toString();
  }
  final s = v.toString().trim();
  return s.isEmpty ? fallback : s;
}
