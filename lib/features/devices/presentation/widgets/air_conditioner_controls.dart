import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../data/device_providers.dart';
import '../../domain/device.dart';

/// Bảng điều khiển Điều hòa chuyên nghiệp (Air Conditioner Controls)
/// Phù hợp hoàn toàn với API backend tại iot-ac.http:
/// - SET_POWER (on/off)
/// - SET_TEMPERATURE (16°C - 32°C)
/// - TEMPERATURE_PLUS (+1°C) / TEMPERATURE_MINUS (-1°C)
/// - SET_MODE (COOL, DRY, HEAT, AUTO)
/// - SET_FAN (AUTO, LOW, MID, HIGH)
/// - SET_SWING (đảo gió on/off)
/// - SET_TIMER (hẹn giờ tắt kèm halfHour) & CANCEL_TIMER
/// - Các chế độ thực tế: Turbo, Eco, Sleep Mode
class AirConditionerControls extends ConsumerStatefulWidget {
  const AirConditionerControls({
    required this.device,
    required this.accent,
    super.key,
  });

  final Device device;
  final Color accent;

  @override
  ConsumerState<AirConditionerControls> createState() =>
      _AirConditionerControlsState();
}

class _AirConditionerControlsState
    extends ConsumerState<AirConditionerControls> {
  int _selectedTimerHour = 2;
  bool _isHalfHour = false;
  int? _dragTemp;

  Color _modeAccent(String mode) {
    return switch (mode.toUpperCase()) {
      'COOL' => AppColors.auroraAccent,
      'DRY' => AppColors.orbTeal,
      'HEAT' => AppColors.auroraWarning,
      'AUTO' => AppColors.orbViolet,
      _ => AppColors.auroraAccent,
    };
  }

  void _sendAcCommand(DeviceCommand command) {
    ref
        .read(devicesControllerProvider.notifier)
        .updateDevice(widget.device.id, command);
  }

  void _adjustTemp(int delta) {
    HapticFeedback.selectionClick();
    final action = delta > 0 ? 'TEMPERATURE_PLUS' : 'TEMPERATURE_MINUS';
    final current = widget.device.temperature ?? 24;
    final next = (current + delta).clamp(16, 32);
    _sendAcCommand(
      DeviceCommand(isAc: true, acAction: action, temperature: next),
    );
  }

  void _setTemp(int temp) {
    HapticFeedback.selectionClick();
    _sendAcCommand(
      DeviceCommand(
        isAc: true,
        acAction: 'SET_TEMPERATURE',
        temperature: temp.clamp(16, 32),
      ),
    );
  }

  void _setMode(String mode) {
    HapticFeedback.selectionClick();
    _sendAcCommand(
      DeviceCommand(isAc: true, acAction: 'SET_MODE', mode: mode, isOn: true),
    );
  }

  void _setFan(String fan) {
    HapticFeedback.selectionClick();
    _sendAcCommand(DeviceCommand(isAc: true, acAction: 'SET_FAN', fan: fan));
  }

  void _toggleSwing() {
    HapticFeedback.selectionClick();
    final current = widget.device.acSwing ?? false;
    _sendAcCommand(
      DeviceCommand(isAc: true, acAction: 'SET_SWING', swing: !current),
    );
  }

  void _applyTimer() {
    HapticFeedback.mediumImpact();
    _sendAcCommand(
      DeviceCommand(
        isAc: true,
        acAction: 'SET_TIMER',
        hour: _selectedTimerHour,
        halfHour: _isHalfHour,
      ),
    );
  }

  void _cancelTimer() {
    HapticFeedback.mediumImpact();
    _sendAcCommand(
      const DeviceCommand(
        isAc: true,
        cancelTimer: true,
        acAction: 'CANCEL_TIMER',
      ),
    );
  }

  void _applyPreset(String preset) {
    HapticFeedback.mediumImpact();
    switch (preset) {
      case 'TURBO':
        _sendAcCommand(
          const DeviceCommand(
            isAc: true,
            mode: 'COOL',
            fan: 'HIGH',
            temperature: 20,
            isOn: true,
          ),
        );
      case 'ECO':
        _sendAcCommand(
          const DeviceCommand(
            isAc: true,
            mode: 'COOL',
            fan: 'AUTO',
            temperature: 26,
            isOn: true,
          ),
        );
      case 'SLEEP':
        _sendAcCommand(
          const DeviceCommand(
            isAc: true,
            mode: 'COOL',
            fan: 'LOW',
            swing: false,
            temperature: 27,
            isOn: true,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final device = widget.device;
    final isOn = device.isOn;
    final currentTemp = (_dragTemp ?? device.temperature ?? 24).clamp(16, 32);
    final currentMode = (device.acMode ?? 'COOL').toUpperCase();
    final currentFan = (device.acFan ?? 'AUTO').toUpperCase();
    final isSwing = device.acSwing ?? false;
    final isTimerActive = device.timerEnabled ?? false;
    final timerHour = device.timerHour ?? 0;
    final timerHalfHour = device.timerHalfHour ?? false;
    final activeAccent = isOn
        ? _modeAccent(currentMode)
        : AppColors.onDarkMuted;

    final scheme = theme.colorScheme;
    final cardShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(24),
      side: BorderSide(color: scheme.outlineVariant),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── KHỐI CHÍNH: CUNG XOAY NHIỆT ĐỘ 16°C–32°C (M3 CARD) ──
        Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          color: scheme.surface,
          shape: cardShape,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              children: [
                _AcArcDial(
                  temperature: currentTemp,
                  minTemp: 16,
                  maxTemp: 32,
                  mode: currentMode,
                  isOn: isOn,
                  accent: activeAccent,
                  subtitle: isOn
                      ? 'Quạt: $currentFan • Đảo gió: ${isSwing ? "Bật" : "Tắt"}'
                      : 'Điều hòa đang tắt',
                  onDragTemp: (val) => setState(() => _dragTemp = val),
                  onCommitTemp: (val) {
                    setState(() => _dragTemp = null);
                    if (val != (device.temperature ?? 24).clamp(16, 32)) {
                      _setTemp(val);
                    }
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton.filledTonal(
                      tooltip: 'Giảm 1°C',
                      style: IconButton.styleFrom(
                        fixedSize: const Size.square(52),
                      ),
                      icon: const Icon(Icons.remove_rounded),
                      onPressed: (isOn && currentTemp > 16)
                          ? () => _adjustTemp(-1)
                          : null,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                      ),
                      child: Text(
                        '16° – 32°C',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    IconButton.filledTonal(
                      tooltip: 'Tăng 1°C',
                      style: IconButton.styleFrom(
                        fixedSize: const Size.square(52),
                      ),
                      icon: const Icon(Icons.add_rounded),
                      onPressed: (isOn && currentTemp < 32)
                          ? () => _adjustTemp(1)
                          : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: AppSpacing.md),

        // ── CHẾ ĐỘ ĐIỀU HÒA (COOL, DRY, HEAT, AUTO) ──
        Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          color: scheme.surface,
          shape: cardShape,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Chế độ hoạt động',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    _modeCard(
                      'COOL',
                      'Lạnh',
                      Icons.ac_unit_rounded,
                      currentMode,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    _modeCard(
                      'DRY',
                      'Hút ẩm',
                      Icons.water_drop_outlined,
                      currentMode,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    _modeCard(
                      'HEAT',
                      'Sưởi',
                      Icons.wb_sunny_rounded,
                      currentMode,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    _modeCard(
                      'AUTO',
                      'Tự động',
                      Icons.auto_mode_rounded,
                      currentMode,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: AppSpacing.md),

        // ── TỐC ĐỘ QUẠT (FAN) & ĐẢO GIÓ (SWING) ──
        Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          color: scheme.surface,
          shape: cardShape,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.xs,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Tốc độ quạt',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  expandedInsets: EdgeInsets.zero,
                  segments: const [
                    ButtonSegment(value: 'AUTO', label: Text('Auto')),
                    ButtonSegment(value: 'LOW', label: Text('Nhẹ')),
                    ButtonSegment(value: 'MID', label: Text('Vừa')),
                    ButtonSegment(value: 'HIGH', label: Text('Mạnh')),
                  ],
                  selected: {
                    const {'AUTO', 'LOW', 'MID', 'HIGH'}.contains(currentFan)
                        ? currentFan
                        : 'AUTO',
                  },
                  onSelectionChanged: (sel) => _setFan(sel.single),
                ),
                const SizedBox(height: AppSpacing.xs),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(
                    Icons.air_rounded,
                    color: isSwing ? activeAccent : scheme.onSurfaceVariant,
                  ),
                  title: const Text('Đảo gió (Swing)'),
                  value: isSwing,
                  onChanged: (_) => _toggleSwing(),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: AppSpacing.md),

        // ── CÀI ĐẶT NHANH & HẸN GIỜ TẮT ──
        Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          color: scheme.surface,
          shape: cardShape,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.timer_outlined,
                    color: isTimerActive
                        ? scheme.secondary
                        : scheme.onSurfaceVariant,
                  ),
                  title: const Text('Hẹn giờ tắt'),
                  subtitle: Text(
                    isTimerActive
                        ? 'Tự tắt sau: $timerHour giờ ${timerHalfHour ? "30 phút" : ""}'
                        : 'Chưa thiết lập hẹn giờ',
                  ),
                  trailing: isTimerActive
                      ? TextButton(
                          onPressed: _cancelTimer,
                          style: TextButton.styleFrom(
                            foregroundColor: scheme.error,
                          ),
                          child: const Text('Hủy'),
                        )
                      : FilledButton.tonal(
                          onPressed: () =>
                              _openTimerSheet(context, activeAccent),
                          child: const Text('Cài đặt'),
                        ),
                  onTap: isTimerActive
                      ? _cancelTimer
                      : () => _openTimerSheet(context, activeAccent),
                ),
                const Divider(height: AppSpacing.md),
                Row(
                  children: [
                    _presetButton('TURBO', 'Làm mát nhanh', Icons.bolt_rounded),
                    const SizedBox(width: AppSpacing.sm),
                    _presetButton('ECO', 'Tiết kiệm điện', Icons.eco_rounded),
                    const SizedBox(width: AppSpacing.sm),
                    _presetButton('SLEEP', 'Chế độ ngủ', Icons.bedtime_rounded),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _openTimerSheet(BuildContext context, Color activeAccent) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Hẹn giờ tắt điều hòa',
                  style: Theme.of(
                    sheetContext,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tắt sau $_selectedTimerHour giờ ${_isHalfHour ? "30 phút" : "00 phút"}',
                  style: Theme.of(sheetContext).textTheme.bodyMedium?.copyWith(
                    color: activeAccent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final h in [1, 2, 3, 4, 6, 8, 12])
                      ChoiceChip(
                        label: Text('${h}h'),
                        selected: _selectedTimerHour == h,
                        onSelected: (_) {
                          setState(() => _selectedTimerHour = h);
                          setSheetState(() {});
                        },
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Cộng thêm 30 phút'),
                  value: _isHalfHour,
                  onChanged: (val) {
                    setState(() => _isHalfHour = val);
                    setSheetState(() {});
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    _applyTimer();
                  },
                  child: const Text('Kích hoạt hẹn giờ'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _modeCard(
    String modeKey,
    String title,
    IconData icon,
    String currentMode,
  ) {
    final isSelected = currentMode == modeKey && widget.device.isOn;
    final color = _modeAccent(modeKey);

    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: () => _setMode(modeKey),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            color: isSelected
                ? color.withValues(alpha: 0.16)
                : scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: isSelected ? color : scheme.outlineVariant,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                color: isSelected ? color : scheme.onSurfaceVariant,
                size: 20,
              ),
              const SizedBox(height: 4),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? color : scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _presetButton(String presetKey, String label, IconData icon) {
    return Expanded(
      child: Tooltip(
        message: label,
        child: FilledButton.tonalIcon(
          onPressed: () => _applyPreset(presetKey),
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
          ),
          icon: Icon(icon, size: 16),
          label: Text(
            presetKey,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }
}

class _AcArcDial extends StatefulWidget {
  const _AcArcDial({
    required this.temperature,
    required this.minTemp,
    required this.maxTemp,
    required this.mode,
    required this.isOn,
    required this.accent,
    required this.subtitle,
    required this.onDragTemp,
    required this.onCommitTemp,
  });

  final int temperature;
  final int minTemp;
  final int maxTemp;
  final String mode;
  final bool isOn;
  final Color accent;
  final String subtitle;
  final ValueChanged<int> onDragTemp;
  final ValueChanged<int> onCommitTemp;

  @override
  State<_AcArcDial> createState() => _AcArcDialState();
}

class _AcArcDialState extends State<_AcArcDial> {
  static const double _size = 232;
  static const double _startAngle = 3 * math.pi / 4; // 135°
  static const double _sweepAngle = 3 * math.pi / 2; // 270°

  int? _latestTemp;

  int _tempFromOffset(Offset localPosition) {
    final center = const Offset(_size / 2, _size / 2);
    final vector = localPosition - center;
    var angle = math.atan2(vector.dy, vector.dx);
    if (angle < 0) angle += 2 * math.pi;
    var rel = angle - _startAngle;
    if (rel < 0) rel += 2 * math.pi;
    // Clamp dead bottom zone (270°..360° relative) to nearest end
    if (rel > _sweepAngle) {
      final deadSpan = 2 * math.pi - _sweepAngle;
      rel = rel - _sweepAngle < deadSpan / 2 ? _sweepAngle : 0.0;
    }
    final progress = (rel / _sweepAngle).clamp(0.0, 1.0);
    return (widget.minTemp + progress * (widget.maxTemp - widget.minTemp))
        .round()
        .clamp(widget.minTemp, widget.maxTemp);
  }

  void _updateFromLocal(Offset pos) {
    final next = _tempFromOffset(pos);
    if (next != _latestTemp) {
      HapticFeedback.selectionClick();
    }
    _latestTemp = next;
    widget.onDragTemp(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress =
        ((widget.temperature - widget.minTemp) /
                (widget.maxTemp - widget.minTemp))
            .clamp(0.0, 1.0);

    return GestureDetector(
      onPanStart: (details) => _updateFromLocal(details.localPosition),
      onPanUpdate: (details) => _updateFromLocal(details.localPosition),
      onPanEnd: (_) {
        final next = _latestTemp ?? widget.temperature;
        _latestTemp = null;
        widget.onCommitTemp(next);
      },
      onTapUp: (details) {
        final next = _tempFromOffset(details.localPosition);
        _latestTemp = null;
        widget.onCommitTemp(next);
      },
      child: SizedBox(
        width: _size,
        height: _size - 16,
        child: Stack(
          alignment: Alignment.center,
          children: [
            CustomPaint(
              size: const Size(_size, _size),
              painter: _AcArcPainter(
                progress: progress,
                accent: widget.accent,
                isOn: widget.isOn,
                startAngle: _startAngle,
                sweepAngle: _sweepAngle,
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: widget.accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    widget.mode,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                      color: widget.isOn ? widget.accent : AppColors.ink54,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${widget.temperature}°C',
                  style: theme.textTheme.displayMedium?.copyWith(
                    fontSize: 48,
                    fontWeight: FontWeight.w700,
                    color: widget.isOn ? AppColors.ink : AppColors.ink38,
                    height: 1.05,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.subtitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11,
                    color: AppColors.ink54,
                  ),
                ),
              ],
            ),
            Positioned(
              left: 34,
              bottom: 6,
              child: Text(
                '${widget.minTemp}°',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink54,
                ),
              ),
            ),
            Positioned(
              right: 34,
              bottom: 6,
              child: Text(
                '${widget.maxTemp}°',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink54,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AcArcPainter extends CustomPainter {
  const _AcArcPainter({
    required this.progress,
    required this.accent,
    required this.isOn,
    required this.startAngle,
    required this.sweepAngle,
  });

  final double progress;
  final Color accent;
  final bool isOn;
  final double startAngle;
  final double sweepAngle;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 22;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // Outer tick marks
    const tickCount = 16;
    final tickPaint = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i <= tickCount; i++) {
      final t = i / tickCount;
      final a = startAngle + t * sweepAngle;
      final inner = radius + 8;
      final outer = radius + (i % 4 == 0 ? 14 : 11);
      tickPaint
        ..strokeWidth = i % 4 == 0 ? 1.8 : 1.1
        ..color = (t <= progress && isOn)
            ? accent.withValues(alpha: 0.75)
            : AppColors.ink.withValues(alpha: 0.16);
      canvas.drawLine(
        Offset(
          center.dx + math.cos(a) * inner,
          center.dy + math.sin(a) * inner,
        ),
        Offset(
          center.dx + math.cos(a) * outer,
          center.dy + math.sin(a) * outer,
        ),
        tickPaint,
      );
    }

    // Track arc
    final trackPaint = Paint()
      ..color = AppColors.ink.withValues(alpha: 0.09)
      ..strokeWidth = 12
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, startAngle, sweepAngle, false, trackPaint);

    // Active progress arc
    if (progress > 0) {
      final activePaint = Paint()
        ..color = isOn ? accent : AppColors.ink38
        ..strokeWidth = 12
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        rect,
        startAngle,
        sweepAngle * progress,
        false,
        activePaint,
      );
    }

    // Thumb indicator
    final thumbAngle = startAngle + sweepAngle * progress;
    final thumbCenter = Offset(
      center.dx + math.cos(thumbAngle) * radius,
      center.dy + math.sin(thumbAngle) * radius,
    );
    canvas.drawCircle(
      thumbCenter,
      10,
      Paint()..color = isOn ? accent.withValues(alpha: 0.25) : Colors.black12,
    );
    canvas.drawCircle(thumbCenter, 7, Paint()..color = Colors.white);
    canvas.drawCircle(
      thumbCenter,
      7,
      Paint()
        ..color = isOn ? accent : AppColors.ink38
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_AcArcPainter old) =>
      old.progress != progress || old.accent != accent || old.isOn != isOn;
}
