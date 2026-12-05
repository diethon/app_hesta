import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons_500.dart';

import '../../../../core/widgets/studio.dart';
import '../../data/recommendation_providers.dart';
import '../../domain/recommendation_models.dart';

/// Thẻ "HESTA đang học thói quen" — cùng tiêu đề và câu mô tả với web (RecommendationsPage.tsx).
class MlModelStatusCard extends ConsumerWidget {
  const MlModelStatusCard({super.key});

  static String _description(MlModelStatus? m, {required bool loading}) {
    if (m != null && m.isReady) {
      final actions = m.metrics['user_actions'];
      final days = m.metrics['train_days'];
      return actions != null && days != null
          ? 'HESTA đã học từ $actions lần bạn bật/tắt thiết bị trong $days ngày qua.'
          : 'HESTA đã hiểu thói quen của gia đình bạn và sẵn sàng gợi ý.';
    }
    if (m != null && m.isColdStart) {
      return 'HESTA vẫn đang làm quen với ngôi nhà. Hãy dùng thêm vài ngày để gợi ý chính xác hơn.';
    }
    if (loading) return 'Đang chuẩn bị…';
    return 'Tính năng gợi ý đang tạm nghỉ. Bạn vẫn dùng mọi thứ khác bình thường.';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statusAsync = ref.watch(mlModelStatusProvider);
    final c = StudioColors.of(context);
    final model = statusAsync.valueOrNull;
    final loading = statusAsync.isLoading && model == null;
    final ready = model?.isReady ?? false;
    final coldStart = model?.isColdStart ?? false;
    final dot = ready
        ? c.on
        : coldStart || loading
        ? c.off
        : c.danger;

    return Semantics(
      container: true,
      label: 'HESTA đang học thói quen',
      child: StudioCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const StudioIconTile(icon: LucideIcons500.sparkles),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          ready || coldStart || loading
                              ? 'HESTA đang học thói quen của bạn'
                              : 'Gợi ý thông minh',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: c.text,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: dot,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _description(model, loading: loading),
                    style: TextStyle(fontSize: 13, height: 1.4, color: c.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
