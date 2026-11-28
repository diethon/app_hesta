import 'package:flutter_test/flutter_test.dart';
import 'package:syna/features/devices/data/device_providers.dart';
import 'package:syna/features/devices/data/mock_device_repository.dart';
import 'package:syna/features/devices/domain/device.dart';

class _FailingFavoriteRepository extends MockDeviceRepository {
  @override
  Future<Device> setFavorite(String id, bool favorite) async {
    throw Exception('offline');
  }
}

void main() {
  test('toggleFavorite flips the flag through the repository', () async {
    final controller = DevicesController(MockDeviceRepository());
    await controller.load();
    final device = controller.state.value!.first;

    final result = await controller.toggleFavorite(device.id);

    expect(result, !device.isFavorite);
    final after = controller.state.value!.firstWhere((d) => d.id == device.id);
    expect(after.isFavorite, !device.isFavorite);
  });

  test('toggleFavorite reverts and reports when the request fails', () async {
    final errors = <String>[];
    final controller = DevicesController(
      _FailingFavoriteRepository(),
      onCommandError: errors.add,
    );
    await controller.load();
    final device = controller.state.value!.first;

    final result = await controller.toggleFavorite(device.id);

    expect(result, isNull);
    final after = controller.state.value!.firstWhere((d) => d.id == device.id);
    expect(after.isFavorite, device.isFavorite);
    expect(errors, hasLength(1));
  });
}
