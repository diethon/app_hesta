import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons_500.dart';

import '../../../app/theme/app_spacing.dart';
import '../../../core/utils/search_text.dart';
import '../../../core/widgets/glass/glass_app_bar.dart';
import '../../../core/widgets/glass/glass_filter_chip.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/studio.dart';
import '../data/scene_providers.dart';
import '../domain/scene.dart';
import 'scene_editor_screen.dart';
import 'scene_format.dart';
import 'scene_history_screen.dart';
import 'scene_icons.dart';
import 'scene_templates.dart';
import 'scene_timer.dart';

/// Danh sách kịch bản — cùng nội dung và câu chữ với ScenePage.tsx trên web.
class ScenesScreen extends ConsumerStatefulWidget {
  const ScenesScreen({this.isEmbedded = false, super.key});

  final bool isEmbedded;

  @override
  ConsumerState<ScenesScreen> createState() => _ScenesScreenState();
}

enum _Filter { all, enabled, disabled }

class _ScenesScreenState extends ConsumerState<ScenesScreen> {
  _Filter _filter = _Filter.all;
  String _query = '';
  final _search = TextEditingController();
  String? _runningId;
  String? _successId;

  /// Scenes whose last run (in this session) failed, as the web tracks them.
  final _failedIds = <String>{};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  ScenesListNotifier get _notifier => ref.read(scenesListProvider.notifier);

  Future<void> _run(Scene scene) async {
    await HapticFeedback.mediumImpact();
    if (!mounted) return;
    setState(() => _runningId = scene.id);
    final error = await _notifier.executeScene(scene.id);
    if (!mounted) return;
    setState(() {
      _runningId = null;
      if (error == null) {
        _successId = scene.id;
        _failedIds.remove(scene.id);
      } else {
        _failedIds.add(scene.id);
      }
    });
    showStudioAlert(
      context,
      error ?? 'Đã chạy "${scene.name}"',
      success: error == null,
    );
    if (error == null) {
      await Future<void>.delayed(const Duration(milliseconds: 1400));
      if (mounted && _successId == scene.id) setState(() => _successId = null);
    }
  }

  Future<void> _runLater(Scene scene) async {
    final seconds = await showRunLaterSheet(context, sceneName: scene.name);
    if (seconds == null || !mounted) return;
    final error = await _notifier.runLater(scene.id, seconds);
    if (!mounted) return;
    final runAt = ref
        .read(scenesListProvider)
        .valueOrNull
        ?.where((s) => s.id == scene.id)
        .firstOrNull
        ?.pendingRunAt
        ?.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    showStudioAlert(
      context,
      error ??
          (runAt == null
              ? 'Đã hẹn giờ "${scene.name}"'
              : '"${scene.name}" sẽ chạy lúc ${two(runAt.hour)}:${two(runAt.minute)}:${two(runAt.second)}'),
      success: error == null,
    );
  }

  Future<void> _cancelRunLater(Scene scene) async {
    final error = await _notifier.cancelRunLater(scene.id);
    if (!mounted) return;
    showStudioAlert(
      context,
      error ?? 'Đã hủy hẹn giờ "${scene.name}"',
      success: error == null,
    );
  }

  Future<void> _openHistory(Scene scene) => Navigator.of(
    context,
    rootNavigator: true,
  ).push(MaterialPageRoute(builder: (_) => SceneHistoryScreen(scene: scene)));

  Future<void> _openEditor({Scene? scene, SceneTemplate? quickStart}) async {
    await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(
        builder: (_) => SceneEditorScreen(scene: scene, quickStart: quickStart),
      ),
    );
    if (mounted) unawaited(_notifier.refresh());
  }

  Future<void> _duplicate(Scene scene) async {
    final created = await _notifier.duplicateScene(scene);
    if (!mounted) return;
    showStudioAlert(
      context,
      created != null
          ? 'Đã nhân bản kịch bản "${created.name}"'
          : 'Không thể nhân bản kịch bản',
      success: created != null,
    );
  }

  Future<void> _delete(Scene scene) async {
    final ok = await showStudioConfirm(
      context,
      title: 'Xóa “${scene.name}”?',
      message:
          'Kịch bản sẽ bị xóa khỏi ngôi nhà này. Thao tác này không thể hoàn tác.',
      confirmLabel: 'Xóa kịch bản',
      cancelLabel: 'Hủy',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final deleted = await _notifier.deleteScene(scene.id);
    if (!mounted) return;
    showStudioAlert(
      context,
      deleted ? 'Đã xóa kịch bản "${scene.name}"' : 'Không thể xóa kịch bản',
      success: deleted,
    );
  }

  Future<void> _toggle(Scene scene) async {
    final ok = await _notifier.toggleScene(scene.id);
    if (!mounted) return;
    showStudioAlert(
      context,
      !ok
          ? 'Không thể cập nhật trạng thái kịch bản'
          : scene.enabled
          ? 'Đã tạm dừng "${scene.name}"'
          : 'Đã dùng lại "${scene.name}"',
      success: ok,
    );
  }

  void _resetFilters() => setState(() {
    _search.clear();
    _query = '';
    _filter = _Filter.all;
  });

  Widget _buildContent(BuildContext context, AsyncValue<List<Scene>> async) {
    final c = StudioColors.of(context);
    final scenes = async.valueOrNull ?? const <Scene>[];
    final activeCount = scenes.where((s) => s.enabled).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          async.isLoading && scenes.isEmpty
              ? 'Đang tải kịch bản...'
              : '${scenes.length} kịch bản · $activeCount đang dùng',
          style: TextStyle(fontSize: 12.5, color: c.muted),
        ),
        const SizedBox(height: 4),
        Text(
          'Gom nhiều thao tác thành một lần chạm: chạy ngay, theo lịch hoặc từ quy tắc tự động.',
          style: TextStyle(fontSize: 13, height: 1.4, color: c.muted),
        ),
        const SizedBox(height: AppSpacing.md),
        Semantics(
          label: 'Lọc kịch bản',
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (f, label) in const [
                  (_Filter.all, 'Tất cả'),
                  (_Filter.enabled, 'Đang dùng'),
                  (_Filter.disabled, 'Tạm dừng'),
                ]) ...[
                  GlassFilterChip(
                    activeColor: c.accent,
                    label: label,
                    selected: _filter == f,
                    onTap: () => setState(() => _filter = f),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextField(
          controller: _search,
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(LucideIcons500.search),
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
        const SizedBox(height: AppSpacing.md),
        async.when(
          data: (scenes) {
            final visible =
                scenes.where((s) {
                  if (_query.isNotEmpty &&
                      !foldForSearch(s.name).contains(_query) &&
                      !foldForSearch(s.description ?? '').contains(_query)) {
                    return false;
                  }
                  return switch (_filter) {
                    _Filter.enabled => s.enabled,
                    _Filter.disabled => !s.enabled,
                    _Filter.all => true,
                  };
                }).toList()..sort(
                  // Enabled first; List.sort is not stable, so break ties by the server order.
                  (a, b) => a.enabled == b.enabled
                      ? scenes.indexOf(a).compareTo(scenes.indexOf(b))
                      : (a.enabled ? -1 : 1),
                );

            if (scenes.isEmpty) return _emptyState(c);
            if (visible.isEmpty) {
              return _noMatch(c, search: _query.isNotEmpty);
            }
            return Column(
              children: [
                for (final scene in visible)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: _ScenarioCard(
                      scene: scene,
                      running: _runningId == scene.id,
                      runSuccess: _successId == scene.id,
                      hasFailed: _failedIds.contains(scene.id),
                      onOpen: () => _openEditor(scene: scene),
                      onToggle: () => _toggle(scene),
                      onRun: () => _run(scene),
                      onRunLater: () => _runLater(scene),
                      onCancelRunLater: () => _cancelRunLater(scene),
                      onHistory: () => _openHistory(scene),
                      onDuplicate: () => _duplicate(scene),
                      onDelete: () => _delete(scene),
                    ),
                  ),
              ],
            );
          },
          loading: () => const GlassListSkeleton(itemCount: 3, itemHeight: 240),
          error: (e, _) => Padding(
            padding: const EdgeInsets.only(top: 30),
            child: ErrorView(
              message: 'Lỗi tải danh sách kịch bản',
              onRetry: () => unawaited(_notifier.refresh()),
            ),
          ),
        ),
      ],
    );
  }

  Widget _noMatch(StudioColors c, {required bool search}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36),
      child: Center(
        child: Column(
          children: [
            Icon(LucideIcons500.search, size: 32, color: c.faint),
            const SizedBox(height: 12),
            Text(
              search
                  ? 'Không tìm thấy kịch bản'
                  : 'Không có kịch bản nào trong mục này',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: c.text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Thử từ khóa khác hoặc xem tất cả kịch bản.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: c.muted),
            ),
            const SizedBox(height: 14),
            StudioButton(
              label: 'Xem tất cả',
              kind: StudioButtonKind.outline,
              onPressed: _resetFilters,
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState(StudioColors c) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36),
      child: Center(
        child: Column(
          children: [
            Icon(LucideIcons500.sparkles, size: 32, color: c.accent),
            const SizedBox(height: 12),
            Text(
              'Chưa có kịch bản nào',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: c.text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Kịch bản gom nhiều thao tác thành một lần chạm. Bắt đầu từ một mẫu quen thuộc:',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: c.muted),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final t in sceneTemplates)
                  StudioButton(
                    label: t.name,
                    icon: SceneIcons.getAtmosphere(t.icon).icon,
                    kind: StudioButtonKind.outline,
                    small: true,
                    onPressed: () => _openEditor(quickStart: t),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            StudioButton(
              label: 'Tạo kịch bản',
              icon: LucideIcons500.plus,
              onPressed: _openEditor,
            ),
          ],
        ),
      ),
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
                icon: LucideIcons500.plus,
                label: 'Tạo kịch bản',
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
                    // Tab gốc không có trang trước thì quay về Trang chủ.
                    onBack: () =>
                        context.canPop() ? context.pop() : context.go('/home'),
                    actions: [
                      GlassIconButton(
                        icon: LucideIcons500.refreshCw,
                        tooltip: 'Làm mới',
                        onTap: () => unawaited(_notifier.refresh()),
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

/// Thẻ kịch bản như ScenarioCard trên web: icon + công tắc, tên, mô tả,
/// tối đa 3 thiết bị, chân thẻ (trạng thái, menu tùy chọn, nút Chạy).
class _ScenarioCard extends StatelessWidget {
  const _ScenarioCard({
    required this.scene,
    required this.running,
    required this.runSuccess,
    required this.hasFailed,
    required this.onOpen,
    required this.onToggle,
    required this.onRun,
    required this.onRunLater,
    required this.onCancelRunLater,
    required this.onHistory,
    required this.onDuplicate,
    required this.onDelete,
  });

  final Scene scene;
  final bool running;
  final bool runSuccess;
  final bool hasFailed;
  final VoidCallback onOpen;
  final VoidCallback onToggle;
  final VoidCallback onRun;
  final VoidCallback onRunLater;
  final VoidCallback onCancelRunLater;
  final VoidCallback onHistory;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;

  Widget _status(StudioColors c, List<SceneAction> actions) {
    final pending = scene.pendingRunAt;
    final (Color dot, Widget text) = switch (null) {
      _ when running => (c.on, const Text('Đang chạy…')),
      _ when pending != null => (c.on, SceneCountdown(runAt: pending)),
      _ when hasFailed => (c.danger, const Text('Lần chạy gần nhất lỗi')),
      _ when scene.enabled => (c.on, Text('${actions.length} hành động')),
      _ => (c.off, const Text('Tạm dừng')),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        DefaultTextStyle.merge(
          style: TextStyle(fontSize: 12.5, color: c.muted),
          child: text,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    final on = scene.enabled;
    final actions = [...scene.actions]
      ..sort((a, b) => a.order.compareTo(b.order));
    final description = scene.description?.trim() ?? '';

    return Semantics(
      label: 'Kịch bản ${scene.name}',
      child: StudioCard(
        onTap: onOpen,
        padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
        color: on ? null : c.soft,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                StudioIconTile(
                  icon: SceneIcons.getAtmosphere(scene.icon).icon,
                  active: on,
                ),
                const Spacer(),
                Tooltip(
                  message: on ? 'Tạm dừng kịch bản' : 'Dùng lại kịch bản',
                  child: Semantics(
                    label: on
                        ? 'Tạm dừng kịch bản ${scene.name}'
                        : 'Dùng lại kịch bản ${scene.name}',
                    child: Switch(value: on, onChanged: (_) => onToggle()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              scene.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: on ? c.text : c.muted,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              description.isEmpty
                  ? 'Chạy thủ công hoặc theo lịch'
                  : description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, height: 1.4, color: c.muted),
            ),
            const SizedBox(height: 10),
            if (actions.isEmpty)
              Text(
                'Chưa có hành động nào',
                style: TextStyle(fontSize: 12.5, color: c.faint),
              ),
            for (final a in actions.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: 4, right: 8),
                child: Row(
                  children: [
                    Icon(
                      studioDeviceIcon(a.targetDeviceType, a.targetDeviceName),
                      size: 15,
                      color: c.accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        a.targetDeviceName.isEmpty
                            ? 'Thiết bị'
                            : a.targetDeviceName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: c.text),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        formatSceneAction(a),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: c.muted),
                      ),
                    ),
                  ],
                ),
              ),
            if (actions.length > 3)
              Text(
                '+${actions.length - 3} hành động khác',
                style: TextStyle(fontSize: 12.5, color: c.faint),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: _status(c, actions)),
                _menu(context, actions),
                const SizedBox(width: 4),
                // The backend refuses to run a paused scene, so say how to use it instead of a dead button.
                if (on)
                  // A disabled button ignores taps, so they would fall through and open the editor.
                  GestureDetector(
                    onTap: () {},
                    child: Tooltip(
                      message: 'Chạy kịch bản ngay',
                      child: StudioButton(
                        onPressed: actions.isEmpty || running ? null : onRun,
                        loading: running,
                        icon: runSuccess
                            ? LucideIcons500.check
                            : LucideIcons500.play,
                        label: runSuccess ? 'Xong' : 'Chạy',
                        semanticsLabel: 'Kích hoạt kịch bản ${scene.name}',
                        small: true,
                      ),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      'Bật công tắc để dùng lại',
                      style: TextStyle(fontSize: 12.5, color: c.faint),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _menu(BuildContext context, List<SceneAction> actions) {
    final c = StudioColors.of(context);
    final pending = scene.pendingRunAt != null;
    PopupMenuItem<VoidCallback> item(
      String label,
      IconData icon,
      VoidCallback onTap, {
      bool danger = false,
    }) => PopupMenuItem(
      value: onTap,
      child: Row(
        children: [
          Icon(icon, size: 17, color: danger ? c.danger : c.muted),
          const SizedBox(width: 10),
          Text(label, style: TextStyle(color: danger ? c.danger : c.text)),
        ],
      ),
    );

    return PopupMenuButton<VoidCallback>(
      tooltip: 'Tùy chọn kịch bản',
      icon: Icon(LucideIcons500.ellipsis, size: 18, color: c.muted),
      color: c.card,
      onSelected: (fn) => fn(),
      itemBuilder: (_) => [
        item('Chỉnh sửa', LucideIcons500.pencil, onOpen),
        if (scene.enabled && actions.isNotEmpty)
          item(
            pending ? 'Đổi hẹn giờ chạy' : 'Chạy sau…',
            LucideIcons500.clock,
            onRunLater,
          ),
        if (pending)
          item('Hủy hẹn giờ chạy', LucideIcons500.x, onCancelRunLater),
        item('Xem lịch sử', LucideIcons500.history, onHistory),
        item('Nhân bản', LucideIcons500.copy, onDuplicate),
        const PopupMenuDivider(),
        item('Xóa kịch bản', LucideIcons500.trash2, onDelete, danger: true),
      ],
    );
  }
}
