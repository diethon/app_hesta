import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../gesture/presentation/gesture_common.dart';
import '../data/biometric_providers.dart';
import '../domain/biometric_models.dart';
import 'biometric_widgets.dart';

/// Đăng ký vân tay từ app: nhập tên -> app gửi lệnh tới cửa -> làm theo hướng dẫn
/// (đặt tay, nhấc tay, đặt lại) do ESP32 báo về theo thời gian thực.
class FingerprintEnrollScreen extends ConsumerStatefulWidget {
  const FingerprintEnrollScreen({required this.overview, super.key});

  final BiometricOverview overview;

  @override
  ConsumerState<FingerprintEnrollScreen> createState() =>
      _FingerprintEnrollScreenState();
}

class _FingerprintEnrollScreenState
    extends ConsumerState<FingerprintEnrollScreen> {
  final _name = TextEditingController();
  String? _doorId;
  String? _memberId;
  Fingerprint? _enrollment;
  bool _starting = false;
  String? _error;
  Timer? _poll;

  static const _pollInterval = Duration(milliseconds: 900);

  @override
  void initState() {
    super.initState();
    final doors = widget.overview.doors;
    _doorId = doors.isEmpty ? null : doors.first.id;
  }

  @override
  void dispose() {
    _poll?.cancel();
    _name.dispose();
    super.dispose();
  }

  bool get _enrolling =>
      _enrollment != null && _enrollment!.status == FingerprintStatus.enrolling;

  Future<void> _start() async {
    final label = _name.text.trim();
    if (label.isEmpty) {
      setState(
        () => _error = 'Hãy đặt tên cho vân tay (ví dụ: "Ngón trỏ phải - Bố").',
      );
      return;
    }
    if (_doorId == null) {
      setState(() => _error = 'Hãy chọn cửa có cảm biến vân tay.');
      return;
    }
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      final fp = await ref
          .read(biometricRepositoryProvider)
          .startFingerprintEnrollment(
            homeId: widget.overview.homeId,
            doorDeviceId: _doorId!,
            label: label,
            userId: _memberId,
          );
      if (!mounted) return;
      setState(() {
        _enrollment = fp;
        _starting = false;
      });
      _startPolling();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _error = e.toString();
      });
    }
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(_pollInterval, (_) => _refresh());
  }

  Future<void> _refresh() async {
    final current = _enrollment;
    if (current == null) return;
    try {
      final fp = await ref
          .read(biometricRepositoryProvider)
          .getFingerprint(widget.overview.homeId, current.id);
      if (!mounted) return;
      setState(() => _enrollment = fp);
      if (fp.isFinished) {
        _poll?.cancel();
        ref.invalidate(biometricControllerProvider);
      }
    } catch (_) {
      // Mất mạng thoáng qua: thử lại ở chu kỳ sau
    }
  }

  Future<void> _cancel() async {
    final current = _enrollment;
    _poll?.cancel();
    if (current != null && _enrolling) {
      try {
        final fp = await ref
            .read(biometricRepositoryProvider)
            .cancelFingerprintEnrollment(widget.overview.homeId, current.id);
        if (mounted) setState(() => _enrollment = fp);
      } catch (e) {
        if (mounted) setState(() => _error = e.toString());
      }
    }
    ref.invalidate(biometricControllerProvider);
  }

  Future<void> _back() async {
    if (_enrolling) {
      final ok = await gestureConfirm(
        context,
        title: 'Hủy đăng ký vân tay?',
        message:
            'Cảm biến đang chờ bạn đặt ngón tay. Thoát sẽ hủy lần đăng ký này.',
        confirmLabel: 'Hủy đăng ký',
      );
      if (!ok) return;
      await _cancel();
    }
    if (mounted) {
      Navigator.of(
        context,
      ).pop(_enrollment?.status == FingerprintStatus.active);
    }
  }

  void _retry() {
    setState(() {
      _enrollment = null;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_enrolling,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: BiometricScaffold(
        title: 'Đăng ký vân tay',
        subtitle: 'Cảm biến vân tay ở cửa',
        onBack: _back,
        body: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screen,
            AppSpacing.md,
            AppSpacing.screen,
            AppSpacing.navClearance,
          ),
          children: [
            if (_error != null) ...[
              GestureErrorBanner(message: _error!),
              const SizedBox(height: AppSpacing.sm),
            ],
            if (_enrollment == null) ..._form() else ..._progress(_enrollment!),
          ],
        ),
      ),
    );
  }

  List<Widget> _form() => [
    const GestureInfoCard(
      icon: Icons.fingerprint_rounded,
      text:
          'Vân tay được lưu ngay trong cảm biến của cửa (không gửi lên máy chủ). '
          'Sau khi bấm "Bắt đầu", hãy đứng cạnh cửa và đặt ngón tay lên cảm biến 2 lần theo hướng dẫn.',
    ),
    const SizedBox(height: AppSpacing.md),
    BiometricFormFields(
      nameController: _name,
      nameLabel: 'Tên vân tay',
      nameHint: 'Ví dụ: Ngón trỏ phải - Bố',
      overview: widget.overview,
      doorId: _doorId,
      onDoorChanged: (v) => setState(() => _doorId = v),
      memberId: _memberId,
      onMemberChanged: (v) => setState(() => _memberId = v),
    ),
    const SizedBox(height: AppSpacing.lg),
    BiometricPrimaryButton(
      label: 'Bắt đầu đăng ký',
      icon: Icons.fingerprint_rounded,
      busy: _starting,
      onPressed: _start,
    ),
  ];

  List<Widget> _progress(Fingerprint fp) {
    final theme = Theme.of(context);
    final view = _StepView.of(fp);
    return [
      GlassContainer(
        radius: AppRadius.card,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xl,
        ),
        child: Column(
          children: [
            _FingerprintPulse(
              color: view.color(theme),
              icon: view.icon,
              animate: view.waitingForFinger,
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              view.title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              fp.message ?? view.hint,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            _StepDots(current: view.stepIndex, failed: view.failed),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '${fp.doorName ?? 'Cửa'} · vị trí #${fp.fingerprintId} · ${fp.label}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.lg),
      if (_enrolling)
        OutlinedButton.icon(
          onPressed: _cancel,
          icon: const Icon(Icons.close_rounded),
          label: const Text('Hủy đăng ký'),
        )
      else if (fp.status == FingerprintStatus.active)
        BiometricPrimaryButton(
          label: 'Hoàn tất',
          icon: Icons.check_rounded,
          onPressed: () => Navigator.of(context).pop(true),
        )
      else
        BiometricPrimaryButton(
          label: 'Thử lại',
          icon: Icons.refresh_rounded,
          onPressed: _retry,
        ),
    ];
  }
}

/// Nội dung hiển thị cho từng bước ESP32 báo về.
class _StepView {
  const _StepView({
    required this.title,
    required this.hint,
    required this.icon,
    required this.stepIndex,
    this.waitingForFinger = false,
    this.failed = false,
    this.success = false,
  });

  final String title;
  final String hint;
  final IconData icon;
  final int stepIndex; // 0 gửi lệnh, 1 lần 1, 2 nhấc tay, 3 lần 2, 4 xong
  final bool waitingForFinger;
  final bool failed;
  final bool success;

  Color color(ThemeData theme) => failed
      ? theme.colorScheme.error
      : success
      ? Colors.green.shade600
      : theme.colorScheme.primary;

  static _StepView of(Fingerprint fp) {
    switch (fp.status) {
      case FingerprintStatus.active:
        return const _StepView(
          title: 'Đăng ký thành công!',
          hint: 'Từ giờ đặt ngón tay này lên cảm biến để mở cửa chính.',
          icon: Icons.verified_rounded,
          stepIndex: 4,
          success: true,
        );
      case FingerprintStatus.failed:
        return const _StepView(
          title: 'Đăng ký chưa thành công',
          hint: 'Hãy thử lại.',
          icon: Icons.error_outline_rounded,
          stepIndex: 0,
          failed: true,
        );
      case FingerprintStatus.cancelled:
        return const _StepView(
          title: 'Đã hủy đăng ký',
          hint: 'Bạn có thể bắt đầu lại bất cứ lúc nào.',
          icon: Icons.block_rounded,
          stepIndex: 0,
          failed: true,
        );
      case FingerprintStatus.enrolling:
        break;
    }
    return switch (fp.progressStep) {
      FingerprintStep.placeFinger1 => const _StepView(
        title: 'Đặt ngón tay lên cảm biến',
        hint: 'Đặt phẳng ngón tay, giữ yên cho đến khi được báo nhấc ra.',
        icon: Icons.fingerprint_rounded,
        stepIndex: 1,
        waitingForFinger: true,
      ),
      FingerprintStep.removeFinger => const _StepView(
        title: 'Nhấc ngón tay ra',
        hint: 'Lần 1 đã xong. Nhấc tay ra khỏi cảm biến.',
        icon: Icons.back_hand_outlined,
        stepIndex: 2,
      ),
      FingerprintStep.retryRemove => const _StepView(
        title: 'Nhấc tay ra và thử lại',
        hint: 'Ảnh vân tay chưa rõ. Lau khô ngón tay rồi đặt lại.',
        icon: Icons.back_hand_outlined,
        stepIndex: 1,
      ),
      FingerprintStep.placeFinger2 => const _StepView(
        title: 'Đặt lại CÙNG ngón tay đó',
        hint: 'Lần 2: đặt lại đúng ngón tay vừa rồi để cảm biến xác nhận.',
        icon: Icons.fingerprint_rounded,
        stepIndex: 3,
        waitingForFinger: true,
      ),
      _ => const _StepView(
        title: 'Đang kết nối tới cửa...',
        hint: 'Đang gửi lệnh đăng ký tới cảm biến vân tay.',
        icon: Icons.sensors_rounded,
        stepIndex: 0,
      ),
    };
  }
}

class _StepDots extends StatelessWidget {
  const _StepDots({required this.current, required this.failed});

  final int current;
  final bool failed;

  static const _labels = ['Kết nối', 'Lần 1', 'Nhấc tay', 'Lần 2', 'Xong'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < _labels.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  width: i == current ? 22 : 10,
                  height: 10,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(5),
                    color: failed
                        ? theme.colorScheme.onSurface.withValues(alpha: 0.15)
                        : i <= current
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurface.withValues(alpha: 0.15),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _labels[i],
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Biểu tượng vân tay có vòng sóng lan ra khi đang chờ đặt ngón tay.
class _FingerprintPulse extends StatefulWidget {
  const _FingerprintPulse({
    required this.color,
    required this.icon,
    required this.animate,
  });

  final Color color;
  final IconData icon;
  final bool animate;

  @override
  State<_FingerprintPulse> createState() => _FingerprintPulseState();
}

class _FingerprintPulseState extends State<_FingerprintPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 160,
      height: 160,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = widget.animate ? _controller.value : 0.0;
          return Stack(
            alignment: Alignment.center,
            children: [
              if (widget.animate)
                for (final offset in [0.0, 0.5])
                  Opacity(
                    opacity: (1 - ((t + offset) % 1)).clamp(0.0, 1.0) * 0.5,
                    child: Container(
                      width: 90 + 70 * ((t + offset) % 1),
                      height: 90 + 70 * ((t + offset) % 1),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: widget.color, width: 2),
                      ),
                    ),
                  ),
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color.withValues(alpha: 0.12),
                ),
                child: Icon(widget.icon, size: 56, color: widget.color),
              ),
            ],
          );
        },
      ),
    );
  }
}
