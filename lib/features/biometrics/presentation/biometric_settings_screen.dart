import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/state_views.dart';
import '../../camera_ai/presentation/faces_screen.dart';
import '../../gesture/presentation/gesture_common.dart';
import '../data/biometric_providers.dart';
import '../domain/biometric_models.dart';
import 'biometric_access_log_screen.dart';
import 'biometric_widgets.dart';
import 'fingerprint_enroll_screen.dart';
import '../../../core/widgets/app_pull_to_refresh.dart';

/// Cài đặt → Vân tay & khuôn mặt: đăng ký / quản lý vân tay của cảm biến cửa và khuôn mặt cho Face AI.
class BiometricSettingsScreen extends ConsumerWidget {
  const BiometricSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(biometricControllerProvider);
    final controller = ref.read(biometricControllerProvider.notifier);
    final overview = state.overview;

    Widget body;
    if (state.isLoading && overview == null) {
      body = const LoadingView();
    } else if (overview == null) {
      body = ErrorView(
        message: state.errorMessage ?? 'Không thể tải vân tay & khuôn mặt.',
        onRetry: controller.load,
      );
    } else {
      body = AppPullToRefresh(
        onRefresh: controller.load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screen,
            AppSpacing.md,
            AppSpacing.screen,
            AppSpacing.navClearance,
          ),
          children: [
            if (state.errorMessage != null) ...[
              GestureErrorBanner(message: state.errorMessage!),
              const SizedBox(height: AppSpacing.sm),
            ],
            if (state.isSaving) ...[
              const LinearProgressIndicator(minHeight: 2),
              const SizedBox(height: AppSpacing.sm),
            ],
            GestureInfoCard(
              icon: overview.canEdit
                  ? Icons.shield_outlined
                  : Icons.lock_outline_rounded,
              text: overview.canEdit
                  ? 'Vân tay được lưu trong cảm biến của cửa. Khuôn mặt đăng ký bằng camera RealSense D455 '
                        '(chỉ lưu đặc trưng, không lưu ảnh). Người đã đăng ký đứng trước camera cửa chính '
                        'hoặc đặt ngón tay lên cảm biến để mở cửa chính.'
                  : 'Chỉ chủ nhà mới được đăng ký vân tay và khuôn mặt; bạn đang xem danh sách hiện tại.',
            ),
            if (overview.doors.isEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              const GestureInfoCard(
                icon: Icons.door_front_door_outlined,
                text:
                    'Nhà chưa có thiết bị cửa (loại DOOR / GATE). Hãy thêm cửa chính trước khi đăng ký vân tay hoặc mở cửa bằng khuôn mặt.',
              ),
            ],
            ..._fingerprintSection(context, ref, overview),
            // Đăng ký khuôn mặt bằng camera D455 (giống trang Camera → Khuôn mặt).
            const FaceAiSettingsSection(),
            const GestureSectionHeader(title: 'Lịch sử'),
            GestureGroupCard(
              rows: [
                GestureTargetRow(
                  icon: Icons.history_rounded,
                  title: 'Lịch sử mở cửa',
                  subtitle: 'Vân tay, khuôn mặt, người lạ trước camera',
                  chip: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _push(
                    context,
                    BiometricAccessLogScreen(homeId: overview.homeId),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          GlassAppBar(
            title: 'Vân tay & khuôn mặt',
            subtitle: 'Mở cửa bằng sinh trắc học',
            onBack: () => Navigator.of(context).maybePop(),
            actions: [
              if (overview != null &&
                  overview.canEdit &&
                  overview.doors.isNotEmpty)
                GlassIconButton(
                  icon: Icons.sync_rounded,
                  tooltip: 'Đồng bộ vân tay với cảm biến',
                  onTap: state.isSaving
                      ? null
                      : () async {
                          var ok = true;
                          for (final door in overview.doors) {
                            ok &= await controller.syncFingerprints(door.id);
                          }
                          if (ok && context.mounted) {
                            gestureToast(
                              context,
                              'Đã yêu cầu cửa gửi danh sách vân tay',
                            );
                            Future<void>.delayed(
                              const Duration(seconds: 2),
                              () => controller.load(silent: true),
                            );
                          }
                        },
                ),
            ],
          ),
          Expanded(child: body),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ fingerprints

  List<Widget> _fingerprintSection(
    BuildContext context,
    WidgetRef ref,
    BiometricOverview overview,
  ) {
    final fingerprints = overview.liveFingerprints;
    return [
      GestureSectionHeader(
        title: 'Vân tay',
        trailing: '${fingerprints.length} vân tay',
      ),
      GestureGroupCard(
        rows: [
          if (fingerprints.isEmpty)
            const GestureTargetRow(
              icon: Icons.fingerprint_rounded,
              title: 'Chưa có vân tay nào',
              subtitle: 'Đăng ký vân tay để mở cửa chính không cần chìa khóa',
              chip: SizedBox.shrink(),
            ),
          for (final fp in fingerprints)
            GestureTargetRow(
              icon: Icons.fingerprint_rounded,
              title: fp.label,
              subtitle: [
                fp.doorName ?? 'Cửa',
                '#${fp.fingerprintId}',
                if (fp.memberName != null) fp.memberName!,
                if (fp.lastUsedAt != null) 'mở cửa ${formatAgo(fp.lastUsedAt)}',
              ].join(' · '),
              chip: fp.status == FingerprintStatus.enrolling
                  ? BiometricStatusPill(
                      label: 'Đang đăng ký',
                      color: Theme.of(context).colorScheme.primary,
                      busy: true,
                    )
                  : BiometricStatusPill(
                      label: 'Hoạt động',
                      color: Colors.green.shade600,
                    ),
              onTap: overview.canEdit
                  ? () => _editFingerprint(context, ref, overview, fp)
                  : null,
            ),
          if (overview.canEdit && overview.doors.isNotEmpty)
            GestureTargetRow(
              icon: Icons.add_circle_outline_rounded,
              title: 'Thêm vân tay',
              subtitle: 'Đặt ngón tay lên cảm biến ở cửa theo hướng dẫn',
              chip: const Icon(Icons.chevron_right_rounded),
              onTap: () =>
                  _push(context, FingerprintEnrollScreen(overview: overview)),
            ),
        ],
      ),
    ];
  }

  Future<void> _editFingerprint(
    BuildContext context,
    WidgetRef ref,
    BiometricOverview overview,
    Fingerprint fp,
  ) async {
    final controller = ref.read(biometricControllerProvider.notifier);
    final name = TextEditingController(text: fp.label);
    String? memberId = fp.userId;
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.screen,
            0,
            AppSpacing.screen,
            MediaQuery.of(sheetContext).viewInsets.bottom + AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Vân tay #${fp.fingerprintId} · ${fp.doorName ?? 'Cửa'}',
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: name,
                maxLength: 100,
                decoration: const InputDecoration(
                  labelText: 'Tên vân tay',
                  counterText: '',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<String?>(
                initialValue: memberId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Thuộc về thành viên',
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Không gắn thành viên'),
                  ),
                  for (final m in overview.members)
                    DropdownMenuItem<String?>(
                      value: m.userId,
                      child: Text(m.fullName),
                    ),
                ],
                onChanged: (v) => setSheet(() => memberId = v),
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                onPressed: () => Navigator.of(sheetContext).pop('save'),
                child: const Text('Lưu'),
              ),
              TextButton.icon(
                onPressed: () => Navigator.of(sheetContext).pop('delete'),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Xóa vân tay khỏi cảm biến'),
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(sheetContext).colorScheme.error,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted || action == null) return;
    if (action == 'save' && name.text.trim().isNotEmpty) {
      if (await controller.renameFingerprint(fp, name.text.trim(), memberId) &&
          context.mounted) {
        gestureToast(context, 'Đã lưu vân tay');
      }
    } else if (action == 'delete') {
      final ok = await gestureConfirm(
        context,
        title: 'Xóa vân tay "${fp.label}"?',
        message:
            'Vân tay sẽ bị xóa khỏi cảm biến và không mở được cửa nữa. Cửa cần đang online.',
        confirmLabel: 'Xóa',
      );
      if (ok && await controller.deleteFingerprint(fp) && context.mounted) {
        gestureToast(context, 'Đã xóa vân tay');
      }
    }
  }

  static void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }
}
