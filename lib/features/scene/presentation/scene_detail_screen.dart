import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/widgets/glass/ambient_background.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/utils/time_format.dart';
import '../../../core/widgets/glass/glass_app_bar.dart';
import '../../../core/widgets/glass/glass_toggle.dart';
import '../../../core/widgets/studio.dart';
import '../data/scene_providers.dart';
import '../domain/scene.dart';
import 'scene_editor_screen.dart';
import 'scene_history_screen.dart';
import 'scene_icons.dart';
import 'scene_timer.dart';

class SceneDetailScreen extends ConsumerStatefulWidget {
  const SceneDetailScreen({required this.scene, super.key});

  final Scene scene;

  @override
  ConsumerState<SceneDetailScreen> createState() => _SceneDetailScreenState();
}

class _SceneDetailScreenState extends ConsumerState<SceneDetailScreen> {
  late Scene _scene;
  bool _isExecuting = false;

  @override
  void initState() {
    super.initState();
    _scene = widget.scene;
  }

  Future<void> _execute() async {
    await HapticFeedback.mediumImpact();
    if (!mounted) return;
    setState(() => _isExecuting = true);
    final error = await ref
        .read(scenesListProvider.notifier)
        .executeScene(_scene.id);
    if (!mounted) return;
    setState(() => _isExecuting = false);
    showStudioAlert(
      context,
      error ?? 'Đã chạy "${_scene.name}"',
      success: error == null,
    );
  }

  Future<void> _runLater() async {
    final seconds = await showRunLaterSheet(context);
    if (seconds == null || !mounted) return;
    final error = await ref
        .read(scenesListProvider.notifier)
        .runLater(_scene.id, seconds);
    if (!mounted) return;
    showStudioAlert(
      context,
      error ?? 'Đã hẹn giờ "${_scene.name}"',
      success: error == null,
    );
  }

  Future<void> _cancelRunLater() async {
    final error = await ref
        .read(scenesListProvider.notifier)
        .cancelRunLater(_scene.id);
    if (!mounted) return;
    showStudioAlert(context, error ?? 'Đã huỷ hẹn giờ', success: error == null);
  }

  Future<void> _confirmDelete() async {
    await HapticFeedback.selectionClick();
    if (!mounted) return;
    final nav = Navigator.of(context);
    final confirmed = await showStudioConfirm(
      context,
      title: 'Xoá kịch bản?',
      message:
          '"${_scene.name}" sẽ bị xoá cùng lịch hẹn giờ của nó. Không thể hoàn tác.',
      confirmLabel: 'Xoá kịch bản',
      destructive: true,
    );

    if (confirmed && mounted) {
      final deleted = await ref
          .read(scenesListProvider.notifier)
          .deleteScene(_scene.id);
      if (!mounted) return;
      if (!deleted) {
        showStudioAlert(
          context,
          'Không xoá được kịch bản. Thử lại sau.',
          success: false,
        );
        return;
      }
      nav.pop();
      showStudioAlert(context, 'Đã xoá "${_scene.name}"');
    }
  }

  void _openHistory() => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) =>
          AmbientBackground(child: SceneHistoryScreen(scene: _scene)),
    ),
  );

  Future<void> _duplicate() async {
    final copy = await ref
        .read(scenesListProvider.notifier)
        .duplicateScene(_scene);
    if (!mounted) return;
    showStudioAlert(
      context,
      copy == null
          ? 'Không thể nhân bản kịch bản'
          : 'Đã nhân bản kịch bản "${copy.name}"',
      success: copy != null,
    );
  }

  Future<void> _edit() async {
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            AmbientBackground(child: SceneEditorScreen(scene: _scene)),
      ),
    );
    if (updated == true && mounted) {
      await ref.read(scenesListProvider.notifier).refresh();
      if (mounted) closeStudioScreen(context);
    }
  }

  PopupMenuItem<VoidCallback> _menuItem(
    BuildContext context,
    IconData icon,
    String label,
    VoidCallback onTap, {
    bool danger = false,
  }) {
    final c = StudioColors.of(context);
    final color = danger ? c.danger : c.text;
    return PopupMenuItem(
      value: onTap,
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 12),
          Text(label, style: TextStyle(color: color)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final schedulesAsync = ref.watch(sceneSchedulesProvider(_scene.id));
    // The list provider follows realtime, so a timer set on the web shows up here too.
    final live = ref
        .watch(scenesListProvider)
        .valueOrNull
        ?.where((s) => s.id == _scene.id)
        .firstOrNull;
    final pendingRunAt = (live ?? _scene).pendingRunAt;
    final enabled = (live ?? _scene).enabled;
    final canRun = enabled && _scene.actions.isNotEmpty;

    return StudioBackground(
      child: Builder(
        builder: (context) {
          final c = StudioColors.of(context);
          final desc = _scene.description;
          return Scaffold(
            backgroundColor: Colors.transparent,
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
                    onBack: () => Navigator.of(context).maybePop(),
                    actions: [
                      PopupMenuButton<VoidCallback>(
                        tooltip: 'Tuỳ chọn kịch bản',
                        icon: Icon(LucideIcons.ellipsis, color: c.text),
                        onSelected: (fn) => fn(),
                        itemBuilder: (ctx) => [
                          _menuItem(
                            ctx,
                            LucideIcons.history,
                            'Lịch sử chạy',
                            _openHistory,
                          ),
                          _menuItem(
                            ctx,
                            LucideIcons.copy,
                            'Nhân bản',
                            _duplicate,
                          ),
                          _menuItem(
                            ctx,
                            LucideIcons.trash2,
                            'Xoá kịch bản',
                            _confirmDelete,
                            danger: true,
                          ),
                        ],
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
                      StudioCard(
                        padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
                        child: Column(
                          children: [
                            StudioIconTile(
                              icon: SceneIcons.getAtmosphere(_scene.icon).icon,
                              size: 68,
                              active: enabled,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _scene.name,
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: c.text,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            if (desc != null && desc.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                desc,
                                style: TextStyle(
                                  fontSize: 14,
                                  height: 1.4,
                                  color: c.muted,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                            const SizedBox(height: 18),
                            StudioButton(
                              onPressed: canRun ? _execute : null,
                              loading: _isExecuting,
                              icon: LucideIcons.play,
                              label: _isExecuting ? 'Đang chạy…' : 'Chạy ngay',
                              expand: true,
                            ),
                            const SizedBox(height: 10),
                            if (pendingRunAt != null)
                              Container(
                                padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                                margin: const EdgeInsets.only(bottom: 10),
                                decoration: BoxDecoration(
                                  color: c.accentSoft,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      LucideIcons.timer,
                                      size: 18,
                                      color: c.accent,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: SceneCountdown(
                                        runAt: pendingRunAt,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: c.accent,
                                        ),
                                      ),
                                    ),
                                    StudioButton(
                                      onPressed: _runLater,
                                      label: 'Đổi',
                                      kind: StudioButtonKind.ghost,
                                      small: true,
                                    ),
                                    StudioButton(
                                      onPressed: _cancelRunLater,
                                      label: 'Huỷ',
                                      kind: StudioButtonKind.outline,
                                      small: true,
                                    ),
                                  ],
                                ),
                              ),
                            Row(
                              children: [
                                if (pendingRunAt == null) ...[
                                  Expanded(
                                    child: _SecondaryButton(
                                      icon: LucideIcons.timer,
                                      label: 'Chạy sau…',
                                      onTap: canRun ? _runLater : null,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                ],
                                Expanded(
                                  child: _SecondaryButton(
                                    icon: LucideIcons.pencil,
                                    label: 'Chỉnh sửa',
                                    onTap: _edit,
                                  ),
                                ),
                              ],
                            ),
                            if (_scene.actions.isEmpty) ...[
                              const SizedBox(height: 10),
                              Text(
                                'Thêm thiết bị để có thể chạy kịch bản.',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 13, color: c.muted),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Divider(height: 1, color: c.border),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        enabled ? 'Đang dùng' : 'Đang tạm dừng',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: c.text,
                                        ),
                                      ),
                                      Text(
                                        enabled
                                            ? 'Chạy được bằng tay và theo lịch'
                                            : 'Không chạy, kể cả theo lịch',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: c.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Semantics(
                                  label: enabled
                                      ? 'Tạm dừng kịch bản'
                                      : 'Dùng lại kịch bản',
                                  child: GlassToggle(
                                    activeColor: StudioColors.of(context).on,
                                    value: enabled,
                                    onChanged: (_) async {
                                      await HapticFeedback.selectionClick();
                                      final ok = await ref
                                          .read(scenesListProvider.notifier)
                                          .toggleScene(_scene.id);
                                      if (!context.mounted) return;
                                      showStudioAlert(
                                        context,
                                        !ok
                                            ? 'Không đổi được trạng thái kịch bản. Thử lại sau.'
                                            : enabled
                                            ? 'Đã tạm dừng kịch bản'
                                            : 'Đã dùng lại kịch bản',
                                        success: ok,
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      _SectionTitle('Thiết bị sẽ được điều khiển'),
                      StudioCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        child: _scene.actions.isEmpty
                            ? Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 20,
                                ),
                                child: Center(
                                  child: Text(
                                    'Chưa có thiết bị nào.',
                                    style: TextStyle(color: c.faint),
                                  ),
                                ),
                              )
                            : Column(
                                children: [
                                  for (final (i, act)
                                      in _scene.actions.indexed) ...[
                                    if (i > 0)
                                      Divider(height: 1, color: c.border),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 10,
                                      ),
                                      child: Row(
                                        children: [
                                          StudioIconTile(
                                            icon: _getDeviceIcon(
                                              act.targetDeviceType,
                                              act.targetDeviceName,
                                            ),
                                            size: 36,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Text(
                                              act.targetDeviceName,
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                color: c.text,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            describeAction(
                                              act.action,
                                              value: act.value,
                                            ),
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: c.accent,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                      ),
                      const SizedBox(height: 24),

                      _SectionTitle('Lịch tự động chạy'),
                      schedulesAsync.when(
                        data: (schedules) => StudioCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 6,
                          ),
                          child: schedules.isEmpty
                              ? Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 18,
                                  ),
                                  child: Center(
                                    child: Text(
                                      'Chưa hẹn giờ. Bạn có thể thêm khi chỉnh sửa.',
                                      style: TextStyle(color: c.faint),
                                    ),
                                  ),
                                )
                              : Column(
                                  children: [
                                    for (final sched in schedules)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 10,
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              LucideIcons.alarmClock,
                                              size: 20,
                                              color: sched.enabled
                                                  ? c.accent
                                                  : c.off,
                                            ),
                                            const SizedBox(width: 12),
                                            Text(
                                              displayTime(sched.time),
                                              style: TextStyle(
                                                fontSize: 17,
                                                fontWeight: FontWeight.w700,
                                                color: c.text,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Text(
                                                [
                                                  describeDays(
                                                    sched.repeatDays,
                                                  ),
                                                  if (sched.enabled &&
                                                      _scene.enabled &&
                                                      sched.nextRunAt != null)
                                                    'lần tới ${formatNextRun(sched.nextRunAt!)}',
                                                ].join(' · '),
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  color: c.muted,
                                                ),
                                              ),
                                            ),
                                            StudioTag(
                                              label: sched.enabled
                                                  ? 'Bật'
                                                  : 'Tắt',
                                              color: sched.enabled
                                                  ? c.on
                                                  : null,
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                        ),
                        loading: () => const Center(
                          child: Padding(
                            padding: EdgeInsets.all(16),
                            child: CircularProgressIndicator(),
                          ),
                        ),
                        error: (_, __) => const SizedBox(),
                      ),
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

  IconData _getDeviceIcon(String? type, String name) {
    final n = name.toLowerCase();
    final t = (type ?? '').toLowerCase();
    if (n.contains('đèn') || t.contains('light')) {
      return LucideIcons.lightbulb;
    }
    if (n.contains('lạnh') || n.contains('điều hòa') || t.contains('climate')) {
      return LucideIcons.snowflake;
    }
    if (n.contains('rèm') || t.contains('curtain')) {
      return LucideIcons.blinds;
    }
    if (n.contains('khóa') || t.contains('lock')) {
      return LucideIcons.lock;
    }
    if (n.contains('quạt') || t.contains('fan')) return LucideIcons.wind;
    return LucideIcons.monitorSmartphone;
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: StudioColors.of(context).text,
        ),
      ),
    );
  }
}

class _SecondaryButton extends StatelessWidget {
  const _SecondaryButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return StudioButton(
      onPressed: onTap,
      icon: icon,
      label: label,
      kind: StudioButtonKind.outline,
      small: true,
      expand: true,
    );
  }
}
