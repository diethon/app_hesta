import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/widgets/glass/ambient_background.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/glass/glass_app_bar.dart';
import '../../../core/utils/search_text.dart';
import '../../../core/widgets/glass/glass_filter_chip.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/studio.dart';
import '../data/scene_providers.dart';
import '../domain/scene.dart';
import 'scene_detail_screen.dart';
import 'scene_history_screen.dart';
import 'scene_editor_screen.dart';
import 'scene_icons.dart';
import 'scene_timer.dart';

class ScenesScreen extends ConsumerStatefulWidget {
  const ScenesScreen({this.isEmbedded = false, super.key});

  final bool isEmbedded;

  @override
  ConsumerState<ScenesScreen> createState() => _ScenesScreenState();
}

class _ScenesScreenState extends ConsumerState<ScenesScreen> {
  String _selectedFilter = 'all'; // all, enabled, disabled
  String _query = '';
  String? _executingSceneId;

  /// Ô vừa chạy xong hiện dấu "Đã chạy" trong chốc lát.
  String? _doneSceneId;

  Future<void> _executeScene(Scene scene) async {
    await HapticFeedback.mediumImpact();
    if (!mounted) return;
    setState(() => _executingSceneId = scene.id);

    final error = await ref
        .read(scenesListProvider.notifier)
        .executeScene(scene.id);

    if (!mounted) return;
    setState(() {
      _executingSceneId = null;
      _doneSceneId = error == null ? scene.id : null;
    });
    showStudioAlert(
      context,
      error ?? 'Đã chạy "${scene.name}"',
      success: error == null,
    );
    if (error == null) {
      await Future<void>.delayed(const Duration(seconds: 2));
      if (mounted && _doneSceneId == scene.id) {
        setState(() => _doneSceneId = null);
      }
    }
  }

  Future<void> _openDetail(Scene scene) async {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) =>
            AmbientBackground(child: SceneDetailScreen(scene: scene)),
      ),
    );
    if (mounted) unawaited(ref.read(scenesListProvider.notifier).refresh());
  }

  Future<void> _runLater(Scene scene) async {
    final seconds = await showRunLaterSheet(context);
    if (seconds == null || !mounted) return;
    final error = await ref
        .read(scenesListProvider.notifier)
        .runLater(scene.id, seconds);
    if (mounted) {
      showStudioAlert(
        context,
        error ?? 'Đã hẹn giờ "${scene.name}"',
        success: error == null,
      );
    }
  }

  Future<void> _cancelRunLater(Scene scene) async {
    final error = await ref
        .read(scenesListProvider.notifier)
        .cancelRunLater(scene.id);
    if (mounted) {
      showStudioAlert(
        context,
        error ?? 'Đã huỷ hẹn giờ',
        success: error == null,
      );
    }
  }

  Future<void> _openHistory(Scene scene) =>
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(
          builder: (_) =>
              AmbientBackground(child: SceneHistoryScreen(scene: scene)),
        ),
      );

  Future<void> _editScene(Scene scene) async {
    await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            AmbientBackground(child: SceneEditorScreen(scene: scene)),
      ),
    );
    if (mounted) unawaited(ref.read(scenesListProvider.notifier).refresh());
  }

  Future<void> _deleteScene(Scene scene) async {
    final ok = await showStudioConfirm(
      context,
      title: 'Xoá kịch bản?',
      message:
          '"${scene.name}" sẽ bị xoá cùng lịch hẹn giờ của nó. Không thể hoàn tác.',
      confirmLabel: 'Xoá kịch bản',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final deleted = await ref
        .read(scenesListProvider.notifier)
        .deleteScene(scene.id);
    if (!mounted) return;
    showStudioAlert(
      context,
      deleted
          ? 'Đã xoá "${scene.name}"'
          : 'Không xoá được kịch bản. Thử lại sau.',
      success: deleted,
    );
  }

  Future<void> _openEditor() async {
    await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(
        builder: (_) => const AmbientBackground(child: SceneEditorScreen()),
      ),
    );
    if (mounted) unawaited(ref.read(scenesListProvider.notifier).refresh());
  }

  Future<void> _toggle(Scene scene) async {
    final ok = await ref
        .read(scenesListProvider.notifier)
        .toggleScene(scene.id);
    if (!mounted) return;
    showStudioAlert(
      context,
      !ok
          ? 'Không đổi được trạng thái kịch bản. Thử lại sau.'
          : scene.enabled
          ? 'Đã tạm dừng "${scene.name}"'
          : 'Đã dùng lại "${scene.name}"',
      success: ok,
    );
  }

  Widget _buildContent(
    BuildContext context,
    AsyncValue<List<Scene>> scenesAsync,
  ) {
    final c = StudioColors.of(context);
    final allScenes = scenesAsync.valueOrNull ?? [];
    final enabledCount = allScenes.where((s) => s.enabled).length;
    final disabledCount = allScenes.where((s) => !s.enabled).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (allScenes.isNotEmpty || _query.isNotEmpty) ...[
          // Tìm kiếm (giống web): theo tên, mô tả hoặc thiết bị trong kịch bản.
          TextField(
            decoration: InputDecoration(
              isDense: true,
              prefixIcon: const Icon(LucideIcons.search),
              hintText: 'Tìm kịch bản',
              filled: true,
              fillColor: c.card,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: c.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: c.border),
              ),
            ),
            onChanged: (v) => setState(() => _query = foldForSearch(v)),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (allScenes.isNotEmpty) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                GlassFilterChip(
                  activeColor: StudioColors.of(context).accent,
                  label: 'Tất cả (${allScenes.length})',
                  selected: _selectedFilter == 'all',
                  onTap: () => setState(() => _selectedFilter = 'all'),
                ),
                const SizedBox(width: AppSpacing.sm),
                GlassFilterChip(
                  activeColor: StudioColors.of(context).accent,
                  label: 'Đang dùng ($enabledCount)',
                  selected: _selectedFilter == 'enabled',
                  onTap: () => setState(() => _selectedFilter = 'enabled'),
                ),
                const SizedBox(width: AppSpacing.sm),
                GlassFilterChip(
                  activeColor: StudioColors.of(context).accent,
                  label: 'Tạm dừng ($disabledCount)',
                  selected: _selectedFilter == 'disabled',
                  onTap: () => setState(() => _selectedFilter = 'disabled'),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (allScenes.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              'Chạm vào thẻ để xem chi tiết. Công tắc bật/tắt kịch bản, các nút dưới thẻ để hẹn giờ, xem lịch sử, sửa hoặc xoá.',
              style: TextStyle(fontSize: 12.5, color: c.muted),
            ),
          ),

        // Scenes List
        scenesAsync.when(
          data: (scenes) {
            final matched = scenes.where((s) {
              if (_selectedFilter == 'enabled' && !s.enabled) return false;
              if (_selectedFilter == 'disabled' && s.enabled) return false;
              if (_query.isEmpty) return true;
              return [
                s.name,
                s.description ?? '',
                ...s.actions.map((a) => a.targetDeviceName),
              ].any((t) => foldForSearch(t).contains(_query));
            }).toList();
            // Enabled first; split instead of sort to keep the server order within each group.
            final filtered = [
              ...matched.where((s) => s.enabled),
              ...matched.where((s) => !s.enabled),
            ];

            if (filtered.isEmpty) {
              final isFiltered = _selectedFilter != 'all' || _query.isNotEmpty;
              return Padding(
                padding: const EdgeInsets.only(top: 36, bottom: 44),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      EmptyView(
                        message: _query.isNotEmpty
                            ? 'Không tìm thấy kịch bản phù hợp.'
                            : isFiltered
                            ? (_selectedFilter == 'enabled'
                                  ? 'Không có kịch bản nào đang dùng.'
                                  : 'Không có kịch bản nào đang tạm dừng.')
                            : 'Chưa có kịch bản nào.\nTạo một kịch bản để điều khiển nhiều thiết bị chỉ với một chạm.',
                        icon: LucideIcons.layers,
                      ),
                      if (!isFiltered) ...[
                        const SizedBox(height: 16),
                        StudioButton(
                          onPressed: _openEditor,
                          icon: LucideIcons.plus,
                          label: 'Tạo kịch bản',
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }

            return Column(
              children: [
                for (final scene in filtered)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: _SceneCard(
                      scene: scene,
                      isRunning: _executingSceneId == scene.id,
                      isDone: _doneSceneId == scene.id,
                      onTap: () => _openDetail(scene),
                      onRun: () => _executeScene(scene),
                      onToggle: () => _toggle(scene),
                      onTimer: scene.pendingRunAt == null
                          ? () => _runLater(scene)
                          : () => _cancelRunLater(scene),
                      onHistory: () => _openHistory(scene),
                      onEdit: () => _editScene(scene),
                      onDelete: () => _deleteScene(scene),
                    ),
                  ),
              ],
            );
          },
          loading: () => const GlassListSkeleton(itemCount: 3, itemHeight: 240),
          error: (e, _) => Padding(
            padding: const EdgeInsets.only(top: 30),
            child: ErrorView(
              message: 'Không tải được kịch bản. Kiểm tra kết nối rồi thử lại.',
              onRetry: () =>
                  unawaited(ref.read(scenesListProvider.notifier).refresh()),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scenesAsync = ref.watch(scenesListProvider);
    if (widget.isEmbedded) return _buildContent(context, scenesAsync);

    return StudioBackground(
      child: Builder(
        builder: (context) {
          return Scaffold(
            backgroundColor: Colors.transparent,
            floatingActionButton: Padding(
              // A nested Scaffold ignores the shell's floating nav bar; its height is in padding.bottom.
              padding: EdgeInsets.only(
                bottom: AppSpacing.md + MediaQuery.paddingOf(context).bottom,
              ),
              child: StudioButton(
                onPressed: _openEditor,
                icon: LucideIcons.plus,
                label: 'Thêm kịch bản',
              ),
            ),
            body: CustomScrollView(
              slivers: [
                SliverAppBar(
                  pinned: false,
                  elevation: 0,
                  backgroundColor: Colors.transparent,
                  surfaceTintColor: Colors.transparent,
                  automaticallyImplyLeading: false,
                  toolbarHeight: 68,
                  flexibleSpace: GlassAppBar(
                    title: 'Kịch bản',
                    // Là tab gốc của thanh điều hướng thì không có gì để quay lại.
                    onBack: Navigator.of(context).canPop()
                        ? () => Navigator.of(context).maybePop()
                        : null,
                    actions: [
                      GlassIconButton(
                        icon: LucideIcons.refreshCw,
                        tooltip: 'Làm mới',
                        onTap: () => unawaited(
                          ref.read(scenesListProvider.notifier).refresh(),
                        ),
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
                      _buildContent(context, scenesAsync),
                    ]),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Thẻ kịch bản giống web: đầu thẻ (icon, tên, số lệnh, trạng thái, công tắc),
/// mô tả, chuỗi thiết bị, chân thẻ (nút chạy + hẹn giờ/lịch sử/sửa/xoá).
class _SceneCard extends StatelessWidget {
  const _SceneCard({
    required this.scene,
    required this.isRunning,
    required this.isDone,
    required this.onTap,
    required this.onRun,
    required this.onToggle,
    required this.onTimer,
    required this.onHistory,
    required this.onEdit,
    required this.onDelete,
  });

  static const _maxChips = 3;

  final Scene scene;
  final bool isRunning;
  final bool isDone;
  final VoidCallback onTap;
  final VoidCallback onRun;
  final VoidCallback onToggle;
  final VoidCallback onTimer;
  final VoidCallback onHistory;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    final on = scene.enabled;
    final actions = [...scene.actions]
      ..sort((a, b) => a.order.compareTo(b.order));
    final pending = scene.pendingRunAt;
    final description = scene.description?.trim() ?? '';

    return StudioCard(
      onTap: onTap,
      padding: EdgeInsets.zero,
      color: on ? null : c.soft,
      borderColor: isDone ? c.on : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StudioIconTile(
                  icon: SceneIcons.getAtmosphere(scene.icon).icon,
                  active: on,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        scene.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                          color: on ? c.text : c.muted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          StudioTag(
                            label: '${actions.length} lệnh',
                            icon: LucideIcons.zap,
                          ),
                          StudioTag(
                            label: !on
                                ? 'Tạm tắt'
                                : actions.isEmpty
                                ? 'Chưa có thiết bị'
                                : 'Sẵn sàng',
                            icon: LucideIcons.dot,
                            color: !on
                                ? null
                                : actions.isEmpty
                                ? c.warn
                                : c.on,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Semantics(
                  label: on
                      ? 'Tắt kịch bản ${scene.name}'
                      : 'Bật kịch bản ${scene.name}',
                  child: Switch(value: on, onChanged: (_) => onToggle()),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(
              description.isEmpty
                  ? 'Chạy một lần để điều khiển ${actions.length} thiết bị cùng lúc.'
                  : description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, height: 1.45, color: c.muted),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CHUỖI THIẾT BỊ (${actions.length})',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 0.6,
                    fontWeight: FontWeight.w700,
                    color: c.faint,
                  ),
                ),
                const SizedBox(height: 8),
                if (actions.isEmpty)
                  Text(
                    'Chưa gán thiết bị nào cho kịch bản này.',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontStyle: FontStyle.italic,
                      color: c.faint,
                    ),
                  )
                else
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final a in actions.take(_maxChips))
                        _DeviceChip(
                          icon: studioDeviceIcon(
                            a.targetDeviceType,
                            a.targetDeviceName,
                          ),
                          name: a.targetDeviceName,
                          action: describeAction(a.action, value: a.value),
                        ),
                      if (actions.length > _maxChips)
                        StudioTag(
                          label: '+${actions.length - _maxChips} lệnh nữa',
                          color: c.accent,
                        ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: c.border),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            child: Row(
              children: [
                Expanded(child: _runControl(c, pending)),
                const SizedBox(width: 4),
                StudioIconButton(
                  icon: pending == null
                      ? LucideIcons.timer
                      : LucideIcons.timerOff,
                  tooltip: pending == null
                      ? 'Hẹn chạy sau ${scene.name}'
                      : 'Huỷ hẹn giờ ${scene.name}',
                  onPressed: on && actions.isNotEmpty ? onTimer : null,
                ),
                StudioIconButton(
                  icon: LucideIcons.history,
                  tooltip: 'Lịch sử ${scene.name}',
                  onPressed: onHistory,
                ),
                StudioIconButton(
                  icon: LucideIcons.pencil,
                  tooltip: 'Sửa ${scene.name}',
                  onPressed: onEdit,
                ),
                StudioIconButton(
                  icon: LucideIcons.trash2,
                  tooltip: 'Xoá ${scene.name}',
                  onPressed: onDelete,
                  color: c.danger,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Nút chạy, hoặc đồng hồ đếm ngược khi đã hẹn giờ.
  Widget _runControl(StudioColors c, DateTime? pending) {
    if (pending != null && !isRunning) {
      return Row(
        children: [
          Icon(LucideIcons.timer, size: 16, color: c.accent),
          const SizedBox(width: 6),
          Flexible(
            child: SceneCountdown(
              runAt: pending,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: c.accent,
              ),
            ),
          ),
        ],
      );
    }
    return StudioButton(
      onPressed: scene.enabled && scene.actions.isNotEmpty && !isRunning
          ? onRun
          : null,
      loading: isRunning,
      icon: isDone ? LucideIcons.check : LucideIcons.play,
      label: isRunning
          ? 'Đang chạy…'
          : isDone
          ? 'Đã chạy'
          : 'Kích hoạt ngay',
      semanticsLabel: 'Kích hoạt ${scene.name}',
      small: true,
      expand: true,
    );
  }
}

class _DeviceChip extends StatelessWidget {
  const _DeviceChip({
    required this.icon,
    required this.name,
    required this.action,
  });

  final IconData icon;
  final String name;
  final String action;

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    return Tooltip(
      message: '$name: $action',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: c.soft,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: c.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: c.accent),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 110),
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: c.text,
                ),
              ),
            ),
            const SizedBox(width: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 110),
              child: Text(
                action,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: c.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
