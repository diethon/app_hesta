import '../../../core/exceptions/app_exception.dart';
import '../domain/biometric_models.dart';
import '../domain/biometric_repository.dart';

/// Offline repository for USE_MOCK builds: simulates the ESP32 enrollment steps and the AI training.
class MockBiometricRepository implements BiometricRepository {
  MockBiometricRepository();

  static const _door = BiometricDoor(
    id: 'door-main',
    name: 'Cửa chính',
    deviceType: 'DOOR',
    roomName: 'Phòng khách',
    status: 'ONLINE',
  );
  static const _members = [
    BiometricMember(userId: 'u-1', fullName: 'Chủ nhà'),
    BiometricMember(userId: 'u-2', fullName: 'Thành viên'),
  ];

  final List<Fingerprint> _fingerprints = [
    const Fingerprint(
      id: 'fp-1',
      doorDeviceId: 'door-main',
      doorName: 'Cửa chính',
      fingerprintId: 1,
      userId: 'u-1',
      memberName: 'Chủ nhà',
      label: 'Ngón trỏ phải',
      status: FingerprintStatus.active,
      progressStep: FingerprintStep.done,
    ),
  ];
  final List<FaceProfile> _faces = [];
  final Map<String, DateTime> _startedAt = {};
  int _seq = 10;

  @override
  Future<BiometricOverview> getOverview(String homeId) async {
    await _delay();
    return BiometricOverview(
      homeId: homeId,
      canEdit: true,
      doors: const [_door],
      members: _members,
      fingerprints: [for (final f in _fingerprints) _advance(f)],
      faceProfiles: [for (final f in _faces) _train(f)],
    );
  }

  @override
  Future<Fingerprint> startFingerprintEnrollment({
    required String homeId,
    required String doorDeviceId,
    required String label,
    String? userId,
  }) async {
    await _delay();
    if (_fingerprints.any((f) => f.status == FingerprintStatus.enrolling)) {
      throw const ValidationException(
        'Cảm biến đang đăng ký một vân tay khác, vui lòng chờ hoặc hủy phiên trước',
      );
    }
    final used = _fingerprints.map((f) => f.fingerprintId).toSet();
    var slot = 1;
    while (used.contains(slot)) {
      slot++;
    }
    final fp = Fingerprint(
      id: 'fp-${_seq++}',
      doorDeviceId: doorDeviceId,
      doorName: _door.name,
      fingerprintId: slot,
      userId: userId,
      memberName: _memberName(userId),
      label: label,
      status: FingerprintStatus.enrolling,
      progressStep: FingerprintStep.sending,
    );
    _fingerprints.add(fp);
    _startedAt[fp.id] = DateTime.now();
    return fp;
  }

  @override
  Future<Fingerprint> getFingerprint(
    String homeId,
    String fingerprintId,
  ) async {
    await _delay(150);
    return _advance(_find(fingerprintId));
  }

  /// Mô phỏng: gửi lệnh (1s) -> đặt tay (3s) -> nhấc tay (2s) -> đặt lại (3s) -> xong.
  Fingerprint _advance(Fingerprint fp) {
    final started = _startedAt[fp.id];
    if (fp.status != FingerprintStatus.enrolling || started == null) return fp;
    final s = DateTime.now().difference(started).inMilliseconds / 1000;
    final next = s < 1
        ? _copy(fp, step: FingerprintStep.sending)
        : s < 4
        ? _copy(fp, step: FingerprintStep.placeFinger1)
        : s < 6
        ? _copy(fp, step: FingerprintStep.removeFinger)
        : s < 9
        ? _copy(fp, step: FingerprintStep.placeFinger2)
        : _copy(
            fp,
            step: FingerprintStep.done,
            status: FingerprintStatus.active,
          );
    _replace(next);
    return next;
  }

  @override
  Future<Fingerprint> cancelFingerprintEnrollment(
    String homeId,
    String fingerprintId,
  ) async {
    final fp = _copy(
      _find(fingerprintId),
      status: FingerprintStatus.cancelled,
      message: 'Đã hủy đăng ký',
    );
    _replace(fp);
    return fp;
  }

  @override
  Future<Fingerprint> updateFingerprint({
    required String homeId,
    required String fingerprintId,
    required String label,
    String? userId,
  }) async {
    final old = _find(fingerprintId);
    final fp = Fingerprint(
      id: old.id,
      doorDeviceId: old.doorDeviceId,
      doorName: old.doorName,
      fingerprintId: old.fingerprintId,
      userId: userId,
      memberName: _memberName(userId),
      label: label,
      status: old.status,
      progressStep: old.progressStep,
    );
    _replace(fp);
    return fp;
  }

  @override
  Future<void> deleteFingerprint(String homeId, String fingerprintId) async {
    await _delay();
    _fingerprints.removeWhere((f) => f.id == fingerprintId);
  }

  @override
  Future<void> syncFingerprints(String homeId, String doorDeviceId) => _delay();

  @override
  Future<FaceProfile> createFaceProfile({
    required String homeId,
    required String displayName,
    required String videoPath,
    String? userId,
    String? doorDeviceId,
    bool unlockEnabled = true,
    void Function(double progress)? onUploadProgress,
  }) async {
    for (var i = 1; i <= 10; i++) {
      await _delay(80);
      onUploadProgress?.call(i / 10);
    }
    final face = FaceProfile(
      id: 'face-${_seq++}',
      displayName: displayName,
      userId: userId,
      memberName: _memberName(userId),
      status: FaceProfileStatus.pendingTraining,
      unlockEnabled: unlockEnabled,
      doorDeviceId: doorDeviceId,
      doorName: doorDeviceId == null ? null : _door.name,
      hasSample: true,
      trainingMessage: 'Đang chờ AI học khuôn mặt',
    );
    _faces.add(face);
    _startedAt[face.id] = DateTime.now();
    return face;
  }

  @override
  Future<FaceProfile> replaceFaceVideo({
    required String homeId,
    required String profileId,
    required String videoPath,
    void Function(double progress)? onUploadProgress,
  }) async {
    onUploadProgress?.call(1);
    final old = _faces.firstWhere((f) => f.id == profileId);
    final face = _copyFace(
      old,
      status: FaceProfileStatus.pendingTraining,
      version: old.sampleVersion + 1,
      message: 'Đang chờ AI học lại khuôn mặt',
    );
    _faces[_faces.indexOf(old)] = face;
    _startedAt[face.id] = DateTime.now();
    return face;
  }

  /// Mô phỏng AI: chờ 2s -> đang học 3s -> đã học.
  FaceProfile _train(FaceProfile face) {
    final started = _startedAt[face.id];
    if (started == null || !face.status.isLearning) return face;
    final s = DateTime.now().difference(started).inSeconds;
    final next = s < 2
        ? face
        : s < 5
        ? _copyFace(
            face,
            status: FaceProfileStatus.training,
            message: 'AI đang học khuôn mặt...',
          )
        : _copyFace(
            face,
            status: FaceProfileStatus.trained,
            message: 'Đã học 32 góc mặt (quay ngang 70°, ngẩng/cúi 35°).',
            samples: 32,
          );
    _faces[_faces.indexWhere((f) => f.id == face.id)] = next;
    return next;
  }

  @override
  Future<FaceProfile> updateFaceProfile({
    required String homeId,
    required String profileId,
    required String displayName,
    required bool unlockEnabled,
    String? userId,
    String? doorDeviceId,
  }) async {
    final old = _faces.firstWhere((f) => f.id == profileId);
    final face = FaceProfile(
      id: old.id,
      displayName: displayName,
      userId: userId,
      memberName: _memberName(userId),
      status: old.status,
      unlockEnabled: unlockEnabled,
      doorDeviceId: doorDeviceId,
      doorName: doorDeviceId == null ? null : _door.name,
      hasSample: old.hasSample,
      sampleVersion: old.sampleVersion,
      trainedVersion: old.trainedVersion,
      samplesUsed: old.samplesUsed,
      trainingMessage: old.trainingMessage,
    );
    _faces[_faces.indexOf(old)] = face;
    return face;
  }

  @override
  Future<void> deleteFaceProfile(String homeId, String profileId) async {
    _faces.removeWhere((f) => f.id == profileId);
  }

  @override
  Future<List<FaceProfile>> getFaceProfiles(String homeId) async {
    await _delay(150);
    return [for (final f in _faces) _train(f)];
  }

  @override
  Future<List<BiometricAccessLog>> getAccessLogs(
    String homeId, {
    int limit = 50,
  }) async => [
    BiometricAccessLog(
      id: 'log-1',
      method: 'FINGERPRINT',
      result: 'UNLOCKED',
      personLabel: 'Ngón trỏ phải',
      detail: 'Mở cửa bằng vân tay',
      createdAt: DateTime.now().subtract(const Duration(minutes: 12)),
    ),
    BiometricAccessLog(
      id: 'log-2',
      method: 'FACE',
      result: 'UNKNOWN_PERSON',
      confidence: 0.21,
      detail: 'Phát hiện người lạ (camera front-door)',
      createdAt: DateTime.now().subtract(const Duration(hours: 2)),
    ),
  ];

  // ------------------------------------------------------------------ helpers

  Future<void> _delay([int ms = 300]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  String? _memberName(String? userId) {
    for (final m in _members) {
      if (m.userId == userId) return m.fullName;
    }
    return null;
  }

  Fingerprint _find(String id) => _fingerprints.firstWhere(
    (f) => f.id == id,
    orElse: () => throw const NotFoundException('Không tìm thấy vân tay'),
  );

  void _replace(Fingerprint fp) {
    final i = _fingerprints.indexWhere((f) => f.id == fp.id);
    if (i >= 0) _fingerprints[i] = fp;
  }

  static Fingerprint _copy(
    Fingerprint f, {
    String? step,
    FingerprintStatus? status,
    String? message,
  }) => Fingerprint(
    id: f.id,
    doorDeviceId: f.doorDeviceId,
    doorName: f.doorName,
    fingerprintId: f.fingerprintId,
    userId: f.userId,
    memberName: f.memberName,
    label: f.label,
    status: status ?? f.status,
    progressStep: step ?? f.progressStep,
    message: message ?? f.message,
  );

  static FaceProfile _copyFace(
    FaceProfile f, {
    FaceProfileStatus? status,
    String? message,
    int? version,
    int? samples,
  }) => FaceProfile(
    id: f.id,
    displayName: f.displayName,
    userId: f.userId,
    memberName: f.memberName,
    status: status ?? f.status,
    unlockEnabled: f.unlockEnabled,
    doorDeviceId: f.doorDeviceId,
    doorName: f.doorName,
    hasSample: true,
    sampleVersion: version ?? f.sampleVersion,
    trainedVersion: status == FaceProfileStatus.trained
        ? (version ?? f.sampleVersion)
        : f.trainedVersion,
    samplesUsed: samples ?? f.samplesUsed,
    qualityScore: status == FaceProfileStatus.trained ? 0.91 : f.qualityScore,
    trainingMessage: message ?? f.trainingMessage,
  );
}
