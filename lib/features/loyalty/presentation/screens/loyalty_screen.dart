import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/constants/route_paths.dart';
import '../../domain/entities/loyalty_account.dart';
import '../providers/loyalty_providers.dart';

final _rm = NumberFormat.currency(symbol: 'RM ', decimalDigits: 2);

Color _tierColor(LoyaltyTier? t, ColorScheme cs) {
  final hex = t?.color;
  if (hex != null && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)) {
    return Color(int.parse('FF${hex.substring(1)}', radix: 16));
  }
  return cs.primary;
}

class LoyaltyScreen extends ConsumerWidget {
  const LoyaltyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(loyaltyAccountProvider);
    final theme = Theme.of(context);
    final tier = account.tier;
    final next = account.nextTier;
    final basis = account.lifetimePoints;
    final floor = tierForPoints(basis, account.tiers)?.minPoints ?? 0;
    final progress = next == null
        ? 1.0
        : ((basis - floor) / (next.minPoints - floor)).clamp(0.0, 1.0);
    final sub = account.subscription;

    return Scaffold(
      appBar: AppBar(
        title: const Text('iCoins & Membership'),
        actions: [
          TextButton(
            onPressed: () => context.push(RoutePaths.customerWallet),
            child: const Text('Wallet'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () =>
            ref.read(loyaltyAccountProvider.notifier).refreshFromApi(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${account.points}',
                                  style: theme.textTheme.headlineMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: theme.colorScheme.primary,
                                      ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'iCoins',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Chip(
                          label: Text(account.tierName),
                          avatar: Icon(
                            Icons.workspace_premium,
                            size: 18,
                            color: _tierColor(tier, theme.colorScheme),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Lifetime earned: $basis iCoins',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      next == null
                          ? 'Highest tier reached by iCoins'
                          : '${next.minPoints - basis} more lifetime iCoins to ${next.name}',
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 10),
                    LinearProgressIndicator(value: progress),
                    const SizedBox(height: 10),
                    if (sub != null)
                      Text(
                        '${sub.tierName} membership (${sub.period})'
                        '${sub.endsAt != null ? ' until ${DateFormat('d MMM yyyy').format(sub.endsAt!)}' : ''}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    Text(
                      'Earn ${_fmt(account.pointsPerRm)} iCoin per RM1 on delivered shipments'
                      '${tier != null && tier.multiplier != 1 ? ' × ${_fmt(tier.multiplier)} (${tier.name})' : ''}'
                      ' · Member since ${DateFormat('MMM yyyy').format(account.memberSince)}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Tiers',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (account.walletBalance != null)
                  Text(
                    'Wallet ${_rm.format(account.walletBalance)}',
                    style: theme.textTheme.labelMedium,
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Reach a tier with lifetime iCoins, or subscribe with your IPOSB wallet. '
              'The higher of the two applies.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            for (final t in account.tiers)
              _TierCard(
                tier: t,
                current: tier?.code == t.code,
                earned: basis >= t.minPoints,
                subscribedHere: sub?.tierCode == t.code,
                rankAboveCurrent:
                    tier == null ||
                    account.tiers.indexOf(t) >=
                        account.tiers.indexWhere((x) => x.code == tier.code),
              ),
            if (account.history.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text(
                'iCoin history',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    for (final e in account.history)
                      ListTile(
                        dense: true,
                        title: Text(
                          e.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: e.createdAt == null
                            ? null
                            : Text(
                                DateFormat(
                                  'd MMM yyyy, HH:mm',
                                ).format(e.createdAt!),
                              ),
                        trailing: Text(
                          '${e.points > 0 ? '+' : ''}${e.points}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: e.points >= 0
                                ? theme.colorScheme.primary
                                : theme.colorScheme.error,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            Text(
              'Redeem',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            for (final reward in loyaltyRewards)
              _RewardTile(
                reward: reward,
                points: account.points,
                redeemed: account.redeemedIds.contains(reward.id),
                onRedeem: () {
                  final err = ref
                      .read(loyaltyAccountProvider.notifier)
                      .redeem(reward);
                  final messenger = ScaffoldMessenger.of(context);
                  if (err != null) {
                    messenger.showSnackBar(SnackBar(content: Text(err)));
                  } else {
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          'Redeemed ${reward.title} (demo voucher)',
                        ),
                      ),
                    );
                  }
                },
              ),
          ],
        ),
      ),
    );
  }
}

String _fmt(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

class _TierCard extends ConsumerStatefulWidget {
  const _TierCard({
    required this.tier,
    required this.current,
    required this.earned,
    required this.subscribedHere,
    required this.rankAboveCurrent,
  });

  final LoyaltyTier tier;
  final bool current;
  final bool earned;
  final bool subscribedHere;
  final bool rankAboveCurrent;

  @override
  ConsumerState<_TierCard> createState() => _TierCardState();
}

class _TierCardState extends ConsumerState<_TierCard> {
  bool _busy = false;

  Future<void> _subscribe(String period) async {
    final t = widget.tier;
    final price = period == 'monthly' ? t.monthlyPrice : t.yearlyPrice;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${widget.subscribedHere ? 'Renew' : 'Join'} ${t.name}'),
        content: Text(
          '${_rm.format(price)} will be paid from your IPOSB wallet for '
          '1 ${period == 'monthly' ? 'month' : 'year'} of ${t.name}.'
          '${widget.subscribedHere ? ' It is added after your current period.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Pay'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final err = await ref
        .read(loyaltyAccountProvider.notifier)
        .subscribe(t, period);
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(err ?? 'Welcome to ${t.name}!')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = widget.tier;
    final color = _tierColor(t, theme.colorScheme);
    final showBuy = t.canSubscribe && !widget.earned && widget.rankAboveCurrent;

    return Card(
      color: widget.current
          ? theme.colorScheme.primaryContainer.withValues(alpha: .45)
          : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  widget.current
                      ? Icons.verified
                      : Icons.workspace_premium_outlined,
                  color: color,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  '${NumberFormat.decimalPattern().format(t.minPoints)}+ lifetime',
                  style: theme.textTheme.labelSmall,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(t.allPerks.join(' · '), style: theme.textTheme.bodySmall),
            if (showBuy) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (t.monthlyPrice > 0)
                    OutlinedButton(
                      onPressed: _busy ? null : () => _subscribe('monthly'),
                      child: Text('${_rm.format(t.monthlyPrice)} / month'),
                    ),
                  if (t.yearlyPrice > 0)
                    FilledButton.tonal(
                      onPressed: _busy ? null : () => _subscribe('yearly'),
                      child: Text('${_rm.format(t.yearlyPrice)} / year'),
                    ),
                ],
              ),
            ] else if (widget.earned) ...[
              const SizedBox(height: 6),
              Text(
                'Unlocked with your iCoins',
                style: theme.textTheme.labelSmall?.copyWith(color: color),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RewardTile extends StatelessWidget {
  const _RewardTile({
    required this.reward,
    required this.points,
    required this.redeemed,
    required this.onRedeem,
  });

  final LoyaltyReward reward;
  final int points;
  final bool redeemed;
  final VoidCallback onRedeem;

  @override
  Widget build(BuildContext context) {
    final can = !redeemed && points >= reward.pointsCost;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    reward.title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(reward.subtitle),
                  const SizedBox(height: 6),
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text('${reward.pointsCost} iCoins'),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: can ? onRedeem : null,
              child: Text(redeemed ? 'Done' : 'Redeem'),
            ),
          ],
        ),
      ),
    );
  }
}
