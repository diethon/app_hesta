import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/dashboard_theme.dart';
import '../../../camera/data/camera_providers.dart';
import '../../../camera/presentation/widgets/mjpeg_live_player.dart';
import '../../../camera_ai/data/perception_client.dart';
import '../../../camera_ai/domain/perception_models.dart';
import '../../../camera_ai/presentation/mjpeg_view.dart';
import '../../../devices/domain/device.dart';

class HomeCameraPreview extends ConsumerStatefulWidget {
  const HomeCameraPreview({required this.devices, super.key});

  final List<Device> devices;

  @override
  ConsumerState<HomeCameraPreview> createState() => _HomeCameraPreviewState();
}

class _HomeCameraPreviewState extends ConsumerState<HomeCameraPreview> {
  static const _fallFeed = '';

  late final AppLifecycleListener _lifecycle;
  bool _foreground = true;
  bool _preview = false;
  String? _cameraKey;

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
    final fallUrl = active
        ? ref.watch(cameraRepositoryProvider).videoFeedUrl
        : '';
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

    final devices = widget.devices;
    final online = devices.where((d) => d.status == DeviceStatus.online);
    final sensors = online.where((d) => d.type == DeviceType.sensor);
    final temperatures = sensors.map((d) => d.temperature).whereType<int>();
    final humidities = sensors.map((d) => d.humidity).whereType<int>();
    final watts = online.map((d) => d.energyWatts).whereType<double>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (showFallFeed)
                  MjpegLivePlayer(
                    key: ValueKey(fallUrl),
                    streamUrl: fallUrl,
                    fallback: const ColoredBox(
                      color: DashboardPalette.ink,
                      child: Center(
                        child: Text(
                          'Đang chờ hình ảnh camera…',
                          style: TextStyle(color: Colors.white),
                          textAlign: TextAlign.center,
                        ),
                      ),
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
                    key: ValueKey(camera.key),
                    url: ref
                        .watch(perceptionClientProvider)
                        .streamUrl(Uri.encodeComponent(camera.key)),
                    fit: BoxFit.cover,
                  ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xAD081320),
                        Colors.transparent,
                        Color(0xAD081320),
                      ],
                      stops: [0, 0.5, 1],
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  left: 12,
                  right: 12,
                  child: Row(
                    children: [
                      const Icon(
                        Icons.videocam_outlined,
                        color: Colors.white,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          camera == null || camera.name.isEmpty
                              ? 'Camera trực tiếp'
                              : camera.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                      ),
                      if (available.length + (fallUrl.isNotEmpty ? 1 : 0) > 1)
                        PopupMenuButton<String>(
                          tooltip: 'Chọn camera',
                          icon: const Icon(
                            Icons.expand_more_rounded,
                            color: Colors.white,
                          ),
                          onSelected: (key) => setState(() => _cameraKey = key),
                          itemBuilder: (context) => [
                            if (fallUrl.isNotEmpty)
                              const PopupMenuItem(
                                value: _fallFeed,
                                child: Text('Camera phòng khách'),
                              ),
                            for (final option in available)
                              PopupMenuItem(
                                value: option.key,
                                child: Text(
                                  option.name.isEmpty
                                      ? option.key
                                      : option.name,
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
                        child: Text(
                          cameras.isLoading
                              ? 'Đang kết nối camera…'
                              : cameras.hasError
                              ? 'Không kết nối được camera'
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
                    children: [
                      if (!_preview)
                        FilledButton.icon(
                          onPressed: () => setState(() => _preview = true),
                          icon: const Icon(Icons.play_arrow_rounded, size: 20),
                          label: const Text('Xem trực tiếp'),
                        )
                      else
                        IconButton.filledTonal(
                          onPressed: () => setState(() => _preview = false),
                          tooltip: 'Dừng xem trực tiếp',
                          icon: const Icon(Icons.stop_rounded),
                        ),
                      const Spacer(),
                      IconButton.filledTonal(
                        tooltip: 'Mở trang camera',
                        onPressed: () => context.go('/camera'),
                        icon: const Icon(Icons.fullscreen_rounded),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            if (devices.isNotEmpty)
              _CameraStatus(
                icon: Icons.sensors_rounded,
                label: '${online.length}/${devices.length} trực tuyến',
              ),
            if (temperatures.isNotEmpty)
              _CameraStatus(
                icon: Icons.thermostat_outlined,
                label: '${_average(temperatures)} °C',
              ),
            if (humidities.isNotEmpty)
              _CameraStatus(
                icon: Icons.water_drop_outlined,
                label: '${_average(humidities)}%',
              ),
            if (watts.isNotEmpty)
              _CameraStatus(
                icon: Icons.bolt_rounded,
                label:
                    '${watts.fold(0.0, (sum, watt) => sum + watt).round()} W',
              ),
          ],
        ),
      ],
    );
  }

  int _average(Iterable<int> values) =>
      (values.reduce((total, value) => total + value) / values.length).round();
}

class _CameraStatus extends StatelessWidget {
  const _CameraStatus({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Chip(
    avatar: Icon(icon, size: 16, color: DashboardPalette.accent),
    label: Text(label),
    backgroundColor: DashboardPalette.surface,
    side: const BorderSide(color: DashboardPalette.border),
    shape: const StadiumBorder(),
  );
}
