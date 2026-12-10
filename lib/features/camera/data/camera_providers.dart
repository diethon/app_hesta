import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/providers.dart';
import '../../../core/network/network_client.dart';
import '../../../core/services/websocket_service.dart';
import '../../authentication/data/auth_providers.dart' show kUseMockData;
import '../../authentication/presentation/auth_controller.dart';
import '../../home/data/home_providers.dart';
import '../domain/camera_repository.dart';
import '../domain/fall_incident.dart';
import 'api_camera_repository.dart';
import 'mock_camera_repository.dart';

final cameraRepositoryProvider = Provider<CameraRepository>((ref) {
  if (kUseMockData) {
    return MockCameraRepository();
  }
  final environment = ref.watch(appEnvironmentProvider);
  return ApiCameraRepository(
    ref.watch(cloudApiClientProvider),
    cloudBaseUrl: environment.baseUrl,
    localEdgeBaseUrl: environment.localFallCameraBaseUrl,
  );
});

final fallCameraStreamUrlProvider = Provider.autoDispose<String>((ref) {
  if (!ref.watch(authControllerProvider).isAuthenticated) return '';
  final homeId = ref.watch(currentHomeIdProvider);
  final status = ref.watch(fallCameraStatusProvider);
  final isLocal =
      ref.watch(appEnvironmentProvider).localFallCameraBaseUrl != null;
  if (!isLocal && status == null) return '';
  return ref.watch(cameraRepositoryProvider).videoFeedUrl(homeId);
});

final fallCameraStatusProvider = Provider.autoDispose<AiStatus?>((ref) {
  final auth = ref.watch(authControllerProvider);
  if (!auth.isAuthenticated) return null;
  ref.watch(_fallCameraHudPollingProvider);
  final homeId = ref.watch(currentHomeIdProvider);
  final state = ref.watch(activeFallControllerProvider);
  return state.aiStatusScope == (homeId, auth.session?.userId)
      ? state.aiStatus
      : null;
});

final _fallCameraHudPollingProvider = Provider.autoDispose<void>((ref) {
  final controller = ref.watch(activeFallControllerProvider.notifier);
  var active = true;
  ref.onDispose(() {
    active = false;
    controller.stopAiHudPolling();
  });
  scheduleMicrotask(() {
    if (active && controller.mounted) controller.startAiHudPolling();
  });
});

class ActiveFallState {
  const ActiveFallState({
    this.incident,
    this.countdown = 30,
    this.aiStatus,
    this.aiStatusScope,
    this.isMuted = false,
    this.demoVideos = const [],
    this.isSelectingVideo = false,
  });

  final FallIncident? incident;
  final int countdown;
  final AiStatus? aiStatus;
  final (String?, String?)? aiStatusScope;
  final bool isMuted;
  final List<DemoVideoItem> demoVideos;
  final bool isSelectingVideo;

  bool get hasActiveAlert => incident != null && incident!.isActive;

  ActiveFallState copyWith({
    FallIncident? incident,
    int? countdown,
    AiStatus? aiStatus,
    (String?, String?)? aiStatusScope,
    bool? isMuted,
    List<DemoVideoItem>? demoVideos,
    bool? isSelectingVideo,
    bool clearIncident = false,
    bool clearAiStatus = false,
  }) {
    return ActiveFallState(
      incident: clearIncident ? null : (incident ?? this.incident),
      countdown: countdown ?? this.countdown,
      aiStatus: clearAiStatus ? null : aiStatus ?? this.aiStatus,
      aiStatusScope: clearAiStatus ? null : aiStatusScope ?? this.aiStatusScope,
      isMuted: isMuted ?? this.isMuted,
      demoVideos: demoVideos ?? this.demoVideos,
      isSelectingVideo: isSelectingVideo ?? this.isSelectingVideo,
    );
  }
}

class ActiveFallController extends StateNotifier<ActiveFallState> {
  ActiveFallController(this._repository, this._ref)
    : super(const ActiveFallState()) {
    _initListeners();
  }

  final CameraRepository _repository;
  final Ref _ref;
  Timer? _countdownTimer;
  Timer? _aiPollTimer;
  bool _aiPollInFlight = false;
  StreamSubscription<Map<String, dynamic>>? _wsSubscription;

  void _initListeners() {
    // 1. Subscribe to backend STOMP WebSocket: /user/topic/fall
    if (!kUseMockData && _ref.read(authControllerProvider).isAuthenticated) {
      final ws = _ref.read(webSocketServiceProvider);
      _wsSubscription = ws.subscribeJson('/user/topic/fall').listen((event) {
        final incident = FallIncident.fromJson(event);
        if (incident.isActive) {
          triggerAlert(incident);
        } else {
          _countdownTimer?.cancel();
          if (mounted) {
            state = state.copyWith(clearIncident: true, countdown: 30);
          }
        }
      });
      unawaited(syncActiveIncidents());
    }
  }

  Future<void> syncActiveIncidents() async {
    try {
      final homeId = _ref.read(currentHomeIdProvider);
      final active = await _repository.getActiveIncidents(homeId);
      if (!mounted) {
        return;
      }
      if (active.isNotEmpty && state.incident == null) {
        triggerAlert(active.first);
      }
    } catch (_) {
      // Offline / unauthenticated fallback
    }
  }

  void startAiHudPolling() {
    if (_aiPollTimer != null) {
      return;
    }
    unawaited(_pollAiOnce());
    _aiPollTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      unawaited(_pollAiOnce());
    });
  }

  void stopAiHudPolling() {
    _aiPollTimer?.cancel();
    _aiPollTimer = null;
  }

  Future<void> _pollAiOnce() async {
    if (_aiPollInFlight) return;
    _aiPollInFlight = true;
    try {
      final homeId = _ref.read(currentHomeIdProvider);
      final auth = _ref.read(authControllerProvider);
      if (!auth.isAuthenticated) return;
      final userId = auth.session?.userId;
      final status = await _repository.checkAiStatus(homeId: homeId);
      if (!mounted ||
          homeId != _ref.read(currentHomeIdProvider) ||
          userId != _ref.read(authControllerProvider).session?.userId) {
        return;
      }
      // Production SOS incidents arrive from the backend.
      state = state.copyWith(
        aiStatus: status,
        aiStatusScope: (homeId, userId),
        clearAiStatus: status == null,
      );
      if (status != null &&
          status.alert &&
          state.incident == null &&
          _ref.read(appEnvironmentProvider).localFallCameraBaseUrl != null) {
        triggerAlert(
          FallIncident(
            id: 'ai-fall-${DateTime.now().millisecondsSinceEpoch}',
            homeId: homeId,
            roomName: 'Camera Phòng Khách',
            incidentType: status.incidentType != 'NONE'
                ? status.incidentType
                : 'ACCIDENTAL_FALL',
            confidenceScore: 0.96,
            metrics: status.metrics,
            snapshotUrl: _repository.videoFeedUrl(homeId),
          ),
        );
      }
    } finally {
      _aiPollInFlight = false;
    }
  }

  void triggerAlert(FallIncident incident) {
    _countdownTimer?.cancel();
    state = state.copyWith(
      incident: incident,
      countdown: incident.countdownRemainingSec > 0
          ? incident.countdownRemainingSec
          : 30,
    );

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (state.countdown <= 1) {
        timer.cancel();
        if (state.incident != null) {
          state = state.copyWith(
            countdown: 0,
            incident: state.incident!.copyWith(state: 'ESCALATED_SOS'),
          );
        }
      } else {
        state = state.copyWith(countdown: state.countdown - 1);
      }
    });
  }

  Future<void> dismiss() async {
    _countdownTimer?.cancel();
    final incident = state.incident;
    if (incident != null && !incident.id.startsWith('demo-fall-')) {
      await _repository.dismissIncident(incident.id, homeId: incident.homeId);
    } else {
      await _repository.dismissAiLocal(
        homeId: incident?.homeId ?? _ref.read(currentHomeIdProvider),
      );
    }
    if (mounted) {
      state = state.copyWith(clearIncident: true, countdown: 30);
    }
  }

  Future<void> acknowledge() async {
    final incId = state.incident?.id;
    if (incId != null) {
      await _repository.acknowledgeIncident(incId);
      if (mounted && state.incident != null) {
        state = state.copyWith(
          incident: state.incident!.copyWith(state: 'ACKNOWLEDGED'),
        );
      }
    }
  }

  Future<void> resolve({String note = 'Đã hỗ trợ cấp cứu an toàn'}) async {
    _countdownTimer?.cancel();
    final incident = state.incident;
    if (incident != null && !incident.id.startsWith('demo-fall-')) {
      await _repository.resolveIncident(
        incident.id,
        note: note,
        homeId: incident.homeId,
      );
    } else {
      await _repository.dismissAiLocal(
        homeId: incident?.homeId ?? _ref.read(currentHomeIdProvider),
      );
    }
    if (mounted) {
      state = state.copyWith(clearIncident: true, countdown: 30);
    }
  }

  Future<void> loadDemoVideos() async {
    final videos = await _repository.getDemoVideos();
    if (mounted) {
      state = state.copyWith(demoVideos: videos);
    }
  }

  Future<bool> selectVideo(String videoId) async {
    state = state.copyWith(isSelectingVideo: true);
    final ok = await _repository.selectDemoVideo(videoId);
    final videos = await _repository.getDemoVideos();
    if (mounted) {
      state = state.copyWith(isSelectingVideo: false, demoVideos: videos);
    }
    return ok;
  }

  Future<void> triggerDemoFall() async {
    final homeId = _ref.read(currentHomeIdProvider);
    final triggered = await _repository.triggerDemoFall(homeId: homeId);
    if (!mounted || !triggered || homeId != _ref.read(currentHomeIdProvider)) {
      return;
    }
    final demo = FallIncident(
      id: 'demo-fall-${DateTime.now().millisecondsSinceEpoch}',
      homeId: homeId ?? 'home-mock-1',
      roomName: 'Camera Phòng Khách',
      incidentType: 'ACCIDENTAL_FALL',
      state: 'DETECTED',
      confidenceScore: 0.98,
      countdownRemainingSec: 30,
      detectedAt: DateTime.now().toIso8601String(),
      metrics: const FallMetrics(
        vNorm: 2.15,
        accelG: 3.1,
        spineAngle: 85.0,
        motionEnergy: 6.2,
      ),
      snapshotUrl: _repository.videoFeedUrl(homeId),
    );
    if (state.incident == null) triggerAlert(demo);
  }

  void toggleMute() {
    state = state.copyWith(isMuted: !state.isMuted);
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _aiPollTimer?.cancel();
    unawaited(_wsSubscription?.cancel());
    super.dispose();
  }
}

final activeFallControllerProvider =
    StateNotifierProvider<ActiveFallController, ActiveFallState>((ref) {
      final repo = ref.watch(cameraRepositoryProvider);
      return ActiveFallController(repo, ref);
    });
