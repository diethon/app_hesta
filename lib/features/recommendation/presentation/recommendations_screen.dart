import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/glass/glass_app_bar.dart';
import '../../../core/widgets/glass/glass_filter_chip.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/studio.dart';
import '../data/recommendation_providers.dart';
import '../domain/recommendation_models.dart';
import 'widgets/ml_model_status_card.dart';
import 'widgets/recommendation_item_card.dart';

class RecommendationsScreen extends ConsumerStatefulWidget {
  const RecommendationsScreen({this.isEmbedded = false, super.key});

  final bool isEmbedded;

  @override
  ConsumerState<RecommendationsScreen> createState() =>
      _RecommendationsScreenState();
}

class _RecommendationsScreenState extends ConsumerState<RecommendationsScreen> {
  String _selectedTab = 'pending'; // pending, history
  Widget _buildContent(
    BuildContext context,
    AsyncValue<List<Recommendation>> recsAsync,
  ) {
    final allItems = recsAsync.valueOrNull ?? [];
    final pendingCount = allItems.where((r) => r.isPending).length;
    final historyCount = allItems.length - pendingCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ML Neural Model Status Card
        const MlModelStatusCard(),
        const SizedBox(height: AppSpacing.md),

        const SizedBox(height: 20),

        // Sub-filter tabs
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              GlassFilterChip(
                label: 'Gợi ý mới ($pendingCount)',
                selected: _selectedTab == 'pending',
                onTap: () => setState(() => _selectedTab = 'pending'),
              ),
              const SizedBox(width: AppSpacing.sm),
              GlassFilterChip(
                label: 'Đã xử lý ($historyCount)',
                selected: _selectedTab == 'history',
                onTap: () => setState(() => _selectedTab = 'history'),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Recommendations List
        recsAsync.when(
          data: (items) {
            final filtered = items
                .where(
                  (r) => _selectedTab == 'pending' ? r.isPending : !r.isPending,
                )
                .toList();

            if (filtered.isEmpty) {
              final emptyMsg = _selectedTab == 'history'
                  ? 'Bạn chưa xử lý gợi ý nào.'
                  : 'Chưa có gợi ý mới.\nHesta sẽ báo khi thấy một thói quen lặp lại.';

              return Padding(
                padding: const EdgeInsets.only(top: 36, bottom: 44),
                child: EmptyView(message: emptyMsg, icon: LucideIcons.sparkles),
              );
            }

            return Column(
              children: filtered
                  .map(
                    (rec) => Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: RecommendationItemCard(
                        recommendation: rec,
                        onApprove: () async {
                          final success = await ref
                              .read(recommendationsListProvider.notifier)
                              .approve(rec.id);
                          if (!context.mounted) return;
                          showStudioAlert(
                            context,
                            success
                                ? 'Đã tạo quy tắc cho ${rec.deviceName ?? "thiết bị"}. Xem ở tab Quy tắc.'
                                : 'Không tạo được quy tắc. Thử lại sau.',
                            success: success,
                          );
                        },
                        onReject: () async {
                          final ok = await ref
                              .read(recommendationsListProvider.notifier)
                              .reject(rec.id);
                          if (!context.mounted) return;
                          showStudioAlert(
                            context,
                            ok
                                ? 'Đã bỏ qua gợi ý này'
                                : 'Không cập nhật được gợi ý. Thử lại sau.',
                            success: ok,
                          );
                        },
                        onDismiss: () async {
                          final ok = await ref
                              .read(recommendationsListProvider.notifier)
                              .dismiss(rec.id);
                          if (!context.mounted) return;
                          showStudioAlert(
                            context,
                            ok
                                ? 'Đã để sau, gợi ý chuyển sang Đã xử lý'
                                : 'Không cập nhật được gợi ý. Thử lại sau.',
                            success: ok,
                          );
                        },
                      ),
                    ),
                  )
                  .toList(),
            );
          },
          loading: () => const GlassListSkeleton(itemCount: 3, itemHeight: 180),
          error: (e, _) => Padding(
            padding: const EdgeInsets.only(top: 20),
            child: ErrorView(
              message: 'Không tải được gợi ý. Kiểm tra kết nối rồi thử lại.',
              onRetry: () =>
                  ref.read(recommendationsListProvider.notifier).refresh(),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final recsAsync = ref.watch(recommendationsListProvider);

    if (widget.isEmbedded) {
      return _buildContent(context, recsAsync);
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StudioBackground(
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              pinned: false,
              elevation: 0,
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              automaticallyImplyLeading: false,
              toolbarHeight: 68,
              flexibleSpace: GlassAppBar(
                title: 'Gợi ý thông minh',
                onBack: () => Navigator.of(context).maybePop(),
                actions: [
                  GlassIconButton(
                    icon: LucideIcons.refreshCw,
                    tooltip: 'Làm mới',
                    onTap: () {
                      ref.read(recommendationsListProvider.notifier).refresh();
                      ref.read(mlModelStatusProvider.notifier).refresh();
                    },
                  ),
                ],
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screen,
                AppSpacing.sm,
                AppSpacing.screen,
                AppSpacing.navClearance * 1.5,
              ),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  _buildContent(context, recsAsync),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
