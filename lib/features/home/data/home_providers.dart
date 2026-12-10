import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/network_client.dart';
import '../../authentication/data/auth_providers.dart';
import '../../authentication/presentation/auth_controller.dart';
import 'models/home_dto.dart';

final selectedHomeIdProvider = StateProvider<String?>((ref) => null);

final myHomesProvider = FutureProvider.autoDispose<List<HomeDto>>((ref) async {
  if (kUseMockData) {
    return const [
      HomeDto(id: 'mock-home-1', name: 'Nhà của tôi', role: 'OWNER'),
    ];
  }
  final session = ref.watch(authControllerProvider).session;
  if (session == null) {
    return const [];
  }

  final client = ref.watch(cloudApiClientProvider);
  final response = await client.get<dynamic>('/api/v1/homes/my-homes');
  final body = response.data;
  final result = body is Map
      ? (body['result'] ?? body['data'])
      : (body is List ? body : null);

  if (result is List && result.isNotEmpty) {
    return result
        .whereType<Map>()
        .map((m) => HomeDto.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  // Nếu người dùng mới chưa có nhà, tự động tạo nhà mặc định trên backend_hesta
  try {
    final createRes = await client.post<Map<String, dynamic>>(
      '/api/v1/homes',
      data: {'name': 'Nhà của ${session.name}'},
    );
    final createResult = createRes.data?['result'];
    if (createResult is Map<String, dynamic>) {
      return [HomeDto.fromJson(createResult)];
    }
  } catch (_) {}

  return const [];
});

final currentHomeProvider = Provider.autoDispose<HomeDto?>((ref) {
  final homes = ref.watch(myHomesProvider).valueOrNull;
  if (homes == null || homes.isEmpty) return null;
  final selectedId = ref.watch(selectedHomeIdProvider);
  if (selectedId != null) {
    for (final home in homes) {
      if (home.id == selectedId) return home;
    }
  }
  return homes.first;
});

final currentHomeIdProvider = Provider.autoDispose<String?>((ref) {
  return ref.watch(currentHomeProvider)?.id;
});

final homeActionsProvider = Provider<HomeActions>((ref) => HomeActions(ref));

class HomeActions {
  const HomeActions(this._ref);
  final Ref _ref;

  Future<HomeDto> createHome(String name) async {
    final client = _ref.read(cloudApiClientProvider);
    final res = await client.post<Map<String, dynamic>>(
      '/api/v1/homes',
      data: {'name': name.trim()},
    );
    final result = res.data?['result'];
    if (result is! Map) {
      throw const FormatException('Không thể tạo ngôi nhà');
    }
    final created = HomeDto.fromJson(Map<String, dynamic>.from(result));
    _ref.invalidate(myHomesProvider);
    _ref.read(selectedHomeIdProvider.notifier).state = created.id;
    return created;
  }

  Future<void> renameHome(String homeId, String name) async {
    final client = _ref.read(cloudApiClientProvider);
    await client.put<Map<String, dynamic>>(
      '/api/v1/homes/${Uri.encodeComponent(homeId)}',
      data: {'name': name.trim()},
    );
    _ref.invalidate(myHomesProvider);
  }
}
