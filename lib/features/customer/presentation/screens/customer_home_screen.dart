import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/config/env.dart';
import '../../../../core/constants/route_paths.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../loyalty/presentation/providers/loyalty_providers.dart';
import '../../../loyalty/presentation/screens/loyalty_screen.dart';
import '../../../notification/presentation/widgets/notification_bell_button.dart';
import '../../../profile/presentation/screens/profile_screen.dart';
import '../../../wallet/presentation/providers/wallet_providers.dart';
import '../../domain/entities/customer_order.dart';
import '../../domain/entities/shipping_service.dart';
import '../providers/customer_shop_providers.dart';
import '../widgets/order_card.dart';
import 'customer_orders_tab.dart';
import 'customer_ship_tab.dart';

/// Customer app shell: Home · Orders · Ship · Rewards · Me.
class CustomerHomeScreen extends ConsumerWidget {
  const CustomerHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final index = ref.watch(customerTabProvider);
    final cartCount = ref.watch(cartProvider).length;
    final toPay =
        ref
            .watch(customerOrdersProvider)
            .valueOrNull
            ?.where((o) => o.tab == OrderTab.toPay)
            .length ??
        0;

    return Scaffold(
      body: IndexedStack(
        index: index,
        children: const [
          _HomeTab(),
          CustomerOrdersTab(),
          CustomerShipTab(),
          LoyaltyScreen(),
          ProfileScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) =>
            ref.read(customerTabProvider.notifier).state = i,
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: toPay > 0,
              label: Text('$toPay'),
              child: const Icon(Icons.receipt_long_outlined),
            ),
            selectedIcon: const Icon(Icons.receipt_long),
            label: 'Orders',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: cartCount > 0,
              label: Text('$cartCount'),
              child: const Icon(Icons.add_box_outlined),
            ),
            selectedIcon: const Icon(Icons.add_box),
            label: 'Ship',
          ),
          const NavigationDestination(
            icon: Icon(Icons.card_giftcard_outlined),
            selectedIcon: Icon(Icons.card_giftcard),
            label: 'Rewards',
          ),
          const NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Me',
          ),
        ],
      ),
    );
  }
}

class _HomeTab extends ConsumerWidget {
  const _HomeTab();

  void _goOrders(WidgetRef ref, OrderTab tab) {
    ref.read(orderTabFilterProvider.notifier).state = tab;
    ref.read(customerTabProvider.notifier).state = 1;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = ref.watch(currentUserProfileProvider).valueOrNull?.fullName;
    final ordersAsync = ref.watch(customerOrdersProvider);
    final orders = ordersAsync.valueOrNull ?? const <CustomerOrder>[];
    int count(OrderTab t) => orders.where((o) => o.tab == t).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('IPOSB'),
        actions: [
          const NotificationBellButton(),
          IconButton(
            tooltip: 'Cart',
            onPressed: () => ref.read(customerTabProvider.notifier).state = 2,
            icon: Badge(
              isLabelVisible: ref.watch(cartProvider).isNotEmpty,
              label: Text('${ref.watch(cartProvider).length}'),
              child: const Icon(Icons.shopping_cart_outlined),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await ref.read(loyaltyAccountProvider.notifier).refreshFromApi();
          ref.invalidate(customerOrdersProvider);
          await ref.read(customerOrdersProvider.future);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            Text(
              'Hi, ${name?.split(' ').first ?? 'there'} — where to today?',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            const _TrackBar(),
            const SizedBox(height: 14),
            _PromoCarousel(
              onRewards: () => ref.read(customerTabProvider.notifier).state = 3,
            ),
            const SizedBox(height: 18),
            _SectionTitle('Services'),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: .95,
              children: [
                for (final s in ShippingService.catalogue)
                  _ServiceTile(service: s),
                _ServiceTile.custom(
                  icon: Icons.menu_book_outlined,
                  title: 'Address book',
                  color: scheme.secondary,
                  onTap: () => context.push(RoutePaths.customerAddressBook),
                ),
                if (Env.useDriverApi && !Env.isSupabaseConfigured)
                  _ServiceTile.custom(
                    icon: Icons.storefront_outlined,
                    title: 'Drop points',
                    color: scheme.tertiary,
                    onTap: () => context.push(RoutePaths.customerDropPoints),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            _SectionTitle(
              'My orders',
              action: 'View all',
              onAction: () => _goOrders(ref, OrderTab.all),
            ),
            const SizedBox(height: 8),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    for (final t in const [
                      (OrderTab.toPay, Icons.account_balance_wallet_outlined),
                      (OrderTab.toShip, Icons.inventory_2_outlined),
                      (OrderTab.shipping, Icons.local_shipping_outlined),
                      (OrderTab.delivered, Icons.verified_outlined),
                    ])
                      Expanded(
                        child: InkWell(
                          onTap: () => _goOrders(ref, t.$1),
                          child: Column(
                            children: [
                              Badge(
                                isLabelVisible: count(t.$1) > 0,
                                label: Text('${count(t.$1)}'),
                                child: Icon(
                                  t.$2,
                                  color: orderTabColor(t.$1, scheme),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                t.$1.label,
                                style: theme.textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            const _WalletLoyaltyStrip(),
            const SizedBox(height: 18),
            _SectionTitle('Recent'),
            const SizedBox(height: 8),
            ordersAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Text(
                'Could not load orders. Pull down to retry.',
                style: TextStyle(color: scheme.error),
              ),
              data: (list) => list.isEmpty
                  ? Card(
                      margin: EdgeInsets.zero,
                      child: ListTile(
                        leading: const Icon(Icons.add_box_outlined),
                        title: const Text('No orders yet'),
                        subtitle: const Text(
                          'Pick a service above to send your first parcel.',
                        ),
                        onTap: () => openBooking(context),
                      ),
                    )
                  : Column(
                      children: [
                        for (final o in list.take(3))
                          OrderCard(order: o, compact: true),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrackBar extends StatefulWidget {
  const _TrackBar();

  @override
  State<_TrackBar> createState() => _TrackBarState();
}

class _TrackBarState extends State<_TrackBar> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _track() {
    final cn = _ctrl.text.trim();
    context.push(
      cn.isEmpty
          ? RoutePaths.trackOrder
          : Uri(
              path: RoutePaths.trackOrder,
              queryParameters: {'cn': cn},
            ).toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _ctrl,
      textInputAction: TextInputAction.search,
      textCapitalization: TextCapitalization.characters,
      onSubmitted: (_) => _track(),
      decoration: InputDecoration(
        hintText: 'Track a consignment number',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: IconButton(
          tooltip: 'Track',
          icon: const Icon(Icons.arrow_forward),
          onPressed: _track,
        ),
        filled: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 0),
      ),
    );
  }
}

class _PromoCarousel extends StatefulWidget {
  const _PromoCarousel({required this.onRewards});

  final VoidCallback onRewards;

  @override
  State<_PromoCarousel> createState() => _PromoCarouselState();
}

class _PromoCarouselState extends State<_PromoCarousel> {
  final _page = PageController(viewportFraction: .92);
  int _index = 0;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final promos = [
      (
        'Express across Sabah',
        'Priority handling and a faster delivery promise.',
        Icons.bolt,
        const [Color(0xFFE65100), Color(0xFFFFA000)],
        () => openBooking(context, ShippingService.byId('express')),
      ),
      (
        'Earn iCoins on every RM',
        'Reach Silver, Gold or Platinum for member discounts.',
        Icons.workspace_premium,
        const [Color(0xFF6A1B9A), Color(0xFFAB47BC)],
        widget.onRewards,
      ),
      (
        'Ship bulky by sea',
        'Best value for heavy parcels and cargo.',
        Icons.directions_boat,
        const [Color(0xFF00838F), Color(0xFF26C6DA)],
        () => openBooking(context, ShippingService.byId('sea')),
      ),
    ];

    return Column(
      children: [
        SizedBox(
          height: 128,
          child: PageView.builder(
            controller: _page,
            padEnds: false,
            itemCount: promos.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) {
              final p = promos[i];
              return Padding(
                padding: const EdgeInsets.only(right: 10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: p.$5,
                  child: Ink(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      gradient: LinearGradient(colors: p.$4),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                p.$1,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                p.$2,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white70),
                              ),
                            ],
                          ),
                        ),
                        Icon(p.$3, size: 48, color: Colors.white),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < promos.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _index ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: i == _index
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _ServiceTile extends StatelessWidget {
  _ServiceTile({required ShippingService this.service})
    : icon = service.icon,
      title = service.title,
      color = service.color,
      badge = service.badge,
      onTap = null;

  const _ServiceTile.custom({
    required this.icon,
    required this.title,
    required this.color,
    required this.onTap,
  }) : badge = null,
       service = null;

  final IconData icon;
  final String title;
  final Color color;
  final String? badge;
  final VoidCallback? onTap;
  final ShippingService? service;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap ?? () => openBooking(context, service),
        child: Stack(
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: color.withValues(alpha: .12),
                    child: Icon(icon, color: color),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            if (badge != null)
              Positioned(
                top: 6,
                right: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    badge!,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        if (action != null)
          TextButton(onPressed: onAction, child: Text(action!)),
      ],
    );
  }
}

class _WalletLoyaltyStrip extends ConsumerWidget {
  const _WalletLoyaltyStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wallet = ref.watch(walletAccountProvider);
    final loyalty = ref.watch(loyaltyAccountProvider);
    final theme = Theme.of(context);
    final money = NumberFormat.currency(symbol: 'RM ', decimalDigits: 2);

    Widget tile({
      required String label,
      required String value,
      required Color tint,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Ink(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: tint.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    maxLines: 1,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        tile(
          label: 'Wallet',
          value: money.format(wallet.balance),
          tint: theme.colorScheme.primary,
          onTap: () => context.push(RoutePaths.customerWallet),
        ),
        const SizedBox(width: 12),
        tile(
          label: '${loyalty.tierName} · iCoins',
          value: '${loyalty.points} pts',
          tint: theme.colorScheme.tertiary,
          onTap: () => ref.read(customerTabProvider.notifier).state = 3,
        ),
      ],
    );
  }
}
