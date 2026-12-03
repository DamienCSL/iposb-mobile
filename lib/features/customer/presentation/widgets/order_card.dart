import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/demo_zones.dart';
import '../../../../core/constants/route_paths.dart';
import '../../../../core/errors/exceptions.dart';
import '../../../../core/network/driver_api_providers.dart';
import '../../domain/entities/customer_order.dart';
import '../providers/customer_shop_providers.dart';

final _rm = NumberFormat.currency(symbol: 'RM ', decimalDigits: 2);
final _date = DateFormat('d MMM, h:mm a');

IconData transportIcon(String mode) => switch (mode) {
  'air' => Icons.flight_takeoff_outlined,
  'sea' => Icons.directions_boat_outlined,
  'multi' => Icons.route_outlined,
  _ => Icons.local_shipping_outlined,
};

Color orderTabColor(OrderTab tab, ColorScheme scheme) => switch (tab) {
  OrderTab.toPay => const Color(0xFFE65100),
  OrderTab.toShip => scheme.primary,
  OrderTab.shipping => const Color(0xFF00838F),
  OrderTab.delivered => const Color(0xFF2E7D32),
  OrderTab.closed => scheme.outline,
  OrderTab.all => scheme.primary,
};

/// Opens the payment gateway for a prepaid order awaiting payment.
Future<void> payForOrder(
  BuildContext context,
  WidgetRef ref,
  CustomerOrder order,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final res = await ref
        .read(driverApiClientProvider)
        .initiateCustomerPayment(order.cnNo);
    final url = (res['redirectUrl'] ?? '').toString();
    if (url.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Payment started — no checkout page returned.'),
        ),
      );
      return;
    }
    final opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          opened
              ? 'Finish payment in the browser, then pull to refresh your orders.'
              : 'Could not open the payment page.',
        ),
      ),
    );
  } on AppException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('$e')));
  } finally {
    ref.invalidate(customerOrdersProvider);
  }
}

class OrderCard extends ConsumerWidget {
  const OrderCard({super.key, required this.order, this.compact = false});

  final CustomerOrder order;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tab = order.tab;
    final tone = orderTabColor(tab, scheme);
    void open() => context.push(RoutePaths.customerShipmentDetail(order.cnNo));

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    transportIcon(order.transportMode),
                    size: 18,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      order.cnNo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    tab == OrderTab.toPay
                        ? 'Awaiting payment'
                        : (order.isCancelled
                            ? 'Cancelled'
                            : (order.label.isEmpty ? tab.label : order.label)),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: tone,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const Divider(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      DemoZones.labelOf(order.originZone),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Icon(
                      Icons.arrow_forward,
                      size: 16,
                      color: scheme.outline,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      DemoZones.labelOf(order.destinationZone),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              if (!compact) ...[
                const SizedBox(height: 6),
                Text(
                  [
                    if (order.recipientName.isNotEmpty)
                      'To ${order.recipientName}',
                    '${order.pieces} pc',
                    if (order.weight > 0)
                      '${order.weight.toStringAsFixed(1)} kg',
                    if (order.transportLabel.isNotEmpty) order.transportLabel,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      order.createdAt == null
                          ? ''
                          : _date.format(order.createdAt!.toLocal()),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (order.isCod && !order.isCancelled)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Text(
                        'COD',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: tone,
                        ),
                      ),
                    ),
                  if (order.invoiceNo != null &&
                      order.invoiceNo!.isNotEmpty &&
                      !order.isCancelled)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Text(
                        order.invoicePaid ? 'Paid' : 'Unpaid',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: order.invoicePaid
                              ? const Color(0xFF2E7D32)
                              : tone,
                        ),
                      ),
                    ),
                  Text(
                    order.totalAmount == null
                        ? ''
                        : _rm.format(order.totalAmount),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              if (!compact) _actions(context, ref, tab),
            ],
          ),
        ),
      ),
    );
  }

  Widget _actions(BuildContext context, WidgetRef ref, OrderTab tab) {
    final buttons = <Widget>[
      if (tab == OrderTab.toPay)
        FilledButton(
          onPressed: () => payForOrder(context, ref, order),
          child: const Text('Pay now'),
        ),
      if (tab == OrderTab.shipping || tab == OrderTab.toShip)
        OutlinedButton(
          onPressed: () => context.push(
            Uri(
              path: RoutePaths.trackOrder,
              queryParameters: {'cn': order.cnNo},
            ).toString(),
          ),
          child: const Text('Track'),
        ),
      if (tab == OrderTab.delivered || tab == OrderTab.closed)
        OutlinedButton(
          onPressed: () => context.push(
            Uri(
              path: RoutePaths.customerCreateShipment,
              queryParameters: {
                'service': order.transportMode == 'road'
                    ? 'standard'
                    : order.transportMode,
              },
            ).toString(),
          ),
          child: const Text('Ship again'),
        ),
    ];
    if (buttons.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Wrap(alignment: WrapAlignment.end, spacing: 8, children: buttons),
    );
  }
}
