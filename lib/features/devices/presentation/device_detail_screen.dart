import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/localization/l10n_extensions.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/glass_tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/state_views.dart';
import '../../rooms/data/room_providers.dart';
import '../data/device_providers.dart';
import '../domain/device.dart';
import 'device_visuals.dart';
import 'widgets/air_conditioner_controls.dart';
import 'widgets/device_detail_energy.dart';
import 'widgets/device_detail_summary.dart';
import 'widgets/led_rgb_controls.dart';
import 'widgets/tv_remote_panel.dart';

part 'widgets/device_detail_panel.dart';

class DeviceDetailScreen extends ConsumerStatefulWidget {
  const DeviceDetailScreen({
    required this.deviceId,
    this.alignRightOnWide = false,
    super.key,
  });

  final String deviceId;
  final bool alignRightOnWide;

  @override
  ConsumerState<DeviceDetailScreen> createState() => _DeviceDetailScreenState();
}

class _DeviceDetailScreenState extends ConsumerState<DeviceDetailScreen> {
  DeviceUptimeInfo? _uptimeInfo;
  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final notifier = ref.read(devicesControllerProvider.notifier);
      try {
        await notifier.fetchDeviceHealth(widget.deviceId);
      } catch (_) {}
      try {
        final uptime = await notifier.getDeviceUptime(widget.deviceId);
        if (mounted) {
          setState(() => _uptimeInfo = uptime);
        }
      } catch (_) {}
    });
  }

  @override
  Widget build(BuildContext context) {
    final devices = ref.watch(devicesControllerProvider);
    final device = devices.valueOrNull
        ?.where((item) => item.id == widget.deviceId)
        .firstOrNull;
    final panel = device == null
        ? Center(
            child: devices.isLoading
                ? const CircularProgressIndicator()
                : EmptyView(message: context.l10n.emptyTitle),
          )
        : _DeviceDetailPanel(device: device, uptimeInfo: _uptimeInfo);

    final alignRight = widget.alignRightOnWide;
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        final surface = Material(
          color: scheme.surface,
          borderRadius: wide ? BorderRadius.circular(AppRadius.hero) : null,
          clipBehavior: Clip.antiAlias,
          child: panel,
        );
        return Scaffold(
          backgroundColor: wide ? Colors.transparent : scheme.surface,
          body: Stack(
            fit: StackFit.expand,
            children: [
              if (wide)
                ModalBarrier(
                  color: Colors.black54,
                  onDismiss: () => context.pop(),
                  semanticsLabel: MaterialLocalizations.of(
                    context,
                  ).closeButtonTooltip,
                ),
              SafeArea(
                child: wide
                    ? Align(
                        alignment: alignRight
                            ? Alignment.centerRight
                            : Alignment.center,
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: SizedBox(
                            width: alignRight ? 480 : 560,
                            height: alignRight ? double.infinity : 780,
                            child: surface,
                          ),
                        ),
                      )
                    : surface,
              ),
            ],
          ),
        );
      },
    );
  }
}

ThemeData _darkOverlayTheme(BuildContext context) {
  final theme = Theme.of(context);
  if (theme.brightness == Brightness.dark) {
    return theme;
  }
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.auroraAccent,
      brightness: Brightness.dark,
      primary: AppColors.auroraAccent,
    ),
    textTheme: theme.textTheme.apply(
      bodyColor: AppColors.onDark,
      displayColor: AppColors.onDark,
    ),
    splashFactory: NoSplash.splashFactory,
  );
}

void _showEditDeviceConfigSheet(
  BuildContext context,
  WidgetRef ref,
  Device device,
) {
  final nameController = TextEditingController(text: device.name);
  final rooms = ref.read(roomsProvider);
  final validRoomIds = rooms.map((r) => r.id).toSet();
  String? selectedRoomId = validRoomIds.contains(device.roomId)
      ? device.roomId
      : (rooms.isNotEmpty ? rooms.first.id : null);
  String selectedIcon = 'lightbulb';
  bool isSaving = false;

  const iconChoices = <(String, String, IconData)>[
    ('lightbulb', 'Đèn', Icons.lightbulb_outline_rounded),
    ('ac_unit', 'Điều hòa', Icons.ac_unit_rounded),
    ('door_front_door', 'Cổng/Cửa', Icons.door_front_door_outlined),
    ('fan', 'Quạt', Icons.air_rounded),
    ('sensors', 'Cảm biến', Icons.sensors_rounded),
    ('tv', 'TV', Icons.tv_rounded),
    ('water_drop', 'Bơm', Icons.water_drop_outlined),
    ('speaker', 'Loa', Icons.speaker_outlined),
  ];

  showModalBottomSheet<void>(
    useRootNavigator: true,
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (sheetContext) {
      return Theme(
        data: _darkOverlayTheme(sheetContext),
        child: StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final theme = Theme.of(sheetContext);
            return GlassBottomSheet(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Chỉnh Sửa Thông Tin Thiết Bị',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.onDark,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: nameController,
                    maxLength: 150,
                    style: const TextStyle(color: AppColors.onDark),
                    decoration: glassInputDecoration(
                      sheetContext,
                      labelText: 'Tên thiết bị',
                      prefixIcon: const Icon(
                        Icons.devices_rounded,
                        size: 20,
                        color: AppColors.auroraAccent,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm + 4),
                  if (rooms.isNotEmpty) ...[
                    Text(
                      'Phòng lắp đặt',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: AppColors.onDarkMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs + 2),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      decoration: BoxDecoration(
                        color: GlassTokens.fillDarkActive,
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        border: Border.all(
                          color: GlassTokens.borderSolid(Brightness.dark),
                        ),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          dropdownColor: AppColors.auroraCanvasMid,
                          value: selectedRoomId,
                          style: const TextStyle(color: AppColors.onDark),
                          items: rooms
                              .map(
                                (r) => DropdownMenuItem<String>(
                                  value: r.id,
                                  child: Text(r.name),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            setSheetState(() => selectedRoomId = val);
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  Text(
                    'Biểu tượng',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: AppColors.onDarkMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: iconChoices.map((item) {
                      return GlassFilterChip(
                        label: item.$2,
                        icon: item.$3,
                        selected: selectedIcon == item.$1,
                        onTap: () {
                          setSheetState(() => selectedIcon = item.$1);
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            foregroundColor: AppColors.onDarkMuted,
                            side: BorderSide(
                              color: GlassTokens.borderSolid(Brightness.dark),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppRadius.lg),
                            ),
                          ),
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          child: const Text('Hủy'),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm + 4),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            backgroundColor: AppColors.auroraAccent,
                            foregroundColor: AppColors.auroraCanvasTop,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppRadius.lg),
                            ),
                          ),
                          onPressed: isSaving
                              ? null
                              : () async {
                                  final nextName = nameController.text.trim();
                                  if (nextName.isEmpty) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        behavior: SnackBarBehavior.floating,
                                        content: Text(
                                          'Tên thiết bị không được để trống',
                                        ),
                                      ),
                                    );
                                    return;
                                  }
                                  setSheetState(() => isSaving = true);
                                  try {
                                    await ref
                                        .read(
                                          devicesControllerProvider.notifier,
                                        )
                                        .updateDeviceConfig(
                                          device.id,
                                          name: nextName,
                                          roomId: selectedRoomId,
                                          icon: selectedIcon,
                                        );
                                    if (sheetContext.mounted) {
                                      Navigator.of(sheetContext).pop();
                                    }
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          behavior: SnackBarBehavior.floating,
                                          backgroundColor:
                                              AppColors.auroraMintOnLight,
                                          content: Text(
                                            'Đã cập nhật thiết bị "$nextName"',
                                          ),
                                        ),
                                      );
                                    }
                                  } catch (e) {
                                    setSheetState(() => isSaving = false);
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          behavior: SnackBarBehavior.floating,
                                          backgroundColor:
                                              AppColors.auroraError,
                                          content: Text(
                                            'Cập nhật thất bại: $e',
                                          ),
                                        ),
                                      );
                                    }
                                  }
                                },
                          child: isSaving
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.auroraCanvasTop,
                                  ),
                                )
                              : const Text(
                                  'Lưu Thay Đổi',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      );
    },
  ).whenComplete(nameController.dispose);
}

void _confirmRemoveDevice(BuildContext context, WidgetRef ref, Device device) {
  showDialog<void>(
    context: context,
    builder: (dialogCtx) => Theme(
      data: _darkOverlayTheme(dialogCtx),
      child: GlassDialog(
        icon: Icons.delete_outline_rounded,
        iconColor: AppColors.auroraError,
        title: 'Gỡ bỏ thiết bị?',
        content: Text(
          'Bạn có chắc chắn muốn gỡ "${device.name}" khỏi ngôi nhà?\n\nHệ thống sẽ tự động dọn dẹp các liên kết với Kịch bản và Quy tắc tự động hóa liên quan.',
          style: Theme.of(dialogCtx).textTheme.bodyMedium?.copyWith(
            color: AppColors.onDarkMuted,
            height: 1.4,
          ),
        ),
        actions: [
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
              foregroundColor: AppColors.onDarkMuted,
              side: BorderSide(color: GlassTokens.borderSolid(Brightness.dark)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
            ),
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
              backgroundColor: AppColors.auroraError,
              foregroundColor: AppColors.auroraCanvasTop,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
            ),
            onPressed: () async {
              Navigator.of(dialogCtx).pop();
              try {
                await ref
                    .read(devicesControllerProvider.notifier)
                    .removeDevice(device.id);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      behavior: SnackBarBehavior.floating,
                      backgroundColor: AppColors.auroraMintOnLight,
                      content: Text('Đã gỡ bỏ "${device.name}" khỏi nhà'),
                    ),
                  );
                  context.pop();
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      behavior: SnackBarBehavior.floating,
                      backgroundColor: AppColors.auroraError,
                      content: Text('Không thể gỡ thiết bị: $e'),
                    ),
                  );
                }
              }
            },
            child: const Text(
              'Gỡ thiết bị',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    ),
  );
}

void _showEditWattageDialog(
  BuildContext context,
  WidgetRef ref,
  Device device,
) {
  final controller = TextEditingController(
    text: device.energyWatts != null && device.energyWatts! > 0
        ? device.energyWatts!.toStringAsFixed(0)
        : '40',
  );

  showModalBottomSheet<void>(
    useRootNavigator: true,
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (sheetContext) {
      return Theme(
        data: _darkOverlayTheme(sheetContext),
        child: StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final theme = Theme.of(sheetContext);
            return GlassBottomSheet(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.auroraAccent.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          border: Border.all(
                            color: AppColors.auroraAccent.withValues(
                              alpha: 0.25,
                            ),
                          ),
                        ),
                        child: const Icon(
                          Icons.bolt_rounded,
                          color: AppColors.auroraAccent,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm + 4),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Cấu Hình Công Suất Định Mức',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.onDark,
                              ),
                            ),
                            Text(
                              device.name,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.onDarkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm + 4),
                  Text(
                    'Công suất danh định (Watts) được HESTA dùng để tính toán năng lượng tiêu thụ, tích phân Riemann kWh và đối soát bậc thang EVN.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.onDarkMuted,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: controller,
                    keyboardType: TextInputType.number,
                    autofocus: true,
                    onChanged: (_) => setSheetState(() {}),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: AppColors.onDark,
                    ),
                    decoration: glassInputDecoration(
                      sheetContext,
                      labelText: 'Công suất tiêu thụ',
                      suffixText: 'W',
                      accentColor: AppColors.auroraAccent,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm + 4),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [15, 40, 60, 100, 680, 1500, 2200].map((w) {
                      return GlassFilterChip(
                        label: '${w}W',
                        selected: controller.text.trim() == w.toString(),
                        onTap: () {
                          setSheetState(() {
                            controller.text = w.toString();
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            foregroundColor: AppColors.onDarkMuted,
                            side: BorderSide(
                              color: GlassTokens.borderSolid(Brightness.dark),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppRadius.lg),
                            ),
                          ),
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          child: const Text('Hủy'),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm + 4),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            backgroundColor: AppColors.auroraAccent,
                            foregroundColor: AppColors.auroraCanvasTop,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppRadius.lg),
                            ),
                          ),
                          onPressed: () async {
                            final val = double.tryParse(controller.text.trim());
                            if (val == null || val <= 0 || val > 25000) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  behavior: SnackBarBehavior.floating,
                                  content: Text(
                                    'Vui lòng nhập công suất hợp lệ (1W - 25000W)',
                                  ),
                                ),
                              );
                              return;
                            }
                            Navigator.of(sheetContext).pop();
                            await ref
                                .read(devicesControllerProvider.notifier)
                                .updateDeviceWattage(device.id, val);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  behavior: SnackBarBehavior.floating,
                                  backgroundColor: AppColors.auroraMintOnLight,
                                  content: Row(
                                    children: [
                                      const Icon(
                                        Icons.check_circle_rounded,
                                        color: Colors.white,
                                        size: 20,
                                      ),
                                      const SizedBox(width: AppSpacing.sm),
                                      Expanded(
                                        child: Text(
                                          'Đã cập nhật công suất ${device.name}: ${val.toStringAsFixed(0)}W',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }
                          },
                          child: const Text(
                            'Lưu Công Suất',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      );
    },
  ).whenComplete(controller.dispose);
}

// ─────────────────────────────────────────────────────────────────────
// Khối điều khiển chính theo DeviceType
// ─────────────────────────────────────────────────────────────────────
class _MainControls extends ConsumerWidget {
  const _MainControls({required this.device, required this.accent});

  final Device device;
  final Color accent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (device.isGate) {
      return _GateControls(device: device, accent: accent);
    }
    return switch (device.type) {
      DeviceType.light => _LightControls(device: device, accent: accent),
      DeviceType.ledRgb => LedRgbControls(device: device, accent: accent),
      DeviceType.lock => _LockControls(device: device),
      DeviceType.thermostat => AirConditionerControls(
        device: device,
        accent: accent,
      ),
      DeviceType.fan => _FanControls(device: device, accent: accent),
      DeviceType.speaker when DeviceVisuals.isPlug(device) => _SwitchControls(
        device: device,
        accent: accent,
        icon: Icons.power_rounded,
        onLabel: 'Ổ cắm đang cấp điện',
        offLabel: 'Ổ cắm đang ngắt điện',
      ),
      DeviceType.speaker => _SpeakerControls(device: device, accent: accent),
      DeviceType.waterPump => _SwitchControls(
        device: device,
        accent: accent,
        icon: Icons.water_drop_rounded,
        onLabel: 'Máy bơm đang hoạt động',
        offLabel: 'Máy bơm đang tắt',
      ),
      DeviceType.sensor ||
      DeviceType.camera => _SensorControls(device: device, accent: accent),
      DeviceType.tv => TvRemotePanel(device: device),
      DeviceType.computer => _ComputerControls(device: device, accent: accent),
    };
  }
}

/// Máy tính có HestaSmartHomePcService: chỉ tắt được từ xa. Máy nhận lệnh sẽ
/// đếm ngược 60 giây (hiện thông báo để con lưu bài) rồi mới tắt.
class _ComputerControls extends ConsumerWidget {
  const _ComputerControls({required this.device, required this.accent});

  final Device device;
  final Color accent;

  Future<void> _confirmShutdown(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Tắt máy tính?'),
        content: Text(
          '${device.name} sẽ hiện thông báo và tự tắt sau 60 giây để con kịp '
          'lưu bài. Máy đã tắt thì không bật lại từ xa được.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Huỷ'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Tắt máy'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    unawaited(HapticFeedback.mediumImpact());
    await ref
        .read(devicesControllerProvider.notifier)
        .updateDevice(device.id, const DeviceCommand(isOn: false));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final offline = device.status == DeviceStatus.offline;
    final running = device.isOn && !offline;

    return GlassContainer(
      radius: AppRadius.hero,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      device.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      running ? 'Đang được sử dụng' : 'Máy tính đang tắt',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: running
                            ? AppColors.auroraMint
                            : AppColors.ink.withValues(alpha: 0.6),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.computer_rounded,
                size: 32,
                color: running ? accent : AppColors.ink.withValues(alpha: 0.3),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: AppColors.ink.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Row(
              children: [
                Icon(
                  running ? Icons.timer_outlined : Icons.power_off_rounded,
                  color: AppColors.ink.withValues(alpha: 0.5),
                  size: 20,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    running
                        ? 'Bấm "Tắt máy": máy đếm ngược 60 giây để con lưu bài rồi tự tắt.'
                        : 'Máy tắt thì không nhận được lệnh, nên không bật từ xa được. '
                              'Bạn sẽ nhận thông báo khi con bật máy.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.ink.withValues(alpha: 0.8),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (running) ...[
            const SizedBox(height: AppSpacing.md),
            FilledButton.icon(
              onPressed: () => _confirmShutdown(context, ref),
              icon: const Icon(Icons.power_settings_new_rounded),
              label: const Text('Tắt máy'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.ink,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Nút nguồn tròn kính dùng chung.
class _PowerButton extends ConsumerWidget {
  const _PowerButton({required this.device, required this.accent});

  final Device device;
  final Color accent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Semantics(
      button: true,
      toggled: device.isOn,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.mediumImpact();
          ref
              .read(devicesControllerProvider.notifier)
              .updateDevice(device.id, DeviceCommand(isOn: !device.isOn));
        },
        child: GlassContainer(
          shape: BoxShape.circle,
          active: device.isOn,
          fill: device.isOn ? accent : null,
          shadows: device.isOn
              ? GlassTokens.glow(accent, intensity: 0.8)
              : null,
          child: SizedBox.square(
            dimension: 64,
            child: Icon(
              Icons.power_settings_new_rounded,
              color: device.isOn
                  ? Colors.white
                  : AppColors.ink.withValues(alpha: 0.6),
              size: 28,
            ),
          ),
        ),
      ),
    );
  }
}

class _LightControls extends ConsumerStatefulWidget {
  const _LightControls({required this.device, required this.accent});

  final Device device;
  final Color accent;

  @override
  ConsumerState<_LightControls> createState() => _LightControlsState();
}

class _LightControlsState extends ConsumerState<_LightControls> {
  int _colorTemp = 1;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final device = widget.device;
    final brightness = (device.brightness ?? 0) / 100;

    return GlassContainer(
      radius: AppRadius.hero,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlassSegmentedControl(
            segments: [
              GlassSegment(
                label: l10n.colorTempWarm,
                icon: Icons.local_fire_department_outlined,
              ),
              GlassSegment(
                label: l10n.colorTempNeutral,
                icon: Icons.brightness_medium_outlined,
              ),
              GlassSegment(
                label: l10n.colorTempCold,
                icon: Icons.ac_unit_rounded,
              ),
            ],
            selectedIndex: _colorTemp,
            onChanged: (index) => setState(() => _colorTemp = index),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              _PowerButton(device: device, accent: widget.accent),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: GlassSlider(
                  value: brightness,
                  labelBuilder: (value) => '${(value * 100).round()}%',
                  leadingIcon: Icons.brightness_low_rounded,
                  trailingIcon: Icons.brightness_high_rounded,
                  height: 64,
                  onChanged: (_) {},
                  onChangeEnd: (value) {
                    ref
                        .read(devicesControllerProvider.notifier)
                        .updateDevice(
                          device.id,
                          DeviceCommand(
                            brightness: (value * 100).round(),
                            isOn: value > 0,
                          ),
                        );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LockControls extends ConsumerWidget {
  const _LockControls({required this.device});

  final Device device;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final mint = AppColors.auroraMint;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 3 thẻ hành động nhanh.
        Row(
          children: [
            Expanded(
              child: GlassIconTile(
                icon: Icons.pin_outlined,
                label: l10n.lockTempCode,
                onTap: () {},
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: GlassIconTile(
                icon: Icons.group_outlined,
                label: l10n.lockMembers,
                color: AppColors.orbViolet,
                onTap: () {},
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: GlassIconTile(
                icon: Icons.auto_awesome_outlined,
                label: l10n.lockScenes,
                color: AppColors.orbTeal,
                onTap: () {},
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        // Kéo để mở khoá — bắt buộc kéo, không tap.
        SlideToConfirm(
          label: device.isOn ? l10n.slideToUnlock : l10n.slideToLock,
          icon: device.isOn ? Icons.lock_open_rounded : Icons.lock_rounded,
          color: device.isOn ? theme.colorScheme.primary : mint,
          onConfirmed: () {
            ref
                .read(devicesControllerProvider.notifier)
                .updateDevice(device.id, DeviceCommand(isOn: !device.isOn));
          },
        ),
      ],
    );
  }
}

class _GateControls extends ConsumerStatefulWidget {
  const _GateControls({required this.device, required this.accent});

  final Device device;
  final Color accent;

  @override
  ConsumerState<_GateControls> createState() => _GateControlsState();
}

class _GateControlsState extends ConsumerState<_GateControls> {
  static const _transitLockDuration = Duration(milliseconds: 4500);
  bool _transitLocked = false;
  Timer? _transitTimer;

  @override
  void didUpdateWidget(covariant _GateControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextState = widget.device.gateState?.toUpperCase();
    if (nextState != oldWidget.device.gateState?.toUpperCase() &&
        (nextState == 'OPEN' ||
            nextState == 'CLOSED' ||
            nextState == 'STOPPED')) {
      _transitTimer?.cancel();
      _transitTimer = null;
      if (_transitLocked) {
        setState(() => _transitLocked = false);
      }
    }
  }

  @override
  void dispose() {
    _transitTimer?.cancel();
    super.dispose();
  }

  void _armTransitLock() {
    _transitTimer?.cancel();
    setState(() => _transitLocked = true);
    _transitTimer = Timer(_transitLockDuration, () {
      if (mounted) {
        setState(() => _transitLocked = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final device = widget.device;
    final theme = Theme.of(context);
    final offline = device.status == DeviceStatus.offline;
    final controller = ref.read(devicesControllerProvider.notifier);

    final gate = device.gateState?.toUpperCase();
    final isClosing = gate == 'CLOSING';
    final isOpening = gate == 'OPENING';
    final isStopped = gate == 'STOPPED' || gate == 'STOP';
    final isClosed =
        gate == 'CLOSED' || gate == 'CLOSE' || (gate == null && device.isOn);
    final isOpen = gate == 'OPEN';
    final isMoving = isOpening || isClosing || _transitLocked;
    final disableOpen = offline || isOpen || isMoving;
    final disableClose = offline || isClosed || isMoving;
    final disableStop = offline || !isMoving;
    final targetName = device.apertureLabel;
    final canStop = !device.isDoor;

    void sendGate(String action) {
      if (action == 'OPEN' && disableOpen) return;
      if (action == 'CLOSE' && disableClose) return;
      if (action == 'STOP' && disableStop) return;
      HapticFeedback.mediumImpact();
      if (action == 'STOP') {
        _transitTimer?.cancel();
        _transitTimer = null;
        setState(() => _transitLocked = false);
      } else {
        _armTransitLock();
      }
      controller.updateDevice(device.id, DeviceCommand(gateAction: action));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Khối trạng thái & điều khiển 3 nút chính (có khóa liên động hành trình)
        GlassContainer(
          radius: AppRadius.hero,
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          device.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          offline
                              ? 'Thiết bị ngoại tuyến'
                              : (isOpening
                                    ? 'Đang mở $targetName...'
                                    : (isClosing
                                          ? 'Đang đóng $targetName...'
                                          : (_transitLocked
                                                ? 'Đang vận hành motor...'
                                                : (isStopped
                                                      ? 'Đã dừng $targetName'
                                                      : (isClosed
                                                            ? 'Đã đóng $targetName hoàn toàn'
                                                            : (isOpen
                                                                  ? 'Đã mở $targetName hoàn toàn'
                                                                  : 'Sẵn sàng điều khiển')))))),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: offline
                                ? AppColors.auroraError
                                : (isMoving
                                      ? AppColors.auroraWarning
                                      : (isClosed
                                            ? AppColors.auroraMint
                                            : AppColors.orbTeal)),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color:
                          (isClosed ? AppColors.auroraMint : AppColors.orbTeal)
                              .withValues(alpha: 0.15),
                      boxShadow: GlassTokens.glow(
                        isClosed ? AppColors.auroraMint : AppColors.orbTeal,
                        intensity: 0.35,
                      ),
                    ),
                    child: Icon(
                      isClosed
                          ? Icons.door_front_door_rounded
                          : Icons.meeting_room_rounded,
                      color: isClosed
                          ? AppColors.auroraMint
                          : AppColors.orbTeal,
                      size: 26,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              // 3 Nút lệnh: Mở (OPEN), Dừng (STOP), Đóng (CLOSE)
              Row(
                children: [
                  Expanded(
                    child: _GateActionButton(
                      icon: Icons.arrow_upward_rounded,
                      label: 'Mở',
                      active: isOpening || isOpen,
                      accent: AppColors.orbTeal,
                      enabled: !disableOpen,
                      onTap: () => sendGate('OPEN'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  if (canStop) ...[
                    Expanded(
                      child: _GateActionButton(
                        icon: Icons.stop_rounded,
                        label: 'Dừng',
                        active: isStopped,
                        accent: AppColors.auroraWarning,
                        enabled: !disableStop,
                        onTap: () => sendGate('STOP'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                  Expanded(
                    child: _GateActionButton(
                      icon: Icons.arrow_downward_rounded,
                      label: 'Đóng',
                      active: isClosing || isClosed,
                      accent: AppColors.auroraMint,
                      enabled: !disableClose,
                      onTap: () => sendGate('CLOSE'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (!offline && (isMoving || isClosed || isOpen)) ...[
          const SizedBox(height: AppSpacing.md),
          // Thanh trượt xác nhận thao tác mở / đóng / dừng an toàn
          SlideToConfirm(
            label: (isMoving && canStop)
                ? 'Kéo để DỪNG $targetName'
                : (isClosed
                      ? 'Kéo để MỞ $targetName'
                      : 'Kéo để ĐÓNG $targetName'),
            icon: (isMoving && canStop)
                ? Icons.stop_circle_outlined
                : (isClosed ? Icons.lock_open_rounded : Icons.lock_rounded),
            color: (isMoving && canStop)
                ? AppColors.auroraWarning
                : (isClosed ? AppColors.orbTeal : AppColors.auroraMint),
            onConfirmed: () {
              if (isMoving && canStop) {
                sendGate('STOP');
              } else if (isClosed) {
                sendGate('OPEN');
              } else if (isOpen) {
                sendGate('CLOSE');
              }
            },
          ),
        ],
      ],
    );
  }
}

class _GateActionButton extends StatelessWidget {
  const _GateActionButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.accent,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final Color accent;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: AnimatedContainer(
          duration: GlassTokens.durationMed,
          padding: const EdgeInsets.symmetric(
            vertical: AppSpacing.md,
            horizontal: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: active
                ? accent.withValues(alpha: 0.22)
                : AppColors.ink.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: active
                  ? accent.withValues(alpha: 0.8)
                  : AppColors.ink.withValues(alpha: 0.12),
              width: active ? 1.5 : 1.0,
            ),
            boxShadow: active
                ? GlassTokens.glow(accent, intensity: 0.35)
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                color: enabled
                    ? (active ? accent : AppColors.ink.withValues(alpha: 0.85))
                    : AppColors.ink.withValues(alpha: 0.3),
                size: 26,
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  color: enabled
                      ? (active
                            ? AppColors.ink
                            : AppColors.ink.withValues(alpha: 0.75))
                      : AppColors.ink.withValues(alpha: 0.3),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FanControls extends ConsumerWidget {
  const _FanControls({required this.device, required this.accent});

  final Device device;
  final Color accent;

  /// Mức hiện tại 0..3 từ currentState.fan (OFF/LOW/MED/HIGH).
  int get _speed {
    if (!device.isOn) return 0;
    return switch ((device.acFan ?? '').toUpperCase()) {
      'LOW' || '1' => 1,
      'MED' || 'MEDIUM' || '2' => 2,
      'HIGH' || '3' => 3,
      _ => 0,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final offline = device.status == DeviceStatus.offline;
    return GlassContainer(
      radius: AppRadius.hero,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlassSegmentedControl(
            segments: [
              GlassSegment(label: l10n.deviceOff),
              GlassSegment(label: l10n.fanLow),
              GlassSegment(label: l10n.fanMedium),
              GlassSegment(label: l10n.fanHigh),
            ],
            selectedIndex: _speed,
            onChanged: (index) {
              if (offline) return;
              HapticFeedback.selectionClick();
              ref
                  .read(devicesControllerProvider.notifier)
                  .updateDevice(
                    device.id,
                    DeviceCommand(
                      customAction: 'SET_SPEED',
                      customParams: {'speed': index},
                    ),
                  );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          Center(
            child: _PowerButton(device: device, accent: accent),
          ),
        ],
      ),
    );
  }
}

class _SpeakerControls extends ConsumerWidget {
  const _SpeakerControls({required this.device, required this.accent});

  final Device device;
  final Color accent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final volume = (device.brightness ?? 40) / 100;

    return GlassContainer(
      radius: AppRadius.hero,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _PowerButton(device: device, accent: accent),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: GlassSlider(
                  value: volume,
                  height: 64,
                  labelBuilder: (value) =>
                      '${l10n.volume} ${(value * 100).round()}%',
                  leadingIcon: Icons.volume_down_rounded,
                  trailingIcon: Icons.volume_up_rounded,
                  onChanged: (_) {},
                  onChangeEnd: (value) {
                    ref
                        .read(devicesControllerProvider.notifier)
                        .updateDevice(
                          device.id,
                          DeviceCommand(brightness: (value * 100).round()),
                        );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Khối bật/tắt đơn giản (máy bơm, ổ cắm): tên + trạng thái + nút nguồn
/// và dòng mô tả kèm công tắc.
class _SwitchControls extends ConsumerWidget {
  const _SwitchControls({
    required this.device,
    required this.accent,
    required this.icon,
    required this.onLabel,
    required this.offLabel,
  });

  final Device device;
  final Color accent;
  final IconData icon;
  final String onLabel;
  final String offLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final offline = device.status == DeviceStatus.offline;

    return GlassContainer(
      radius: AppRadius.hero,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      device.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      offline
                          ? l10n.deviceOffline
                          : (device.isOn ? l10n.deviceOn : l10n.deviceOff),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: device.isOn
                            ? AppColors.auroraMint
                            : AppColors.ink.withValues(alpha: 0.6),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              _PowerButton(device: device, accent: accent),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: AppColors.ink.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  color: device.isOn
                      ? accent
                      : AppColors.ink.withValues(alpha: 0.4),
                  size: 22,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    device.isOn ? (device.subtitle ?? onLabel) : offLabel,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.ink.withValues(alpha: 0.8),
                    ),
                  ),
                ),
                GlassToggle(
                  value: device.isOn,
                  onChanged: offline
                      ? null
                      : (val) {
                          ref
                              .read(devicesControllerProvider.notifier)
                              .updateDevice(
                                device.id,
                                DeviceCommand(isOn: val),
                              );
                        },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SensorControls extends StatelessWidget {
  const _SensorControls({required this.device, required this.accent});

  final Device device;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassContainer(
      radius: AppRadius.hero,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accent.withValues(alpha: 0.15),
              boxShadow: GlassTokens.glow(accent, intensity: 0.4),
            ),
            child: Icon(DeviceVisuals.iconFor(device), color: accent, size: 26),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(device.name, style: theme.textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(
                  device.subtitle ?? '',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.ink.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────
// Thông tin an toàn của cổng và cửa cuốn
// ─────────────────────────────────────────────────────────────────────
class _GateInfoCard extends StatelessWidget {
  const _GateInfoCard({required this.canStop});

  final bool canStop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassContainer(
      radius: AppRadius.hero,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                color: AppColors.auroraMint,
                size: 20,
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Hướng dẫn điều khiển cổng',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '• Mở cổng: Kích hoạt động cơ trượt mở cổng cho đến khi chạm công tắc giới hạn.\n'
            '• Đóng cổng: Kích hoạt động cơ trượt đóng cổng an toàn.'
            '${canStop ? '\n• Dừng: Dừng ngay chuyển động của cổng tại vị trí hiện tại.' : ''}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.ink.withValues(alpha: 0.7),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────
// PHO-043: Manual Override Card (Khóa ưu tiên điều khiển tay 30 phút)
// ─────────────────────────────────────────────────────────────────────
class _ManualOverrideCard extends ConsumerStatefulWidget {
  const _ManualOverrideCard({required this.device});

  final Device device;

  @override
  ConsumerState<_ManualOverrideCard> createState() =>
      _ManualOverrideCardState();
}

class _ManualOverrideCardState extends ConsumerState<_ManualOverrideCard> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final device = widget.device;
    final isOverride = device.isOverrideActive;

    return GlassContainer(
      radius: AppRadius.card,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: AppColors.ink.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: const Icon(
                        Icons.lock_clock_rounded,
                        color: AppColors.ink,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Flexible(
                      child: Text(
                        'Khóa Ưu Tiên Thủ Công',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm + 2,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: (isOverride ? AppColors.ink : AppColors.auroraMint)
                      .withValues(alpha: 0.08),
                  border: Border.all(
                    color: (isOverride ? AppColors.ink : AppColors.auroraMint)
                        .withValues(alpha: 0.3),
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  isOverride
                      ? '🔒 ${device.formattedOverrideTime}'
                      : '🟢 Tự động AI',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: isOverride ? AppColors.ink : AppColors.auroraMint,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            isOverride
                ? 'Thiết bị đang được ưu tiên điều khiển tay. Mọi kịch bản tự động hóa AI sẽ bị khóa đến khi hết đếm lùi.'
                : 'Bật chế độ khóa thủ công để giữ nguyên trạng thái hiện tại và ngăn kịch bản AI tự ý thay đổi.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.ink.withValues(alpha: 0.65),
              height: 1.35,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              if (isOverride) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                      foregroundColor: AppColors.auroraMint,
                      side: BorderSide(
                        color: AppColors.auroraMint.withValues(alpha: 0.55),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                      ),
                    ),
                    onPressed: () async {
                      try {
                        await ref
                            .read(devicesControllerProvider.notifier)
                            .resumeAutomation(device.id);
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              behavior: SnackBarBehavior.floating,
                              backgroundColor: AppColors.auroraError,
                              content: Text('Không thể hủy khóa: $e'),
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text('Khôi phục AI'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.ink,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                      ),
                    ),
                    onPressed: () async {
                      try {
                        await ref
                            .read(devicesControllerProvider.notifier)
                            .extendAutomation(device.id, minutes: 60);
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              behavior: SnackBarBehavior.floating,
                              backgroundColor: AppColors.auroraError,
                              content: Text('Không thể gia hạn khóa: $e'),
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text(
                      '+60 Phút',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ] else ...[
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.ink,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                      ),
                    ),
                    onPressed: () async {
                      try {
                        await ref
                            .read(devicesControllerProvider.notifier)
                            .cancelAutomation(device.id, minutes: 30);
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              behavior: SnackBarBehavior.floating,
                              backgroundColor: AppColors.auroraError,
                              content: Text('Không thể bật khóa tay: $e'),
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.lock_rounded, size: 16),
                    label: const Text(
                      'Khóa Tự Động 30 Phút',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: AppColors.onDarkMuted,
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () => _showOverrideHistorySheet(context, device.id),
              icon: const Icon(Icons.history_rounded, size: 16),
              label: const Text('Lịch sử khóa', style: TextStyle(fontSize: 12)),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showOverrideHistorySheet(
    BuildContext context,
    String deviceId,
  ) async {
    unawaited(
      showModalBottomSheet<void>(
        useRootNavigator: true,
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (ctx) {
          return Theme(
            data: _darkOverlayTheme(ctx),
            child: GlassBottomSheet(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Lịch Sử Khóa Thủ Công (Override)',
                    style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                      color: AppColors.onDark,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FutureBuilder<List<Map<String, dynamic>>>(
                    future: ref
                        .read(devicesControllerProvider.notifier)
                        .getOverrideHistory(deviceId),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Padding(
                          padding: EdgeInsets.all(AppSpacing.lg),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      final items = snapshot.data ?? const [];
                      if (items.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: AppSpacing.lg,
                          ),
                          child: Center(
                            child: Text(
                              'Chưa có lịch sử khóa ưu tiên nào.',
                              style: TextStyle(color: AppColors.onDarkMuted),
                            ),
                          ),
                        );
                      }
                      return ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 280),
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: items.length,
                          separatorBuilder: (_, __) => Divider(
                            height: 1,
                            color: GlassTokens.borderSolid(Brightness.dark),
                          ),
                          itemBuilder: (_, idx) {
                            final item = items[idx];
                            final action = (item['action'] ?? 'MANUAL_OVERRIDE')
                                .toString();
                            final source = (item['source'] ?? 'APP').toString();
                            final rawTime =
                                (item['createdAt'] ?? item['timestamp'] ?? '')
                                    .toString();
                            final dt = DateTime.tryParse(rawTime);
                            final timeText = dt != null
                                ? DateFormat(
                                    'HH:mm • dd/MM',
                                  ).format(dt.toLocal())
                                : rawTime;
                            final isResume = action.contains('RESUME');
                            return ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                isResume
                                    ? Icons.play_circle_outline_rounded
                                    : Icons.lock_clock_rounded,
                                color: isResume
                                    ? AppColors.auroraMint
                                    : AppColors.auroraWarning,
                              ),
                              title: Text(
                                '$action ($source)',
                                style: const TextStyle(
                                  color: AppColors.onDark,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                timeText,
                                style: const TextStyle(
                                  color: AppColors.onDarkMuted,
                                  fontSize: 11,
                                ),
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────
// PHO-034 & PHO-042: Device Hardware Health & Relay Lifespan Card
// ─────────────────────────────────────────────────────────────────────
class _DeviceHealthCard extends StatelessWidget {
  const _DeviceHealthCard({required this.device, this.uptimeInfo});

  final Device device;
  final DeviceUptimeInfo? uptimeInfo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final healthPercent = device.healthPercent;
    final switchCycles = device.switchCycles;
    final maxRatedCycles = device.maxRatedCycles;
    final uptimePercent = uptimeInfo?.uptimePercent ?? device.uptimePercent;
    final isChattering = device.chatteringWarning == true;
    final isTripped = device.safetyTripped == true;
    final timeline =
        uptimeInfo?.timelinePoints ?? const <UptimeTimelinePoint>[];

    final healthColor = isChattering || isTripped
        ? AppColors.auroraError
        : healthPercent == null
        ? theme.colorScheme.onSurfaceVariant
        : healthPercent >= 80
        ? AppColors.auroraMint
        : AppColors.auroraWarning;

    return GlassContainer(
      radius: AppRadius.card,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: healthColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.sm + 2),
                ),
                child: Icon(
                  Icons.health_and_safety_rounded,
                  color: healthColor,
                  size: 18,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Sức Khỏe & Độ Bền Relay',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm + 2,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: healthColor.withValues(alpha: 0.14),
                  border: Border.all(
                    color: healthColor.withValues(alpha: 0.45),
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isChattering) ...[
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 13,
                        color: healthColor,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                    ],
                    Text(
                      isChattering
                          ? 'Dội Xung'
                          : healthPercent == null
                          ? '—'
                          : '${healthPercent.toStringAsFixed(1)}% còn lại',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: healthColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Lifespan progress bar
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              Text(
                'Tuổi thọ cơ học relay:',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.ink.withValues(alpha: 0.65),
                ),
              ),
              Text(
                '${switchCycles ?? '—'} / ${maxRatedCycles ?? '—'} chu kỳ',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          if (healthPercent != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: LinearProgressIndicator(
                value: (healthPercent / 100).clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: AppColors.ink.withValues(alpha: 0.08),
                valueColor: AlwaysStoppedAnimation<Color>(healthColor),
              ),
            ),
          const SizedBox(height: AppSpacing.sm),

          // Uptime indicator
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Độ sẵn sàng (Uptime 7 ngày):',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.ink.withValues(alpha: 0.65),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.auroraMint,
                      boxShadow: GlassTokens.glow(
                        AppColors.auroraMint,
                        intensity: 0.6,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs + 2),
                  Text(
                    uptimePercent == null
                        ? '—'
                        : '${uptimePercent.toStringAsFixed(1)}%',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.auroraMint,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (uptimeInfo != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Bật ${uptimeInfo!.onHours.toStringAsFixed(1)}h / ${uptimeInfo!.totalHours.toStringAsFixed(0)}h theo dõi',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11,
                color: AppColors.onDarkMuted,
              ),
            ),
          ],
          if (timeline.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm + 4),
            Text(
              'Timeline hoạt động 24h hôm nay',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11,
                color: AppColors.onDarkMuted,
              ),
            ),
            const SizedBox(height: AppSpacing.xs + 2),
            SizedBox(
              height: 20,
              child: Row(
                children: [
                  for (final pt in timeline.take(24))
                    Expanded(
                      child: Tooltip(
                        message:
                            '${pt.hour.toString().padLeft(2, '0')}:00 • ${pt.state}',
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            color:
                                pt.state.toUpperCase() == 'ON' ||
                                    pt.durationSeconds > 0
                                ? AppColors.auroraMint
                                : AppColors.onDark.withValues(alpha: 0.1),
                            border: Border.all(
                              color: AppColors.onDark.withValues(alpha: 0.08),
                              width: 0.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '00:00',
                  style: TextStyle(fontSize: 9, color: AppColors.onDarkMuted),
                ),
                Text(
                  '12:00',
                  style: TextStyle(fontSize: 9, color: AppColors.onDarkMuted),
                ),
                Text(
                  '23:00',
                  style: TextStyle(fontSize: 9, color: AppColors.onDarkMuted),
                ),
              ],
            ),
          ],

          if (isChattering || isTripped) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: AppColors.auroraError.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(
                  color: AppColors.auroraError.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: AppColors.auroraError,
                    size: 16,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Cảnh báo: Phát hiện tiếp điểm đổi trạng thái >10 lần/phút! Mạch đã ngắt an toàn chống dội xung chattering.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                        color: AppColors.auroraError,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────
// Khối Nhật Ký & Báo Cáo Kiểm Toán Excel (PHO-035)
// ─────────────────────────────────────────────────────────────────────
class _AuditHistorySection extends ConsumerStatefulWidget {
  const _AuditHistorySection({required this.device});
  final Device device;

  @override
  ConsumerState<_AuditHistorySection> createState() =>
      _AuditHistorySectionState();
}

class _AuditHistorySectionState extends ConsumerState<_AuditHistorySection> {
  bool _isLoading = true;
  bool _isExporting = false;
  List<Map<String, dynamic>> _history = [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    try {
      final data = await ref
          .read(devicesControllerProvider.notifier)
          .getAuditHistory(widget.device.id);
      if (mounted) {
        setState(() {
          _history = data;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleExport({required bool isExcel}) async {
    setState(() => _isExporting = true);
    try {
      final notifier = ref.read(devicesControllerProvider.notifier);
      final path = isExcel
          ? await notifier.exportAuditExcel(
              widget.device.id,
              widget.device.name,
            )
          : await notifier.exportAuditCsv(widget.device.id, widget.device.name);
      if (!mounted) {
        return;
      }
      final label = isExcel ? 'Excel (.xlsx)' : 'CSV (.csv)';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.auroraMintOnLight,
          content: Row(
            children: [
              const Icon(
                Icons.check_circle_rounded,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Đã xuất báo cáo $label thành công:\n$path',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.auroraError,
          content: Text('Lỗi khi xuất báo cáo: $e'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return GlassContainer(
      radius: AppRadius.card,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.auroraAccent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.sm + 2),
                ),
                child: const Icon(
                  Icons.receipt_long_rounded,
                  color: AppColors.auroraAccent,
                  size: 18,
                ),
              ),
              Text(
                'Nhật Ký & Báo Cáo',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              InkWell(
                onTap: _isExporting
                    ? null
                    : () => _handleExport(isExcel: false),
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.auroraAccent.withValues(alpha: 0.12),
                    border: Border.all(
                      color: AppColors.auroraAccent.withValues(alpha: 0.45),
                    ),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.description_outlined,
                        size: 13,
                        color: AppColors.auroraAccent,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'CSV',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.auroraAccent,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Nút Xuất Excel
              InkWell(
                onTap: _isExporting ? null : () => _handleExport(isExcel: true),
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.auroraMint.withValues(alpha: 0.14),
                    border: Border.all(
                      color: AppColors.auroraMint.withValues(alpha: 0.45),
                    ),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_isExporting)
                        const SizedBox.square(
                          dimension: 12,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.auroraMint,
                          ),
                        )
                      else
                        const Icon(
                          Icons.table_chart_rounded,
                          size: 14,
                          color: AppColors.auroraMint,
                        ),
                      const SizedBox(width: 4),
                      Text(
                        _isExporting ? 'Đang xuất...' : 'Xuất Excel',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.auroraMint,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: AppSpacing.md),

          // Timeline Body
          if (_isLoading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.md),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_history.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Center(
                child: Text(
                  'Chưa có lịch sử hoạt động',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.ink54,
                  ),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _history.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(height: AppSpacing.md),
              itemBuilder: (context, index) {
                final item = _history[index];
                final source = item['source']?.toString() ?? 'APP';
                final changedAtStr = item['changedAt']?.toString();
                final dt = changedAtStr != null
                    ? DateTime.tryParse(changedAtStr)
                    : null;
                final timeLabel = dt != null
                    ? '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} ${dt.day}/${dt.month}'
                    : 'Gần đây';

                final (sourceLabel, sourceColor, sourceIcon) = switch (source) {
                  'APP' => (
                    'Bấm App',
                    AppColors.auroraAccent,
                    Icons.touch_app_rounded,
                  ),
                  'MANUAL_OVERRIDE' => (
                    'Khóa tay 30p',
                    AppColors.auroraWarning,
                    Icons.lock_clock_rounded,
                  ),
                  'AUTOMATION' => (
                    'Tự động hóa AI',
                    AppColors.orbViolet,
                    Icons.smart_toy_rounded,
                  ),
                  'VOICE' => (
                    'Giọng nói',
                    AppColors.orbTeal,
                    Icons.mic_rounded,
                  ),
                  _ => ('Vật lý', AppColors.onDarkMuted, Icons.power_rounded),
                };

                final prevMap = item['previousState'] as Map?;
                final newMap = item['newState'] as Map?;
                final prevStr = _formatAuditState(prevMap);
                final newStr = _formatAuditState(newMap);

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Timeline indicator
                    Container(
                      width: 8,
                      height: 8,
                      margin: const EdgeInsets.only(top: 4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: sourceColor,
                        boxShadow: GlassTokens.glow(
                          sourceColor,
                          intensity: 0.45,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.xs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                timeLabel,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontFamily: 'monospace',
                                  color: AppColors.ink70,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: sourceColor.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.sm,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      sourceIcon,
                                      size: 10,
                                      color: sourceColor,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      sourceLabel,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: sourceColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Wrap(
                            runSpacing: AppSpacing.xs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.ink10,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  prevStr,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.ink70,
                                  ),
                                ),
                              ),
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 4),
                                child: Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 12,
                                  color: AppColors.ink38,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.auroraAccent.withValues(
                                    alpha: 0.18,
                                  ),
                                  border: Border.all(
                                    color: AppColors.auroraAccent.withValues(
                                      alpha: 0.4,
                                    ),
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.sm,
                                  ),
                                ),
                                child: Text(
                                  newStr,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.auroraAccent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  String _formatAuditState(Map? state) {
    if (state == null) return 'N/A';
    if (state.containsKey('manualOverride')) {
      return state['manualOverride'] == true
          ? 'Đè tay ${state['durationMinutes'] ?? 30}p'
          : 'Hủy đè';
    }
    if (state.containsKey('isOn')) {
      final on = state['isOn'] == true;
      if (!on) return 'TẮT';
      final b = state['brightness'];
      return b != null ? 'BẬT ($b%)' : 'BẬT';
    }
    return state.values.firstOrNull?.toString() ?? 'OK';
  }
}
