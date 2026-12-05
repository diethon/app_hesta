import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../devices/data/device_providers.dart';
import '../../devices/domain/device.dart';
import '../data/perception_client.dart';
import '../domain/perception_models.dart';
import 'ai_common.dart';
import 'camera_ai_actions.dart';

class MonitorPageData {
  const MonitorPageData({
    required this.status,
    required this.alerts,
    required this.camera,
  });

  final MonitorStatus status;
  final List<MonitorAlert> alerts;
  final AiCamera camera;
}

final monitorPageProvider = FutureProvider.autoDispose<MonitorPageData>((
  ref,
) async {
  final client = ref.watch(perceptionClientProvider);
  final results = await Future.wait([
    client.monitorStatus(),
    client.monitorAlerts(limit: 30),
    client.camera('tv_room', log: 0),
  ]);
  return MonitorPageData(
    status: results[0] as MonitorStatus,
    alerts: results[1] as List<MonitorAlert>,
    camera: results[2] as AiCamera,
  );
});

/// "Giám sát con chơi game, xem TV": bật / tắt giám sát, số phút cho phép, trạng thái trực tiếp,
/// lịch sử báo cáo và tắt TV / máy tính từ xa.
class ScreenMonitorScreen extends ConsumerWidget {
  const ScreenMonitorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AiPage<MonitorPageData>(
      title: 'Giám sát con',
      subtitle: 'Chơi game, xem TV',
      provider: monitorPageProvider,
      refreshEvery: const Duration(seconds: 2),
      builder: (context, data) => [
        _ModeCard(data: data),
        const SizedBox(height: AppSpacing.md),
        _LiveCard(data: data),
        const AiSectionHeader(title: 'Giới hạn liên tục'),
        _LimitsCard(settings: data.status.settings),
        const AiSectionHeader(title: 'Tắt từ xa'),
        const _PowerOffCard(),
        AiSectionHeader(
          title: 'Báo cáo đã gửi',
          trailing: Text(
            '${data.alerts.length}',
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ),
        if (data.alerts.isEmpty)
          const AiInfoCard(
            icon: Icons.notifications_none_rounded,
            text:
                'Chưa có báo cáo. Khi con xem TV hoặc ngồi máy tính liên tục quá số phút '
                'đã đặt, báo cáo sẽ hiện ở đây kèm nút tắt thiết bị.',
          )
        else
          AiGroupCard(rows: [for (final a in data.alerts) _AlertRow(alert: a)]),
      ],
    );
  }
}

class _ModeCard extends ConsumerStatefulWidget {
  const _ModeCard({required this.data});

  final MonitorPageData data;

  @override
  ConsumerState<_ModeCard> createState() => _ModeCardState();
}

class _ModeCardState extends ConsumerState<_ModeCard> {
  bool _busy = false;

  Future<void> _toggle() async {
    final client = ref.read(perceptionClientProvider);
    final active = widget.data.status.settings.active;
    final cam = widget.data.camera;
    setState(() => _busy = true);
    await aiRun(context, () async {
      if (!active && !cam.running) {
        await client.startCamera('tv_room', dryRun: ref.read(aiDryRunProvider));
      }
      await client.updateMonitor(active: !active);
    }, success: active ? 'Đã tắt giám sát' : 'Đã bật giám sát');
    if (!mounted) return;
    setState(() => _busy = false);
    ref.invalidate(monitorPageProvider);
  }

  Future<void> _startCamera() async {
    setState(() => _busy = true);
    await aiRun(
      context,
      () => ref
          .read(perceptionClientProvider)
          .startCamera('tv_room', dryRun: ref.read(aiDryRunProvider)),
      success: 'Đã bật Camera giám sát',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    ref.invalidate(monitorPageProvider);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = widget.data.status.settings;
    final cam = widget.data.camera;
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.6);
    return GlassContainer(
      radius: AppRadius.card,
      active: s.active,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                s.active ? Icons.shield_rounded : Icons.shield_outlined,
                size: 30,
                color: s.active ? aiRunningColor : muted,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.active ? 'ĐANG GIÁM SÁT' : 'KHÔNG GIÁM SÁT',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: s.active ? aiRunningColor : null,
                      ),
                    ),
                    Text(
                      s.active && s.since != null
                          ? 'Bắt đầu lúc ${clockText(s.since)}'
                          : 'Chỉ đếm thời gian khi bật giám sát',
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              AiStatusDot(
                label: cam.running
                    ? 'Camera giám sát đang chạy'
                    : 'Camera giám sát đã dừng',
                color: cam.running ? aiRunningColor : aiWarnColor,
              ),
              const Spacer(),
              if (!cam.running)
                TextButton(
                  onPressed: _busy ? null : _startCamera,
                  child: const Text('Bật camera'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: s.active
                    ? theme.colorScheme.error
                    : AppColors.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
              ),
              onPressed: _busy ? null : _toggle,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(
                      s.active ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    ),
              label: Text(s.active ? 'Tắt giám sát' : 'Bật giám sát'),
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveCard extends StatelessWidget {
  const _LiveCard({required this.data});

  final MonitorPageData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final live = data.status.live;
    final s = data.status.settings;
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.6);
    if (!live.available || live.stale) {
      return const AiInfoCard(
        icon: Icons.videocam_off_rounded,
        text:
            'Chưa có trạng thái trực tiếp: Camera giám sát chưa chạy. Bật camera để xem '
            'có ai đang xem TV / ngồi máy tính.',
      );
    }
    final tvText = switch (live.tv) {
      'ON' => 'TV đang bật',
      'OFF' => 'TV đang tắt',
      'CAMERA_ON_TV' => 'Camera gắn trên TV',
      _ => 'Không thấy TV',
    };
    return GlassContainer(
      radius: AppRadius.card,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Trực tiếp', style: theme.textTheme.titleSmall),
              const Spacer(),
              Text(
                'cập nhật ${timeAgo(live.updatedAt)}',
                style: theme.textTheme.labelSmall?.copyWith(color: muted),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              GlassStatusPill(
                icon: Icons.person_rounded,
                value: '${live.people}',
                label: 'người',
                color: live.people > 0 ? aiRunningColor : null,
              ),
              GlassStatusPill(
                icon: Icons.tv_rounded,
                label: tvText,
                color: live.tv == 'ON' ? AppColors.orbViolet : null,
              ),
              GlassStatusPill(
                icon: Icons.computer_rounded,
                value: '${live.computers}',
                label: live.computerInUse
                    ? 'máy tính · có người ngồi'
                    : 'máy tính',
                color: live.computerInUse ? AppColors.orbAzure : null,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          _Progress(
            icon: Icons.tv_rounded,
            label: 'Xem TV',
            seconds: live.continuousSeconds,
            limitMinutes: s.tvMinutes,
            counting: live.counting,
            today: live.todaySeconds,
            color: AppColors.orbViolet,
          ),
          const SizedBox(height: AppSpacing.md),
          _Progress(
            icon: Icons.computer_rounded,
            label: 'Chơi máy tính',
            seconds: live.computerContinuousSeconds,
            limitMinutes: s.computerMinutes,
            counting: live.computerCounting,
            today: live.computerTodaySeconds,
            color: AppColors.orbAzure,
          ),
        ],
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({
    required this.icon,
    required this.label,
    required this.seconds,
    required this.limitMinutes,
    required this.counting,
    required this.today,
    required this.color,
  });

  final IconData icon;
  final String label;
  final double seconds;
  final double limitMinutes;
  final bool counting;
  final double today;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final limit = limitMinutes * 60;
    final ratio = limit <= 0 ? 0.0 : (seconds / limit).clamp(0.0, 1.0);
    final over = limit > 0 && seconds >= limit;
    final barColor = over ? theme.colorScheme.error : color;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: barColor),
            const SizedBox(width: 6),
            Text(label, style: theme.textTheme.labelMedium),
            if (counting) ...[
              const SizedBox(width: 6),
              const AiStatusDot(label: 'đang đếm', color: aiRunningColor),
            ],
            const Spacer(),
            Text(
              '${formatDuration(seconds)} / ${formatNumber(limitMinutes)} phút',
              style: theme.textTheme.labelMedium?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
                color: over ? theme.colorScheme.error : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 8,
            color: barColor,
            backgroundColor: barColor.withValues(alpha: 0.15),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Hôm nay: ${formatMinutesText(today)}',
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
          ),
        ),
      ],
    );
  }
}

class _LimitsCard extends ConsumerStatefulWidget {
  const _LimitsCard({required this.settings});

  final MonitorSettings settings;

  @override
  ConsumerState<_LimitsCard> createState() => _LimitsCardState();
}

class _LimitsCardState extends ConsumerState<_LimitsCard> {
  late double _tv = widget.settings.tvMinutes;
  late double _computer = widget.settings.computerMinutes;
  late double _repeat = widget.settings.repeatMinutes;
  bool _dirty = false;
  bool _saving = false;

  @override
  void didUpdateWidget(covariant _LimitsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dirty) {
      _tv = widget.settings.tvMinutes;
      _computer = widget.settings.computerMinutes;
      _repeat = widget.settings.repeatMinutes;
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final ok = await aiRun(
      context,
      () => ref
          .read(perceptionClientProvider)
          .updateMonitor(
            tvMinutes: _tv,
            computerMinutes: _computer,
            repeatMinutes: _repeat,
          ),
      success: 'Đã lưu — camera áp dụng ngay',
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok) _dirty = false;
    });
    ref.invalidate(monitorPageProvider);
  }

  void _set(void Function() fn) => setState(() {
    fn();
    _dirty = true;
  });

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      radius: AppRadius.card,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.xs,
        AppSpacing.sm,
      ),
      child: Column(
        children: [
          AiMinutesField(
            label: 'Báo khi xem TV liên tục quá',
            value: _tv,
            onChanged: (v) => _set(() => _tv = v),
          ),
          AiMinutesField(
            label: 'Báo khi ngồi máy tính liên tục quá',
            value: _computer,
            onChanged: (v) => _set(() => _computer = v),
          ),
          AiMinutesField(
            label: 'Nhắc lại mỗi (0 = chỉ báo 1 lần)',
            value: _repeat,
            min: 0,
            onChanged: (v) => _set(() => _repeat = v),
          ),
          if (_dirty)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Đang lưu...' : 'Lưu cài đặt'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

Future<void> confirmPowerOff(
  BuildContext context,
  WidgetRef ref,
  String device,
) async {
  final name = device == 'computer' ? 'máy tính' : 'TV';
  final ok = await aiConfirm(
    context,
    title: 'Tắt $name?',
    message: device == 'computer'
        ? 'Gửi lệnh tắt tới máy tính của con (cần agent trên máy tính nhận lệnh).'
        : 'Gửi lệnh tắt TV.',
    confirmLabel: 'Tắt $name',
    destructive: true,
  );
  if (!ok || !context.mounted) return;
  if (device == 'tv') {
    await _powerOffTv(context, ref);
    return;
  }
  try {
    final msg = await ref.read(perceptionClientProvider).powerOff(device);
    if (context.mounted) aiToast(context, msg);
  } on PerceptionException catch (e) {
    if (context.mounted) {
      aiToast(
        context,
        e.statusCode == 409
            ? 'Chưa cấu hình id thiết bị $name (config.yaml home.devices) — ${e.message}'
            : e.message,
      );
    }
  }
}

/// Tắt TV bằng đúng lệnh của nút nguồn ở màn hình thiết bị (TvRemotePanel / _PowerButton): app gửi
/// thẳng `DeviceCommand(isOn: false)` tới backend, không đi qua perception service. Lỗi (vd TV ngoại
/// tuyến) hiện bằng thông báo chung của DevicesController, giống màn hình thiết bị.
Future<void> _powerOffTv(BuildContext context, WidgetRef ref) async {
  final controller = ref.read(devicesControllerProvider.notifier);
  var devices = ref.read(devicesControllerProvider).valueOrNull;
  if (devices == null) {
    // Danh sách thiết bị chưa tải (chưa mở màn hình thiết bị lần nào): tải rồi mới tìm TV.
    await controller.refresh();
    if (!context.mounted) return;
    devices = ref.read(devicesControllerProvider).valueOrNull ?? const <Device>[];
  }
  final tvs = devices.where((d) => d.type == DeviceType.tv).toList();
  if (tvs.isEmpty) {
    aiToast(context, 'Không tìm thấy TV trong danh sách thiết bị của nhà');
    return;
  }
  // Nhiều TV: ưu tiên TV đang bật.
  final tv = tvs.firstWhere((d) => d.isOn, orElse: () => tvs.first);
  aiToast(context, 'Đang tắt ${tv.name}…');
  await controller.updateDevice(tv.id, const DeviceCommand(isOn: false));
}

class _PowerOffCard extends ConsumerWidget {
  const _PowerOffCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => confirmPowerOff(context, ref, 'tv'),
            icon: const Icon(Icons.tv_off_rounded),
            label: const Text('Tắt TV'),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => confirmPowerOff(context, ref, 'computer'),
            icon: const Icon(Icons.power_settings_new_rounded),
            label: const Text('Tắt máy tính'),
          ),
        ),
      ],
    );
  }
}

class _AlertRow extends ConsumerWidget {
  const _AlertRow({required this.alert});

  final MonitorAlert alert;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AiRow(
      icon: alert.isComputer ? Icons.computer_rounded : Icons.tv_rounded,
      iconColor: Theme.of(context).colorScheme.error,
      title: alert.message.isNotEmpty
          ? alert.message
          : '${alert.isComputer ? 'Ngồi máy tính' : 'Xem TV'} '
                '${formatDuration(alert.watchedSeconds)}',
      subtitle:
          '${clockText(alert.time)} · giới hạn ${formatNumber(alert.thresholdMinutes)} phút',
      trailing: alert.canPowerOff
          ? IconButton(
              tooltip: alert.isComputer ? 'Tắt máy tính' : 'Tắt TV',
              onPressed: () => confirmPowerOff(context, ref, alert.device),
              icon: const Icon(Icons.power_settings_new_rounded),
            )
          : null,
    );
  }
}
