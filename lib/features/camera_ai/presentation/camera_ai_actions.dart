import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../data/perception_client.dart';
import '../domain/perception_models.dart';
import 'ai_common.dart';

/// Chạy thử: camera nhận diện nhưng không gửi lệnh mở cửa / điều khiển thiết bị.
final aiDryRunProvider = StateProvider<bool>((ref) => false);

IconData cameraModeIcon(String mode) => switch (mode) {
  'gesture' => Icons.back_hand_rounded,
  'door' => Icons.door_front_door_rounded,
  'study' => Icons.menu_book_rounded,
  'garage' => Icons.garage_rounded,
  'tv' => Icons.connected_tv_rounded,
  'face-local' => Icons.face_retouching_natural_rounded,
  _ => Icons.videocam_rounded,
};

/// Trung tâm Camera AI: 5 camera của perception service + các tính năng đi kèm.

/// Màn quản lý đi kèm mỗi chế độ AI (null = không có).
String? cameraManageRoute(String mode) => switch (mode) {
  'tv' => '/camera/monitor',
  'study' => '/camera/study',
  'garage' => '/camera/garage',
  'door' || 'face-local' => '/camera/faces',
  'gesture' => '/profile/settings/gestures',
  _ => null,
};

String cameraManageLabel(String mode) => switch (mode) {
  'tv' => 'Giám sát con',
  'study' => 'Học tập của con',
  'garage' => 'Biển số xe',
  'door' || 'face-local' => 'Khuôn mặt',
  'gesture' => 'Cử chỉ',
  _ => 'Quản lý',
};

/// Bật AI của [cam] (hỏi khi dùng chung camera vật lý, chọn con cho camera phòng con). true = đã bật.
Future<bool> startAiCamera(
  BuildContext context,
  WidgetRef ref,
  AiCamera cam,
  List<AiCamera> all,
) async {
  if (cam.sharedWithRunning.isNotEmpty) {
    final names = all
        .where((c) => cam.sharedWithRunning.contains(c.key))
        .map((c) => c.name)
        .join(', ');
    final ok = await aiConfirm(
      context,
      title: 'Dùng chung camera',
      message:
          '${cam.name} dùng chung ${cam.sourceLabel} với $names. '
          'Bật ${cam.name} sẽ dừng $names.',
      confirmLabel: 'Bật',
    );
    if (!ok || !context.mounted) return false;
  }
  String? child;
  if (cam.mode == 'study') {
    final picked = await pickChild(context, ref);
    if (picked == null) return false;
    child = picked.isEmpty ? null : picked;
  }
  if (!context.mounted) return false;
  final ok = await aiRun(
    context,
    () => ref
        .read(perceptionClientProvider)
        .startCamera(cam.key, child: child, dryRun: ref.read(aiDryRunProvider)),
  );
  ref.invalidate(aiCamerasProvider);
  return ok;
}

Future<bool> stopAiCamera(
  BuildContext context,
  WidgetRef ref,
  AiCamera cam,
) async {
  final ok = await aiRun(
    context,
    () => ref.read(perceptionClientProvider).stopCamera(cam.key),
    success: 'Đã dừng AI: ${cam.name}',
  );
  ref.invalidate(aiCamerasProvider);
  return ok;
}

void openCameraManage(BuildContext context, String mode) {
  final route = cameraManageRoute(mode);
  if (route != null) context.push(route);
}

/// Chọn con để camera phòng con đếm giờ học. '' = đếm cho mọi người, null = huỷ.
Future<String?> pickChild(BuildContext context, WidgetRef ref) async {
  final FaceOverview faces;
  try {
    faces = await ref.read(perceptionClientProvider).faces();
  } on PerceptionException catch (e) {
    if (context.mounted) aiToast(context, e.message);
    return null;
  }
  if (!context.mounted) return null;
  if (faces.faces.isEmpty) {
    aiToast(context, 'Chưa có ai đăng ký khuôn mặt. Vào mục Khuôn mặt trước.');
    return null;
  }
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          const ListTile(
            title: Text('Đếm giờ học cho ai?'),
            subtitle: Text('Camera phòng con chỉ đếm giờ của người được chọn'),
          ),
          for (final f in faces.faces)
            ListTile(
              leading: const Icon(Icons.child_care_rounded),
              title: Text(f.name),
              onTap: () => Navigator.pop(ctx, f.name),
            ),
          ListTile(
            leading: const Icon(Icons.groups_rounded),
            title: const Text('Mọi người đã đăng ký'),
            onTap: () => Navigator.pop(ctx, ''),
          ),
        ],
      ),
    ),
  );
}

/// Nhật ký tiến trình camera (stdout của `python -m app.main`), tự làm mới.
Future<void> showCameraLog(BuildContext context, AiCamera cam) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _CameraLogSheet(camera: cam),
  );
}

class _CameraLogSheet extends ConsumerStatefulWidget {
  const _CameraLogSheet({required this.camera});

  final AiCamera camera;

  @override
  ConsumerState<_CameraLogSheet> createState() => _CameraLogSheetState();
}

class _CameraLogSheetState extends ConsumerState<_CameraLogSheet> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (mounted) ref.invalidate(aiCameraDetailProvider(widget.camera.key));
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final detail = ref.watch(aiCameraDetailProvider(widget.camera.key));
    final cam = detail.valueOrNull ?? widget.camera;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.7,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          AppSpacing.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(cam.name, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              '${cam.purpose} · ${cam.sourceLabel}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: const Color(0xFF16161A),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: cam.log.isEmpty
                    ? const Center(
                        child: Text(
                          'Chưa có nhật ký (camera chưa được bật từ app)',
                          style: TextStyle(color: Colors.white54),
                        ),
                      )
                    : ListView(
                        reverse: true,
                        children: [
                          for (final line in cam.log.reversed)
                            Text(
                              line,
                              style: const TextStyle(
                                color: Color(0xFFD7F5DD),
                                fontFamily: 'monospace',
                                fontSize: 11.5,
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
