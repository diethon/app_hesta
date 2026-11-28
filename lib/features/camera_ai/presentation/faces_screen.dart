import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/glass/glass.dart';
import '../data/perception_client.dart';
import '../domain/perception_models.dart';
import 'ai_common.dart';
import 'camera_ai_actions.dart';
import 'mjpeg_view.dart';

/// Khuôn mặt người nhà (gallery trên máy perception): dùng cho camera cửa chính và phòng con.
class FacesScreen extends ConsumerWidget {
  const FacesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AiPage<FaceOverview>(
      title: 'Khuôn mặt',
      subtitle: 'Cửa chính · Phòng con',
      provider: facesProvider,
      refreshEvery: const Duration(seconds: 3),
      actions: [
        GlassIconButton(
          icon: Icons.person_add_alt_1_rounded,
          tooltip: 'Đăng ký khuôn mặt mới',
          onTap: () => enrollFaceFlow(context, ref),
        ),
      ],
      builder: (context, data) => faceAiWidgets(context, ref, data),
    );
  }
}

/// Nội dung quản lý khuôn mặt (dùng ở trang Khuôn mặt và Cài đặt → Vân tay & khuôn mặt).
List<Widget> faceAiWidgets(
  BuildContext context,
  WidgetRef ref,
  FaceOverview data, {
  bool showInfo = true,
}) {
  return [
    if (data.enroll.running) ...[
      _EnrollingCard(enroll: data.enroll),
      const SizedBox(height: AppSpacing.md),
    ],
    if (showInfo)
      const AiInfoCard(
        icon: Icons.privacy_tip_outlined,
        text:
            'Đăng ký bằng camera RealSense D455 (có chống giả mạo). Chỉ lưu đặc trưng khuôn mặt, không lưu '
            'ảnh. Khi đăng ký, hình camera hiện ngay trong app kèm hướng dẫn: nhìn thẳng, quay trái, quay phải.',
      ),
    AiSectionHeader(
      title: 'Đã đăng ký',
      trailing: Text(
        '${data.faces.length}',
        style: Theme.of(context).textTheme.labelSmall,
      ),
    ),
    AiGroupCard(
      rows: [
        for (final f in data.faces)
          AiRow(
            icon: Icons.face_rounded,
            title: f.name,
            subtitle:
                '${f.samples} mẫu đăng ký'
                '${f.learnedSamples > 0 ? ' · tự học thêm ${f.learnedSamples}' : ''}'
                '${f.trainedAt != null ? ' · ${clockText(f.trainedAt)}' : ''}',
            trailing: PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'again') {
                  await enrollFaceFlow(context, ref, name: f.name);
                } else if (v == 'delete') {
                  final ok = await aiConfirm(
                    context,
                    title: 'Xoá khuôn mặt của ${f.name}?',
                    message:
                        'Camera cửa chính và phòng con sẽ không nhận ra ${f.name} nữa.',
                    confirmLabel: 'Xoá',
                    destructive: true,
                  );
                  if (!ok || !context.mounted) return;
                  await aiRun(
                    context,
                    () => ref.read(perceptionClientProvider).deleteFace(f.id),
                    success: 'Đã xoá. Camera đang chạy cần bật lại để áp dụng',
                  );
                  ref.invalidate(facesProvider);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'again', child: Text('Đăng ký lại')),
                PopupMenuItem(value: 'delete', child: Text('Xoá')),
              ],
            ),
          ),
        AiRow(
          icon: Icons.person_add_alt_1_rounded,
          title: data.faces.isEmpty
              ? 'Đăng ký khuôn mặt đầu tiên'
              : 'Đăng ký khuôn mặt mới',
          subtitle: 'Đứng trước camera D455 khoảng 15 giây',
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: data.enroll.running
              ? null
              : () => enrollFaceFlow(context, ref),
        ),
      ],
    ),
  ];
}

/// Đang đăng ký: hình camera (có hướng dẫn quay mặt) chạy ngay trong app.
class _EnrollingCard extends ConsumerWidget {
  const _EnrollingCard({required this.enroll});

  final AiCamera enroll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final name = enroll.options['name'] ?? '';
    final url = ref.watch(perceptionClientProvider).streamUrl('enroll');
    return GlassContainer(
      active: true,
      radius: AppRadius.card,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  'Đang đăng ký khuôn mặt $name — làm theo hướng dẫn trên hình',
                  style: theme.textTheme.titleSmall,
                ),
              ),
              TextButton(
                onPressed: () => showCameraLog(context, enroll),
                child: const Text('Nhật ký'),
              ),
              TextButton(
                onPressed: () async {
                  await aiRun(
                    context,
                    () =>
                        ref.read(perceptionClientProvider).stopCamera('enroll'),
                    success: 'Đã huỷ đăng ký',
                  );
                  ref.invalidate(facesProvider);
                },
                child: const Text('Huỷ'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: MjpegView(url: url),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Mục khuôn mặt trong Cài đặt → Vân tay & khuôn mặt (tự làm mới để thấy tiến độ đăng ký).
class FaceAiSettingsSection extends ConsumerStatefulWidget {
  const FaceAiSettingsSection({super.key});

  @override
  ConsumerState<FaceAiSettingsSection> createState() =>
      _FaceAiSettingsSectionState();
}

class _FaceAiSettingsSectionState extends ConsumerState<FaceAiSettingsSection> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted) ref.invalidate(facesProvider);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(facesProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: async.when(
        skipLoadingOnRefresh: true,
        loading: () => const [
          AiSectionHeader(title: 'Khuôn mặt (camera D455)'),
          Center(child: CircularProgressIndicator()),
        ],
        error: (e, _) => [
          const AiSectionHeader(title: 'Khuôn mặt (camera D455)'),
          AiInfoCard(
            icon: Icons.videocam_off_rounded,
            text:
                '$e. Bật máy chủ camera AI (perception service) để đăng ký khuôn mặt.',
          ),
        ],
        data: (data) => [
          const AiSectionHeader(title: 'Khuôn mặt (camera D455)'),
          ...faceAiWidgets(context, ref, data, showInfo: false),
        ],
      ),
    );
  }
}

/// Hỏi tên + camera dùng để đăng ký rồi mở chế độ đăng ký trên máy perception.
Future<void> enrollFaceFlow(
  BuildContext context,
  WidgetRef ref, {
  String? name,
}) async {
  final controller = TextEditingController(text: name ?? '');
  var camera = 'front_door';
  final again = name != null;
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(again ? 'Đăng ký lại $name' : 'Đăng ký khuôn mặt'),
        // Cuộn được để bàn phím bật lên không báo "overflowed".
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!again)
                TextField(
                  controller: controller,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Tên người',
                    hintText: 'VD: Bin, Bố, Mẹ',
                  ),
                ),
              const SizedBox(height: AppSpacing.md),
              const Text('Dùng camera'),
              RadioGroup<String>(
                groupValue: camera,
                onChanged: (v) => setState(() => camera = v ?? camera),
                child: const Column(
                  children: [
                    RadioListTile(
                      value: 'front_door',
                      title: Text('Camera cửa chính'),
                      contentPadding: EdgeInsets.zero,
                    ),
                    RadioListTile(
                      value: 'kid_room',
                      title: Text('Camera phòng con'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Bắt đầu'),
          ),
        ],
      ),
    ),
  );
  final person = controller.text.trim();
  disposeAfterDialog([controller]);
  if (result != true || !context.mounted) return;
  if (person.isEmpty) {
    aiToast(context, 'Vui lòng nhập tên người cần đăng ký');
    return;
  }
  final client = ref.read(perceptionClientProvider);
  try {
    await client.enrollFace(person, camera: camera, overwrite: again);
  } on PerceptionException catch (e) {
    if (e.statusCode != 409 || !context.mounted) {
      if (context.mounted) aiToast(context, e.message);
      return;
    }
    final overwrite = await aiConfirm(
      context,
      title: '$person đã đăng ký',
      message: 'Đăng ký lại (ghi đè khuôn mặt cũ)?',
      confirmLabel: 'Đăng ký lại',
    );
    if (!overwrite || !context.mounted) return;
    final ok = await aiRun(
      context,
      () => client.enrollFace(person, camera: camera, overwrite: true),
    );
    if (!ok) return;
  }
  ref.invalidate(facesProvider);
  if (context.mounted) {
    aiToast(context, 'Đã mở camera trên máy tính — $person nhìn vào camera');
  }
}
