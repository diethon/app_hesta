import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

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
import '../../camera_ai/data/perception_client.dart';
import '../../camera_ai/domain/perception_models.dart';
import '../../camera_ai/presentation/ai_common.dart';
import '../../camera_ai/presentation/camera_ai_actions.dart';
import '../../camera_ai/presentation/mjpeg_view.dart';
import '../data/camera_providers.dart';
import '../domain/fall_incident.dart';

/// Camera đang xem trên trang Camera (giữ khi chuyển tab).
final selectedCameraKeyProvider = StateProvider<String>((ref) => 'living_room');

/// Sự kiện gần đây của các camera AI: báo cáo giám sát con + xe ra vào garage.
final cameraEventsProvider = FutureProvider.autoDispose<List<_CameraEvent>>((
  ref,
) async {
  final client = ref.watch(perceptionClientProvider);
  final results = await Future.wait([
    client.monitorAlerts(limit: 10).catchError((_) => <MonitorAlert>[]),
    client.garage().then((g) => g.events).catchError((_) => <PlateEvent>[]),
  ]);
  final events = <_CameraEvent>[
    for (final a in results[0] as List<MonitorAlert>)
      _CameraEvent(
        title: a.isComputer ? 'Ngồi máy tính quá giờ' : 'Xem TV quá giờ',
        location: 'Camera giám sát',
        time: a.time,
        icon: a.isComputer ? Icons.computer_rounded : Icons.tv_rounded,
        color: AppColors.auroraError,
        highlighted: true,
        cameraKey: 'tv_room',
      ),
    for (final e in results[1] as List<PlateEvent>) _garageEvent(e),
  ]..sort((a, b) => (b.time ?? DateTime(0)).compareTo(a.time ?? DateTime(0)));
  return events.take(8).toList();
});

_CameraEvent _garageEvent(PlateEvent e) {
  final style = plateVerdictStyle(e.verdict);
  return _CameraEvent(
    title: e.display.isEmpty ? 'Xe không rõ biển' : 'Xe ${e.display}',
    location: 'Camera Garage${e.owner.isNotEmpty ? ' · ${e.owner}' : ''}',
    time: e.time,
    icon: Icons.directions_car_rounded,
    color: style.color,
    highlighted: e.verdict == PlateVerdict.spoof,
    cameraKey: 'garage',
    badge: style,
  );
}

/// Khoá "camera" Phát hiện té ngã (YOLOv8-Pose trên Edge AI), nằm cùng dãy với các camera AI.
const kFallCameraKey = 'fall_detection';
const _fallCameraName = 'Phát hiện té ngã';

/// Trang Camera: hình camera chạy ngay trong app (luồng MJPEG từ perception service). Bấm một camera bên
/// dưới để xem và chạy AI tương ứng (cử chỉ, biển số, giờ học, khuôn mặt, giám sát con).
class CameraScreen extends ConsumerStatefulWidget {
  const CameraScreen({super.key});

  @override
  ConsumerState<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends ConsumerState<CameraScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  late final ActiveFallController _fallController;
  Timer? _refresh;
  int _tick = 0;

  /// Tỉ lệ khung hình của camera đang xem (đổi theo camera: 640x480, 848x480...).
  double _aspect = 16 / 9;

  /// Camera vừa bấm chạy AI, còn chờ tải model (hiệu ứng loading).
  final _starting = <String>{};

  bool _isLoading(AiCamera? cam) =>
      cam != null && (_starting.contains(cam.key) || cam.loading);

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _fallController = ref.read(activeFallControllerProvider.notifier);
    Future.microtask(() {
      unawaited(_fallController.loadDemoVideos());
    });
    _refresh = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _tick++;
      final cams = ref.read(aiCamerasProvider).valueOrNull?.cameras ?? [];
      // Đang tải model -> cập nhật mỗi giây; bình thường mỗi 3 giây.
      if (_starting.isNotEmpty ||
          cams.any((c) => c.loading) ||
          _tick % 3 == 0) {
        ref.invalidate(aiCamerasProvider);
      }
      if (_tick % 12 == 0) ref.invalidate(cameraEventsProvider);
    });
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _pulseCtrl.dispose();
    super.dispose();
  }

  Future<void> _snapshot(AiCamera? cam, String key) async {
    unawaited(HapticFeedback.mediumImpact());
    if (key == kFallCameraKey) {
      aiToast(
        context,
        'Camera té ngã chưa hỗ trợ chụp ảnh — dùng Toàn màn hình',
      );
      return;
    }
    try {
      final bytes = await ref.read(perceptionClientProvider).snapshot(key);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.memory(bytes, fit: BoxFit.contain),
              ListTile(
                title: Text(cam?.name ?? 'Ảnh chụp'),
                subtitle: Text(
                  DateFormat('HH:mm:ss • dd/MM').format(DateTime.now()),
                ),
                trailing: TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Đóng'),
                ),
              ),
            ],
          ),
        ),
      );
    } on PerceptionException catch (e) {
      if (mounted) aiToast(context, e.message);
    }
  }

  /// Bấm một camera: xem camera đó và chạy AI; hiện loading tới khi AI tải xong model (có khung hình đầu).
  Future<void> _runAi(AiCamera cam, List<AiCamera> all) async {
    ref.read(selectedCameraKeyProvider.notifier).state = cam.key;
    if (cam.running || _starting.contains(cam.key)) return;
    setState(() => _starting.add(cam.key));
    final ok = await startAiCamera(context, ref, cam, all);
    if (ok) {
      final client = ref.read(perceptionClientProvider);
      final deadline = DateTime.now().add(const Duration(seconds: 90));
      while (mounted && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        try {
          final status = await client.camera(cam.key, log: 0);
          if (status.ready) break;
          if (!status.running) {
            if (mounted) {
              aiToast(
                context,
                'Không bật được ${cam.name}'
                '${status.lastExitCode != null ? ' (mã ${status.lastExitCode})' : ''}',
              );
            }
            break;
          }
        } on PerceptionException {
          // mạng chập chờn: thử lại vòng sau
        }
      }
    }
    if (!mounted) return;
    setState(() => _starting.remove(cam.key));
    ref.invalidate(aiCamerasProvider);
  }

  /// Tablet: khung camera chính (đúng tỉ lệ ảnh, không viền đen) + cột ô camera bên phải cao bằng khung.
  /// Điện thoại: khung camera trên, dãy ô camera cuộn ngang bên dưới.
  /// Mỗi ô có khung hình xem trước như camera đang quay; bấm để đổi camera / chạy AI.
  Widget _feedAndCameras({
    required AsyncValue<AiCameraList> camerasAsync,
    required List<AiCamera> cameras,
    required AiCamera? selected,
    required String selectedKey,
    required String streamUrl,
    required AiStatus? fallStatus,
    required bool showFallCamera,
  }) {
    final isFall = selectedKey == kFallCameraKey;
    final feed = _MainFeedPlayer(
      name: isFall ? _fallCameraName : (selected?.name ?? 'Camera'),
      streamUrl: streamUrl,
      isFallCamera: isFall,
      aiRunning: isFall
          ? (fallStatus?.isOnline ?? false)
          : (selected?.running ?? false),
      loading: !isFall && _isLoading(selected),
      purpose: isFall ? 'YOLOv8-Pose' : selected?.purpose,
      pulseAnimation: _pulseCtrl,
      onFrameSize: (size) {
        final aspect = size.width / size.height;
        if ((aspect - _aspect).abs() > 0.01 && mounted) {
          setState(() => _aspect = aspect);
        }
      },
    );

    Widget tile(AiCamera cam, {required bool compact}) => _AiCameraTile(
      camera: cam,
      selected: cam.key == selectedKey,
      loading: _isLoading(cam),
      compact: compact,
      onTap: () => _runAi(cam, cameras),
    );

    Widget fallTile({required bool compact}) => _AiCameraTile.fall(
      online: fallStatus?.isOnline ?? false,
      fallen: fallStatus?.state == 'FALLEN',
      selected: isFall,
      compact: compact,
      onTap: () {
        unawaited(HapticFeedback.selectionClick());
        ref.read(selectedCameraKeyProvider.notifier).state = kFallCameraKey;
      },
    );

    final serverDown = camerasAsync.hasError && cameras.isEmpty;
    final offline = _ServerOffline(
      message: camerasAsync.error.toString(),
      onRetry: () => ref.invalidate(aiCamerasProvider),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        if (maxWidth >= 720) {
          // Khung chính ~70% bề ngang; cột bên phải tối thiểu 300 cho ô có khung hình.
          const minSide = 300.0;
          final feedWidth = math.min(
            maxWidth * 0.70,
            maxWidth - minSide - AppSpacing.md,
          );
          final feedHeight = feedWidth / _aspect;
          return AnimatedSize(
            duration: GlassTokens.durationMed,
            curve: Curves.easeOutCubic,
            alignment: Alignment.topLeft,
            child: SizedBox(
              height: feedHeight,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(width: feedWidth, child: feed),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      children: [
                        if (serverDown)
                          Expanded(
                            flex: 3,
                            child: SingleChildScrollView(child: offline),
                          )
                        else if (cameras.isEmpty)
                          const Expanded(
                            flex: 3,
                            child: Center(child: CircularProgressIndicator()),
                          )
                        else
                          for (final cam in cameras) ...[
                            Expanded(child: tile(cam, compact: true)),
                            const SizedBox(height: AppSpacing.sm),
                          ],
                        if (showFallCamera && (serverDown || cameras.isEmpty))
                          const SizedBox(height: AppSpacing.sm),
                        if (showFallCamera)
                          Expanded(child: fallTile(compact: true)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return Column(
          children: [
            AspectRatio(aspectRatio: _aspect, child: feed),
            const SizedBox(height: AppSpacing.md),
            if (serverDown) ...[offline, const SizedBox(height: AppSpacing.sm)],
            if (showFallCamera || cameras.isNotEmpty)
              SizedBox(
                height: 150,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  itemCount: cameras.length + (showFallCamera ? 1 : 0),
                  separatorBuilder: (_, __) =>
                      const SizedBox(width: AppSpacing.sm),
                  itemBuilder: (context, index) => showFallCamera && index == 0
                      ? fallTile(compact: false)
                      : tile(
                          cameras[showFallCamera ? index - 1 : index],
                          compact: false,
                        ),
                ),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final fallState = ref.watch(activeFallControllerProvider);
    final fallStatus = ref.watch(fallCameraStatusProvider);
    final fallUrl = ref.watch(fallCameraStreamUrlProvider);
    final camerasAsync = ref.watch(aiCamerasProvider);
    final cameras = camerasAsync.valueOrNull?.cameras ?? const <AiCamera>[];
    final requestedKey = ref.watch(selectedCameraKeyProvider);
    final selectedKey = requestedKey == kFallCameraKey && fallUrl.isEmpty
        ? (cameras.firstOrNull?.key ?? 'living_room')
        : requestedKey;
    AiCamera? selected;
    for (final c in cameras) {
      if (c.key == selectedKey) selected = c;
    }
    final isFall = selectedKey == kFallCameraKey;
    final streamUrl = isFall
        ? fallUrl
        : ref.watch(perceptionClientProvider).streamUrl(selectedKey);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: false,
            elevation: 0,
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            automaticallyImplyLeading: false,
            toolbarHeight: 68,
            flexibleSpace: GlassAppBar(
              title: l10n.camera,
              subtitle: 'Hesta AI',
              actions: [
                GlassIconButton(
                  icon: Icons.dns_rounded,
                  tooltip: 'Máy chủ camera AI',
                  onTap: () => showServerUrlDialog(context, ref),
                ),
                GlassIconButton(
                  icon: Icons.notifications_outlined,
                  tooltip: l10n.notifications,
                  onTap: () => context.go('/profile/notifications'),
                ),
              ],
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screen,
              AppSpacing.lg,
              AppSpacing.screen,
              AppSpacing.navClearance,
            ),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                _feedAndCameras(
                  camerasAsync: camerasAsync,
                  cameras: cameras,
                  selected: selected,
                  selectedKey: selectedKey,
                  streamUrl: streamUrl,
                  fallStatus: fallStatus,
                  showFallCamera: fallUrl.isNotEmpty,
                ),
                const SizedBox(height: AppSpacing.md),
                // Bảng điều khiển của ô đang chọn: té ngã -> các nút / chọn nguồn của
                // phát hiện té ngã; camera AI -> bật / tắt AI và các nút của camera đó.
                if (isFall) ...[
                  _AiVisionHud(
                    aiStatus: fallStatus,
                    demoVideos: fallState.demoVideos,
                    isSelectingVideo: fallState.isSelectingVideo,
                    onSelectVideo: (videoId) async {
                      final ok = await _fallController.selectVideo(videoId);
                      if (!context.mounted) {
                        return;
                      }
                      if (!ok) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Đã gửi chuyển nguồn AI (kiểm tra kết nối Edge AI).',
                            ),
                          ),
                        );
                      }
                    },
                    onTriggerDemo: () {
                      unawaited(_fallController.triggerDemoFall());
                    },
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ] else if (selected != null) ...[
                  _AiPanel(
                    camera: selected,
                    loading: _isLoading(selected),
                    onStart: () => _runAi(selected!, cameras),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ],

                // Cụm nút điều khiển kính.
                Row(
                  children: [
                    Expanded(
                      child: _CameraAction(
                        icon: Icons.photo_camera_outlined,
                        label: l10n.snapshot,
                        onTap: () => _snapshot(selected, selectedKey),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: _CameraAction(
                        icon: Icons.fullscreen_rounded,
                        label: 'Toàn màn hình',
                        onTap: () => _openFullscreen(
                          context,
                          streamUrl,
                          isFall
                              ? _fallCameraName
                              : (selected?.name ?? 'Camera'),
                          isFallCamera: isFall,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: _CameraAction(
                        icon: Icons.face_rounded,
                        label: 'Khuôn mặt',
                        onTap: () => context.push('/camera/faces'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: _CameraAction(
                        icon: Icons.stop_circle_outlined,
                        label: 'Dừng tất cả',
                        activeColor: AppColors.auroraError,
                        active: cameras.any((c) => c.running),
                        onTap: () async {
                          final ok = await aiConfirm(
                            context,
                            title: 'Dừng tất cả AI?',
                            message:
                                'Các camera đang chạy AI sẽ dừng nhận diện '
                                '(vẫn xem được hình trực tiếp).',
                            confirmLabel: 'Dừng tất cả',
                            destructive: true,
                          );
                          if (!ok || !context.mounted) return;
                          await aiRun(
                            context,
                            () => ref.read(perceptionClientProvider).stopAll(),
                            success: 'Đã dừng tất cả AI',
                          );
                          ref.invalidate(aiCamerasProvider);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),

                // Timeline sự kiện.
                Text(l10n.cameraEvents, style: theme.textTheme.headlineMedium),
                const SizedBox(height: AppSpacing.md),
                ...ref
                    .watch(cameraEventsProvider)
                    .when(
                      skipLoadingOnRefresh: true,
                      loading: () => const [
                        Center(child: CircularProgressIndicator()),
                      ],
                      error: (_, __) => const [
                        AiInfoCard(text: 'Chưa tải được sự kiện camera.'),
                      ],
                      data: (events) => events.isEmpty
                          ? const [
                              AiInfoCard(
                                icon: Icons.history_rounded,
                                text:
                                    'Chưa có sự kiện. Báo cáo giám sát con và xe ra vào garage '
                                    'sẽ hiện ở đây.',
                              ),
                            ]
                          : [
                              for (final event in events)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: AppSpacing.sm,
                                  ),
                                  child: _EventCard(
                                    event: event,
                                    onTap: () =>
                                        ref
                                                .read(
                                                  selectedCameraKeyProvider
                                                      .notifier,
                                                )
                                                .state =
                                            event.cameraKey,
                                  ),
                                ),
                            ],
                    ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

void _openFullscreen(
  BuildContext context,
  String url,
  String name, {
  required bool isFallCamera,
}) {
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  Navigator.of(context, rootNavigator: true)
      .push(
        MaterialPageRoute<void>(
          builder: (ctx) => Scaffold(
            backgroundColor: Colors.black,
            body: Stack(
              fit: StackFit.expand,
              children: [
                Consumer(
                  builder: (context, ref, _) => MjpegView(
                    url: isFallCamera
                        ? ref.watch(fallCameraStreamUrlProvider)
                        : url,
                    sendPerceptionAuth: !isFallCamera,
                    sendBackendAuth: isFallCamera,
                  ),
                ),
                Positioned(
                  top: AppSpacing.lg,
                  left: AppSpacing.lg,
                  child: GlassIconButton(
                    icon: Icons.close_rounded,
                    iconColor: Colors.white,
                    onTap: () => Navigator.of(ctx).pop(),
                  ),
                ),
                Positioned(
                  top: AppSpacing.lg + 6,
                  right: AppSpacing.lg,
                  child: Text(
                    name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      shadows: [Shadow(blurRadius: 6)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      )
      .whenComplete(
        () => SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge),
      );
}

// ─────────────────────────────────────────────────────────────────────
// Khung feed live: bo góc lớn + overlay kính (LIVE / AI, timestamp, tên)
// ─────────────────────────────────────────────────────────────────────
class _MainFeedPlayer extends StatefulWidget {
  const _MainFeedPlayer({
    required this.name,
    required this.streamUrl,
    required this.isFallCamera,
    required this.aiRunning,
    required this.loading,
    required this.pulseAnimation,
    this.purpose,
    this.onFrameSize,
  });

  final String name;
  final String streamUrl;
  final bool isFallCamera;
  final bool aiRunning;
  final bool loading;
  final String? purpose;
  final Animation<double> pulseAnimation;
  final ValueChanged<Size>? onFrameSize;

  @override
  State<_MainFeedPlayer> createState() => _MainFeedPlayerState();
}

class _MainFeedPlayerState extends State<_MainFeedPlayer> {
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final timestamp = DateFormat('HH:mm:ss • dd/MM').format(DateTime.now());
    final badgeColor = widget.aiRunning && !widget.loading
        ? AppColors.auroraMint
        : AppColors.auroraError;

    Widget glassPill(Widget child) => GlassContainer(
      radius: AppRadius.pill,
      blur: GlassTokens.blurSm,
      fill: Colors.black.withValues(alpha: 0.4),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      child: child,
    );

    return GlassContainer(
      radius: AppRadius.hero,
      padding: EdgeInsets.zero,
      shadows: GlassTokens.shadowSoft,
      child: SizedBox.expand(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Khung đã đúng tỉ lệ ảnh nên cover không cắt hình, không viền đen.
            MjpegView(
              url: widget.streamUrl,
              sendPerceptionAuth: !widget.isFallCamera,
              sendBackendAuth: widget.isFallCamera,
              fit: BoxFit.cover,
              onFrameSize: widget.onFrameSize,
            ),
            // LIVE / AI badge (kính).
            Positioned(
              top: AppSpacing.md,
              left: AppSpacing.md,
              child: glassPill(
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedBuilder(
                      animation: widget.pulseAnimation,
                      builder: (context, child) => Opacity(
                        opacity: 0.5 + widget.pulseAnimation.value * 0.5,
                        child: child,
                      ),
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: badgeColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      widget.loading
                          ? 'LIVE • đang tải AI'
                          : (widget.aiRunning ? 'LIVE • AI đang chạy' : 'LIVE'),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Tên camera (kính).
            Positioned(
              top: AppSpacing.md,
              right: AppSpacing.md,
              child: glassPill(
                Text(
                  widget.name,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            // Timestamp + fullscreen (kính) dưới đáy.
            Positioned(
              left: AppSpacing.md,
              right: AppSpacing.md,
              bottom: AppSpacing.md,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: glassPill(
                      Text(
                        timestamp,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  GlassIconButton(
                    icon: Icons.fullscreen_rounded,
                    size: 36,
                    iconColor: Colors.white,
                    onTap: () => _openFullscreen(
                      context,
                      widget.streamUrl,
                      widget.name,
                      isFallCamera: widget.isFallCamera,
                    ),
                  ),
                ],
              ),
            ),
            // Đang tải model AI.
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !widget.loading,
                child: AnimatedOpacity(
                  opacity: widget.loading ? 1 : 0,
                  duration: GlassTokens.durationMed,
                  child: _AiLoadingOverlay(
                    name: widget.name,
                    purpose: widget.purpose,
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

/// Lớp phủ mờ + vòng quay trong lúc tiến trình AI nạp model và mở camera.
class _AiLoadingOverlay extends StatelessWidget {
  const _AiLoadingOverlay({required this.name, this.purpose});

  final String name;
  final String? purpose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: ColoredBox(
          color: Colors.black.withValues(alpha: 0.45),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 46,
                  height: 46,
                  child: CircularProgressIndicator(
                    strokeWidth: 3.5,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Đang đổi Camera…',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    name,
                    if (purpose != null && purpose!.isNotEmpty) purpose!,
                  ].join(' • '),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.white70,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                SizedBox(
                  width: 180,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: LinearProgressIndicator(
                      minHeight: 4,
                      color: AppColors.auroraMint,
                      backgroundColor: Colors.white.withValues(alpha: 0.18),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Khung hình xem trước của từng camera (cảnh trong nhà): đoán theo tên camera, rồi theo chế độ AI.
String _cameraScene({required String name, required String mode}) {
  const dir = 'assets/images/rooms/horizontal_room';
  final n = name.toLowerCase();
  if (n.contains('garage') || n.contains('gara')) return '$dir/garage.jpg';
  if (n.contains('khách')) return '$dir/livingroom.jpg';
  if (n.contains('ngủ')) return '$dir/bedroom.jpg';
  if (n.contains('bếp')) return '$dir/kitchen.jpg';
  if (n.contains('tắm')) return '$dir/bathroom.jpg';
  if (n.contains('vườn') || n.contains('cổng') || n.contains('cửa')) {
    return '$dir/garden.jpg';
  }
  return switch (mode) {
    'garage' => '$dir/garage.jpg',
    'door' => '$dir/garden.jpg',
    'tv' => '$dir/livingroom.jpg',
    'study' => '$dir/bedroom.jpg',
    'face-local' => '$dir/kitchen.jpg',
    'fall' => '$dir/bedroom.jpg',
    _ => '$dir/livingroom.jpg',
  };
}

/// Ô camera: khung hình như đang quay (REC, giờ) + tên + trạng thái; bấm để xem camera đó và chạy AI.
class _AiCameraTile extends StatelessWidget {
  _AiCameraTile({
    required AiCamera camera,
    required this.selected,
    required this.loading,
    required this.compact,
    required this.onTap,
  }) : name = camera.name,
       scene = _cameraScene(name: camera.name, mode: camera.mode),
       running = camera.running,
       crashed = camera.crashed,
       runningLabel = 'AI đang chạy',
       idleLabel = null;

  /// Ô "Phát hiện té ngã": Edge AI chạy riêng (YOLOv8-Pose), không bật / tắt từ perception service.
  _AiCameraTile.fall({
    required bool online,
    required bool fallen,
    required this.selected,
    required this.compact,
    required this.onTap,
  }) : name = _fallCameraName,
       scene = _cameraScene(name: '', mode: 'fall'),
       running = online,
       crashed = fallen,
       loading = false,
       runningLabel = 'Đang giám sát',
       idleLabel = 'Chưa kết nối';

  final String name;
  final String scene;
  final bool running;

  /// Lỗi (camera AI) / nghi vấn ngã (té ngã): chấm đỏ.
  final bool crashed;
  final String runningLabel;
  final String? idleLabel;
  final bool selected;
  final bool loading;

  /// true: dạng hàng ngang (cột bên phải khung camera, co giãn theo chiều cao).
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final running = this.running && !loading;
    final isFall = idleLabel != null;
    final statusColor = crashed
        ? theme.colorScheme.error
        : (running
              ? AppColors.auroraMint
              : theme.colorScheme.onSurface.withValues(alpha: 0.35));
    // Camera chưa chạy AI thì không ghi chú gì thêm dưới tên.
    final statusText = loading
        ? 'Đang đổi Camera…'
        : (isFall && crashed
              ? 'Nghi vấn ngã!'
              : (running
                    ? runningLabel
                    : (crashed ? 'Lỗi — bấm để chạy lại' : idleLabel)));
    final preview = ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: _CctvPreview(scene: scene, loading: loading, live: running),
    );
    final indicator = Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
    );
    final nameText = Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
    );
    final sub = statusText == null
        ? null
        : Text(
            statusText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: crashed
                  ? theme.colorScheme.error
                  : theme.colorScheme.onSurface.withValues(alpha: 0.55),
            ),
          );

    return GlassCard(
      onTap: onTap,
      radius: AppRadius.lg,
      padding: const EdgeInsets.all(6),
      active: selected || running,
      borderGradient: selected
          ? LinearGradient(colors: [accent, accent.withValues(alpha: 0.4)])
          : null,
      shadows: selected ? GlassTokens.glow(accent, intensity: 0.4) : null,
      semanticLabel: name,
      child: compact
          ? Row(
              children: [
                // Khung hình 16:10 cao bằng ô.
                AspectRatio(aspectRatio: 16 / 10, child: preview),
                const SizedBox(width: AppSpacing.sm),
                // Ô thấp (nhiều camera / khung chính thấp): 2 dòng chữ co lại thay vì tràn khi
                // hiện thêm dòng trạng thái lúc đổi camera.
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Flexible(child: nameText),
                      if (sub != null) Flexible(child: sub),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                indicator,
                const SizedBox(width: AppSpacing.xs),
              ],
            )
          : SizedBox(
              width: 170,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: preview),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(child: nameText),
                      const SizedBox(width: AppSpacing.xs),
                      indicator,
                    ],
                  ),
                  // Luôn giữ 1 dòng trạng thái cao cố định: đổi camera không làm ô đổi chiều cao.
                  SizedBox(height: 16, child: sub ?? const SizedBox.shrink()),
                ],
              ),
            ),
    );
  }
}

/// Khung hình nhỏ như camera giám sát đang quay: cảnh hơi nhạt màu, viền tối, "● REC" nhấp nháy
/// và đồng hồ chạy từng giây.
class _CctvPreview extends StatefulWidget {
  const _CctvPreview({
    required this.scene,
    required this.loading,
    required this.live,
  });

  final String scene;
  final bool loading;

  /// AI đang chạy trên camera này: nhãn "AI" xanh cạnh REC.
  final bool live;

  @override
  State<_CctvPreview> createState() => _CctvPreviewState();
}

class _CctvPreviewState extends State<_CctvPreview> {
  Timer? _clock;
  bool _blink = true;

  // Giảm bão hoà màu ~25% cho giống hình camera giám sát.
  static const _cctvTone = ColorFilter.matrix(<double>[
    0.80, 0.18, 0.02, 0, 0, //
    0.06, 0.92, 0.02, 0, 0, //
    0.06, 0.18, 0.76, 0, 0, //
    0, 0, 0, 1, 0, //
  ]);

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _blink = !_blink);
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const overlayText = TextStyle(
      color: Colors.white,
      fontSize: 9,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.4,
      fontFeatures: [FontFeature.tabularFigures()],
      shadows: [Shadow(blurRadius: 3)],
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        ColorFiltered(
          colorFilter: _cctvTone,
          child: Image.asset(
            widget.scene,
            fit: BoxFit.cover,
            cacheWidth: 480,
            errorBuilder: (_, __, ___) => const ColoredBox(
              color: Colors.black87,
              child: Icon(Icons.videocam_rounded, color: Colors.white54),
            ),
          ),
        ),
        // Viền tối 4 góc như ống kính camera.
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              radius: 0.95,
              colors: [Colors.transparent, Colors.black54],
              stops: [0.6, 1],
            ),
          ),
        ),
        Positioned(
          top: 4,
          left: 5,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedOpacity(
                opacity: _blink ? 1 : 0.2,
                duration: const Duration(milliseconds: 300),
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: AppColors.auroraError,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              const SizedBox(width: 3),
              const Text('REC', style: overlayText),
              if (widget.live) ...[
                const SizedBox(width: 4),
                Text(
                  'AI',
                  style: overlayText.copyWith(color: AppColors.auroraMint),
                ),
              ],
            ],
          ),
        ),
        Positioned(
          left: 5,
          bottom: 3,
          child: Text(
            DateFormat('HH:mm:ss').format(DateTime.now()),
            style: overlayText,
          ),
        ),
        if (widget.loading)
          const ColoredBox(
            color: Colors.black45,
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Bảng điều khiển AI của camera đang chọn: bật / tắt AI, các nút thay phím (A, D, G...), chạy thử,
/// mở màn quản lý.
class _AiPanel extends ConsumerStatefulWidget {
  const _AiPanel({
    required this.camera,
    required this.loading,
    required this.onStart,
  });

  final AiCamera camera;
  final bool loading;
  final Future<void> Function() onStart;

  @override
  ConsumerState<_AiPanel> createState() => _AiPanelState();
}

class _AiPanelState extends ConsumerState<_AiPanel> {
  bool _busy = false;

  /// Trạng thái vừa bấm của các nút bật / tắt, hiện ngay trước khi máy chủ
  /// xác nhận (camera đọc phím sau ~0,1–1 giây).
  final _pending = <String, ({bool on, DateTime at})>{};

  bool _isOn(AiCameraAction action) {
    final p = _pending[action.key];
    if (p == null) return action.on;
    if (p.on == action.on ||
        DateTime.now().difference(p.at) > const Duration(seconds: 4)) {
      _pending.remove(action.key);
      return action.on;
    }
    return p.on;
  }

  Future<void> _toggle(bool on) async {
    setState(() => _busy = true);
    if (on) {
      await widget.onStart();
    } else {
      await stopAiCamera(context, ref, widget.camera);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _press(AiCameraAction action) async {
    unawaited(HapticFeedback.selectionClick());
    final next = !_isOn(action);
    if (action.toggle) {
      setState(() => _pending[action.key] = (on: next, at: DateTime.now()));
    }
    final ok = await aiRun(
      context,
      () => ref
          .read(perceptionClientProvider)
          .sendKey(widget.camera.key, action.key),
      success: action.toggle
          ? '${action.label}: ${next ? 'đã bật' : 'đã tắt'}'
          : null,
    );
    if (!mounted) return;
    if (!ok) {
      setState(() => _pending.remove(action.key));
      return;
    }
    // Lấy trạng thái thật từ máy chủ sau khi camera đã đọc phím.
    for (final ms in const [500, 1500]) {
      unawaited(
        Future<void>.delayed(Duration(milliseconds: ms), () {
          if (mounted) ref.invalidate(aiCamerasProvider);
        }),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cam = widget.camera;
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.6);
    final manage = cameraManageRoute(cam.mode);
    final child = cam.options['child'];
    final canPress = cam.running && !widget.loading;
    bool enabled(AiCameraAction a) => a.offline || canPress;
    // Camera giám sát con (tv): chỉ giữ nút bật / tắt giám sát, bỏ các nút
    // ± phút (đã chỉnh ở màn "Giám sát con").
    final actions = cam.mode == 'tv'
        ? cam.actions.where((a) => a.key == 'g').toList()
        : cam.actions;
    return GlassContainer(
      radius: AppRadius.card,
      active: cam.running,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                cameraModeIcon(cam.mode),
                color: cam.running
                    ? AppColors.auroraMintOnLight
                    : theme.colorScheme.primary,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cam.purpose.isEmpty ? cam.name : cam.purpose,
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      '${cam.sourceLabel}'
                      '${child != null ? ' · đếm giờ của $child' : ''}',
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ],
                ),
              ),
              if (_busy || widget.loading)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                GlassToggle(value: cam.running, onChanged: _toggle),
            ],
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                for (final action in actions)
                  if (action.toggle)
                    _ToggleActionButton(
                      icon: _actionIcon(action.key),
                      label: action.label,
                      on: _isOn(action),
                      onTap: enabled(action) ? () => _press(action) : null,
                    )
                  else
                    ActionChip(
                      avatar: Icon(_actionIcon(action.key), size: 18),
                      label: Text(action.label),
                      onPressed: enabled(action) ? () => _press(action) : null,
                    ),
              ],
            ),
            if (!cam.running && actions.any((a) => !a.offline))
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Bật AI để dùng các nút trên.',
                  style: theme.textTheme.labelSmall?.copyWith(color: muted),
                ),
              ),
          ],
          if (manage != null) ...[
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: () => openCameraManage(context, cam.mode),
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: Text(cameraManageLabel(cam.mode)),
            ),
          ],
        ],
      ),
    );
  }

  static IconData _actionIcon(String key) => switch (key) {
    'd' => Icons.layers_rounded,
    'a' => Icons.verified_user_rounded,
    'g' => Icons.shield_rounded,
    'u' => Icons.notifications_active_rounded,
    'r' => Icons.replay_rounded,
    '+' || ']' => Icons.add_rounded,
    '-' || '[' => Icons.remove_rounded,
    _ => Icons.touch_app_rounded,
  };
}

/// Nút bật / tắt của camera AI: BẬT = nền xanh + nhãn "BẬT", TẮT = viền xám +
/// nhãn "TẮT"; đổi trạng thái có hiệu ứng chuyển màu / đổi biểu tượng.
class _ToggleActionButton extends StatelessWidget {
  const _ToggleActionButton({
    required this.icon,
    required this.label,
    required this.on,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback? onTap;

  static const _duration = Duration(milliseconds: 220);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    const onColor = AppColors.auroraMintOnLight;
    final offColor = onSurface.withValues(alpha: 0.55);
    return Semantics(
      button: true,
      toggled: on,
      label: label,
      child: AnimatedOpacity(
        duration: _duration,
        opacity: onTap == null ? 0.45 : 1,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: AnimatedContainer(
              duration: _duration,
              curve: Curves.easeOut,
              padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
              decoration: BoxDecoration(
                color: on
                    ? onColor.withValues(alpha: 0.16)
                    : onSurface.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(AppRadius.pill),
                border: Border.all(
                  color: on
                      ? onColor.withValues(alpha: 0.8)
                      : onSurface.withValues(alpha: 0.18),
                  width: on ? 1.6 : 1,
                ),
                boxShadow: on
                    ? [
                        BoxShadow(
                          color: onColor.withValues(alpha: 0.25),
                          blurRadius: 10,
                        ),
                      ]
                    : const [],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedSwitcher(
                    duration: _duration,
                    transitionBuilder: (child, anim) =>
                        ScaleTransition(scale: anim, child: child),
                    child: Icon(
                      on ? icon : _offIcon(icon),
                      key: ValueKey(on),
                      size: 18,
                      color: on ? onColor : offColor,
                    ),
                  ),
                  const SizedBox(width: 6),
                  AnimatedDefaultTextStyle(
                    duration: _duration,
                    style: (theme.textTheme.labelMedium ?? const TextStyle())
                        .copyWith(
                          color: on ? onColor : onSurface,
                          fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                        ),
                    child: Text(label),
                  ),
                  const SizedBox(width: 8),
                  AnimatedContainer(
                    duration: _duration,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: on ? onColor : onSurface.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      on ? 'BẬT' : 'TẮT',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: on ? Colors.white : offColor,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static IconData _offIcon(IconData icon) {
    if (icon == Icons.notifications_active_rounded) {
      return Icons.notifications_off_rounded;
    }
    if (icon == Icons.shield_rounded || icon == Icons.verified_user_rounded) {
      return Icons.remove_moderator_rounded;
    }
    if (icon == Icons.layers_rounded) return Icons.layers_clear_rounded;
    return icon;
  }
}

class _ServerOffline extends ConsumerWidget {
  const _ServerOffline({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return GlassContainer(
      radius: AppRadius.card,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Icon(Icons.videocam_off_rounded, color: theme.colorScheme.error),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              '$message\nMáy chủ: ${ref.watch(perceptionBaseUrlProvider)}',
              style: theme.textTheme.bodySmall,
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Thử lại')),
          TextButton(
            onPressed: () => showServerUrlDialog(context, ref),
            child: const Text('Đổi'),
          ),
        ],
      ),
    );
  }
}

class _CameraAction extends StatelessWidget {
  const _CameraAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.activeColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tint = activeColor ?? theme.colorScheme.primary;

    return GlassCard(
      onTap: onTap,
      radius: AppRadius.lg,
      active: active,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      shadows: active ? GlassTokens.glow(tint, intensity: 0.4) : null,
      semanticLabel: label,
      child: Column(
        children: [
          Icon(
            icon,
            size: 24,
            color: active
                ? tint
                : theme.colorScheme.onSurface.withValues(alpha: 0.75),
          ),
          const SizedBox(height: AppSpacing.xs + 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(
              color: active
                  ? tint
                  : theme.colorScheme.onSurface.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }
}

class _CameraEvent {
  const _CameraEvent({
    required this.title,
    required this.location,
    required this.time,
    required this.icon,
    required this.color,
    required this.cameraKey,
    this.highlighted = false,
    this.badge,
  });

  /// Nhãn trạng thái nền đặc (vd. "Xe lạ", "Đã mở cửa").
  final ({String label, Color color, IconData icon})? badge;

  final String title;
  final String location;
  final DateTime? time;
  final IconData icon;
  final Color color;
  final String cameraKey;
  final bool highlighted;
}

class _EventCard extends StatelessWidget {
  const _EventCard({required this.event, required this.onTap});

  final _CameraEvent event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;

    return GlassCard(
      onTap: onTap,
      radius: AppRadius.card,
      padding: const EdgeInsets.all(AppSpacing.sm),
      active: event.highlighted,
      shadows: event.highlighted
          ? GlassTokens.glow(accent, intensity: 0.25)
          : null,
      semanticLabel: event.title,
      child: Row(
        children: [
          Container(
            width: 60,
            height: 52,
            decoration: BoxDecoration(
              color: event.color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: event.color.withValues(alpha: 0.35)),
            ),
            child: Icon(event.icon, color: event.color),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  event.location,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (event.badge case final badge?) ...[
                AiVerdictBadge(
                  label: badge.label,
                  color: badge.color,
                  icon: badge.icon,
                ),
                const SizedBox(height: 4),
              ],
              Text(
                timeAgo(event.time),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AiVisionHud extends StatelessWidget {
  const _AiVisionHud({
    required this.aiStatus,
    required this.onTriggerDemo,
    this.demoVideos = const [],
    this.isSelectingVideo = false,
    this.onSelectVideo,
  });

  final AiStatus? aiStatus;
  final VoidCallback onTriggerDemo;
  final List<DemoVideoItem> demoVideos;
  final bool isSelectingVideo;
  final ValueChanged<String>? onSelectVideo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    final mint = isDark ? AppColors.auroraMint : AppColors.auroraMintOnLight;
    final danger = isDark ? AppColors.auroraError : AppColors.error;
    final isOnline = aiStatus?.isOnline ?? false;
    final fps = aiStatus?.fps ?? 0;
    final stateStr = aiStatus?.state ?? 'STANDING';
    final isFallen = stateStr == 'FALLEN';
    final metrics = aiStatus?.metrics ?? const FallMetrics();

    return GlassCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isOnline
                      ? mint
                      : theme.colorScheme.onSurface.withValues(alpha: 0.35),
                  boxShadow: isOnline
                      ? GlassTokens.glow(mint, intensity: 0.6)
                      : null,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  isOnline
                      ? 'Phát hiện té ngã (YOLOv8-Pose, $fps FPS)'
                      : 'Phát hiện té ngã (YOLOv8-Pose) — chưa kết nối',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (isOnline)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm + 2,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: (isFallen ? danger : accent).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(
                      color: (isFallen ? danger : accent).withValues(
                        alpha: 0.35,
                      ),
                    ),
                  ),
                  child: Text(
                    isFallen ? 'NGHI VẤN NGÃ' : 'BÌNH THƯỜNG',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: isFallen ? danger : accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm + 4),
          Row(
            children: [
              Expanded(
                child: _HudMetricTile(
                  label: 'Vận tốc chuẩn',
                  value: metrics.vNorm.toStringAsFixed(2),
                  color: accent,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _HudMetricTile(
                  label: 'Gia tốc',
                  value: '${metrics.accelG.toStringAsFixed(1)}G',
                  color: AppColors.auroraWarning,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _HudMetricTile(
                  label: 'Góc lưng',
                  value: '${metrics.spineAngle.toStringAsFixed(0)}°',
                  color: isFallen ? danger : mint,
                ),
              ),
            ],
          ),
          if (demoVideos.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                itemCount: demoVideos.length,
                separatorBuilder: (_, __) =>
                    const SizedBox(width: AppSpacing.sm),
                itemBuilder: (context, idx) {
                  final video = demoVideos[idx];
                  return GlassFilterChip(
                    label: video.name,
                    selected: video.active,
                    onTap: () {
                      if (!isSelectingVideo) {
                        onSelectVideo?.call(video.id);
                      }
                    },
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
                foregroundColor: danger,
                backgroundColor: danger.withValues(alpha: 0.08),
                side: BorderSide(
                  color: danger.withValues(alpha: 0.55),
                  width: 1.2,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
              ),
              onPressed: onTriggerDemo,
              icon: const Icon(Icons.bolt_rounded, size: 18),
              label: const Text(
                'Bắn Sự Kiện Ngã Demo (Test SOS 30s)',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HudMetricTile extends StatelessWidget {
  const _HudMetricTile({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: GlassTokens.fill(theme.brightness, active: false),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: GlassTokens.borderSolid(theme.brightness)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelLarge?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
