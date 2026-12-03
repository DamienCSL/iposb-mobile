import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/env.dart';
import '../../../../core/errors/exceptions.dart';
import '../../../../core/network/driver_api_providers.dart';
import '../../domain/entities/loyalty_account.dart';

class LoyaltyNotifier extends StateNotifier<LoyaltyAccount> {
  LoyaltyNotifier(this._ref)
    : super(
        LoyaltyAccount(
          points: 2460,
          lifetimePoints: 2460,
          memberSince: DateTime(2026, 3, 12),
          redeemedIds: const [],
        ),
      );

  final Ref _ref;

  bool get _apiMode => Env.useDriverApi && !Env.isSupabaseConfigured;

  Future<void> refreshFromApi() async {
    if (!_apiMode) return;
    try {
      final api = _ref.read(driverApiClientProvider);
      final json = await api.getJson('/loyalty/me');
      state = LoyaltyAccount.fromJson(json, previous: state);
    } catch (_) {
      // Best-effort (demo mode keeps local points).
    }
  }

  /// Pays for a tier from the IPOSB wallet. Returns an error message or null.
  Future<String?> subscribe(LoyaltyTier tier, String period) async {
    if (!_apiMode) {
      return 'Memberships need the live IPOSB server.';
    }
    try {
      final api = _ref.read(driverApiClientProvider);
      final json = await api.postJson(
        '/loyalty/subscribe',
        body: {'tier': tier.code, 'period': period},
      );
      state = LoyaltyAccount.fromJson(json, previous: state);
      return null;
    } on AppException catch (e) {
      return e.message;
    } catch (e) {
      return '$e';
    }
  }

  String? redeem(LoyaltyReward reward) {
    // Redemption is still a demo-only flow on the Flutter side.
    if (_apiMode) {
      return 'Redeem is disabled in API mode (demo vouchers not wired).';
    }
    if (state.redeemedIds.contains(reward.id)) {
      return 'Already redeemed';
    }
    if (state.points < reward.pointsCost) {
      return 'Not enough points';
    }
    state = state.copyWith(
      points: state.points - reward.pointsCost,
      redeemedIds: [...state.redeemedIds, reward.id],
    );
    return null;
  }
}

final loyaltyAccountProvider =
    StateNotifierProvider<LoyaltyNotifier, LoyaltyAccount>((ref) {
      final notifier = LoyaltyNotifier(ref);
      // Auto-refresh once when the provider is created.
      Future.microtask(notifier.refreshFromApi);
      return notifier;
    });
