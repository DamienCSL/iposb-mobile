import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/config/app_flavor.dart';
import '../../../../core/config/env.dart';
import '../../../../core/constants/route_paths.dart';
import '../../../../shared/widgets/ui_kit.dart';
import '../viewmodels/login_viewmodel.dart';
import '../widgets/auth_header.dart';
import '../widgets/auth_text_field.dart';

typedef _TestAccount = ({
  String label,
  String user,
  String password,
  bool staff,
  AppFlavor flavor,
  IconData icon,
});

/// Seeded demo logins, one per app module (Driver API mode outside production).
const _testAccounts = <_TestAccount>[
  (
    label: 'Courier',
    user: 'driver@iposb.demo',
    password: 'driver123',
    staff: false,
    flavor: AppFlavor.courier,
    icon: Icons.delivery_dining_rounded,
  ),
  (
    label: 'Dispatcher',
    user: 'dispatcher@iposb.demo',
    password: 'dispatcher123',
    staff: false,
    flavor: AppFlavor.station,
    icon: Icons.assignment_ind_outlined,
  ),
  (
    label: 'Drop point',
    user: 'droppoint@iposb.demo',
    password: 'droppoint123',
    staff: false,
    flavor: AppFlavor.droppoint,
    icon: Icons.storefront_outlined,
  ),
  (
    label: 'Customer',
    user: 'customer@iposb.demo',
    password: 'customer123',
    staff: false,
    flavor: AppFlavor.customer,
    icon: Icons.person_outline_rounded,
  ),
  (
    label: 'Hub manager',
    user: 'hubmgr01',
    password: 'admin123',
    staff: true,
    flavor: AppFlavor.hub,
    icon: Icons.warehouse_outlined,
  ),
  (
    label: 'Admin',
    user: 'admin',
    password: 'admin123',
    staff: true,
    flavor: AppFlavor.hub,
    icon: Icons.admin_panel_settings_outlined,
  ),
];

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  static final _flavor = AppFlavor.current;

  /// Office staff (Hub Manager, Storekeeper, Cargo Team, Admin) sign in with their FMS username.
  bool _staff = _flavor.login == LoginKind.staff;

  Future<void> _useTestAccount(_TestAccount a) async {
    setState(() {
      _staff = a.staff;
      _emailController.text = a.user;
      _passwordController.text = a.password;
    });
    await _onSubmit();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _onSubmit() async {
    if (!_formKey.currentState!.validate()) return;

    final success = await ref
        .read(loginViewModelProvider.notifier)
        .signIn(
          email: _emailController.text,
          password: _passwordController.text,
          staff: _staff,
        );

    if (success && mounted) {
      // GoRouter redirect handles role-based navigation.
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(loginViewModelProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      body: AppPageBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AuthHeader(
                        title: _flavor.isDev
                            ? 'Sign in to test any role'
                            : _flavor.appName,
                        subtitle: _flavor.isDev
                            ? 'One app for every module. Tap a quick login or open Test Lab.'
                            : _flavor.tagline,
                      ),
                      const SizedBox(height: 28),
                      SoftCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (state.errorMessage != null) ...[
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: scheme.errorContainer,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.error_outline,
                                      color: scheme.onErrorContainer,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        state.errorMessage!,
                                        style: TextStyle(
                                          color: scheme.onErrorContainer,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                            ],
                            if (Env.useDriverApi &&
                                _flavor.login == LoginKind.both) ...[
                              SegmentedButton<bool>(
                                segments: [
                                  ButtonSegment(
                                    value: false,
                                    label: Text(_flavor.mobileLabel),
                                    icon: const Icon(Icons.person_outline),
                                  ),
                                  ButtonSegment(
                                    value: true,
                                    label: Text(_flavor.staffLabel),
                                    icon: const Icon(Icons.badge_outlined),
                                  ),
                                ],
                                selected: {_staff},
                                onSelectionChanged: (s) =>
                                    setState(() => _staff = s.first),
                              ),
                              const SizedBox(height: 16),
                            ],
                            AuthTextField(
                              controller: _emailController,
                              label: _staff ? 'FMS username' : 'Email',
                              hint: _staff ? 'hubmgr01' : 'you@example.com',
                              keyboardType: _staff
                                  ? TextInputType.text
                                  : TextInputType.emailAddress,
                              prefixIcon: _staff
                                  ? Icons.badge_outlined
                                  : Icons.email_outlined,
                              textInputAction: TextInputAction.next,
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return _staff
                                      ? 'Username is required'
                                      : 'Email is required';
                                }
                                if (!_staff &&
                                    !value.contains('@') &&
                                    value.trim().toLowerCase() != 'demo') {
                                  return 'Enter a valid email';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),
                            AuthTextField(
                              controller: _passwordController,
                              label: 'Password',
                              obscureText: _obscurePassword,
                              prefixIcon: Icons.lock_outlined,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _onSubmit(),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                onPressed: () {
                                  setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  );
                                },
                              ),
                              validator: (value) {
                                if (value == null || value.isEmpty) {
                                  return 'Password is required';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 20),
                            FilledButton(
                              onPressed: state.isLoading ? null : _onSubmit,
                              child: state.isLoading
                                  ? SizedBox(
                                      height: 22,
                                      width: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.4,
                                        color: scheme.onPrimary,
                                      ),
                                    )
                                  : const Text('Sign In'),
                            ),
                          ],
                        ),
                      ),
                      if (Env.useDriverApi) ...[
                        const SizedBox(height: 12),
                        Text(
                          'API · ${Env.driverApiUrl}',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (Env.useDriverApi && Env.appEnv != 'production') ...[
                        const SizedBox(height: 22),
                        const SectionLabel('Quick login'),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _testAccounts
                              .where(
                                (a) => _flavor.isDev || a.flavor == _flavor,
                              )
                              .map(
                                (a) => ActionChip(
                                  avatar: Icon(a.icon, size: 18),
                                  label: Text(a.label),
                                  onPressed: state.isLoading
                                      ? null
                                      : () => _useTestAccount(a),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                      const SizedBox(height: 16),
                      if (Env.useDriverApi && _flavor.isDev)
                        ActionTile(
                          icon: Icons.science_outlined,
                          title: 'Open Test Lab',
                          subtitle: 'Switch any role without reinstalling',
                          onTap: () => context.push(RoutePaths.devLab),
                          filled: true,
                        ),
                      if (Env.useDriverApi &&
                          (_flavor.isDev ||
                              _flavor == AppFlavor.customer)) ...[
                        const SizedBox(height: 10),
                        ActionTile(
                          icon: Icons.travel_explore_rounded,
                          title: 'Track an order',
                          subtitle: 'Public tracking — no login needed',
                          onTap: () => context.push(RoutePaths.trackOrder),
                        ),
                      ],
                      if (_flavor.isDev || _flavor.registerAs != null) ...[
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              "Don't have an account?",
                              style: theme.textTheme.bodyMedium,
                            ),
                            TextButton(
                              onPressed: () =>
                                  context.go(RoutePaths.register),
                              child: const Text('Register'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
