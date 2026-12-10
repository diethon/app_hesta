import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/localization/l10n_extensions.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/dashboard_theme.dart';
import '../../../core/widgets/state_views.dart';
import '../data/device_providers.dart';
import 'widgets/device_tile_card.dart';

class DashboardDevicesScreen extends ConsumerWidget {
  const DashboardDevicesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final devices = ref.watch(devicesControllerProvider);
    return DashboardTheme(
      child: DashboardBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(title: const Text('Thiết bị')),
          body: SafeArea(
            child: devices.when(
              data: (items) => items.isEmpty
                  ? Center(child: Text(context.l10n.emptyTitle))
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: DeviceMasonryGrid(
                        devices: items,
                        minColumnWidth: 136,
                        tileHeight: 210,
                        dashboard: true,
                        onOpen: (device) => Navigator.of(context).pop(device),
                      ),
                    ),
              loading: () => const LoadingView(),
              error: (error, _) => ErrorView(
                message: error.toString(),
                onRetry: () =>
                    ref.read(devicesControllerProvider.notifier).load(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
