import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../gesture/presentation/gesture_common.dart';
import '../data/biometric_providers.dart';
import '../domain/biometric_models.dart';
import 'biometric_widgets.dart';

/// Một bước hướng dẫn khi quay khuôn mặt.
class FaceCaptureStep {
  const FaceCaptureStep(this.instruction, this.icon, this.duration);

  final String instruction;
  final IconData icon;
  final Duration duration;
}

/// Quay ~12 giây: nhìn thẳng, quay trái, quay phải, ngẩng lên, cúi xuống -> AI học đủ các góc mặt.
const faceCaptureSteps = [
  FaceCaptureStep(
    'Nhìn thẳng vào camera',
    Icons.face_rounded,
    Duration(milliseconds: 2000),
  ),
  FaceCaptureStep(
    'Từ từ quay mặt sang TRÁI',
    Icons.arrow_back_rounded,
    Duration(milliseconds: 2500),
  ),
  FaceCaptureStep(
    'Từ từ quay mặt sang PHẢI',
    Icons.arrow_forward_rounded,
    Duration(milliseconds: 2500),
  ),
  FaceCaptureStep(
    'Ngẩng mặt lên một chút',
    Icons.arrow_upward_rounded,
    Duration(milliseconds: 2000),
  ),
  FaceCaptureStep(
    'Cúi mặt xuống một chút',
    Icons.arrow_downward_rounded,
    Duration(milliseconds: 2000),
  ),
  FaceCaptureStep(
    'Nhìn thẳng lại',
    Icons.face_retouching_natural_rounded,
    Duration(milliseconds: 1500),
  ),
];

enum _Phase {
  form,
  camera,
  countdown,
  recording,
  uploading,
  training,
  done,
  failed,
}

/// Đăng ký khuôn mặt: nhập thông tin -> quay video khuôn mặt theo hướng dẫn -> tải lên ->
/// AI (smarthome-perception-service) tự trích xuất đặc trưng và học -> báo kết quả.
/// Truyền [existing] để quay lại khuôn mặt của một hồ sơ đã có.
class FaceEnrollScreen extends ConsumerStatefulWidget {
  const FaceEnrollScreen({required this.overview, this.existing, super.key});

  final BiometricOverview overview;
  final FaceProfile? existing;

  @override
  ConsumerState<FaceEnrollScreen> createState() => _FaceEnrollScreenState();
}

class _FaceEnrollScreenState extends ConsumerState<FaceEnrollScreen> {
  final _name = TextEditingController();
  String? _doorId;
  String? _memberId;
  bool _unlockEnabled = true;

  _Phase _phase = _Phase.form;
  CameraController? _camera;
  String? _error;
  int _countdown = 3;
  int _stepIndex = 0;
  double _recordProgress = 0;
  double _uploadProgress = 0;
  FaceProfile? _profile;
  DateTime? _trainingSince;
  Timer? _ticker;
  Timer? _poll;
  bool _cancelled = false;

  static final _totalDuration = faceCaptureSteps.fold<Duration>(
    Duration.zero,
    (sum, s) => sum + s.duration,
  );

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _name.text = existing.displayName;
      _doorId = existing.doorDeviceId;
      _memberId = existing.userId;
      _unlockEnabled = existing.unlockEnabled;
      WidgetsBinding.instance.addPostFrameCallback((_) => _openCamera());
    } else {
      final doors = widget.overview.doors;
      _doorId = doors.isEmpty ? null : doors.first.id;
    }
  }

  @override
  void dispose() {
    _cancelled = true;
    _ticker?.cancel();
    _poll?.cancel();
    _camera?.dispose();
    _name.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------ camera

  Future<void> _openCamera() async {
    if (widget.existing == null && _name.text.trim().isEmpty) {
      setState(() => _error = 'Hãy nhập tên người cần đăng ký khuôn mặt.');
      return;
    }
    setState(() {
      _error = null;
      _phase = _Phase.camera;
    });
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw CameraException('NoCamera', 'Thiết bị không có camera');
      }
      final front = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        front,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize();
      await controller.prepareForVideoRecording();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _camera = controller);
    } on CameraException catch (e) {
      _fail(
        e.code.contains('Denied') || e.code.contains('denied')
            ? 'Ứng dụng chưa được cấp quyền camera. Hãy bật quyền Camera trong Cài đặt của điện thoại.'
            : 'Không mở được camera: ${e.description ?? e.code}',
      );
    }
  }

  Future<void> _startCountdown() async {
    setState(() {
      _phase = _Phase.countdown;
      _countdown = 3;
    });
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_countdown <= 1) {
        t.cancel();
        _record();
      } else {
        setState(() => _countdown--);
      }
    });
  }

  Future<void> _record() async {
    final camera = _camera;
    if (camera == null) return;
    try {
      await camera.startVideoRecording();
    } on CameraException catch (e) {
      _fail('Không quay được video: ${e.description ?? e.code}');
      return;
    }
    final started = DateTime.now();
    setState(() {
      _phase = _Phase.recording;
      _stepIndex = 0;
      _recordProgress = 0;
    });
    _ticker = Timer.periodic(const Duration(milliseconds: 50), (t) async {
      final elapsed = DateTime.now().difference(started);
      var acc = Duration.zero;
      var index = faceCaptureSteps.length - 1;
      for (var i = 0; i < faceCaptureSteps.length; i++) {
        acc += faceCaptureSteps[i].duration;
        if (elapsed < acc) {
          index = i;
          break;
        }
      }
      if (!mounted) return;
      setState(() {
        _stepIndex = index;
        _recordProgress =
            (elapsed.inMilliseconds / _totalDuration.inMilliseconds).clamp(
              0.0,
              1.0,
            );
      });
      if (elapsed >= _totalDuration) {
        t.cancel();
        await _stopAndUpload();
      }
    });
  }

  Future<void> _stopAndUpload() async {
    final camera = _camera;
    if (camera == null || !camera.value.isRecordingVideo) return;
    XFile file;
    try {
      file = await camera.stopVideoRecording();
    } on CameraException catch (e) {
      _fail('Không lưu được video: ${e.description ?? e.code}');
      return;
    }
    if (_cancelled) return;
    setState(() {
      _phase = _Phase.uploading;
      _uploadProgress = 0;
    });
    await _camera?.dispose();
    _camera = null;
    await _upload(file.path);
  }

  // ------------------------------------------------------------------ upload & training

  Future<void> _upload(String path) async {
    final repo = ref.read(biometricRepositoryProvider);
    final homeId = widget.overview.homeId;
    void onProgress(double p) {
      if (mounted) setState(() => _uploadProgress = p);
    }

    try {
      final existing = widget.existing;
      final profile = existing == null
          ? await repo.createFaceProfile(
              homeId: homeId,
              displayName: _name.text.trim(),
              videoPath: path,
              userId: _memberId,
              doorDeviceId: _doorId,
              unlockEnabled: _unlockEnabled,
              onUploadProgress: onProgress,
            )
          : await repo.replaceFaceVideo(
              homeId: homeId,
              profileId: existing.id,
              videoPath: path,
              onUploadProgress: onProgress,
            );
      if (!mounted) return;
      ref.invalidate(biometricControllerProvider);
      setState(() {
        _profile = profile;
        _phase = _Phase.training;
        _trainingSince = DateTime.now();
      });
      _poll = Timer.periodic(
        const Duration(seconds: 2),
        (_) => _refreshTraining(),
      );
    } catch (e) {
      _fail(e.toString());
    } finally {
      // Video khuôn mặt là dữ liệu sinh trắc học: không giữ lại trên điện thoại
      try {
        await File(path).delete();
      } catch (_) {}
    }
  }

  Future<void> _refreshTraining() async {
    final current = _profile;
    if (current == null) return;
    try {
      final all = await ref
          .read(biometricRepositoryProvider)
          .getFaceProfiles(widget.overview.homeId);
      final profile = all.where((p) => p.id == current.id).firstOrNull;
      if (!mounted || profile == null) return;
      setState(() => _profile = profile);
      if (!profile.status.isLearning) {
        _poll?.cancel();
        ref.invalidate(biometricControllerProvider);
        setState(
          () => _phase = profile.status == FaceProfileStatus.trained
              ? _Phase.done
              : _Phase.failed,
        );
      }
    } catch (_) {}
  }

  void _fail(String message) {
    _ticker?.cancel();
    if (!mounted) return;
    setState(() {
      _error = message;
      _phase = _Phase.failed;
    });
  }

  Future<void> _retake() async {
    _poll?.cancel();
    setState(() {
      _error = null;
      _profile = _profile ?? widget.existing;
    });
    if (_profile != null && widget.existing == null) {
      // Hồ sơ đã tạo: quay lại = thay video của hồ sơ đó
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<bool>(
          builder: (_) =>
              FaceEnrollScreen(overview: widget.overview, existing: _profile),
        ),
      );
      return;
    }
    await _openCamera();
  }

  // ------------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    final recording = _phase == _Phase.recording || _phase == _Phase.countdown;
    return PopScope(
      canPop: !recording && _phase != _Phase.uploading,
      child: BiometricScaffold(
        title: widget.existing == null
            ? 'Đăng ký khuôn mặt'
            : 'Quay lại khuôn mặt',
        subtitle: 'Face AI mở cửa chính',
        body: switch (_phase) {
          _Phase.form => _formView(),
          _Phase.camera ||
          _Phase.countdown ||
          _Phase.recording => _cameraView(),
          _ => _resultView(),
        },
      ),
    );
  }

  Widget _formView() {
    final theme = Theme.of(context);
    return ListView(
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
        const GestureInfoCard(
          icon: Icons.face_retouching_natural_rounded,
          text:
              'Bạn sẽ quay video khuôn mặt khoảng 12 giây và làm theo hướng dẫn trên màn hình '
              '(nhìn thẳng, quay trái, quay phải, ngẩng lên, cúi xuống). AI sẽ tự lấy đặc điểm '
              'khuôn mặt từ video, tự học và tiếp tục học thêm mỗi lần nhận ra bạn ở cửa.',
        ),
        const SizedBox(height: AppSpacing.md),
        BiometricFormFields(
          nameController: _name,
          nameLabel: 'Tên người',
          nameHint: 'Ví dụ: Bố, Mẹ, Minh...',
          overview: widget.overview,
          doorId: _doorId,
          onDoorChanged: (v) => setState(() => _doorId = v),
          memberId: _memberId,
          onMemberChanged: (v) => setState(() => _memberId = v),
          allowNoDoor: true,
        ),
        const SizedBox(height: AppSpacing.sm),
        GlassContainer(
          radius: AppRadius.card,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              Icon(Icons.lock_open_rounded, color: theme.colorScheme.primary),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  'Cho phép mở cửa khi nhận diện được người này',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              GlassToggle(
                value: _unlockEnabled,
                onChanged: (v) => setState(() => _unlockEnabled = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        const _Tips(),
        const SizedBox(height: AppSpacing.lg),
        BiometricPrimaryButton(
          label: 'Mở camera',
          icon: Icons.videocam_rounded,
          onPressed: _openCamera,
        ),
      ],
    );
  }

  Widget _cameraView() {
    final theme = Theme.of(context);
    final camera = _camera;
    final step = faceCaptureSteps[_stepIndex];
    final instruction = switch (_phase) {
      _Phase.camera => 'Đưa khuôn mặt vào khung tròn',
      _Phase.countdown => 'Chuẩn bị...',
      _ => step.instruction,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        AppSpacing.md,
        AppSpacing.screen,
        AppSpacing.navClearance,
      ),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 1,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: ClipOval(
                        child: camera == null || !camera.value.isInitialized
                            ? Container(
                                color: Colors.black87,
                                child: const Center(
                                  child: CircularProgressIndicator(),
                                ),
                              )
                            : FittedBox(
                                fit: BoxFit.cover,
                                child: SizedBox(
                                  width:
                                      camera.value.previewSize?.height ?? 480,
                                  height:
                                      camera.value.previewSize?.width ?? 640,
                                  child: CameraPreview(camera),
                                ),
                              ),
                      ),
                    ),
                    CustomPaint(
                      painter: _RingPainter(
                        progress: _phase == _Phase.recording
                            ? _recordProgress
                            : 0,
                        color: theme.colorScheme.primary,
                        track: theme.colorScheme.onSurface.withValues(
                          alpha: 0.12,
                        ),
                      ),
                    ),
                    if (_phase == _Phase.countdown)
                      Center(
                        child: Text(
                          '$_countdown',
                          style: theme.textTheme.displayLarge?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            shadows: const [
                              Shadow(blurRadius: 12, color: Colors.black54),
                            ],
                          ),
                        ),
                      ),
                    if (_phase == _Phase.recording)
                      Align(
                        alignment: Alignment.topCenter,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 28),
                          child: _RecDot(),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Row(
              key: ValueKey('$_phase-$_stepIndex'),
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_phase == _Phase.recording) ...[
                  Icon(step.icon, size: 30, color: theme.colorScheme.primary),
                  const SizedBox(width: AppSpacing.sm),
                ],
                Flexible(
                  child: Text(
                    instruction,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            _phase == _Phase.recording
                ? 'Bước ${_stepIndex + 1}/${faceCaptureSteps.length} · quay chậm, giữ mặt trong khung'
                : 'Đứng nơi đủ sáng, không đeo khẩu trang / kính râm',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (_phase == _Phase.camera)
            BiometricPrimaryButton(
              label: 'Bắt đầu quay',
              icon: Icons.fiber_manual_record_rounded,
              onPressed: camera != null && camera.value.isInitialized
                  ? _startCountdown
                  : null,
            ),
        ],
      ),
    );
  }

  Widget _resultView() {
    final theme = Theme.of(context);
    final profile = _profile;
    final waitedLong =
        _trainingSince != null &&
        DateTime.now().difference(_trainingSince!) >
            const Duration(seconds: 40);

    late final IconData icon;
    late final Color color;
    late final String title;
    late final String message;
    switch (_phase) {
      case _Phase.uploading:
        icon = Icons.cloud_upload_rounded;
        color = theme.colorScheme.primary;
        title = 'Đang tải video lên...';
        message = '${(_uploadProgress * 100).round()}%';
      case _Phase.training:
        icon = Icons.psychology_rounded;
        color = theme.colorScheme.primary;
        title = profile?.status == FaceProfileStatus.training
            ? 'AI đang học khuôn mặt...'
            : 'Đang chờ AI học khuôn mặt';
        message = waitedLong
            ? 'Dịch vụ Face AI có thể chưa chạy. Hồ sơ đã được lưu và sẽ tự được học khi dịch vụ hoạt động — bạn có thể đóng màn hình này.'
            : (profile?.trainingMessage ??
                  'AI đang trích xuất đặc điểm khuôn mặt từ video.');
      case _Phase.done:
        icon = Icons.verified_rounded;
        color = Colors.green.shade600;
        title = 'AI đã học xong khuôn mặt!';
        message =
            '${profile?.trainingMessage ?? ''}\n'
            '${profile?.doorName != null && profile!.unlockEnabled ? 'Đứng trước camera ở ${profile.doorName} để mở cửa.' : 'Người này sẽ được nhận diện nhưng không mở cửa.'}';
      default:
        icon = Icons.error_outline_rounded;
        color = theme.colorScheme.error;
        title = 'Chưa học được khuôn mặt';
        message = _error ?? profile?.trainingMessage ?? 'Hãy quay lại video.';
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        AppSpacing.md,
        AppSpacing.screen,
        AppSpacing.navClearance,
      ),
      children: [
        GlassContainer(
          radius: AppRadius.card,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xl,
          ),
          child: Column(
            children: [
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: 0.12),
                ),
                child: Icon(icon, size: 52, color: color),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                message.trim(),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
              if (_phase == _Phase.uploading || _phase == _Phase.training) ...[
                const SizedBox(height: AppSpacing.lg),
                LinearProgressIndicator(
                  value: _phase == _Phase.uploading ? _uploadProgress : null,
                  minHeight: 4,
                  borderRadius: BorderRadius.circular(2),
                ),
              ],
              if (_phase == _Phase.done && profile?.samplesUsed != null) ...[
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.sm,
                  children: [
                    BiometricStatusPill(
                      label: '${profile!.samplesUsed} góc mặt',
                      color: theme.colorScheme.primary,
                    ),
                    if (profile.qualityScore != null)
                      BiometricStatusPill(
                        label:
                            'Chất lượng ${(profile.qualityScore! * 100).round()}%',
                        color: Colors.green.shade600,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (_phase == _Phase.done || _phase == _Phase.training)
          BiometricPrimaryButton(
            label: _phase == _Phase.done ? 'Hoàn tất' : 'Đóng (AI sẽ học sau)',
            icon: Icons.check_rounded,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        if (_phase == _Phase.failed) ...[
          BiometricPrimaryButton(
            label: 'Quay lại khuôn mặt',
            icon: Icons.videocam_rounded,
            onPressed: _retake,
          ),
          const SizedBox(height: AppSpacing.sm),
          const _Tips(),
        ],
      ],
    );
  }
}

class _Tips extends StatelessWidget {
  const _Tips();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
    );
    const tips = [
      'Đứng nơi đủ ánh sáng, ánh sáng chiếu vào mặt (không ngược sáng).',
      'Giữ điện thoại ngang tầm mắt, mặt chiếm phần lớn khung tròn.',
      'Quay đầu chậm và đều; chỉ một người trong khung hình.',
      'Bỏ khẩu trang, kính râm, mũ che mặt.',
    ];
    return GlassContainer(
      radius: AppRadius.card,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Mẹo để AI nhận diện chính xác',
            style: theme.textTheme.labelMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final tip in tips)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 16,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(child: Text(tip, style: style)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _RecDot extends StatefulWidget {
  @override
  State<_RecDot> createState() => _RecDotState();
}

class _RecDotState extends State<_RecDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.3, end: 1).animate(_c),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.red.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: const Text(
          'REC',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

/// Vòng tiến trình quay quanh khung mặt.
class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.color,
    required this.track,
  });

  final double progress;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final deflated = rect.deflate(5);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..color = track;
    canvas.drawArc(deflated, 0, math.pi * 2, false, base);
    if (progress <= 0) return;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(deflated, -math.pi / 2, math.pi * 2 * progress, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color || old.track != track;
}
