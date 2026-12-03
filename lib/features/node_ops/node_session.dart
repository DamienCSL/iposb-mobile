import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/driver_api_session.dart';

/// Live view of the signed-in session for the delivery-node apps (Hub, Station, Drop Point, Linehaul).
class NodeSession {
  NodeSession(this._read, this._notifier);

  final DriverApiSession? Function() _read;
  final DriverApiSessionNotifier _notifier;

  DriverApiSession? get _s => _read();

  String? get token => _s?.token;
  String? get name => _s?.displayName;
  String get email => _s?.email ?? '';
  bool get isOffice => _s?.isOffice ?? false;
  String? get officeRole => _s?.officeRole;
  String? get homeHubCode => _s?.homeHubCode;
  String? get hubOverride => _s?.hubOverride;

  Future<void> setHubOverride(String? code) => _notifier.setHubOverride(code);

  Future<void> signOut() => _notifier.signOut();
}

final nodeSessionProvider = Provider<NodeSession>((ref) {
  return NodeSession(
    () => ref.read(driverApiSessionProvider),
    ref.read(driverApiSessionProvider.notifier),
  );
});

/// Route builder for the delivery-node screens, which take a [NodeSession].
class NodeScope extends ConsumerWidget {
  const NodeScope({super.key, required this.builder});

  final Widget Function(NodeSession session) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      builder(ref.read(nodeSessionProvider));
}

/// GoRouter's session redirect takes the user back to /login.
Future<void> logout(BuildContext context, NodeSession session) =>
    session.signOut();
