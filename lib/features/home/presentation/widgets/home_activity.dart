import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../app/localization/l10n_extensions.dart';
import '../../../../app/theme/dashboard_theme.dart';
import '../../../../core/network/network_client.dart';
import '../../../authentication/data/auth_providers.dart';

final _recentActivityProvider = FutureProvider.autoDispose
    .family<List<_Activity>, String>((ref, homeId) async {
      if (kUseMockData || homeId.isEmpty) return const [];
      final response = await ref
          .watch(cloudApiClientProvider)
          .get<dynamic>(
            '/api/v1/homes/${Uri.encodeComponent(homeId)}/devices/recent-activity',
            queryParameters: {'limit': 5},
          );
      final body = response.data;
      final result = body is Map ? body['result'] ?? body['data'] : body;
      if (result is! List) throw const FormatException('Invalid activity');
      return result.whereType<Map>().map(_Activity.fromJson).toList();
    });

class HomeRecentActivity extends ConsumerWidget {
  const HomeRecentActivity({required this.homeId, super.key});

  final String? homeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final id = homeId ?? '';
    final provider = _recentActivityProvider(id);
    final entries = ref.watch(provider);
    return DashboardSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.recentActivity, style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          entries.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, stackTrace) => Row(
              children: [
                const Expanded(
                  child: Text('Không tải được hoạt động gần đây.'),
                ),
                TextButton(
                  onPressed: () => ref.invalidate(provider),
                  child: const Text('Thử lại'),
                ),
              ],
            ),
            data: (items) => items.isEmpty
                ? const Text('Chưa có hoạt động gần đây')
                : Column(
                    children: [
                      for (final (index, activity) in items.indexed) ...[
                        if (index != 0) const Divider(height: 16),
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 17,
                              backgroundColor: DashboardPalette.accentSoft,
                              child: Icon(
                                activity.icon,
                                color: DashboardPalette.accent,
                                size: 17,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                activity.description,
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                            if (activity.at case final at?) ...[
                              const SizedBox(width: 8),
                              Text(
                                DateFormat.Md(
                                  l10n.localeName,
                                ).add_Hm().format(at.toLocal()),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: DashboardPalette.muted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _Activity {
  const _Activity(this.description, this.at, this.icon);

  final String description;
  final DateTime? at;
  final IconData icon;

  factory _Activity.fromJson(Map<dynamic, dynamic> json) {
    final name = json['deviceName']?.toString().trim();
    final type = json['deviceType']?.toString().toUpperCase() ?? '';
    final state = json['newState'];
    final values = state is Map ? state : const {};
    final action =
        (values['state'] ??
                values['gateAction'] ??
                values['gate'] ??
                values['power'])
            ?.toString()
            .toUpperCase();
    final description = switch (action) {
      'OPEN' || 'OPENING' => 'đã mở',
      'CLOSE' || 'CLOSED' || 'CLOSING' => 'đã đóng',
      'STOP' || 'STOPPED' => 'đã dừng',
      'ON' || 'TRUE' => 'đã bật',
      'OFF' || 'FALSE' => 'đã tắt',
      _ when values['brightness'] is num =>
        'chỉnh độ sáng ${values['brightness']}%',
      _ when values['temperature'] is num =>
        'cập nhật nhiệt độ ${values['temperature']} °C',
      _ => 'cập nhật trạng thái',
    };
    return _Activity(
      '${name == null || name.isEmpty ? 'Thiết bị' : name} $description',
      DateTime.tryParse(json['changedAt']?.toString() ?? ''),
      switch (type) {
        _ when type.contains('LIGHT') || type.contains('LED') =>
          Icons.lightbulb_outline,
        _ when type.contains('CAMERA') => Icons.videocam_outlined,
        _ when type.contains('DOOR') || type.contains('LOCK') =>
          Icons.door_front_door_outlined,
        _ => Icons.history_rounded,
      },
    );
  }
}
