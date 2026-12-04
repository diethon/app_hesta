import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/network_client.dart';
import '../../authentication/data/auth_providers.dart' show kUseMockData;
import '../../home/data/home_providers.dart';
import '../domain/biometric_models.dart';
import '../domain/biometric_repository.dart';
import 'api_biometric_repository.dart';
import 'mock_biometric_repository.dart';
import '../../../core/refresh/app_data_refresh.dart';

final biometricRepositoryProvider = Provider<BiometricRepository>((ref) {
  if (kUseMockData) {
    return MockBiometricRepository();
  }
  return ApiBiometricRepository(ref.watch(cloudApiClientProvider));
});

@immutable
class BiometricState {
  const BiometricState({
    this.overview,
    this.isLoading = false,
    this.isSaving = false,
    this.errorMessage,
  });

  final BiometricOverview? overview;
  final bool isLoading;
  final bool isSaving;
  final String? errorMessage;

  bool get canEdit => overview?.canEdit ?? false;

  BiometricState copyWith({
    BiometricOverview? overview,
    bool? isLoading,
    bool? isSaving,
    String? errorMessage,
    bool clearError = false,
  }) => BiometricState(
    overview: overview ?? this.overview,
    isLoading: isLoading ?? this.isLoading,
    isSaving: isSaving ?? this.isSaving,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
  );
}

/// Màn "Vân tay & khuôn mặt": tải tổng quan, tự làm mới khi AI đang học khuôn mặt.
class BiometricController extends StateNotifier<BiometricState>
    implements PullRefreshable {
  @override
  Future<void> pullRefresh() => load(silent: true);

  BiometricController(this._repository, this.homeId)
    : super(const BiometricState()) {
    load();
  }

  final BiometricRepository _repository;
  final String? homeId;
  Timer? _poll;

  static const _pollInterval = Duration(seconds: 3);

  Future<void> load({bool silent = false}) async {
    final id = homeId;
    if (id == null) {
      state = state.copyWith(errorMessage: 'Chưa có nhà nào được chọn.');
      return;
    }
    if (!silent) state = state.copyWith(isLoading: true, clearError: true);
    try {
      final overview = await _repository.getOverview(id);
      if (!mounted) return;
      state = state.copyWith(overview: overview, isLoading: false);
      _schedulePoll(overview);
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: silent ? null : e.toString(),
      );
    }
  }

  /// Đang có khuôn mặt chờ AI học / vân tay đang đăng ký -> làm mới định kỳ.
  void _schedulePoll(BiometricOverview overview) {
    _poll?.cancel();
    final busy =
        overview.faceProfiles.any((f) => f.status.isLearning) ||
        overview.fingerprints.any(
          (f) => f.status == FingerprintStatus.enrolling,
        );
    if (busy) {
      _poll = Timer(_pollInterval, () => load(silent: true));
    }
  }

  void clearError() => state = state.copyWith(clearError: true);

  Future<bool> _run(Future<void> Function(String homeId) action) async {
    final id = homeId;
    if (id == null || !state.canEdit) return false;
    state = state.copyWith(isSaving: true, clearError: true);
    try {
      await action(id);
      final overview = await _repository.getOverview(id);
      if (!mounted) return true;
      state = state.copyWith(overview: overview, isSaving: false);
      _schedulePoll(overview);
      return true;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(isSaving: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<bool> renameFingerprint(
    Fingerprint fp,
    String label,
    String? userId,
  ) => _run(
    (id) => _repository.updateFingerprint(
      homeId: id,
      fingerprintId: fp.id,
      label: label,
      userId: userId,
    ),
  );

  Future<bool> deleteFingerprint(Fingerprint fp) =>
      _run((id) => _repository.deleteFingerprint(id, fp.id));

  Future<bool> syncFingerprints(String doorDeviceId) =>
      _run((id) => _repository.syncFingerprints(id, doorDeviceId));

  Future<bool> updateFace(
    FaceProfile face, {
    required String displayName,
    required bool unlockEnabled,
    String? userId,
    String? doorDeviceId,
  }) => _run(
    (id) => _repository.updateFaceProfile(
      homeId: id,
      profileId: face.id,
      displayName: displayName,
      unlockEnabled: unlockEnabled,
      userId: userId,
      doorDeviceId: doorDeviceId,
    ),
  );

  Future<bool> deleteFace(FaceProfile face) =>
      _run((id) => _repository.deleteFaceProfile(id, face.id));

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }
}

final biometricControllerProvider =
    StateNotifierProvider.autoDispose<BiometricController, BiometricState>((
      ref,
    ) {
      return BiometricController(
        ref.watch(biometricRepositoryProvider),
        ref.watch(currentHomeIdProvider),
      );
    });

final biometricAccessLogsProvider = FutureProvider.autoDispose
    .family<List<BiometricAccessLog>, String>((ref, homeId) {
      return ref.watch(biometricRepositoryProvider).getAccessLogs(homeId);
    });
