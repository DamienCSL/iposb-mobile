import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/config/env.dart';
import '../../../../core/constants/demo_zones.dart';
import '../../../../core/constants/route_paths.dart';
import '../../domain/entities/customer_order.dart';
import '../../domain/entities/shipping_service.dart';
import '../providers/customer_shop_providers.dart';

final _rm = NumberFormat.currency(symbol: 'RM ', decimalDigits: 2);

void openBooking(BuildContext context, [ShippingService? service]) {
  context.push(
    service == null
        ? RoutePaths.customerCreateShipment
        : Uri(
            path: RoutePaths.customerCreateShipment,
            queryParameters: {'service': service.id},
          ).toString(),
  );
}

class CustomerShipTab extends ConsumerStatefulWidget {
  const CustomerShipTab({super.key});

  @override
  ConsumerState<CustomerShipTab> createState() => _CustomerShipTabState();
}

class _CustomerShipTabState extends ConsumerState<CustomerShipTab> {
  bool _busy = false;

  Future<void> _checkout() async {
    final cart = ref.read(cartProvider);
    if (cart.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Book ${cart.length} parcel(s)?'),
        content: Text(
          'Each parcel gets its own consignment number. '
          'Prepaid parcels then wait under Orders › To pay.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Not yet'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Book all'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _busy = true);
    final result = await ref.read(cartProvider.notifier).checkout();
    if (!mounted) return;
    setState(() => _busy = false);

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => _CheckoutResultSheet(result: result),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final total = ref.read(cartProvider.notifier).total;
    final theme = Theme.of(context);
    final apiMode = Env.useDriverApi && !Env.isSupabaseConfigured;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ship'),
        actions: [
          if (cart.isNotEmpty)
            TextButton(
              onPressed: _busy
                  ? null
                  : () => ref.read(cartProvider.notifier).clear(),
              child: const Text('Clear'),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
        children: [
          Text(
            'Choose a service',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 112,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: ShippingService.catalogue.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final s = ShippingService.catalogue[i];
                return SizedBox(
                  width: 128,
                  child: Card(
                    margin: EdgeInsets.zero,
                    color: s.color.withValues(alpha: .08),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => openBooking(context, s),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(s.icon, color: s.color),
                            const Spacer(),
                            Text(
                              s.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              s.tagline,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: Text(
                  apiMode ? 'Cart (${cart.length})' : 'Cart',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _busy ? null : () => openBooking(context),
                icon: const Icon(Icons.add),
                label: const Text('Add parcel'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (cart.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Icon(
                      Icons.shopping_cart_outlined,
                      size: 48,
                      color: theme.colorScheme.outline,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      apiMode
                          ? 'Your cart is empty. Fill in a parcel and tap "Add to cart" to book several at once.'
                          : 'Pick a service above to book a parcel.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          else
            for (final item in cart) _CartTile(item: item, enabled: !_busy),
        ],
      ),
      bottomNavigationBar: cart.isEmpty
          ? null
          : SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  border: Border(
                    top: BorderSide(color: theme.colorScheme.outlineVariant),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Estimated total',
                            style: theme.textTheme.bodySmall,
                          ),
                          Text(
                            _rm.format(total),
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: _busy ? null : _checkout,
                      icon: _busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.shopping_cart_checkout),
                      label: Text('Checkout (${cart.length})'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _CartTile extends ConsumerWidget {
  const _CartTile({required this.item, required this.enabled});

  final CartItem item;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = item.request;
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.serviceTitle,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${DemoZones.labelOf(r.originZone)} → ${DemoZones.labelOf(r.destinationZone)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    [
                      if ((r.recipientName ?? '').isNotEmpty)
                        'To ${r.recipientName}',
                      '${r.packageCount} pc · ${r.weightKg} kg',
                      r.payMode == 'COD' ? 'COD' : 'Prepaid',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Text(
              item.quoteTotal == null
                  ? 'Quote at booking'
                  : _rm.format(item.quoteTotal),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            IconButton(
              tooltip: 'Remove',
              onPressed: enabled
                  ? () => ref.read(cartProvider.notifier).remove(item.id)
                  : null,
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
      ),
    );
  }
}

class _CheckoutResultSheet extends ConsumerWidget {
  const _CheckoutResultSheet({required this.result});

  final CheckoutResult result;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final prepaid = result.booked.where((s) => !s.isCod).length;

    void goOrders(OrderTab tab) {
      ref.read(orderTabFilterProvider.notifier).state = tab;
      ref.read(customerTabProvider.notifier).state = 1;
      Navigator.pop(context);
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              result.allOk
                  ? 'Booked ${result.booked.length} parcel(s)'
                  : 'Some parcels were not booked',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            for (final s in result.booked)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.check_circle, color: Colors.green),
                title: Text(s.trackingNumber),
                subtitle: Text('${s.originCity} → ${s.destinationCity}'),
              ),
            for (final err in result.failed.values)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.error_outline,
                  color: theme.colorScheme.error,
                ),
                title: Text(err, maxLines: 3, overflow: TextOverflow.ellipsis),
                subtitle: const Text(
                  'Still in your cart — try checkout again.',
                ),
              ),
            const SizedBox(height: 12),
            if (prepaid > 0)
              FilledButton(
                onPressed: () => goOrders(OrderTab.toPay),
                child: Text('Pay for $prepaid prepaid parcel(s)'),
              )
            else if (result.booked.isNotEmpty)
              FilledButton(
                onPressed: () => goOrders(OrderTab.toShip),
                child: const Text('View orders'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  }
}
