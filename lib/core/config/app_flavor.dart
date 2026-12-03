import 'package:flutter/services.dart' show appFlavor;

import '../../shared/enums/user_role.dart';
import '../constants/route_paths.dart';

/// How a flavor's login form signs people in.
enum LoginKind { mobile, staff, both }

/// One APK per delivery node role (`flutter build apk --flavor <name>`).
/// [dev] is the all-roles build used for testing.
enum AppFlavor {
  dev(
    appName: 'IPOSB',
    tagline: 'All modules (testing build)',
    roles: null,
    home: null,
    login: LoginKind.both,
  ),
  customer(
    appName: 'IPOSB',
    tagline: 'Send, track and pay for parcels',
    roles: {UserRole.customer},
    home: RoutePaths.customerHome,
    login: LoginKind.mobile,
    registerAs: UserRole.customer,
  ),
  hub(
    appName: 'IPOSB Hub',
    tagline: 'Hub Manager — seals, manifests, inbound & outbound',
    roles: {UserRole.office},
    home: RoutePaths.hubHome,
    login: LoginKind.staff,
  ),
  station(
    appName: 'IPOSB Delivery Point',
    tagline: 'Storekeeper & dispatchers — receive, dispatch, returns, COD',
    roles: {UserRole.dispatcher, UserRole.storekeeper},
    home: RoutePaths.stationHome,
    login: LoginKind.both,
    registerAs: UserRole.dispatcher,
    mobileLabel: 'Dispatcher',
    staffLabel: 'Storekeeper',
  ),
  droppoint(
    appName: 'IPOSB Drop Point',
    tagline: 'Agent counter — drop-offs, shelf & collections',
    roles: {UserRole.dropPoint},
    home: RoutePaths.dropPointHome,
    login: LoginKind.mobile,
  ),
  linehaul(
    appName: 'IPOSB Linehaul',
    tagline: 'Linehaul driver — load, trip & unload',
    roles: {UserRole.linehaul},
    home: RoutePaths.linehaulHome,
    login: LoginKind.mobile,
  ),
  cargo(
    appName: 'IPOSB Cargo',
    tagline: 'Cargo Team — airport & port handovers',
    roles: {UserRole.cargo},
    home: RoutePaths.cargoHome,
    login: LoginKind.staff,
  ),
  courier(
    appName: 'IPOSB Courier',
    tagline: 'Pickups, deliveries and COD',
    roles: {UserRole.hubWorker, UserRole.driver},
    home: RoutePaths.hubWorkerHome,
    login: LoginKind.mobile,
    registerAs: UserRole.hubWorker,
  );

  const AppFlavor({
    required this.appName,
    required this.tagline,
    required this.roles,
    required this.home,
    required this.login,
    this.registerAs,
    this.mobileLabel = 'Mobile account',
    this.staffLabel = 'Office staff',
  });

  /// Launcher / title name.
  final String appName;
  final String tagline;

  /// Roles that may sign in; null = any (dev build).
  final Set<UserRole>? roles;

  /// Landing route for every allowed role; null = per-role default.
  final String? home;
  final LoginKind login;

  /// Self sign-up role on the register screen; null hides Register.
  final UserRole? registerAs;
  final String mobileLabel;
  final String staffLabel;

  bool get isDev => this == AppFlavor.dev;

  bool allows(UserRole role) => roles == null || roles!.contains(role);

  /// Which flavor a role belongs to, to point people at the right APK.
  static AppFlavor forRole(UserRole role) {
    for (final f in values) {
      if (!f.isDev && f.roles!.contains(role)) return f;
    }
    return dev;
  }

  static final AppFlavor current = _resolve();

  static AppFlavor _resolve() {
    const fromDefine = String.fromEnvironment('APP_FLAVOR');
    final raw = (appFlavor ?? fromDefine).trim().toLowerCase();
    for (final f in values) {
      if (f.name == raw) return f;
    }
    return dev;
  }
}
