import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/config/env.dart';
import '../../../../core/constants/demo_zones.dart';
import '../../../../core/constants/route_paths.dart';
import '../../../../core/utils/provider_refresh.dart';
import '../../../../shared/widgets/loading_indicator.dart';
import '../../../../shared/widgets/ui_kit.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../driver/domain/entities/driver_task.dart';
import '../../../driver/presentation/widgets/driver_task_tile.dart';
import '../../../ops_map/presentation/providers/driver_run_sheet_provider.dart';
import '../../../ops_map/presentation/screens/driver_navigate_screen.dart';
import '../../../notification/presentation/widgets/notification_bell_button.dart';
import '../providers/hub_worker_providers.dart';

/// Unified ops home for the merged hub-worker role (legacy driver+dispatcher).
class HubWorkerHomeScreen extends ConsumerWidget {
  const HubWorkerHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(currentUserProfileProvider);
    final hubAsync = ref.watch(hubWorkerProfileProvider);
    final runSheet = ref.watch(driverRunSheetProvider);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Courier tasks'),
          actions: [
            IconButton(
              icon: const Icon(Icons.qr_code_scanner_rounded),
              tooltip: 'Scan CN',
              onPressed: () => context.push(RoutePaths.hubWorkerScan),
            ),
            IconButton(
              icon: Badge(
                isLabelVisible: runSheet.isNotEmpty,
                label: Text('${runSheet.length}'),
                child: const Icon(Icons.map_outlined),
              ),
              tooltip: 'Route to pickup',
              onPressed: () => context.push(RoutePaths.hubWorkerMap),
            ),
            if (!(Env.useDriverApi && !Env.isSupabaseConfigured))
              const NotificationBellButton(),
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (value) {
                switch (value) {
                  case 'demo':
                    context.push(RoutePaths.hubWorkerDemoDesk);
                  case 'track':
                    context.push(RoutePaths.trackOrder);
                  case 'profile':
                    context.push(RoutePaths.profile);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'demo',
                  child: ListTile(
                    leading: Icon(Icons.add_box_outlined),
                    title: Text('Demo desk'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'track',
                  child: ListTile(
                    leading: Icon(Icons.travel_explore),
                    title: Text('Track order'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'profile',
                  child: ListTile(
                    leading: Icon(Icons.person_outlined),
                    title: Text('Profile'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Pickup', icon: Icon(Icons.upload_outlined)),
              Tab(text: 'Delivery', icon: Icon(Icons.download_outlined)),
            ],
          ),
        ),
        body: profileAsync.when(
          loading: () => const AppLoadingIndicator(),
          error: (e, _) => Center(child: Text('Error: $e')),
          data: (profile) {
            return AppPageBackground(
              child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: GreetingHeader(
                    title: 'Hi, ${profile?.fullName ?? 'Courier'}',
                    subtitle: hubAsync.when(
                      loading: () => 'Loading route…',
                      error: (_, __) => Env.useDriverApi
                          ? 'Could not load driver profile from API'
                          : 'Hub profile missing — run 011_hub_workers.sql + demo_staff.sql',
                      data: (hub) {
                        if (hub == null) {
                          return Env.useDriverApi
                              ? 'No t_driver row — run sql/002_driver_mobile_api.sql'
                              : 'No hub_workers row for this account.';
                        }
                        final zones = hub.preferredZones.isEmpty
                            ? 'any zone'
                            : hub.preferredZones
                                .map(DemoZones.labelOf)
                                .join(', ');
                        return Env.useDriverApi
                            ? 'Branch ${hub.hubId} · $zones'
                            : 'Preferred zones: $zones';
                      },
                    ),
                    trailing: FilledButton.tonalIcon(
                      onPressed: () => context.push(RoutePaths.hubWorkerScan),
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                      label: const Text('Scan'),
                    ),
                  ),
                ),
                if (runSheet.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: ActionTile(
                      icon: Icons.alt_route_rounded,
                      title:
                          '${runSheet.length} stop${runSheet.length == 1 ? '' : 's'} on route',
                      subtitle:
                          'Next: CN ${runSheet.first.cnNo} · ${runSheet.first.typeLabel}',
                      onTap: () => context.push(RoutePaths.hubWorkerMap),
                      color: Theme.of(context).colorScheme.secondary,
                    ),
                  ),
                const Expanded(
                  child: TabBarView(
                    children: [
                      _TaskList(type: DriverTaskType.pickup),
                      _TaskList(type: DriverTaskType.delivery),
                    ],
                  ),
                ),
              ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _TaskList extends ConsumerWidget {
  const _TaskList({required this.type});

  final DriverTaskType type;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasksAsync = type == DriverTaskType.pickup
        ? ref.watch(hubPickupTasksProvider)
        : ref.watch(hubDeliveryTasksProvider);
    final runSheet = ref.watch(driverRunSheetProvider);
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: () async {
        if (type == DriverTaskType.pickup) {
          await refreshAndWait(ref, hubPickupTasksProvider.future);
        } else {
          await refreshAndWait(ref, hubDeliveryTasksProvider.future);
        }
      },
      child: tasksAsync.when(
        loading: () => const AppLoadingIndicator(message: 'Loading tasks...'),
        error: (e, _) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              Env.useDriverApi
                  ? '$e\n\nCheck DRIVER_API_URL in .env and that PHP /api/health is up.'
                  : '$e\n\nRun 011_hub_workers.sql then demo_staff.sql, '
                      'and sign in as hub.kk@iposb.demo.',
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ],
        ),
        data: (tasks) {
          if (tasks.isEmpty) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                EmptyState(
                  icon: type == DriverTaskType.pickup
                      ? Icons.inventory_2_outlined
                      : Icons.local_shipping_outlined,
                  title: type == DriverTaskType.pickup
                      ? 'No pickup jobs yet'
                      : 'No delivery jobs yet',
                  message: Env.useDriverApi
                      ? 'Use Demo desk to create a CN and assign it to yourself.'
                      : type == DriverTaskType.pickup
                          ? 'New customer shipments will appear here.'
                          : 'Delivery jobs appear after the parcel reaches the station.',
                  action: Env.useDriverApi
                      ? FilledButton.tonalIcon(
                          onPressed: () =>
                              context.push(RoutePaths.hubWorkerDemoDesk),
                          icon: const Icon(Icons.add_box_outlined),
                          label: const Text('Open Demo desk'),
                        )
                      : null,
                ),
              ],
            );
          }

          return ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: tasks.length,
            itemBuilder: (context, index) {
              final task = tasks[index];
              final stopId = DriverRouteStop.fromTask(task).id;
              final stopIndex =
                  runSheet.indexWhere((s) => s.id == stopId);
              return DriverTaskTile(
                task: task,
                routeStopNumber: stopIndex >= 0 ? stopIndex + 1 : null,
                onTap: () => context.push(
                  RoutePaths.hubWorkerTaskDetail(task.id),
                ),
                onToggleRoute: () {
                  ref.read(driverRunSheetProvider.notifier).toggleTask(task);
                },
                onRoute: () => context.push(
                  RoutePaths.hubWorkerNavigate,
                  extra: DriverNavigateArgs.fromTask(task),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
