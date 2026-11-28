import 'package:flutter_test/flutter_test.dart';
import 'package:syna/features/biometrics/data/mock_biometric_repository.dart';
import 'package:syna/features/biometrics/domain/biometric_models.dart';

void main() {
  group('BiometricOverview.fromJson', () {
    test('parses the backend overview payload', () {
      final overview = BiometricOverview.fromJson({
        'homeId': 'h1',
        'canEdit': true,
        'doors': [
          {
            'id': 'd1',
            'name': 'Cửa chính',
            'roomName': 'Phòng khách',
            'status': 'ONLINE',
          },
        ],
        'members': [
          {'userId': 'u1', 'fullName': 'Toàn', 'email': 'a@b.c'},
        ],
        'fingerprints': [
          {
            'id': 'f1',
            'doorDeviceId': 'd1',
            'fingerprintId': 3,
            'label': 'Ngón trỏ',
            'status': 'ENROLLING',
            'progressStep': 'PLACE_FINGER_2',
          },
          {
            'id': 'f2',
            'doorDeviceId': 'd1',
            'fingerprintId': 4,
            'label': 'X',
            'status': 'FAILED',
          },
        ],
        'faceProfiles': [
          {
            'id': 'p1',
            'displayName': 'Toàn',
            'status': 'TRAINED',
            'unlockEnabled': true,
            'hasSample': true,
            'samplesUsed': 32,
            'qualityScore': 0.91,
            'trainedAt': '2026-11-20T10:00:00Z',
          },
        ],
      });

      expect(overview.canEdit, isTrue);
      expect(overview.door('d1')!.displayName, 'Cửa chính · Phòng khách');
      expect(overview.members.single.fullName, 'Toàn');
      expect(overview.fingerprints.first.status, FingerprintStatus.enrolling);
      expect(
        overview.fingerprints.first.progressStep,
        FingerprintStep.placeFinger2,
      );
      expect(overview.liveFingerprints.map((f) => f.id), ['f1']);
      final face = overview.faceProfiles.single;
      expect(face.status, FaceProfileStatus.trained);
      expect(face.status.isLearning, isFalse);
      expect(face.samplesUsed, 32);
      expect(face.trainedAt, isNotNull);
    });

    test('unknown statuses fall back to the in-progress state', () {
      expect(FingerprintStatus.parse(null), FingerprintStatus.enrolling);
      expect(FaceProfileStatus.parse('???'), FaceProfileStatus.pendingTraining);
      expect(FaceProfileStatus.parse('training').isLearning, isTrue);
    });
  });

  group('MockBiometricRepository', () {
    test(
      'enrollment reserves the next free slot and rejects a second one',
      () async {
        final repo = MockBiometricRepository();
        final fp = await repo.startFingerprintEnrollment(
          homeId: 'h',
          doorDeviceId: 'door-main',
          label: 'Ngón cái',
        );
        expect(fp.fingerprintId, 2);
        expect(fp.status, FingerprintStatus.enrolling);
        await expectLater(
          () => repo.startFingerprintEnrollment(
            homeId: 'h',
            doorDeviceId: 'door-main',
            label: 'Y',
          ),
          throwsA(anything),
        );
        final cancelled = await repo.cancelFingerprintEnrollment('h', fp.id);
        expect(cancelled.status, FingerprintStatus.cancelled);
      },
    );

    test('a new face profile waits for the AI', () async {
      final repo = MockBiometricRepository();
      final progress = <double>[];
      final face = await repo.createFaceProfile(
        homeId: 'h',
        displayName: 'Lan',
        videoPath: 'face.mp4',
        doorDeviceId: 'door-main',
        onUploadProgress: progress.add,
      );
      expect(face.status, FaceProfileStatus.pendingTraining);
      expect(progress.last, 1.0);
      expect((await repo.getFaceProfiles('h')).single.displayName, 'Lan');
    });
  });
}
