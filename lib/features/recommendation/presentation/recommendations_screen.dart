import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons_500.dart';

import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/glass/glass_app_bar.dart';
import '../../../core/widgets/glass/glass_filter_chip.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/utils/time_format.dart';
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
                activeColor: StudioColors.of(context).accent,
                label: 'Gợi ý mới ($pendingCount)',
                selected: _selectedTab == 'pending',
                onTap: () => setState(() => _selectedTab = 'pending'),
              ),
              const SizedBox(width: AppSpacing.sm),
              GlassFilterChip(
                activeColor: StudioColors.of(context).accent,
                label: 'Đã xem ($historyCount)',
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
                  ? 'Chưa có phản hồi nào\nNhững gợi ý bạn đã tạo quy tắc, bỏ qua hoặc để sau sẽ hiện ở đây.'
                  : 'Chưa có gợi ý nào\nKhi bạn làm một việc vào cùng một giờ nhiều ngày liền, HESTA sẽ gợi ý tự động hóa nó tại đây.';

              return Padding(
                padding: const EdgeInsets.only(top: 36, bottom: 44),
                child: EmptyView(
                  message: emptyMsg,
                  icon: LucideIcons500.sparkles,
                ),
              );
            }

            return Column(
              children: filtered
                  .map(
                    (rec) => Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: RecommendationItemCard(
                        recommendation: rec,
                        onApprove: () => _resolve(rec, _Resolve.approve),
                        onReject: () => _resolve(rec, _Resolve.reject),
                        onDismiss: () => _resolve(rec, _Resolve.dismiss),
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
              message: 'Không thể tải dữ liệu đề xuất.',
              onRetry: () =>
                  ref.read(recommendationsListProvider.notifier).refresh(),
            ),
          ),
        ),
      ],
    );
  }

  /// Như web RecommendationsPage.resolve: hỏi lại khi tạo quy tắc, báo kết quả bằng hộp thoại.
  Future<void> _resolve(Recommendation rec, _Resolve action) async {
    if (action == _Resolve.approve) {
      final time = rec.triggerCondition.time;
      final confirmed = await showStudioConfirm(
        context,
        title: 'Tạo quy tắc tự động?',
        message:
            '${describeAction(rec.proposedAction.action, params: rec.proposedAction.parameters)} '
            '${rec.deviceName ?? 'thiết bị'} vào '
            '${time == null || time.isEmpty ? 'giờ này' : displayTime(time)}.',
        confirmLabel: 'Tạo quy tắc',
        icon: LucideIcons500.sparkles,
      );
      if (!confirmed) return;
    }
    final notifier = ref.read(recommendationsListProvider.notifier);
    final ok = await switch (action) {
      _Resolve.approve => notifier.approve(rec.id),
      _Resolve.reject => notifier.reject(rec.id),
      _Resolve.dismiss => notifier.dismiss(rec.id),
    };
    if (!mounted) return;
    showStudioAlert(
      context,
      ok
          ? switch (action) {
              _Resolve.approve => 'Đã tạo quy tắc tự động từ gợi ý này.',
              _Resolve.reject =>
                'Đã bỏ qua gợi ý này. HESTA sẽ ghi nhớ để gợi ý đúng ý bạn hơn.',
              _Resolve.dismiss => 'Đã để gợi ý này lại sau.',
            }
          : 'Không thể xử lý đề xuất.',
      success: ok,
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
                title: 'Gợi ý cho bạn',
                onBack: () =>
                    context.canPop() ? context.pop() : context.go('/home'),
                actions: [
                  GlassIconButton(
                    icon: LucideIcons500.refreshCw,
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

enum _Resolve { approve, reject, dismiss }
