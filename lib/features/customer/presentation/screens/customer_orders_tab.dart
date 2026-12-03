import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/customer_order.dart';
import '../providers/customer_shop_providers.dart';
import '../widgets/order_card.dart';

class CustomerOrdersTab extends ConsumerStatefulWidget {
  const CustomerOrdersTab({super.key});

  @override
  ConsumerState<CustomerOrdersTab> createState() => _CustomerOrdersTabState();
}

class _CustomerOrdersTabState extends ConsumerState<CustomerOrdersTab>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: OrderTab.values.length,
    vsync: this,
    initialIndex: ref.read(orderTabFilterProvider).index,
  );

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<OrderTab>(orderTabFilterProvider, (_, next) {
      if (_tabs.index != next.index) _tabs.animateTo(next.index);
    });
    final ordersAsync = ref.watch(customerOrdersProvider);
    final orders = ordersAsync.valueOrNull ?? const <CustomerOrder>[];

    int count(OrderTab t) => t == OrderTab.all
        ? orders.length
        : orders.where((o) => o.tab == t).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('My orders'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(customerOrdersProvider),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          onTap: (i) => ref.read(orderTabFilterProvider.notifier).state =
              OrderTab.values[i],
          tabs: [
            for (final t in OrderTab.values)
              Tab(
                text: t == OrderTab.all || count(t) == 0
                    ? t.label
                    : '${t.label} (${count(t)})',
              ),
          ],
        ),
      ),
      body: ordersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _Message(
          icon: Icons.cloud_off_outlined,
          text: 'Could not load orders.\n$e',
          onRetry: () => ref.invalidate(customerOrdersProvider),
        ),
        data: (_) => TabBarView(
          controller: _tabs,
          children: [
            for (final t in OrderTab.values)
              _OrderList(
                orders: t == OrderTab.all
                    ? orders
                    : orders.where((o) => o.tab == t).toList(),
                emptyText: switch (t) {
                  OrderTab.toPay =>
                    'Nothing to pay. Prepaid bookings wait here until paid.',
                  OrderTab.toShip =>
                    'No parcels waiting for courier pickup.',
                  OrderTab.shipping => 'No parcels on the way right now.',
                  OrderTab.delivered => 'Delivered parcels will show here.',
                  OrderTab.closed => 'No cancelled or returned parcels.',
                  OrderTab.all =>
                    'No orders yet — book your first parcel from Ship.',
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _OrderList extends ConsumerWidget {
  const _OrderList({required this.orders, required this.emptyText});

  final List<CustomerOrder> orders;
  final String emptyText;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return RefreshIndicator(
      onRefresh: () => ref.refresh(customerOrdersProvider.future),
      child: orders.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                const SizedBox(height: 80),
                _Message(icon: Icons.receipt_long_outlined, text: emptyText),
              ],
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
              itemCount: orders.length,
              itemBuilder: (_, i) => OrderCard(order: orders[i]),
            ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.onRetry});

  final IconData icon;
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 56, color: scheme.outline),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center),
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ],
      ),
    );
  }
}
