import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/glass/glass.dart';
import '../data/perception_client.dart';
import '../domain/perception_models.dart';
import 'ai_common.dart';
import 'camera_ai_actions.dart';

/// Garage: biển số được phép vào (tự mở cửa garage) và lịch sử xe ra vào.
class GarageScreen extends ConsumerWidget {
  const GarageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AiPage<GarageOverview>(
      title: 'Garage',
      subtitle: 'Nhận diện biển số',
      provider: garageProvider,
      refreshEvery: const Duration(seconds: 4),
      actions: [
        GlassIconButton(
          icon: Icons.add_rounded,
          tooltip: 'Thêm biển số',
          onTap: () => _addPlate(context, ref),
        ),
      ],
      builder: (context, data) => [
        _GarageCameraCard(data: data),
        AiSectionHeader(
          title: 'Xe được vào',
          trailing: Text(
            '${data.plates.length}',
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ),
        if (data.plates.isEmpty)
          AiInfoCard(
            icon: Icons.directions_car_filled_outlined,
            text:
                'Chưa có biển số nào. Bấm + để thêm, ví dụ 30A-123.45 '
                '(biển 2 dòng nhập liền: 29B1-123.45).',
          )
        else
          AiGroupCard(
            rows: [
              for (final p in data.plates)
                AiRow(
                  icon: Icons.directions_car_rounded,
                  title: p.display,
                  subtitle: p.owner.isEmpty ? 'Chưa ghi chủ xe' : p.owner,
                  trailing: IconButton(
                    tooltip: 'Xoá',
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () async {
                      final ok = await aiConfirm(
                        context,
                        title: 'Xoá biển số ${p.display}?',
                        message: 'Xe này sẽ không được tự mở cửa garage nữa.',
                        confirmLabel: 'Xoá',
                        destructive: true,
                      );
                      if (!ok || !context.mounted) return;
                      await aiRun(
                        context,
                        () => ref
                            .read(perceptionClientProvider)
                            .removePlate(p.plate),
                        success: 'Đã xoá ${p.display}',
                      );
                      ref.invalidate(garageProvider);
                    },
                  ),
                ),
            ],
          ),
        const AiSectionHeader(title: 'Lịch sử xe ra vào'),
        if (data.events.isEmpty)
          const AiInfoCard(
            icon: Icons.history_rounded,
            text: 'Chưa có xe nào được camera Garage xác nhận.',
          )
        else
          AiGroupCard(rows: [for (final e in data.events) _EventRow(event: e)]),
      ],
    );
  }

  static Future<void> _addPlate(BuildContext context, WidgetRef ref) async {
    final plate = TextEditingController();
    final owner = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        String? error;
        return StatefulBuilder(
          builder: (ctx, setState) => AlertDialog(
            title: const Text('Thêm xe được vào'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: plate,
                    autofocus: true,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      labelText: 'Biển số',
                      hintText: '30A-123.45',
                      errorText: error,
                    ),
                  ),
                  TextField(
                    controller: owner,
                    decoration: const InputDecoration(
                      labelText: 'Chủ xe',
                      hintText: 'Bố, Mẹ, khách...',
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
                onPressed: () async {
                  try {
                    await ref
                        .read(perceptionClientProvider)
                        .addPlate(plate.text, owner.text);
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  } on PerceptionException catch (e) {
                    setState(() => error = e.message);
                  }
                },
                child: const Text('Thêm'),
              ),
            ],
          ),
        );
      },
    );
    disposeAfterDialog([plate, owner]);
    if (saved == true) {
      ref.invalidate(garageProvider);
      if (context.mounted) aiToast(context, 'Đã thêm biển số');
    }
  }
}

class _GarageCameraCard extends ConsumerStatefulWidget {
  const _GarageCameraCard({required this.data});

  final GarageOverview data;

  @override
  ConsumerState<_GarageCameraCard> createState() => _GarageCameraCardState();
}

class _GarageCameraCardState extends ConsumerState<_GarageCameraCard> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String success) async {
    setState(() => _busy = true);
    await aiRun(context, action, success: success);
    if (!mounted) return;
    setState(() => _busy = false);
    ref.invalidate(garageProvider);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cam = widget.data.camera;
    final client = ref.read(perceptionClientProvider);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.6);
    return GlassContainer(
      radius: AppRadius.card,
      active: cam.running,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                Icons.garage_rounded,
                color: cam.running ? aiRunningColor : theme.colorScheme.primary,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(cam.name, style: theme.textTheme.labelMedium),
                    Text(
                      '${cam.running ? 'Đang chạy' : 'Đã dừng'} · ${cam.sourceLabel}',
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ],
                ),
              ),
              if (_busy)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                GlassToggle(
                  value: cam.running,
                  onChanged: (on) => _run(
                    () => on
                        ? client.startCamera(
                            'garage',
                            dryRun: ref.read(aiDryRunProvider),
                          )
                        : client.stopCamera('garage'),
                    on ? 'Đã bật camera Garage' : 'Đã dừng camera Garage',
                  ),
                ),
            ],
          ),
          const Divider(height: AppSpacing.lg),
          Row(
            children: [
              Icon(
                widget.data.antiSpoof
                    ? Icons.verified_user_rounded
                    : Icons.gpp_maybe_rounded,
                color: widget.data.antiSpoof
                    ? aiRunningColor
                    : AppColors.auroraWarning,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Chống giả mạo biển số',
                      style: theme.textTheme.labelMedium,
                    ),
                    Text(
                      widget.data.antiSpoof
                          ? 'BẬT: dùng RealSense D455 — ảnh in / màn hình không mở được cửa'
                          : 'TẮT (demo): dùng webcam — ảnh biển số vẫn mở được cửa',
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ],
                ),
              ),
              GlassToggle(
                value: widget.data.antiSpoof,
                onChanged: _busy
                    ? null
                    : (v) => _run(
                        () => client.setAntiSpoof(v),
                        v ? 'Đã bật chống giả mạo' : 'Đã tắt chống giả mạo',
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event});

  final PlateEvent event;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (label, color, icon) = switch (event.verdict) {
      PlateVerdict.opened => (
        'Đã mở cửa',
        aiRunningColor,
        Icons.lock_open_rounded,
      ),
      PlateVerdict.allowed => (
        'Được phép',
        AppColors.orbAzure,
        Icons.check_circle_rounded,
      ),
      PlateVerdict.spoof => (
        'Nghi giả mạo',
        theme.colorScheme.error,
        Icons.gpp_bad_rounded,
      ),
      PlateVerdict.unknown => (
        'Xe lạ',
        AppColors.auroraWarning,
        Icons.help_outline_rounded,
      ),
    };
    return AiRow(
      icon: icon,
      iconColor: color,
      title: event.display.isEmpty ? '—' : event.display,
      subtitle: [
        clockText(event.time),
        if (event.owner.isNotEmpty) event.owner,
      ].join(' · '),
      trailing: AiStatusDot(label: label, color: color),
    );
  }
}
