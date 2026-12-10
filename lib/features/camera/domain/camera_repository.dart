import 'fall_incident.dart';

abstract class CameraRepository {
  String videoFeedUrl(String? homeId);

  Future<List<FallIncident>> getActiveIncidents(String? homeId);

  Future<void> dismissIncident(
    String id, {
    String note = 'Người dùng bấm xác nhận an toàn (Tôi ổn)',
    String? homeId,
  });

  Future<void> acknowledgeIncident(String id);

  Future<void> resolveIncident(
    String id, {
    String note = 'Đã cấp cứu an toàn',
    String? homeId,
  });

  Future<AiStatus?> checkAiStatus({String? homeId});

  Future<bool> triggerDemoFall({String? homeId});

  Future<bool> dismissAiLocal({String? homeId});

  Future<List<DemoVideoItem>> getDemoVideos();

  Future<bool> selectDemoVideo(String videoId);
}
