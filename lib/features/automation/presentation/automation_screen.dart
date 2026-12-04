import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/widgets/glass/ambient_background.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/glass/glass_app_bar.dart';
import '../../../core/widgets/studio.dart';
import '../../../core/widgets/glass/glass_segmented_control.dart';
import '../../recommendation/data/recommendation_providers.dart';
import '../../recommendation/presentation/recommendations_screen.dart';
import '../../scene/data/scene_providers.dart';
import '../../scene/presentation/scene_editor_screen.dart';
import '../../scene/presentation/scenes_screen.dart';
import '../data/automation_providers.dart';
import 'automation_rule_editor_screen.dart';
import 'automation_rules_screen.dart';

/// Trung tâm Tự động hoá: 3 tab Quy tắc / Kịch bản / Gợi ý.
class AutomationScreen extends ConsumerStatefulWidget {
  const AutomationScreen({this.initialTab = 0, super.key});

  final int initialTab;

  @override
  ConsumerState<AutomationScreen> createState() => _AutomationScreenState();
}

class _AutomationScreenState extends ConsumerState<AutomationScreen> {
  late int _selectedTab;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab.clamp(0, 2);
  }

  Future<void> _handleRefresh() async {
    await HapticFeedback.lightImpact();
    if (_selectedTab == 0) {
      await ref.read(automationRulesListProvider.notifier).refresh();
    } else if (_selectedTab == 1) {
      await ref.read(scenesListProvider.notifier).refresh();
    } else {
      await ref.read(recommendationsListProvider.notifier).refresh();
      await ref.read(mlModelStatusProvider.notifier).refresh();
    }
  }

  Future<void> _openEditor(
    Widget editor,
    Future<void> Function() refresh,
  ) async {
    await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(builder: (_) => AmbientBackground(child: editor)),
    );
    if (mounted) unawaited(refresh());
  }

  /// Tab Gợi ý không có nút nổi: gợi ý tự xuất hiện khi hệ thống thấy thói quen.
  Widget? _buildFAB(Color accent) {
    final (String label, VoidCallback onTap)? fab = switch (_selectedTab) {
      0 => (
        'Tạo quy tắc',
        () => _openEditor(
          const AutomationRuleEditorScreen(),
          ref.read(automationRulesListProvider.notifier).refresh,
        ),
      ),
      1 => (
        'Thêm kịch bản',
        () => _openEditor(
          const SceneEditorScreen(),
          ref.read(scenesListProvider.notifier).refresh,
        ),
      ),
      _ => null,
    };
    if (fab == null) return null;
    return Padding(
      // A nested Scaffold ignores the shell's floating nav bar; its height is in padding.bottom.
      padding: EdgeInsets.only(
        bottom: AppSpacing.md + MediaQuery.paddingOf(context).bottom,
      ),
      child: StudioButton(
        onPressed: fab.$2,
        icon: LucideIcons.plus,
        label: fab.$1,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = StudioColors.of(context).accent;

    final rulesCount =
        ref.watch(automationRulesListProvider).valueOrNull?.length ?? 0;
    final scenesCount = ref.watch(scenesListProvider).valueOrNull?.length ?? 0;
    final pendingRecsCount =
        ref
            .watch(recommendationsListProvider)
            .valueOrNull
            ?.where((r) => r.isPending)
            .length ??
        0;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: _buildFAB(accent),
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
                title: 'Tự động hoá',
                onBack: () => Navigator.of(context).maybePop(),
                actions: [
                  GlassIconButton(
                    icon: LucideIcons.refreshCw,
                    tooltip: 'Làm mới',
                    onTap: _handleRefresh,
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
                  // Glass Segmented Tab Switcher
                  GlassSegmentedControl(
                    selectedIndex: _selectedTab,
                    onChanged: (index) {
                      setState(() => _selectedTab = index);
                    },
                    segments: [
                      GlassSegment(
                        label: 'Quy tắc ($rulesCount)',
                        icon: LucideIcons.split,
                      ),
                      GlassSegment(
                        label: 'Kịch bản ($scenesCount)',
                        icon: LucideIcons.layers,
                      ),
                      GlassSegment(
                        label: pendingRecsCount > 0
                            ? 'Gợi ý ($pendingRecsCount)'
                            : 'Gợi ý',
                        icon: LucideIcons.sparkles,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // Tab Views
                  IndexedStack(
                    index: _selectedTab,
                    children: const [
                      AutomationRulesScreen(isEmbedded: true),
                      ScenesScreen(isEmbedded: true),
                      RecommendationsScreen(isEmbedded: true),
                    ],
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
