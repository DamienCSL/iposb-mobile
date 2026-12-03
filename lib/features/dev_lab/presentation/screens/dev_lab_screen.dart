import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/config/app_flavor.dart';
import '../../../../core/config/env.dart';
import '../../../../core/constants/route_paths.dart';
import '../../../../core/network/driver_api_session.dart';
import '../../../../core/router/role_redirect.dart';
import '../../../../shared/enums/user_role.dart';
import '../../../../shared/widgets/ui_kit.dart';
import '../../../auth/presentation/viewmodels/login_viewmodel.dart';

typedef DevLabAccount = ({
  String label,
  String subtitle,
  String user,
  String password,
  bool staff,
  IconData icon,
  Color color,
  UserRole role,
});

/// Demo accounts covering every mobile module (dev / all-roles build only).
const kDevLabAccounts = <DevLabAccount>[
  (
    label: 'Customer',
    subtitle: 'Book, pay, track',
    user: 'customer@iposb.demo',
    password: 'customer123',
    staff: false,
    icon: Icons.person_outline,
    color: Color(0xFF1565C0),
    role: UserRole.customer,
  ),
  (
    label: 'Courier',
    subtitle: 'Pickup / delivery / POD',
    user: 'driver@iposb.demo',
    password: 'driver123',
    staff: false,
    icon: Icons.delivery_dining,
    color: Color(0xFF2E7D32),
    role: UserRole.hubWorker,
  ),
  (
    label: 'Dispatcher',
    subtitle: 'Assign desk + station',
    user: 'dispatcher@iposb.demo',
    password: 'dispatcher123',
    staff: false,
    icon: Icons.assignment_ind_outlined,
    color: Color(0xFF6A1B9A),
    role: UserRole.dispatcher,
  ),
  (
    label: 'Drop point',
    subtitle: 'Counter + app-order confirm',
    user: 'droppoint@iposb.demo',
    password: 'droppoint123',
    staff: false,
    icon: Icons.storefront_outlined,
    color: Color(0xFF00838F),
    role: UserRole.dropPoint,
  ),
  (
    label: 'Hub manager',
    subtitle: 'Seals & manifests',
    user: 'hubmgr01',
    password: 'admin123',
    staff: true,
    icon: Icons.warehouse_outlined,
    color: Color(0xFFEF6C00),
    role: UserRole.office,
  ),
  (
    label: 'Admin (any hub)',
    subtitle: 'Pick hub override',
    user: 'admin',
    password: 'admin123',
    staff: true,
    icon: Icons.admin_panel_settings_outlined,
    color: Color(0xFF455A64),
    role: UserRole.office,
  ),
];

/// One place to hop between every IPOSB mobile module while testing.
class DevLabScreen extends ConsumerStatefulWidget {
  const DevLabScreen({super.key});

  @override
  ConsumerState<DevLabScreen> createState() => _DevLabScreenState();
}

class _DevLabScreenState extends ConsumerState<DevLabScreen> {
  String? _busyUser;
  String? _error;

  Future<void> _switchTo(DevLabAccount a) async {
    if (!AppFlavor.current.isDev) return;
    setState(() {
      _busyUser = a.user;
      _error = null;
    });
    try {
      final session = ref.read(driverApiSessionProvider);
      if (session != null) {
        await ref.read(driverApiSessionProvider.notifier).signOut();
      }
      final ok = await ref.read(loginViewModelProvider.notifier).signIn(
            email: a.user,
            password: a.password,
            staff: a.staff,
          );
      if (!mounted) return;
      if (!ok) {
        final msg = ref.read(loginViewModelProvider).errorMessage;
        setState(() => _error = msg ?? 'Sign-in failed for ${a.label}');
        return;
      }
      final next = ref.read(driverApiSessionProvider);
      if (next != null) {
        context.go(homePathForRole(next.role));
      } else {
        context.go(RoutePaths.login);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busyUser = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final session = ref.watch(driverApiSessionProvider);
    final accounts = kDevLabAccounts
        .where((a) => AppFlavor.current.allows(a.role))
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Test Lab'),
        actions: [
          if (session != null)
            IconButton(
              tooltip: 'Back to my module',
              onPressed: () => context.go(homePathForRole(session.role)),
              icon: const Icon(Icons.home_outlined),
            ),
        ],
      ),
      body: AppPageBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            GreetingHeader(
              title: 'Switch role instantly',
              subtitle: AppFlavor.current.isDev
                  ? 'All modules in one app — tap Open to jump in.'
                  : 'This build is locked to ${AppFlavor.current.appName}.',
            ),
            SoftCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'API',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(Env.driverApiUrl, style: theme.textTheme.bodyMedium),
                  if (session != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Now: ${session.displayName} · ${session.role.label}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              SoftCard(
                child: Row(
                  children: [
                    Icon(Icons.error_outline, color: scheme.error),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _error!,
                        style: TextStyle(color: scheme.error),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            const SectionLabel('Roles'),
            ...accounts.map((a) {
              final busy = _busyUser == a.user;
              final current = session != null &&
                  ((a.staff &&
                          session.isOffice &&
                          session.email == a.user) ||
                      (!a.staff &&
                          session.email.toLowerCase() ==
                              a.user.toLowerCase()));
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SoftCard(
                  onTap: _busyUser != null ? null : () => _switchTo(a),
                  padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: a.color.withValues(alpha: 0.14),
                        foregroundColor: a.color,
                        child: Icon(a.icon),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              a.label,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              a.subtitle,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              a.user,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (busy)
                        const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2.4),
                        )
                      else
                        FilledButton(
                          onPressed: _busyUser != null
                              ? null
                              : () => _switchTo(a),
                          child: Text(current ? 'Reload' : 'Open'),
                        ),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 8),
            Text(
              'Linehaul: use a linehaul driver email. Cargo Team: FMS username with role Cargo Team.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            ActionTile(
              icon: Icons.travel_explore_rounded,
              title: 'Public track',
              subtitle: 'Look up a CN without signing in',
              onTap: () => context.push(RoutePaths.trackOrder),
            ),
          ],
        ),
      ),
    );
  }
}
