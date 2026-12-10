import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../camera/data/camera_providers.dart';
import '../../../camera_ai/data/perception_client.dart';
import '../../../camera_ai/domain/perception_models.dart';
import '../../../camera_ai/presentation/mjpeg_view.dart';
import '../../../devices/domain/device.dart';
import 'home_energy_card.dart';

class HomeCameraPreview extends ConsumerStatefulWidget {
  const HomeCameraPreview({
    required this.devices,
    required this.activeLights,
    required this.turningOffLights,
    required this.onTurnOffAllLights,
    super.key,
  });

  final List<Device> devices;
  final int activeLights;
  final bool turningOffLights;
  final VoidCallback onTurnOffAllLights;

  @override
  ConsumerState<HomeCameraPreview> createState() => _HomeCameraPreviewState();
}

class _HomeCameraPreviewState extends ConsumerState<HomeCameraPreview> {
  static const _fallFeed = '';

  late final AppLifecycleListener _lifecycle;
  bool _foreground = true;
  bool _preview = true;
  String? _cameraKey;
  int _reloadSignal = 0;

  void _retryPreview() {
    ref.invalidate(aiCamerasProvider);
    setState(() => _reloadSignal++);
  }

  @override
  void initState() {
    super.initState();
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        setState(() => _foreground = state == AppLifecycleState.resumed);
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // IndexedStack giữ các trang đã mở, nên chỉ tạo luồng khi Home đang hiện.
    final active =
        _preview &&
        _foreground &&
        TickerMode.of(context) &&
        ModalRoute.isCurrentOf(context) != false &&
        (GoRouter.maybeOf(context) == null ||
            GoRouterState.of(context).uri.path == '/home');
    final cameras = active ? ref.watch(aiCamerasProvider) : null;
    final fallUrl = active ? ref.watch(fallCameraStreamUrlProvider) : '';
    final available =
        cameras?.valueOrNull?.cameras.where((c) => c.key.isNotEmpty).toList() ??
        const <AiCamera>[];
    final alternative = available.where((c) => c.key == _cameraKey).firstOrNull;
    final showFallFeed = fallUrl.isNotEmpty && alternative == null;
    final camera = showFallFeed
        ? null
        : alternative ??
              available.where((c) => c.key == 'living_room').firstOrNull ??
              available.firstOrNull;
    final canChooseCamera = available.length + (fallUrl.isNotEmpty ? 1 : 0) > 1;

    final devices = widget.devices;
    final online = devices.where((d) => d.status == DeviceStatus.online);
    final temperature = _averageReading(
      devices,
      (device) => device.temperature,
    );
    final humidity = _averageReading(devices, (device) => device.humidity);
    final breakdown = ref
        .watch(homeEnergyProvider('7D'))
        .valueOrNull
        ?.breakdown;
    final ratedWatts = {
      for (final item in breakdown ?? []) item.deviceId: item.wattage,
    };
    final watts = devices
        .where((device) => device.isOn)
        .fold<double>(
          0,
          (total, device) =>
              total + (device.energyWatts ?? ratedWatts[device.id] ?? 0),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 204),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (showFallFeed)
                    MjpegView(
                      key: ValueKey((fallUrl, _reloadSignal)),
                      url: fallUrl,
                      fit: BoxFit.cover,
                      sendPerceptionAuth: false,
                      sendBackendAuth: true,
                      placeholder: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.asset(
                            'assets/images/rooms/horizontal_room/livingroom.jpg',
                            fit: BoxFit.cover,
                            excludeFromSemantics: true,
                          ),
                          const DecoratedBox(
                            decoration: BoxDecoration(color: Color(0x45081320)),
                          ),
                          Positioned(
                            right: 12,
                            bottom: 52,
                            child: Material(
                              color: const Color(0xB80F172A),
                              shape: const StadiumBorder(
                                side: BorderSide(color: Color(0x38FFFFFF)),
                              ),
                              child: InkWell(
                                customBorder: const StadiumBorder(),
                                onTap: _retryPreview,
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.refresh_rounded,
                                        size: 13,
                                        color: Colors.white,
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        'Kết nối lại',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (camera == null)
                    Image.asset(
                      'assets/images/rooms/horizontal_room/livingroom.jpg',
                      fit: BoxFit.cover,
                      excludeFromSemantics: true,
                    )
                  else
                    MjpegView(
                      key: ValueKey((camera.key, _reloadSignal)),
                      url: ref
                          .watch(perceptionClientProvider)
                          .streamUrl(Uri.encodeComponent(camera.key)),
                      fit: BoxFit.cover,
                    ),
                  const IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x99081320),
                            Colors.transparent,
                            Color(0xB8081320),
                          ],
                          stops: [0, 0.48, 1],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 10,
                    left: 10,
                    right: 10,
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xB80F172A),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: const Color(0x33FFFFFF),
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.circle,
                                    size: 7,
                                    color: Color(0xFFEF4444),
                                  ),
                                  SizedBox(width: 5),
                                  Text(
                                    'TRỰC TIẾP',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            _CameraNamePill(
                              label: camera == null || camera.name.isEmpty
                                  ? 'Camera phòng khách'
                                  : camera.name,
                              canChooseCamera: canChooseCamera,
                              fallUrl: fallUrl,
                              available: available,
                              onSelected: (key) =>
                                  setState(() => _cameraKey = key),
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (temperature != null ||
                                humidity != null ||
                                watts > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xB80F172A),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: const Color(0x33FFFFFF),
                                  ),
                                ),
                                child: Text(
                                  [
                                    if (temperature != null)
                                      '${temperature.toStringAsFixed(1)}°C',
                                    if (humidity != null)
                                      '${humidity.round()}%',
                                    if (watts > 0) '${watts.round()} W',
                                  ].join(' · '),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (cameras != null && camera == null && !showFallFeed)
                    Align(
                      alignment: Alignment.center,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xDD0F172A),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: cameras.hasError
                              ? TextButton.icon(
                                  onPressed: _retryPreview,
                                  style: TextButton.styleFrom(
                                    foregroundColor: Colors.white,
                                  ),
                                  icon: const Icon(Icons.refresh_rounded),
                                  label: const Text('Thử lại camera'),
                                )
                              : Text(
                                  cameras.isLoading
                                      ? 'Đang kết nối camera…'
                                      : 'Chưa có camera',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: Colors.white,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 8,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.circle,
                                size: 7,
                                color: Color(0xFF34D399),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Nhà an toàn · ${widget.activeLights} đèn bật · '
                                  '${online.length}/${devices.length} trực tuyến',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton.filledTonal(
                              onPressed: () =>
                                  setState(() => _preview = !_preview),
                              tooltip: _preview
                                  ? 'Dừng xem trực tiếp'
                                  : 'Xem trực tiếp',
                              icon: Icon(
                                _preview
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                              ),
                            ),
                            const SizedBox(width: 4),
                            IconButton.filledTonal(
                              tooltip: 'Mở trang camera',
                              onPressed: () => context.go('/camera'),
                              icon: const Icon(Icons.fullscreen_rounded),
                            ),
                            const SizedBox(width: 4),
                            IconButton.filledTonal(
                              tooltip: widget.activeLights > 0
                                  ? 'Tắt ${widget.activeLights} đèn'
                                  : 'Tắt nhanh đèn',
                              onPressed: widget.turningOffLights
                                  ? null
                                  : widget.onTurnOffAllLights,
                              icon: widget.turningOffLights
                                  ? const SizedBox.square(
                                      dimension: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.power_settings_new_rounded,
                                    ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  double? _averageReading(List<Device> devices, int? Function(Device) reading) {
    final sensorReadings = devices
        .where((device) => device.type == DeviceType.sensor)
        .map(reading)
        .whereType<int>();
    final readings = sensorReadings.isEmpty
        ? devices.map(reading).whereType<int>()
        : sensorReadings;
    if (readings.isEmpty) return null;
    return readings.reduce((total, value) => total + value) / readings.length;
  }
}

class _CameraNamePill extends StatelessWidget {
  const _CameraNamePill({
    required this.label,
    required this.canChooseCamera,
    required this.fallUrl,
    required this.available,
    required this.onSelected,
  });

  final String label;
  final bool canChooseCamera;
  final String fallUrl;
  final List<AiCamera> available;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xB80F172A),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x33FFFFFF)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.videocam_outlined, size: 12, color: Colors.white),
          const SizedBox(width: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 140),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (canChooseCamera) ...[
            const SizedBox(width: 2),
            const Icon(
              Icons.expand_more_rounded,
              size: 13,
              color: Colors.white,
            ),
          ],
        ],
      ),
    );
    if (!canChooseCamera) return pill;
    return PopupMenuButton<String>(
      tooltip: 'Chọn camera',
      onSelected: onSelected,
      itemBuilder: (context) => [
        if (fallUrl.isNotEmpty)
          const PopupMenuItem(
            value: _HomeCameraPreviewState._fallFeed,
            child: Text('Camera phòng khách'),
          ),
        for (final option in available)
          PopupMenuItem(
            value: option.key,
            child: Text(option.name.isEmpty ? option.key : option.name),
          ),
      ],
      child: pill,
    );
  }
}
