import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons_500.dart';

import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/glass/glass_app_bar.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/studio.dart';
import '../data/scene_providers.dart';
import '../domain/scene.dart';

/// Lịch sử chạy của một kịch bản — cùng nội dung với SceneHistory trên web (ScenePage.tsx).
class SceneHistoryScreen extends ConsumerStatefulWidget {
  const SceneHistoryScreen({required this.scene, super.key});

  final Scene scene;

  @override
  ConsumerState<SceneHistoryScreen> createState() => _SceneHistoryScreenState();
}

enum _Filter { all, success, error }

class _SceneHistoryScreenState extends ConsumerState<SceneHistoryScreen> {
  _Filter _filter = _Filter.all;
  String? _expandedId;
  bool _rerunning = false;

  static String _trigger(String raw) => switch (raw.toUpperCase()) {
    'MANUAL' => 'Bạn bấm chạy',
    'SCHEDULE' => 'Tự chạy theo giờ hẹn',
    'TIMER' => 'Hẹn giờ chạy một lần',
    'AUTOMATION' => 'Do quy tắc tự động',
    'VOICE' => 'Ra lệnh bằng giọng nói',
    _ => 'Tự chạy',
  };

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String _time(DateTime when) {
    final d = when.toLocal();
    final time = '${_two(d.hour)}:${_two(d.minute)}';
    final now = DateTime.now();
    final days = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(d.year, d.month, d.day)).inDays;
    if (days == 0) return 'Hôm nay $time';
    if (days == 1) return 'Hôm qua $time';
    return '${_two(d.day)}/${_two(d.month)} $time';
  }

  String _deviceName(String id) =>
      widget.scene.actions
          .where((a) => a.targetDeviceId == id)
          .firstOrNull
          ?.targetDeviceName ??
      'Thiết bị đã bị xóa';

  Future<void> _rerun() async {
    setState(() => _rerunning = true);
    final error = await ref
        .read(scenesListProvider.notifier)
        .executeScene(widget.scene.id);
    if (!mounted) return;
    setState(() => _rerunning = false);
    showStudioAlert(
      context,
      error ?? 'Đã chạy "${widget.scene.name}"',
      success: error == null,
    );
    ref.invalidate(sceneExecutionsProvider(widget.scene.id));
  }

  @override
  Widget build(BuildContext context) {
    final historyAsync = ref.watch(sceneExecutionsProvider(widget.scene.id));

    return StudioBackground(
      child: Builder(
        builder: (context) {
          final c = StudioColors.of(context);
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
                    title: 'Lịch sử thực thi',
                    subtitle: widget.scene.name,
                    onBack: () => Navigator.of(context).maybePop(),
                    // Same width as the back button so the title is centred.
                    actions: const [SizedBox(width: 44)],
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screen,
                    AppSpacing.sm,
                    AppSpacing.screen,
                    AppSpacing.navClearance,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Wrap(
                      spacing: 8,
                      children: [
                        for (final (f, label) in const [
                          (_Filter.all, 'Tất cả'),
                          (_Filter.success, 'Thành công'),
                          (_Filter.error, 'Có lỗi'),
                        ])
                          ChoiceChip(
                            label: Text(label),
                            selected: _filter == f,
                            onSelected: (_) => setState(() => _filter = f),
                          ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screen,
                    0,
                    AppSpacing.screen,
                    AppSpacing.navClearance,
                  ),
                  sliver: historyAsync.when(
                    data: (executions) {
                      final filtered = executions.where((ex) {
                        final ok = runSucceeded(ex);
                        return switch (_filter) {
                          _Filter.success => ok,
                          _Filter.error => !ok,
                          _Filter.all => true,
                        };
                      }).toList();
                      if (filtered.isEmpty) {
                        return const SliverFillRemaining(
                          hasScrollBody: false,
                          child: EmptyView(
                            message:
                                'Chưa có lịch sử thực thi nào cho kịch bản này.',
                            icon: LucideIcons500.history,
                          ),
                        );
                      }
                      return SliverList(
                        delegate: SliverChildListDelegate([
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text(
                              'Lần chạy gần đây',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: c.text,
                              ),
                            ),
                          ),
                          for (final ex in filtered) _runCard(c, ex),
                        ]),
                      );
                    },
                    loading: () => const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Text('Đang tải lịch sử thực thi...'),
                      ),
                    ),
                    error: (e, _) => SliverFillRemaining(
                      hasScrollBody: false,
                      child: ErrorView(
                        message: 'Lỗi tải lịch sử kịch bản',
                        onRetry: () => ref.invalidate(
                          sceneExecutionsProvider(widget.scene.id),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _runCard(StudioColors c, SceneExecution ex) {
    final ok = runSucceeded(ex);
    final running = ex.status.toUpperCase() == 'PENDING';
    final total = ex.resultDetail.isNotEmpty
        ? ex.resultDetail.length
        : (widget.scene.actions.isNotEmpty ? widget.scene.actions.length : 1);
    final passed = ex.resultDetail.isNotEmpty
        ? ex.resultDetail.where((r) => r.success).length
        : (ok ? total : 0);
    final expanded = _expandedId == ex.id;
    final iconColor = ok || running ? c.on : c.danger;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: StudioCard(
        onTap: () => setState(() => _expandedId = expanded ? null : ex.id),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  running
                      ? LucideIcons500.clock
                      : ok
                      ? LucideIcons500.check
                      : LucideIcons500.triangleAlert,
                  size: 18,
                  color: iconColor,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _time(ex.startedAt),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: c.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _trigger(ex.triggerSource),
                        style: TextStyle(fontSize: 12.5, color: c.muted),
                      ),
                    ],
                  ),
                ),
                Text(
                  running
                      ? 'Đang chờ thiết bị phản hồi…'
                      : '$passed/$total hành động',
                  style: TextStyle(fontSize: 12, color: c.faint),
                ),
              ],
            ),
            if (expanded) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: c.soft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (ex.resultDetail.isEmpty)
                      _detailRow(
                        c,
                        widget.scene.name,
                        ok ? 'Thành công' : 'Có lỗi',
                        ok,
                      )
                    else
                      for (final r in ex.resultDetail)
                        _detailRow(
                          c,
                          '${_deviceName(r.deviceId)} · ${describeAction(r.action)}',
                          r.success
                              ? 'Thành công'
                              : (r.message ?? 'Thiết bị không phản hồi'),
                          r.success,
                        ),
                    if (!ok && !running) ...[
                      const SizedBox(height: 8),
                      StudioButton(
                        label: 'Chạy lại kịch bản',
                        kind: StudioButtonKind.outline,
                        small: true,
                        onPressed: _rerunning ? null : _rerun,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _detailRow(StudioColors c, String label, String result, bool ok) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: c.text),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            result,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: ok ? c.on : c.danger,
            ),
          ),
        ],
      ),
    );
  }
}
