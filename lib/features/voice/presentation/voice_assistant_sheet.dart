import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/glass_tokens.dart';
import '../../../core/widgets/glass/glass_app_bar.dart';
import '../../../core/widgets/glass/glass_modal.dart';
import '../../authentication/presentation/auth_controller.dart';
import '../../home/data/home_providers.dart';
import '../domain/voice_models.dart';
import 'voice_assistant_controller.dart';

/// Nút micro mở trợ lý giọng nói. Ẩn khi chưa có nhà / chưa đăng nhập (giống
/// nút trên thanh điều hướng web).
class VoiceAssistantButton extends ConsumerWidget {
  const VoiceAssistantButton({this.size = 48, super.key});

  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final homeId = ref.watch(currentHomeIdProvider);
    final userId = ref.watch(
      authControllerProvider.select((s) => s.session?.userId),
    );
    if (homeId == null || userId == null) return const SizedBox.shrink();
    return GlassIconButton(
      icon: Icons.mic_none_rounded,
      tooltip: 'Điều khiển bằng giọng nói',
      size: size,
      onTap: () =>
          showVoiceAssistantSheet(context, ref, homeId: homeId, userId: userId),
    );
  }
}

/// Mở sheet trợ lý giọng nói và tự bật micro ngay (giống web).
Future<void> showVoiceAssistantSheet(
  BuildContext context,
  WidgetRef ref, {
  required String homeId,
  String? userId,
}) async {
  final controller = ref.read(voiceAssistantControllerProvider.notifier);
  unawaited(controller.open(homeId: homeId, userId: userId));
  final autoStart = Timer(
    const Duration(milliseconds: 200),
    () => unawaited(controller.startListening()),
  );
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    // Tablet: giữ sheet gọn ở giữa thay vì kéo dài hết bề ngang.
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => const VoiceAssistantSheet(),
  );
  autoStart.cancel();
  controller.close();
}

class VoiceAssistantSheet extends ConsumerWidget {
  const VoiceAssistantSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(voiceAssistantControllerProvider);
    final controller = ref.read(voiceAssistantControllerProvider.notifier);

    return GlassBottomSheet(
      maxHeightFactor: 0.9,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(
            serviceOnline: state.serviceOnline,
            ttsEnabled: state.ttsEnabled,
            isSpeaking: state.isSpeaking,
            onToggleTts: () => unawaited(controller.toggleTts()),
            onClose: () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(height: AppSpacing.lg),
          Center(
            child: _MicOrb(
              phase: state.phase,
              onTap: switch (state.phase) {
                VoicePhase.processing => null,
                VoicePhase.listening => controller.stopListening,
                _ => () => unawaited(controller.startListening()),
              },
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          _StatusLabel(phase: state.phase),
          if (state.transcript.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            _TranscriptCard(text: state.transcript),
          ],
          if (state.result case final result?) ...[
            const SizedBox(height: AppSpacing.sm + 4),
            _ResultCard(
              result: result,
              isSpeaking: state.isSpeaking,
              onReplay: () => unawaited(controller.replay()),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          _QuickCommands(
            commands: state.quickCommands,
            enabled: state.phase != VoicePhase.processing,
            onTap: (cmd) => unawaited(controller.sendCommand(cmd)),
          ),
          if (state.history.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            _History(
              items: state.history,
              onClear: controller.clearHistory,
              onTap: (item) =>
                  unawaited(controller.sendCommand(item.transcript)),
            ),
          ],
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.serviceOnline,
    required this.ttsEnabled,
    required this.isSpeaking,
    required this.onToggleTts,
    required this.onClose,
  });

  final bool? serviceOnline;
  final bool ttsEnabled;
  final bool isSpeaking;
  final VoidCallback onToggleTts;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: theme.colorScheme.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Icon(Icons.mic_rounded, color: theme.colorScheme.primary),
        ),
        const SizedBox(width: AppSpacing.sm + 4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Trợ lý giọng nói HESTA',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  if (serviceOnline != null) ...[
                    _OnlineDot(online: serviceOnline!),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      serviceOnline == null
                          ? 'Điều khiển thiết bị bằng giọng nói'
                          : serviceOnline!
                          ? 'Online'
                          : 'Offline',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: ttsEnabled
              ? 'Giọng phản hồi: đang bật'
              : 'Giọng phản hồi: đang tắt',
          onPressed: onToggleTts,
          icon: Icon(
            ttsEnabled ? Icons.volume_up_rounded : Icons.volume_off_rounded,
            color: ttsEnabled
                ? (isSpeaking ? AppColors.auroraMintOnLight : null)
                : muted,
          ),
        ),
        IconButton(
          tooltip: 'Đóng',
          onPressed: onClose,
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    );
  }
}

class _OnlineDot extends StatelessWidget {
  const _OnlineDot({required this.online});

  final bool online;

  @override
  Widget build(BuildContext context) {
    final color = online ? AppColors.auroraMint : AppColors.auroraError;
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        boxShadow: GlassTokens.glow(color, intensity: 0.4),
      ),
    );
  }
}

/// Nút micro lớn ở giữa, đổi màu / biểu tượng theo trạng thái.
class _MicOrb extends StatefulWidget {
  const _MicOrb({required this.phase, required this.onTap});

  final VoicePhase phase;
  final VoidCallback? onTap;

  @override
  State<_MicOrb> createState() => _MicOrbState();
}

class _MicOrbState extends State<_MicOrb> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void initState() {
    super.initState();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant _MicOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.phase != widget.phase) _syncAnimation();
  }

  void _syncAnimation() {
    if (widget.phase == VoicePhase.listening) {
      _pulse.repeat();
    } else {
      _pulse
        ..stop()
        ..reset();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = switch (widget.phase) {
      VoicePhase.idle => theme.colorScheme.primary,
      VoicePhase.listening => AppColors.auroraError,
      VoicePhase.processing => AppColors.auroraWarning,
      VoicePhase.success => AppColors.auroraMint,
      VoicePhase.error => AppColors.auroraError,
    };
    const size = 96.0;

    final Widget icon = switch (widget.phase) {
      VoicePhase.listening => _WaveformBars(animation: _pulse),
      VoicePhase.processing => const SizedBox(
        width: 34,
        height: 34,
        child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white),
      ),
      VoicePhase.success => const Icon(
        Icons.check_rounded,
        color: Colors.white,
        size: 40,
      ),
      VoicePhase.error => const Icon(
        Icons.close_rounded,
        color: Colors.white,
        size: 40,
      ),
      VoicePhase.idle => const Icon(
        Icons.mic_rounded,
        color: Colors.white,
        size: 40,
      ),
    };

    return Semantics(
      button: true,
      label: widget.phase == VoicePhase.listening
          ? 'Dừng nghe và gửi lệnh'
          : 'Nhấn để nói',
      child: GestureDetector(
        onTap: widget.onTap,
        child: SizedBox(
          width: size * 1.6,
          height: size * 1.6,
          child: AnimatedBuilder(
            animation: _pulse,
            builder: (context, child) {
              return Stack(
                alignment: Alignment.center,
                children: [
                  if (widget.phase == VoicePhase.listening)
                    for (final offset in const [0.0, 0.5])
                      _Ripple(
                        progress: (_pulse.value + offset) % 1,
                        color: color,
                        size: size,
                      ),
                  child!,
                ],
              );
            },
            child: AnimatedContainer(
              duration: GlassTokens.durationMed,
              curve: GlassTokens.curve,
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                boxShadow: GlassTokens.glow(color, intensity: 0.6),
              ),
              alignment: Alignment.center,
              child: icon,
            ),
          ),
        ),
      ),
    );
  }
}

class _Ripple extends StatelessWidget {
  const _Ripple({
    required this.progress,
    required this.color,
    required this.size,
  });

  final double progress;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scale = 1 + progress * 0.6;
    return Container(
      width: size * scale,
      height: size * scale,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.22 * (1 - progress)),
      ),
    );
  }
}

class _WaveformBars extends StatelessWidget {
  const _WaveformBars({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 5; i++)
            Container(
              width: 4,
              height:
                  10 +
                  18 *
                      (0.5 +
                          0.5 *
                              math.sin(
                                (animation.value * 2 * math.pi) + i * 0.9,
                              )),
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
            ),
        ],
      ),
    );
  }
}

class _StatusLabel extends StatelessWidget {
  const _StatusLabel({required this.phase});

  final VoicePhase phase;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (text, color) = switch (phase) {
      VoicePhase.idle => ('Nhấn vào micro để nói', null),
      VoicePhase.listening => (
        'Đang nghe… nói xong sẽ tự gửi, hoặc nhấn để dừng',
        AppColors.auroraError,
      ),
      VoicePhase.processing => ('Đang xử lý lệnh…', AppColors.auroraWarning),
      VoicePhase.success => (
        'Thực thi thành công!',
        AppColors.auroraMintOnLight,
      ),
      VoicePhase.error => ('Có lỗi, nhấn micro để thử lại', AppColors.error),
    };
    return Text(
      text,
      textAlign: TextAlign.center,
      style: theme.textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.w600,
        color: color,
      ),
    );
  }
}

class _TranscriptCard extends StatelessWidget {
  const _TranscriptCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.12),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Bạn vừa nói:',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '"$text"',
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Màu / nhãn / biểu tượng theo mã lỗi, giống hộp kết quả trên web.
({Color color, String label, IconData icon}) _resultStyle(
  bool success,
  String? errorCode,
) {
  if (success) {
    return (
      color: AppColors.auroraMintOnLight,
      label: 'Thành công',
      icon: Icons.check_circle_rounded,
    );
  }
  return switch (errorCode) {
    'DEVICE_OFFLINE' => (
      color: AppColors.auroraWarning,
      label: 'Chưa kết nối / Ngoại tuyến',
      icon: Icons.power_off_rounded,
    ),
    'ACCESS_DENIED' || 'UNAUTHORIZED' => (
      color: AppColors.orbViolet,
      label: 'Không có quyền',
      icon: Icons.lock_rounded,
    ),
    'GATEWAY_DISCONNECTED' => (
      color: AppColors.auroraError,
      label: 'Lỗi Gateway MQTT',
      icon: Icons.router_rounded,
    ),
    _ => (
      color: AppColors.auroraError,
      label: 'Thất bại',
      icon: Icons.error_rounded,
    ),
  };
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.result,
    required this.isSpeaking,
    required this.onReplay,
  });

  final VoiceResult result;
  final bool isSpeaking;
  final VoidCallback onReplay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = _resultStyle(result.success, result.errorCode);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: style.color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: style.color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(style.icon, color: style.color, size: 22),
              const SizedBox(width: AppSpacing.sm + 2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      style.label,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: style.color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(result.message, style: theme.textTheme.bodyMedium),
                    if (result.durationMs > 0) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Phản hồi: ${result.durationMs.round()}ms',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.55,
                          ),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Nghe lại câu phản hồi',
                onPressed: onReplay,
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.volume_up_rounded,
                  color: isSpeaking ? style.color : null,
                ),
              ),
            ],
          ),
          if (result.subCommands.length > 1) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Chi tiết từng thiết bị:',
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            for (final sub in result.subCommands) _SubCommandRow(sub: sub),
          ],
        ],
      ),
    );
  }
}

class _SubCommandRow extends StatelessWidget {
  const _SubCommandRow({required this.sub});

  final SubCommandResult sub;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = _resultStyle(sub.success, sub.errorCode);
    final tag = sub.success
        ? 'OK'
        : switch (sub.errorCode) {
            'DEVICE_OFFLINE' => 'Offline',
            'ACCESS_DENIED' || 'UNAUTHORIZED' => 'Không có quyền',
            _ => 'Lỗi',
          };
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: style.color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          Expanded(child: Text(sub.message, style: theme.textTheme.bodySmall)),
          const SizedBox(width: AppSpacing.sm),
          Text(
            tag,
            style: theme.textTheme.labelSmall?.copyWith(
              color: style.color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickCommands extends StatelessWidget {
  const _QuickCommands({
    required this.commands,
    required this.enabled,
    required this.onTap,
  });

  final List<String> commands;
  final bool enabled;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Lệnh mẫu (chạm để chạy thử)',
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final cmd in commands)
              ActionChip(
                label: Text('"$cmd"'),
                onPressed: enabled ? () => onTap(cmd) : null,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _History extends StatelessWidget {
  const _History({
    required this.items,
    required this.onClear,
    required this.onTap,
  });

  final List<VoiceResult> items;
  final VoidCallback onClear;
  final ValueChanged<VoiceResult> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Lịch sử gần đây',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            TextButton(onPressed: onClear, child: const Text('Xóa lịch sử')),
          ],
        ),
        for (final item in items)
          InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: () => onTap(item),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: item.success
                          ? AppColors.auroraMint
                          : AppColors.auroraError,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm + 2),
                  Expanded(
                    child: Text(
                      item.transcript,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  if (item.durationMs > 0)
                    Text(
                      '${item.durationMs.round()}ms',
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  const SizedBox(width: AppSpacing.sm),
                  Icon(Icons.replay_rounded, size: 16, color: muted),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
