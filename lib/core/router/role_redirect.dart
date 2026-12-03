import '../../shared/enums/user_role.dart';
import '../config/app_flavor.dart';
import '../constants/route_paths.dart';

/// Maps a [UserRole] to its home dashboard route.
String homePathForRole(UserRole role) {
  final flavor = AppFlavor.current;
  if (flavor.home != null && flavor.allows(role)) return flavor.home!;
  return switch (role) {
    UserRole.customer => RoutePaths.customerHome,
    UserRole.hubWorker ||
    UserRole.driver ||
    UserRole.admin => RoutePaths.hubWorkerHome,
    UserRole.dispatcher || UserRole.storekeeper => RoutePaths.stationHome,
    UserRole.dropPoint => RoutePaths.dropPointHome,
    UserRole.office => RoutePaths.hubHome,
    UserRole.linehaul => RoutePaths.linehaulHome,
    UserRole.cargo => RoutePaths.cargoHome,
  };
}

/// Areas a role may open besides its home (dispatcher's assign desk, linehaul's courier jobs).
List<String> extraAreasForRole(UserRole role) {
  return switch (role) {
    UserRole.dispatcher ||
    UserRole.storekeeper => const [RoutePaths.dispatcherHome],
    UserRole.linehaul => const [RoutePaths.hubWorkerHome],
    _ => const [],
  };
}

/// Resolves role from Supabase user metadata.
UserRole roleFromMetadata(Map<String, dynamic>? metadata) {
  final roleValue = metadata?['role'] as String?;
  if (roleValue == null) return UserRole.customer;
  return UserRole.fromValue(roleValue);
}

/// Returns true if the authenticated user may access [location].
bool canAccessRoute(UserRole role, String location) {
  const publicRoutes = {
    RoutePaths.splash,
    RoutePaths.login,
    RoutePaths.register,
  };

  if (publicRoutes.contains(location)) return true;
  if (location == RoutePaths.profile) return true;
  if (location == RoutePaths.notifications) return true;
  if (location == RoutePaths.devLab && AppFlavor.current.isDev) return true;

  if (role.isHubOps) {
    if (location.startsWith(RoutePaths.hubWorkerHome)) return true;
    if (location.startsWith(RoutePaths.driverHome)) return true;
  }

  if (role == UserRole.dispatcher) {
    if (location.startsWith(RoutePaths.dispatcherHome)) return true;
  }

  // Shared ops tools (batch scan, public tracking).
  if (location == RoutePaths.hubWorkerScan ||
      location == RoutePaths.trackOrder) {
    return true;
  }

  return [
    homePathForRole(role),
    ...extraAreasForRole(role),
  ].any((area) => location == area || location.startsWith('$area/'));
}
