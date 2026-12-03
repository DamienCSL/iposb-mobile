class LoyaltyTier {
  const LoyaltyTier({
    required this.code,
    required this.name,
    required this.minPoints,
    required this.perks,
    this.monthlyPrice = 0,
    this.yearlyPrice = 0,
    this.discountPct = 0,
    this.multiplier = 1,
    this.color,
  });

  final String code;
  final String name;

  /// Lifetime iCoins needed to reach this tier.
  final int minPoints;
  final List<String> perks;
  final double monthlyPrice;
  final double yearlyPrice;

  /// % off the delivery fee on app bookings.
  final double discountPct;

  /// iCoin earning multiplier.
  final double multiplier;
  final String? color;

  bool get canSubscribe => monthlyPrice > 0 || yearlyPrice > 0;

  /// Built-in perks first, then admin display text.
  List<String> get allPerks => [
    if (discountPct > 0) '${_trim(discountPct)}% off delivery fee',
    if (multiplier != 1) '${_trim(multiplier)}× iCoins',
    ...perks,
  ];

  factory LoyaltyTier.fromJson(Map<String, dynamic> j) {
    return LoyaltyTier(
      code: '${j['code'] ?? ''}',
      name: '${j['name'] ?? ''}',
      minPoints: _int(j['minLifetimePoints']),
      perks: (j['perkList'] is List)
          ? (j['perkList'] as List).map((e) => '$e').toList()
          : const [],
      monthlyPrice: _num(j['monthlyPrice']),
      yearlyPrice: _num(j['yearlyPrice']),
      discountPct: _num(j['discountPct']),
      multiplier: _num(j['pointsMultiplier'], 1),
      color: (j['color'] as String?)?.isNotEmpty == true
          ? j['color'] as String
          : null,
    );
  }
}

class LoyaltySubscription {
  const LoyaltySubscription({
    required this.tierCode,
    required this.tierName,
    required this.period,
    required this.endsAt,
  });

  final String tierCode;
  final String tierName;
  final String period;
  final DateTime? endsAt;

  factory LoyaltySubscription.fromJson(Map<String, dynamic> j) {
    return LoyaltySubscription(
      tierCode: '${j['tierCode'] ?? ''}',
      tierName: '${j['tierName'] ?? ''}',
      period: '${j['period'] ?? ''}',
      endsAt: DateTime.tryParse('${j['endsAt'] ?? ''}'),
    );
  }
}

class LoyaltyEntry {
  const LoyaltyEntry({
    required this.points,
    required this.description,
    required this.createdAt,
  });

  final int points;
  final String description;
  final DateTime? createdAt;

  factory LoyaltyEntry.fromJson(Map<String, dynamic> j) {
    return LoyaltyEntry(
      points: _int(j['points']),
      description: '${j['description'] ?? ''}',
      createdAt: DateTime.tryParse('${j['createdAt'] ?? ''}'),
    );
  }
}

class LoyaltyReward {
  const LoyaltyReward({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.pointsCost,
  });

  final String id;
  final String title;
  final String subtitle;
  final int pointsCost;
}

class LoyaltyAccount {
  const LoyaltyAccount({
    required this.points,
    required this.memberSince,
    required this.redeemedIds,
    this.lifetimePoints = 0,
    this.tiers = loyaltyTiers,
    this.tierCode,
    this.tierSource,
    this.subscription,
    this.walletBalance,
    this.pointsPerRm = 1,
    this.history = const [],
    this.fromApi = false,
  });

  /// Spendable iCoins.
  final int points;

  /// Total iCoins ever earned; decides the earned tier.
  final int lifetimePoints;
  final DateTime memberSince;
  final List<String> redeemedIds;
  final List<LoyaltyTier> tiers;

  /// Effective tier from the API (earned or subscribed); null = base member.
  final String? tierCode;

  /// 'points' or 'subscription'.
  final String? tierSource;
  final LoyaltySubscription? subscription;
  final double? walletBalance;
  final double pointsPerRm;
  final List<LoyaltyEntry> history;
  final bool fromApi;

  LoyaltyTier? get tier {
    if (fromApi) {
      for (final t in tiers) {
        if (t.code == tierCode) return t;
      }
      return null;
    }
    return tierForPoints(lifetimePoints > 0 ? lifetimePoints : points, tiers);
  }

  String get tierName => tier?.name ?? 'Member';

  LoyaltyTier? get nextTier {
    final basis = lifetimePoints > 0 ? lifetimePoints : points;
    for (final t in tiers) {
      if (t.minPoints > basis) return t;
    }
    return null;
  }

  LoyaltyAccount copyWith({
    int? points,
    DateTime? memberSince,
    List<String>? redeemedIds,
  }) {
    return LoyaltyAccount(
      points: points ?? this.points,
      memberSince: memberSince ?? this.memberSince,
      redeemedIds: redeemedIds ?? this.redeemedIds,
      lifetimePoints: lifetimePoints,
      tiers: tiers,
      tierCode: tierCode,
      tierSource: tierSource,
      subscription: subscription,
      walletBalance: walletBalance,
      pointsPerRm: pointsPerRm,
      history: history,
      fromApi: fromApi,
    );
  }

  factory LoyaltyAccount.fromJson(
    Map<String, dynamic> j, {
    required LoyaltyAccount previous,
  }) {
    final tiersRaw = j['tiers'];
    final tiers = tiersRaw is List && tiersRaw.isNotEmpty
        ? tiersRaw
              .whereType<Map>()
              .map((e) => LoyaltyTier.fromJson(Map<String, dynamic>.from(e)))
              .toList()
        : previous.tiers;
    final tierRaw = j['tier'];
    final subRaw = j['subscription'];
    final historyRaw = j['history'];
    return LoyaltyAccount(
      points: _int(j['points']),
      lifetimePoints: _int(j['lifetimePoints'] ?? j['points']),
      memberSince:
          DateTime.tryParse('${j['memberSince'] ?? ''}') ??
          previous.memberSince,
      redeemedIds: previous.redeemedIds,
      tiers: tiers,
      tierCode: tierRaw is Map ? '${tierRaw['code'] ?? ''}' : null,
      tierSource: j['tierSource'] as String?,
      subscription: subRaw is Map
          ? LoyaltySubscription.fromJson(Map<String, dynamic>.from(subRaw))
          : null,
      walletBalance: j['walletBalance'] == null
          ? null
          : _num(j['walletBalance']),
      pointsPerRm: _num(j['pointsPerRm'], 1),
      history: historyRaw is List
          ? historyRaw
                .whereType<Map>()
                .map((e) => LoyaltyEntry.fromJson(Map<String, dynamic>.from(e)))
                .toList()
          : const [],
      fromApi: true,
    );
  }
}

/// Offline / demo fallback; the API catalog replaces this when signed in.
const loyaltyTiers = <LoyaltyTier>[
  LoyaltyTier(
    code: 'silver',
    name: 'Silver',
    minPoints: 1000,
    perks: ['Priority chat support'],
    monthlyPrice: 9.9,
    yearlyPrice: 99,
    discountPct: 3,
    multiplier: 1.2,
  ),
  LoyaltyTier(
    code: 'gold',
    name: 'Gold',
    minPoints: 5000,
    perks: ['Priority chat support', 'Free redelivery once a month'],
    monthlyPrice: 19.9,
    yearlyPrice: 199,
    discountPct: 5,
    multiplier: 1.5,
  ),
  LoyaltyTier(
    code: 'platinum',
    name: 'Platinum',
    minPoints: 15000,
    perks: [
      'Dedicated customer service line',
      'Free redelivery',
      'Priority pickup',
    ],
    monthlyPrice: 39.9,
    yearlyPrice: 399,
    discountPct: 10,
    multiplier: 2,
  ),
];

const loyaltyRewards = <LoyaltyReward>[
  LoyaltyReward(
    id: 'r1',
    title: 'RM5 shipping voucher',
    subtitle: 'Off next prepaid shipment',
    pointsCost: 500,
  ),
  LoyaltyReward(
    id: 'r2',
    title: 'RM15 shipping voucher',
    subtitle: 'West Coast / KK Metro',
    pointsCost: 1200,
  ),
  LoyaltyReward(
    id: 'r3',
    title: 'Free same-zone delivery',
    subtitle: 'One local Sabah parcel',
    pointsCost: 2000,
  ),
  LoyaltyReward(
    id: 'r4',
    title: 'IPOSB tote bag',
    subtitle: 'Collect at KK hub',
    pointsCost: 3000,
  ),
];

/// Highest tier whose lifetime threshold is met; null = base member.
LoyaltyTier? tierForPoints(
  int lifetimePoints, [
  List<LoyaltyTier> tiers = loyaltyTiers,
]) {
  LoyaltyTier? current;
  for (final t in tiers) {
    if (t.minPoints > 0 && lifetimePoints >= t.minPoints) current = t;
  }
  return current;
}

int _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? 0}') ?? 0;

double _num(Object? v, [double fallback = 0]) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? fallback;

String _trim(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
