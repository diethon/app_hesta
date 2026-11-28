import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/glass_tokens.dart';
import '../../../../core/widgets/glass/glass.dart';
import '../../data/device_providers.dart';
import '../../domain/device.dart';

/// Mã phím gửi xuống TV qua lệnh tuỳ chỉnh `TV_KEY` (`{"key": ...}`).
abstract final class TvKeys {
  static const action = 'TV_KEY';
  static const up = 'UP';
  static const down = 'DOWN';
  static const left = 'LEFT';
  static const right = 'RIGHT';
  static const ok = 'OK';
  static const back = 'BACK';
  static const home = 'HOME';
  static const menu = 'MENU';
  static const input = 'INPUT';
  static const mute = 'MUTE';
  static const volumeUp = 'VOLUME_UP';
  static const volumeDown = 'VOLUME_DOWN';
  static const channelUp = 'CHANNEL_UP';
  static const channelDown = 'CHANNEL_DOWN';
  static const playPause = 'PLAY_PAUSE';
  static const rewind = 'REWIND';
  static const forward = 'FAST_FORWARD';
  static const settings = 'SETTINGS';
  static const guide = 'GUIDE';
  static String digit(int d) => 'NUM_$d';
  static String app(String id) => 'APP_$id';
}

/// Bảng điều khiển remote TV — dùng trong màn chi tiết TV và màn Remote
/// toàn màn hình. Trạng thái âm lượng / kênh / tắt tiếng là trạng thái UI
/// lạc quan (TV IR không phản hồi lại), lệnh thật gửi qua
/// [DevicesController.updateDevice] với `customAction: TV_KEY`.
class TvRemotePanel extends ConsumerStatefulWidget {
  const TvRemotePanel({required this.device, this.onFeedback, super.key});

  final Device device;

  /// Gọi mỗi khi bấm phím — để màn ngoài hiện OSD (VD "Âm lượng 24").
  final ValueChanged<String>? onFeedback;

  @override
  ConsumerState<TvRemotePanel> createState() => _TvRemotePanelState();
}

class _TvRemotePanelState extends ConsumerState<TvRemotePanel> {
  int _volume = 20;
  int _channel = 1;
  bool _muted = false;
  bool _playing = true;

  Device get _device => widget.device;

  Future<void> _send(String key, {String? feedback}) async {
    unawaited(HapticFeedback.selectionClick());
    if (feedback != null) widget.onFeedback?.call(feedback);
    try {
      await ref
          .read(devicesControllerProvider.notifier)
          .updateDevice(
            _device.id,
            DeviceCommand(
              customAction: TvKeys.action,
              customParams: {'key': key},
            ),
          );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Không gửi được lệnh tới TV')),
        );
    }
  }

  Future<void> _power() async {
    unawaited(HapticFeedback.mediumImpact());
    widget.onFeedback?.call(_device.isOn ? 'Tắt TV' : 'Bật TV');
    try {
      await ref
          .read(devicesControllerProvider.notifier)
          .updateDevice(_device.id, DeviceCommand(isOn: !_device.isOn));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Không bật/tắt được TV')));
    }
  }

  void _volumeStep(int delta) {
    setState(() {
      _muted = false;
      _volume = (_volume + delta).clamp(0, 100);
    });
    _send(
      delta > 0 ? TvKeys.volumeUp : TvKeys.volumeDown,
      feedback: 'Âm lượng $_volume',
    );
  }

  void _channelStep(int delta) {
    setState(() => _channel = (_channel + delta).clamp(1, 999));
    _send(
      delta > 0 ? TvKeys.channelUp : TvKeys.channelDown,
      feedback: 'Kênh $_channel',
    );
  }

  Future<void> _openKeypad() async {
    final channel = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (_) => const _NumberPadSheet(),
    );
    if (channel == null) return;
    setState(() => _channel = channel);
    widget.onFeedback?.call('Kênh $channel');
    for (final digit in channel.toString().split('')) {
      await _send(TvKeys.digit(int.parse(digit)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final on = _device.isOn;
    final offline = _device.status == DeviceStatus.offline;

    return GlassContainer(
      radius: AppRadius.hero,
      blur: GlassTokens.blurLg,
      active: true,
      shadows: GlassTokens.shadowSoft,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Opacity(
        opacity: offline ? 0.5 : 1,
        child: AbsorbPointer(
          absorbing: offline,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Header: nguồn + trạng thái + nguồn vào ───────────────
              Row(
                children: [
                  _RemoteKey.circle(
                    icon: Icons.power_settings_new_rounded,
                    tooltip: on ? 'Tắt TV' : 'Bật TV',
                    filled: true,
                    color: on ? AppColors.ink : AppColors.ink38,
                    onTap: _power,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Remote', style: theme.textTheme.titleLarge),
                        Text(
                          offline
                              ? 'TV ngoại tuyến'
                              : (on
                                    ? 'Đang bật • Kênh $_channel'
                                    : 'TV đang tắt — chạm nút nguồn'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _RemoteKey.circle(
                    icon: Icons.input_rounded,
                    tooltip: 'Nguồn vào',
                    onTap: () => _send(TvKeys.input, feedback: 'Nguồn vào'),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  _RemoteKey.circle(
                    icon: _muted
                        ? Icons.volume_off_rounded
                        : Icons.volume_up_rounded,
                    tooltip: 'Tắt tiếng',
                    active: _muted,
                    onTap: () {
                      setState(() => _muted = !_muted);
                      _send(
                        TvKeys.mute,
                        feedback: _muted ? 'Tắt tiếng' : 'Âm lượng $_volume',
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),

              // ── D-pad ───────────────────────────────────────────────
              Center(
                child: _DPad(
                  onKey: (key, label) => _send(key, feedback: label),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              // ── Back / Home / Menu ──────────────────────────────────
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _RemoteKey.circle(
                    icon: Icons.undo_rounded,
                    tooltip: 'Quay lại',
                    onTap: () => _send(TvKeys.back),
                  ),
                  _RemoteKey.circle(
                    icon: Icons.home_rounded,
                    tooltip: 'Trang chủ TV',
                    onTap: () => _send(TvKeys.home, feedback: 'Trang chủ'),
                  ),
                  _RemoteKey.circle(
                    icon: Icons.menu_rounded,
                    tooltip: 'Menu',
                    onTap: () => _send(TvKeys.menu, feedback: 'Menu'),
                  ),
                  _RemoteKey.circle(
                    icon: Icons.dialpad_rounded,
                    tooltip: 'Bàn phím số',
                    onTap: _openKeypad,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),

              // ── Rocker âm lượng / kênh + media ──────────────────────
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _Rocker(
                    label: 'VOL',
                    value: _muted ? 'Mute' : '$_volume',
                    upIcon: Icons.add_rounded,
                    downIcon: Icons.remove_rounded,
                    onUp: () => _volumeStep(1),
                    onDown: () => _volumeStep(-1),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        _VolumeMeter(level: _muted ? 0 : _volume / 100),
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _RemoteKey.circle(
                              icon: Icons.fast_rewind_rounded,
                              tooltip: 'Tua lại',
                              size: 46,
                              onTap: () => _send(TvKeys.rewind),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            _RemoteKey.circle(
                              icon: _playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              tooltip: 'Phát / Tạm dừng',
                              size: 54,
                              filled: true,
                              color: AppColors.ink,
                              onTap: () {
                                setState(() => _playing = !_playing);
                                _send(
                                  TvKeys.playPause,
                                  feedback: _playing ? 'Phát' : 'Tạm dừng',
                                );
                              },
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            _RemoteKey.circle(
                              icon: Icons.fast_forward_rounded,
                              tooltip: 'Tua nhanh',
                              size: 46,
                              onTap: () => _send(TvKeys.forward),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  _Rocker(
                    label: 'CH',
                    value: '$_channel',
                    upIcon: Icons.keyboard_arrow_up_rounded,
                    downIcon: Icons.keyboard_arrow_down_rounded,
                    onUp: () => _channelStep(1),
                    onDown: () => _channelStep(-1),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),

              // ── Lối tắt ứng dụng / tiện ích ─────────────────────────
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                alignment: WrapAlignment.center,
                children: [
                  for (final (id, label, icon) in const [
                    ('MOVIES', 'Phim', Icons.movie_outlined),
                    ('VIDEO', 'Video', Icons.smart_display_outlined),
                    ('MUSIC', 'Nhạc', Icons.music_note_outlined),
                    ('BROWSER', 'Web', Icons.public_rounded),
                  ])
                    _AppChip(
                      icon: icon,
                      label: label,
                      onTap: () => _send(TvKeys.app(id), feedback: label),
                    ),
                  _AppChip(
                    icon: Icons.list_alt_rounded,
                    label: 'Lịch phát',
                    onTap: () => _send(TvKeys.guide, feedback: 'Lịch phát'),
                  ),
                  _AppChip(
                    icon: Icons.tune_rounded,
                    label: 'Cài đặt',
                    onTap: () => _send(TvKeys.settings, feedback: 'Cài đặt'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// D-pad tròn: vòng trắng với 4 mũi tên, nút OK mực đen ở giữa.
class _DPad extends StatelessWidget {
  const _DPad({required this.onKey});

  final void Function(String key, String label) onKey;

  @override
  Widget build(BuildContext context) {
    const size = 228.0;
    Widget arrow(Alignment a, IconData icon, String key, String label) {
      return Align(
        alignment: a,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: _RepeatButton(
            onTrigger: () => onKey(key, label),
            child: SizedBox.square(
              dimension: 64,
              child: Icon(icon, size: 30, color: AppColors.ink70),
            ),
          ),
        ),
      );
    }

    return SizedBox.square(
      dimension: size,
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.white, Color(0xFFEDEDEB)],
          ),
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1A000000),
              blurRadius: 24,
              offset: Offset(0, 12),
            ),
          ],
        ),
        child: Stack(
          children: [
            arrow(
              Alignment.topCenter,
              Icons.keyboard_arrow_up_rounded,
              TvKeys.up,
              '▲',
            ),
            arrow(
              Alignment.bottomCenter,
              Icons.keyboard_arrow_down_rounded,
              TvKeys.down,
              '▼',
            ),
            arrow(
              Alignment.centerLeft,
              Icons.keyboard_arrow_left_rounded,
              TvKeys.left,
              '◀',
            ),
            arrow(
              Alignment.centerRight,
              Icons.keyboard_arrow_right_rounded,
              TvKeys.right,
              '▶',
            ),
            Center(
              child: Semantics(
                button: true,
                label: 'OK',
                child: GestureDetector(
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    onKey(TvKeys.ok, 'OK');
                  },
                  child: Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.ink,
                      boxShadow: GlassTokens.glow(Colors.black, intensity: 0.7),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'OK',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nút bấm giữ để lặp (mũi tên, âm lượng, kênh) — như remote thật.
class _RepeatButton extends StatefulWidget {
  const _RepeatButton({required this.onTrigger, required this.child});

  final VoidCallback onTrigger;
  final Widget child;

  @override
  State<_RepeatButton> createState() => _RepeatButtonState();
}

class _RepeatButtonState extends State<_RepeatButton> {
  Timer? _delay;
  Timer? _repeat;
  bool _pressed = false;

  void _start() {
    setState(() => _pressed = true);
    widget.onTrigger();
    _delay = Timer(const Duration(milliseconds: 420), () {
      _repeat = Timer.periodic(
        const Duration(milliseconds: 160),
        (_) => widget.onTrigger(),
      );
    });
  }

  void _stop() {
    _delay?.cancel();
    _repeat?.cancel();
    if (mounted) setState(() => _pressed = false);
  }

  @override
  void dispose() {
    _delay?.cancel();
    _repeat?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _start(),
      onPointerUp: (_) => _stop(),
      onPointerCancel: (_) => _stop(),
      child: AnimatedContainer(
        duration: GlassTokens.durationFast,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _pressed
              ? AppColors.primary.withValues(alpha: 0.14)
              : Colors.transparent,
        ),
        child: widget.child,
      ),
    );
  }
}

/// Rocker dọc kiểu remote (VOL / CH): + ở trên, nhãn giữa, − ở dưới.
class _Rocker extends StatelessWidget {
  const _Rocker({
    required this.label,
    required this.value,
    required this.upIcon,
    required this.downIcon,
    required this.onUp,
    required this.onDown,
  });

  final String label;
  final String value;
  final IconData upIcon;
  final IconData downIcon;
  final VoidCallback onUp;
  final VoidCallback onDown;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 72,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        color: AppColors.ink.withValues(alpha: 0.05),
        border: Border.all(color: AppColors.ink.withValues(alpha: 0.06)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            label: '$label +',
            child: _RepeatButton(
              onTrigger: onUp,
              child: SizedBox.square(
                dimension: 58,
                child: Icon(upIcon, color: AppColors.ink),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
            ),
          ),
          Text(value, style: theme.textTheme.titleMedium),
          const SizedBox(height: 6),
          Semantics(
            button: true,
            label: '$label −',
            child: _RepeatButton(
              onTrigger: onDown,
              child: SizedBox.square(
                dimension: 58,
                child: Icon(downIcon, color: AppColors.ink),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Vạch âm lượng dạng cột nhỏ.
class _VolumeMeter extends StatelessWidget {
  const _VolumeMeter({required this.level});

  final double level;

  @override
  Widget build(BuildContext context) {
    const bars = 14;
    return SizedBox(
      height: 34,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < bars; i++)
            AnimatedContainer(
              duration: GlassTokens.durationFast,
              width: 5,
              height: 8 + 26 * (i / (bars - 1)),
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                color: (i + 1) / bars <= level + 0.001
                    ? AppColors.primary
                    : AppColors.ink.withValues(alpha: 0.1),
              ),
            ),
        ],
      ),
    );
  }
}

class _AppChip extends StatelessWidget {
  const _AppChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            color: Colors.white,
            border: Border.all(color: AppColors.ink.withValues(alpha: 0.06)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: AppColors.ink70),
              const SizedBox(width: 6),
              Text(label, style: theme.textTheme.labelMedium),
            ],
          ),
        ),
      ),
    );
  }
}

class _RemoteKey extends StatelessWidget {
  const _RemoteKey.circle({
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.size = 52,
    this.filled = false,
    this.active = false,
    this.color,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final double size;
  final bool filled;
  final bool active;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final bg = filled
        ? (color ?? AppColors.ink)
        : (active ? AppColors.primarySoft : Colors.white);
    final fg = filled
        ? Colors.white
        : (active ? AppColors.primary : AppColors.ink);

    final button = Semantics(
      button: true,
      label: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: GlassTokens.durationFast,
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: bg,
            border: filled
                ? null
                : Border.all(color: AppColors.ink.withValues(alpha: 0.06)),
            boxShadow: filled
                ? GlassTokens.glow(bg, intensity: 0.8)
                : const [
                    BoxShadow(
                      color: Color(0x0F000000),
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    ),
                  ],
          ),
          child: Icon(icon, color: fg, size: size * 0.44),
        ),
      ),
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

/// Bàn phím số chọn kênh.
class _NumberPadSheet extends StatefulWidget {
  const _NumberPadSheet();

  @override
  State<_NumberPadSheet> createState() => _NumberPadSheetState();
}

class _NumberPadSheetState extends State<_NumberPadSheet> {
  String _input = '';

  void _tap(String d) {
    HapticFeedback.selectionClick();
    if (_input.length >= 3) return;
    setState(() => _input += d);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget key(String label, {VoidCallback? onTap, IconData? icon}) {
      return GestureDetector(
        onTap: onTap ?? () => _tap(label),
        child: Container(
          height: 64,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            color: Colors.white,
            boxShadow: GlassTokens.shadowSoft,
          ),
          alignment: Alignment.center,
          child: icon != null
              ? Icon(icon, color: AppColors.ink)
              : Text(label, style: theme.textTheme.headlineSmall),
        ),
      );
    }

    return SafeArea(
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _input.isEmpty ? 'Nhập số kênh' : _input,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.displaySmall?.copyWith(
                    color: _input.isEmpty
                        ? theme.colorScheme.onSurface.withValues(alpha: 0.35)
                        : AppColors.ink,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.9,
                  children: [
                    for (var i = 1; i <= 9; i++) key('$i'),
                    key(
                      '',
                      icon: Icons.backspace_outlined,
                      onTap: () => setState(
                        () => _input = _input.isEmpty
                            ? ''
                            : _input.substring(0, _input.length - 1),
                      ),
                    ),
                    key('0'),
                    key(
                      '',
                      icon: Icons.check_rounded,
                      onTap: () {
                        final n = int.tryParse(_input);
                        Navigator.of(
                          context,
                        ).pop(n == null || n == 0 ? null : n);
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
