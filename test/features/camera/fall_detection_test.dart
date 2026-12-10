import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syna/app/config/app_environment.dart';
import 'package:syna/app/config/providers.dart';
import 'package:syna/core/network/network_client.dart';
import 'package:syna/core/services/websocket_service.dart';
import 'package:syna/features/authentication/data/mock_auth_repository.dart';
import 'package:syna/features/authentication/presentation/auth_controller.dart';
import 'package:syna/features/camera/data/camera_providers.dart';
import 'package:syna/features/camera/data/mock_camera_repository.dart';
import 'package:syna/features/camera/domain/fall_incident.dart';
import 'package:syna/features/home/data/home_providers.dart';

import '../../support/in_memory_token_storage.dart';

class _UnusedNetworkClient extends Fake implements NetworkClient {}

class _ScopedCamera extends MockCameraRepository {
  @override
  Future<AiStatus?> checkAiStatus({String? homeId}) async =>
      homeId == 'home-a' ? super.checkAiStatus() : null;

  @override
  String videoFeedUrl(String? homeId) =>
      '/homes/$homeId/fall-camera/video_feed';
}

class _FallWebSocket extends Fake implements WebSocketService {
  _FallWebSocket(this.events);

  final Stream<Map<String, dynamic>> events;

  @override
  Stream<Map<String, dynamic>> subscribeJson(String destination) {
    expect(destination, '/user/topic/fall');
    return events;
  }
}

void main() {
  group('Camera AI & Fall Detection Domain Tests (PHO-040)', () {
    test('Shared camera status updates the HUD without opening SOS', () async {
      final tokens = InMemoryTokenStorage();
      await tokens.saveTokens(accessToken: 'test', refreshToken: 'test');
      final auth = AuthController(MockAuthRepository(tokens));
      await auth.restore();
      final events = StreamController<Map<String, dynamic>>();
      final camera = MockCameraRepository();
      final container = ProviderContainer(
        overrides: [
          appEnvironmentProvider.overrideWithValue(AppEnvironment.production),
          authControllerProvider.overrideWith((_) => auth),
          cameraRepositoryProvider.overrideWithValue(camera),
          currentHomeIdProvider.overrideWith((_) => 'home-a'),
          webSocketServiceProvider.overrideWithValue(
            _FallWebSocket(events.stream),
          ),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await events.close();
      });

      final controller = container.read(activeFallControllerProvider.notifier);
      await Future<void>.delayed(Duration.zero);
      await camera.triggerDemoFall();
      controller.startAiHudPolling();
      await Future<void>.delayed(Duration.zero);

      expect(
        container.read(activeFallControllerProvider).aiStatus?.alert,
        isTrue,
      );
      expect(
        container.read(activeFallControllerProvider).hasActiveAlert,
        isFalse,
      );

      events.add({'id': 'backend-fall', 'state': 'SUSPECTED_COUNTDOWN'});
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(activeFallControllerProvider).incident?.id,
        'backend-fall',
      );
      expect(
        container.read(activeFallControllerProvider).hasActiveAlert,
        isTrue,
      );

      events.add({'id': 'backend-fall', 'state': 'RESOLVED'});
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(activeFallControllerProvider).hasActiveAlert,
        isFalse,
      );
    });

    test('Fall camera scopes remote streams to the selected home', () {
      const vpsProfile =
          String.fromEnvironment('API_BASE_URL') == 'https://api.hesta.homes';
      const scopedUrl =
          'https://api.hesta.homes/api/v1/homes/home-a/fall-camera/video_feed';
      const endpoints = {
        AppEnvironment.production: scopedUrl,
        AppEnvironment.development: vpsProfile
            ? scopedUrl
            : 'http://10.0.2.2:5000/video_feed',
      };

      for (final entry in endpoints.entries) {
        final container = ProviderContainer(
          overrides: [
            appEnvironmentProvider.overrideWithValue(entry.key),
            cloudApiClientProvider.overrideWithValue(_UnusedNetworkClient()),
          ],
        );
        addTearDown(container.dispose);

        expect(
          container.read(cameraRepositoryProvider).videoFeedUrl('home-a'),
          entry.value,
        );
        if (entry.key.isProduction || vpsProfile) {
          final camera = container.read(cameraRepositoryProvider);
          expect(camera.videoFeedUrl(null), isEmpty);
          expect(camera.videoFeedUrl('home-b'), contains('/homes/home-b/'));
        }
      }
    });

    test('Switching homes clears the previous fall camera preview', () async {
      final activeHome = StateProvider<String>((_) => 'home-a');
      final tokens = InMemoryTokenStorage();
      await tokens.saveTokens(accessToken: 'test', refreshToken: 'test');
      final auth = AuthController(MockAuthRepository(tokens));
      await auth.restore();
      final events = StreamController<Map<String, dynamic>>();
      final container = ProviderContainer(
        overrides: [
          appEnvironmentProvider.overrideWithValue(AppEnvironment.production),
          authControllerProvider.overrideWith((_) => auth),
          cameraRepositoryProvider.overrideWithValue(_ScopedCamera()),
          currentHomeIdProvider.overrideWith((ref) => ref.watch(activeHome)),
          webSocketServiceProvider.overrideWithValue(
            _FallWebSocket(events.stream),
          ),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await events.close();
      });

      final camera = container.listen(fallCameraStreamUrlProvider, (_, _) {});
      await Future<void>.delayed(Duration.zero);
      expect(camera.read(), '/homes/home-a/fall-camera/video_feed');

      container.read(activeHome.notifier).state = 'home-b';
      expect(camera.read(), isEmpty);
    });

    test('FallIncident parses JSON from Spring Boot correctly', () {
      final json = {
        'id': 'inc-999',
        'homeId': 'home-uuid-1',
        'deviceId': 'cam-101',
        'roomName': 'Phòng Khách',
        'incidentType': 'ACCIDENTAL_FALL',
        'state': 'DETECTED',
        'confidenceScore': 0.96,
        'countdownRemainingSec': 30,
        'detectedAt': '2026-03-25T14:30:00Z',
        'metrics': {
          'v_norm': 2.1,
          'accel_g': 3.2,
          'spine_angle': 85.5,
          'motion_energy': 5.4,
        },
        'snapshotUrl': 'http://10.0.2.2:5000/video_feed',
      };

      final incident = FallIncident.fromJson(json);

      expect(incident.id, 'inc-999');
      expect(incident.roomName, 'Phòng Khách');
      expect(incident.incidentType, 'ACCIDENTAL_FALL');
      expect(incident.state, 'DETECTED');
      expect(incident.confidenceScore, 0.96);
      expect(incident.countdownRemainingSec, 30);
      expect(incident.isActive, isTrue);
      expect(incident.isEscalated, isFalse);
      expect(incident.metrics.spineAngle, 85.5);
      expect(incident.metrics.accelG, 3.2);
      expect(incident.localizedType, contains('Té Ngã Vô Ý'));
    });

    test('AiStatus parses JSON correctly', () {
      final json = {
        'fps': 30,
        'alert': true,
        'state': 'FALLEN',
        'incident_type': 'ACCIDENTAL_FALL',
        'metrics': {'spine_angle': 88.0},
      };

      final status = AiStatus.fromJson(json);

      expect(status.isOnline, isTrue);
      expect(status.fps, 30);
      expect(status.alert, isTrue);
      expect(status.state, 'FALLEN');
      expect(status.metrics.spineAngle, 88.0);
    });

    test(
      'MockCameraRepository triggers demo fall and handles dismissal',
      () async {
        final repo = MockCameraRepository();

        // Initial state
        final initial = await repo.getActiveIncidents(null);
        expect(initial.isEmpty, isTrue);

        // Trigger demo
        final triggered = await repo.triggerDemoFall();
        expect(triggered, isTrue);

        final active = await repo.getActiveIncidents(null);
        expect(active.length, 1);
        expect(active.first.isActive, isTrue);
        expect(active.first.metrics.spineAngle, greaterThan(80.0));

        // Dismiss incident
        await repo.dismissIncident(active.first.id);
        final afterDismiss = await repo.getActiveIncidents(null);
        expect(afterDismiss.isEmpty, isTrue);
      },
    );

    test(
      'MockCameraRepository handles acknowledge, resolve and demo video selection',
      () async {
        final repo = MockCameraRepository();
        await repo.triggerDemoFall();
        final active = await repo.getActiveIncidents(null);
        expect(active, hasLength(1));

        await repo.acknowledgeIncident(active.first.id);
        final acked = await repo.getActiveIncidents(null);
        expect(acked.single.state, 'ACKNOWLEDGED');

        await repo.resolveIncident(active.first.id);
        final afterResolve = await repo.getActiveIncidents(null);
        expect(afterResolve, isEmpty);

        final videos = await repo.getDemoVideos();
        expect(videos, isNotEmpty);
        expect(await repo.selectDemoVideo(videos.last.id), isTrue);
        final updatedVideos = await repo.getDemoVideos();
        expect(
          updatedVideos.firstWhere((v) => v.id == videos.last.id).active,
          isTrue,
        );
      },
    );
  });
}
