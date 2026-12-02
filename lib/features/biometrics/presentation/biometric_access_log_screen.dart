import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/state_views.dart';
import '../../gesture/presentation/gesture_common.dart';
import '../data/biometric_providers.dart';
import '../domain/biometric_models.dart';
import 'biometric_widgets.dart';
import '../../../core/widgets/app_pull_to_refresh.dart';

/// Lịch sử mở cửa bằng vân tay / khuôn mặt và người lạ trước camera.
class BiometricAccessLogScreen extends ConsumerWidget {
  const BiometricAccessLogScreen({required this.homeId, super.key});

  final String homeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logs = ref.watch(biometricAccessLogsProvider(homeId));
    return BiometricScaffold(
      title: 'Lịch sử mở cửa',
      subtitle: 'Vân tay & khuôn mặt',
      body: logs.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          message: e.toString(),
          onRetry: () => ref.invalidate(biometricAccessLogsProvider(homeId)),
        ),
        data: (items) => AppPullToRefresh(
          onRefresh: () async =>
              ref.invalidate(biometricAccessLogsProvider(homeId)),
          child: items.isEmpty
              ? ListView(
                  children: const [
                    SizedBox(height: 120),
                    EmptyView(
                      message: 'Chưa có lần mở cửa nào',
                      icon: Icons.history_rounded,
                    ),
                  ],
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screen,
                    AppSpacing.md,
                    AppSpacing.screen,
                    AppSpacing.navClearance,
                  ),
                  children: [
                    GestureGroupCard(
                      rows: [for (final log in items) _row(context, log)],
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, BiometricAccessLog log) {
    final theme = Theme.of(context);
    final (label, color) = switch (log.result.toUpperCase()) {
      'UNLOCKED' => ('Mở cửa', Colors.green.shade600),
      'RECOGNIZED' => ('Nhận diện', theme.colorScheme.primary),
      'UNKNOWN_PERSON' => ('Người lạ', Colors.orange.shade700),
      'REJECTED' => ('Từ chối', theme.colorScheme.error),
      'LOCKOUT' => ('Tạm khóa', theme.colorScheme.error),
      _ => ('Lỗi', theme.colorScheme.error),
    };
    final who =
        log.personLabel ??
        (log.result.toUpperCase() == 'UNKNOWN_PERSON'
            ? 'Không rõ'
            : 'Không khớp');
    return GestureTargetRow(
      icon: log.isFace ? Icons.face_rounded : Icons.fingerprint_rounded,
      title: who,
      subtitle: [
        log.isFace ? 'Khuôn mặt' : 'Vân tay',
        formatAgo(log.createdAt),
        if (log.detail != null) log.detail!,
      ].join(' · '),
      chip: BiometricStatusPill(label: label, color: color),
    );
  }
}
