import 'biometric_models.dart';

/// Đăng ký vân tay (cảm biến AS608 trên cửa) và khuôn mặt (Face AI) của một nhà.
abstract class BiometricRepository {
  Future<BiometricOverview> getOverview(String homeId);

  /// Bắt đầu đăng ký: backend giữ một vị trí trong cảm biến và gửi lệnh tới cửa.
  Future<Fingerprint> startFingerprintEnrollment({
    required String homeId,
    required String doorDeviceId,
    required String label,
    String? userId,
  });

  /// Theo dõi tiến trình đăng ký (gọi lặp lại mỗi giây).
  Future<Fingerprint> getFingerprint(String homeId, String fingerprintId);

  Future<Fingerprint> cancelFingerprintEnrollment(
    String homeId,
    String fingerprintId,
  );

  Future<Fingerprint> updateFingerprint({
    required String homeId,
    required String fingerprintId,
    required String label,
    String? userId,
  });

  Future<void> deleteFingerprint(String homeId, String fingerprintId);

  /// Yêu cầu cửa gửi lại danh sách vân tay đang lưu trong cảm biến.
  Future<void> syncFingerprints(String homeId, String doorDeviceId);

  /// Tạo hồ sơ khuôn mặt từ video người dùng quay mặt (AI sẽ tự học).
  Future<FaceProfile> createFaceProfile({
    required String homeId,
    required String displayName,
    required String videoPath,
    String? userId,
    String? doorDeviceId,
    bool unlockEnabled = true,
    void Function(double progress)? onUploadProgress,
  });

  /// Quay lại khuôn mặt -> AI học lại.
  Future<FaceProfile> replaceFaceVideo({
    required String homeId,
    required String profileId,
    required String videoPath,
    void Function(double progress)? onUploadProgress,
  });

  Future<FaceProfile> updateFaceProfile({
    required String homeId,
    required String profileId,
    required String displayName,
    required bool unlockEnabled,
    String? userId,
    String? doorDeviceId,
  });

  Future<void> deleteFaceProfile(String homeId, String profileId);

  Future<List<FaceProfile>> getFaceProfiles(String homeId);

  Future<List<BiometricAccessLog>> getAccessLogs(
    String homeId, {
    int limit = 50,
  });
}
