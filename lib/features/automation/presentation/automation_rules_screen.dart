import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/widgets/glass/ambient_background.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/utils/search_text.dart';
import '../../../core/widgets/glass/glass_app_bar.dart';
import '../../../core/widgets/studio.dart';
import '../../../core/widgets/glass/glass_toggle.dart';
import '../../../core/widgets/state_views.dart';
import '../../recommendation/presentation/recommendations_screen.dart';
import '../../scene/presentation/scenes_screen.dart';
import '../data/automation_providers.dart';
import '../domain/automation_models.dart';
import 'automation_rule_detail_screen.dart';
import 'automation_rule_editor_screen.dart';
import '../domain/rule_options.dart'
    show eventFriendlyNames, formatDuration, kDelayAction;
import '../../groups/domain/device_group.dart';
import 'rule_editor_parts.dart'
    show
        actionSentence,
        capitalize,
        conditionSentence,
        menuItem,
        scheduleSentence;

class AutomationRulesScreen extends ConsumerStatefulWidget {
  const AutomationRulesScreen({this.isEmbedded = false, super.key});

  final bool isEmbedded;

  @override
  ConsumerState<AutomationRulesScreen> createState() =>
      _AutomationRulesScreenState();
}

class _AutomationRulesScreenState extends ConsumerState<AutomationRulesScreen> {
  String _status = 'all'; // all, enabled, disabled
  String _type = 'all'; // all, SENSOR, EVENT, SCHEDULE
  String _query = '';
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// `d:id` hoặc `g:id`: quy tắc theo dõi hoặc điều khiển thiết bị / nhóm đó.
  String _target = '';

  Widget _buildContent(
    BuildContext context,
    AsyncValue<List<AutomationRule>> rulesAsync,
    bool isDark,
    Color accent,
    Color mint,
  ) {
    final theme = Theme.of(context);
    final allRules = rulesAsync.valueOrNull ?? [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Quick Navigation Banners when NOT embedded
        if (!widget.isEmbedded) ...[
          Row(
            children: [
              Expanded(
                child: StudioCard(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const AmbientBackground(
                        child: RecommendationsScreen(),
                      ),
                    ),
                  ),
                  radius: AppRadius.card,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: StudioColors.of(context).accentSoft,
                        ),
                        child: Icon(
                          LucideIcons.sparkles,
                          color: StudioColors.of(context).accent,
                          size: 20,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Gợi ý thông minh',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Từ thói quen của bạn',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: StudioColors.of(context).muted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: StudioCard(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          const AmbientBackground(child: ScenesScreen()),
                    ),
                  ),
                  radius: AppRadius.card,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: StudioColors.of(context).accentSoft,
                        ),
                        child: Icon(
                          LucideIcons.layers,
                          color: accent,
                          size: 20,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Kịch bản',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Điều khiển nhiều thiết bị 1 chạm',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: StudioColors.of(context).muted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
        ],

        // Tìm kiếm + nút lọc (trạng thái, loại, thiết bị nằm trong bảng lọc).
        if (allRules.length > 3 || _filterCount > 0 || _query.isNotEmpty) ...[
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(LucideIcons.search),
                    hintText: 'Tìm quy tắc, thiết bị…',
                    filled: true,
                    fillColor: StudioColors.of(context).card,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: StudioColors.of(context).border,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: StudioColors.of(context).border,
                      ),
                    ),
                  ),
                  onChanged: (v) => setState(() => _query = foldForSearch(v)),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Badge(
                isLabelVisible: _filterCount > 0,
                label: Text('$_filterCount'),
                backgroundColor: accent,
                child: IconButton.outlined(
                  tooltip: 'Lọc quy tắc',
                  onPressed: () => _openFilters(context, allRules),
                  icon: const Icon(LucideIcons.slidersHorizontal),
                  style: IconButton.styleFrom(
                    backgroundColor: StudioColors.of(context).card,
                    side: BorderSide(color: StudioColors.of(context).border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    minimumSize: const Size(48, 48),
                  ),
                ),
              ),
            ],
          ),
          if (_filterCount > 0)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: StudioButton(
                  onPressed: _clearFilters,
                  icon: LucideIcons.x,
                  label: 'Đang lọc ($_filterCount) · Bỏ lọc',
                  kind: StudioButtonKind.secondary,
                  small: true,
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.md),
        ],

        rulesAsync.when(
          data: (rules) {
            // Enabled first; split instead of sort to keep the server order within each group.
            final filtered = [
              ...rules.where((r) => r.enabled && _matches(r)),
              ...rules.where((r) => !r.enabled && _matches(r)),
            ];
            if (filtered.isEmpty) {
              final isFiltered =
                  _status != 'all' ||
                  _type != 'all' ||
                  _query.isNotEmpty ||
                  _target.isNotEmpty;
              return Padding(
                padding: const EdgeInsets.only(top: 40, bottom: 40),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      EmptyView(
                        message: isFiltered
                            ? 'Không có quy tắc nào khớp bộ lọc này.'
                            : 'Chưa có quy tắc nào.\nTạo quy tắc để nhà tự bật/tắt thiết bị theo giờ hoặc cảm biến.',
                        icon: LucideIcons.split,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      if (isFiltered)
                        StudioButton(
                          onPressed: _clearFilters,
                          icon: LucideIcons.filterX,
                          label: 'Xoá bộ lọc',
                          kind: StudioButtonKind.outline,
                        )
                      else
                        StudioButton(
                          onPressed: () => _openEditor(context),
                          icon: LucideIcons.plus,
                          label: 'Tạo quy tắc',
                        ),
                    ],
                  ),
                ),
              );
            }

            const groups = [
              (
                'SENSOR',
                'Cảm biến',
                'Chạy khi giá trị cảm biến khớp điều kiện',
              ),
              ('EVENT', 'Sự kiện', 'Chạy khi thiết bị báo một sự kiện'),
              ('SCHEDULE', 'Lịch giờ', 'Chạy vào giờ đã hẹn'),
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (type, title, hint) in groups)
                  if (filtered.any(
                    (r) => r.triggerType.toUpperCase() == type,
                  )) ...[
                    _GroupHeader(
                      title: title,
                      hint: hint,
                      count: filtered
                          .where((r) => r.triggerType.toUpperCase() == type)
                          .length,
                    ),
                    for (final rule in filtered.where(
                      (r) => r.triggerType.toUpperCase() == type,
                    ))
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: _RuleListItem(
                          rule: rule,
                          onTap: () => _openDetail(context, rule),
                          onToggle: () async {
                            await HapticFeedback.selectionClick();
                            final ok = await ref
                                .read(automationRulesListProvider.notifier)
                                .toggleRule(rule.id);
                            if (!context.mounted) return;
                            showStudioAlert(
                              context,
                              !ok
                                  ? 'Không đổi được trạng thái quy tắc. Thử lại sau.'
                                  : rule.enabled
                                  ? 'Đã tắt "${rule.name}"'
                                  : 'Đã bật "${rule.name}"',
                              success: ok,
                            );
                          },
                          menu: (ctx) => [
                            menuItem(
                              ctx,
                              LucideIcons.pencil,
                              'Chỉnh sửa',
                              () => _openEditor(context, rule: rule),
                            ),
                            menuItem(
                              ctx,
                              LucideIcons.history,
                              'Xem lịch sử',
                              () => _openEditor(
                                context,
                                rule: rule,
                                history: true,
                              ),
                            ),
                            if (rule.triggerType.toUpperCase() == 'SCHEDULE')
                              menuItem(
                                ctx,
                                LucideIcons.alarmClock,
                                'Lịch chạy',
                                () => _openEditor(context, rule: rule),
                              ),
                            menuItem(
                              ctx,
                              LucideIcons.copy,
                              'Nhân bản',
                              () => _duplicate(context, rule),
                            ),
                            menuItem(
                              ctx,
                              LucideIcons.trash2,
                              'Xoá quy tắc',
                              () => _delete(context, rule),
                              danger: true,
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
              ],
            );
          },
          loading: () => const GlassListSkeleton(itemCount: 3, itemHeight: 160),
          error: (e, _) => Padding(
            padding: const EdgeInsets.only(top: 30),
            child: ErrorView(
              message: 'Không tải được quy tắc. Kiểm tra kết nối rồi thử lại.',
              onRetry: () =>
                  ref.read(automationRulesListProvider.notifier).refresh(),
            ),
          ),
        ),
      ],
    );
  }

  int get _filterCount =>
      (_status != 'all' ? 1 : 0) +
      (_type != 'all' ? 1 : 0) +
      (_target.isNotEmpty ? 1 : 0);

  void _clearFilters() => setState(() {
    _status = 'all';
    _type = 'all';
    _target = '';
    _query = '';
    _search.clear();
  });

  Future<void> _openFilters(BuildContext context, List<AutomationRule> rules) {
    final groups =
        ref.read(automationGroupsProvider).valueOrNull ?? const <DeviceGroup>[];
    // Thiết bị lấy từ chính các quy tắc: chỉ những thiết bị có quy tắc dùng tới.
    final devices = <String, String>{
      for (final r in rules) ...{
        for (final c in r.conditions)
          if (c.deviceId != null) c.deviceId!: c.deviceName ?? 'Thiết bị',
        for (final a in r.actions)
          if (a.deviceId != null) a.deviceId!: a.deviceName ?? 'Thiết bị',
      },
    };
    final targets = <(String, String)>[
      ('', 'Mọi thiết bị và nhóm'),
      for (final g in groups) ('g:${g.id}', 'Nhóm · ${g.name}'),
      for (final e in devices.entries) ('d:${e.key}', e.value),
    ];
    int count(bool Function(AutomationRule) test) => rules.where(test).length;
    return showModalBottomSheet<void>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Theme(
        data: studioTheme(context),
        child: StatefulBuilder(
          builder: (ctx, setSheet) {
            final c = StudioColors.of(ctx);
            void update(VoidCallback fn) {
              setState(fn);
              setSheet(() {});
            }

            Widget title(String t) => Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 8),
              child: Text(
                t,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: c.text,
                ),
              ),
            );
            return SafeArea(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.8,
                ),
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  children: [
                    Text(
                      'Lọc quy tắc',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: c.text,
                      ),
                    ),
                    title('Trạng thái'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (key, label, n) in [
                          ('all', 'Tất cả', rules.length),
                          ('enabled', 'Đang bật', count((r) => r.enabled)),
                          ('disabled', 'Đang tắt', count((r) => !r.enabled)),
                        ])
                          ChoiceChip(
                            label: Text('$label ($n)'),
                            selected: _status == key,
                            onSelected: (_) => update(() => _status = key),
                          ),
                      ],
                    ),
                    title('Kiểu kích hoạt'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (key, label) in const [
                          ('all', 'Mọi kiểu'),
                          ('SENSOR', 'Cảm biến'),
                          ('EVENT', 'Sự kiện'),
                          ('SCHEDULE', 'Giờ hẹn'),
                        ])
                          ChoiceChip(
                            label: Text(
                              key == 'all'
                                  ? label
                                  : '$label (${count((r) => r.triggerType.toUpperCase() == key)})',
                            ),
                            selected: _type == key,
                            onSelected: (_) => update(() => _type = key),
                          ),
                      ],
                    ),
                    title('Thiết bị hoặc nhóm'),
                    for (final (value, label) in targets)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(label, style: TextStyle(color: c.text)),
                        trailing: _target == value
                            ? Icon(LucideIcons.check, color: c.accent)
                            : null,
                        onTap: () => update(() => _target = value),
                      ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: StudioButton(
                            onPressed: () {
                              _clearFilters();
                              setSheet(() {});
                            },
                            label: 'Bỏ lọc',
                            kind: StudioButtonKind.outline,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: StudioButton(
                            onPressed: () => Navigator.pop(ctx),
                            label: 'Xong',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  bool _matches(AutomationRule r) {
    if (_status == 'enabled' && !r.enabled) return false;
    if (_status == 'disabled' && r.enabled) return false;
    if (_type != 'all' && r.triggerType.toUpperCase() != _type) return false;
    if (_target.isNotEmpty &&
        !ruleTouches(
          r,
          _target,
          ref.read(automationGroupsProvider).valueOrNull ?? const [],
        )) {
      return false;
    }
    if (_query.isEmpty) return true;
    final hay = [
      r.name,
      r.description ?? '',
      for (final c in r.conditions) ...[c.deviceName ?? '', c.groupName ?? ''],
      for (final a in r.actions) ...[
        a.deviceName ?? '',
        a.sceneName ?? '',
        a.groupName ?? '',
      ],
    ].join(' ');
    return foldForSearch(hay).contains(_query);
  }

  Future<void> _openEditor(
    BuildContext context, {
    AutomationRule? rule,
    bool history = false,
  }) async {
    await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(
        builder: (_) => AmbientBackground(
          child: AutomationRuleEditorScreen(rule: rule, openHistory: history),
        ),
      ),
    );
    if (mounted) {
      unawaited(ref.read(automationRulesListProvider.notifier).refresh());
    }
  }

  Future<void> _openDetail(BuildContext context, AutomationRule rule) async {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) =>
            AmbientBackground(child: AutomationRuleDetailScreen(rule: rule)),
      ),
    );
    if (mounted) {
      unawaited(ref.read(automationRulesListProvider.notifier).refresh());
    }
  }

  Future<void> _duplicate(BuildContext context, AutomationRule rule) async {
    try {
      await ref.read(automationRulesListProvider.notifier).duplicateRule(rule);
      if (context.mounted) {
        showStudioAlert(context, 'Đã tạo bản sao (đang tắt)');
      }
    } catch (_) {
      if (context.mounted) {
        showStudioAlert(context, 'Không nhân bản được quy tắc', success: false);
      }
    }
  }

  Future<void> _delete(BuildContext context, AutomationRule rule) async {
    final ok = await showStudioConfirm(
      context,
      title: 'Xoá quy tắc?',
      message: '"${rule.name}" sẽ ngừng chạy và bị xoá vĩnh viễn.',
      confirmLabel: 'Xoá quy tắc',
      destructive: true,
    );
    if (!ok) return;
    final deleted = await ref
        .read(automationRulesListProvider.notifier)
        .deleteRule(rule.id);
    if (!context.mounted) return;
    showStudioAlert(
      context,
      deleted
          ? 'Đã xoá "${rule.name}"'
          : 'Không xoá được quy tắc. Thử lại sau.',
      success: deleted,
    );
  }

  @override
  Widget build(BuildContext context) {
    final rulesAsync = ref.watch(automationRulesListProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = StudioColors.of(context).accent;
    final mint = StudioColors.of(context).on;

    if (widget.isEmbedded) {
      return _buildContent(context, rulesAsync, isDark, accent, mint);
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: StudioButton(
          onPressed: () => _openEditor(context),
          icon: LucideIcons.plus,
          label: 'Tạo quy tắc',
        ),
      ),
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
                    onTap: () => ref
                        .read(automationRulesListProvider.notifier)
                        .refresh(),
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
                  _buildContent(context, rulesAsync, isDark, accent, mint),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    required this.title,
    required this.hint,
    required this.count,
  });

  final String title;
  final String hint;
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$title ($count)',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: c.text,
            ),
          ),
          Text(hint, style: TextStyle(fontSize: 12.5, color: c.faint)),
        ],
      ),
    );
  }
}

class _RuleListItem extends StatelessWidget {
  const _RuleListItem({
    required this.rule,
    required this.onTap,
    required this.onToggle,
    required this.menu,
  });

  final AutomationRule rule;
  final VoidCallback onTap;
  final VoidCallback onToggle;
  final List<PopupMenuEntry<VoidCallback>> Function(BuildContext) menu;

  static IconData triggerIcon(String type) => switch (type.toUpperCase()) {
    'SCHEDULE' => LucideIcons.clock,
    'EVENT' => LucideIcons.zap,
    _ => LucideIcons.radio,
  };

  String get _when {
    final type = rule.triggerType.toUpperCase();
    if (type == 'SCHEDULE') return scheduleSentence(rule.schedules);
    if (type == 'EVENT') {
      final c = rule.conditions.firstOrNull;
      final ev =
          eventFriendlyNames['${c?.expectedValue}'] ??
          'thiết bị báo có sự kiện';
      return capitalize(
        '$ev${c?.deviceName != null ? ' từ ${c!.deviceName}' : ''}',
      );
    }
    if (rule.conditions.isEmpty) return 'Chưa có điều kiện';
    final ops = rule.conditions
        .skip(1)
        .map((c) => c.logicalOperator.toUpperCase());
    final join = ops.contains('OR') ? ' hoặc ' : ' và ';
    final hold = rule.holdSeconds > 0
        ? ', liên tục ${formatDuration(rule.holdSeconds)}'
        : '';
    // Shown after a "Khi" label, so no "Khi" here.
    return capitalize(
      '${rule.conditions.map((c) => conditionSentence(c, null)).join(join)}$hold',
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    final on = rule.enabled;
    final actions = [...rule.actions]
      ..sort((a, b) => a.order.compareTo(b.order));
    final noActions = actions.isEmpty;

    return StudioCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 12, 4, 14),
      color: on ? null : c.soft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StudioIconTile(icon: triggerIcon(rule.triggerType), active: on),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      rule.name,
                      style: TextStyle(
                        fontSize: 15.5,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                        color: on ? c.text : c.muted,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        StudioTag(
                          label: on ? 'Đang bật' : 'Đang tắt',
                          icon: LucideIcons.dot,
                          color: on ? c.on : null,
                        ),
                        StudioTag(
                          label: describeTrigger(rule.triggerType),
                          icon: triggerIcon(rule.triggerType),
                        ),
                        if (noActions)
                          StudioTag(
                            label: 'Thiếu hành động',
                            icon: LucideIcons.triangleAlert,
                            color: c.warn,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Semantics(
                label: on
                    ? 'Tắt quy tắc ${rule.name}'
                    : 'Bật quy tắc ${rule.name}',
                child: Tooltip(
                  message: noActions && !on
                      ? 'Thêm hành động trước khi bật'
                      : '',
                  child: GlassToggle(
                    activeColor: StudioColors.of(context).on,
                    value: on,
                    onChanged: noActions && !on ? null : (_) => onToggle(),
                  ),
                ),
              ),
              PopupMenuButton<VoidCallback>(
                tooltip: 'Tuỳ chọn ${rule.name}',
                icon: Icon(LucideIcons.ellipsis, color: c.muted),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: c.border),
                ),
                color: c.card,
                onSelected: (fn) => fn(),
                itemBuilder: menu,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Opacity(
            opacity: on ? 1 : 0.6,
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: on ? c.soft : c.card,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  _FlowLine(
                    icon: triggerIcon(rule.triggerType),
                    label: 'Khi',
                    text: _when,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Icon(
                          LucideIcons.arrowRight,
                          size: 16,
                          color: c.accent,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: SizedBox(
                          width: 28,
                          child: Text(
                            'Thì',
                            style: TextStyle(fontSize: 12.5, color: c.muted),
                          ),
                        ),
                      ),
                      Expanded(
                        child: noActions
                            ? Padding(
                                padding: const EdgeInsets.only(top: 5),
                                child: Text(
                                  'Chưa có hành động',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: c.warn,
                                  ),
                                ),
                              )
                            : Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final a in actions.take(3))
                                    _ActionChip(
                                      icon: _actionIcon(a),
                                      text: capitalize(
                                        actionSentence(a, null, null),
                                      ),
                                    ),
                                  if (actions.length > 3)
                                    StudioTag(
                                      label: '+${actions.length - 3}',
                                      color: c.accent,
                                    ),
                                ],
                              ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

IconData _actionIcon(RuleAction a) {
  if (a.action == kDelayAction) return LucideIcons.hourglass;
  if (a.sceneId != null) return LucideIcons.sparkles;
  if (a.groupId != null) return LucideIcons.layoutGrid;
  return studioDeviceIcon(null, a.deviceName);
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: c.accent),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: c.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FlowLine extends StatelessWidget {
  const _FlowLine({
    required this.icon,
    required this.label,
    required this.text,
  });

  final IconData icon;
  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: c.accent),
        const SizedBox(width: 8),
        SizedBox(
          width: 28,
          child: Text(label, style: TextStyle(fontSize: 12.5, color: c.muted)),
        ),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: c.text,
            ),
          ),
        ),
      ],
    );
  }
}

/// Quy tắc có theo dõi / điều khiển thiết bị hoặc nhóm [target] (`d:id` / `g:id`) không.
/// Thiết bị tính cả qua nhóm chứa nó, nhóm tính cả qua thiết bị trong nhóm (giống web).
bool ruleTouches(AutomationRule rule, String target, List<DeviceGroup> groups) {
  final id = target.substring(2);
  final refs = [
    for (final c in rule.conditions) (c.deviceId, c.groupId),
    for (final a in rule.actions) (a.deviceId, a.groupId),
  ];
  if (target.startsWith('g:')) {
    final members =
        groups.where((g) => g.id == id).firstOrNull?.deviceIds ?? const [];
    return refs.any(
      (r) => r.$2 == id || (r.$1 != null && members.contains(r.$1)),
    );
  }
  final groupsOfDevice = {
    for (final g in groups)
      if (g.deviceIds.contains(id)) g.id,
  };
  return refs.any(
    (r) => r.$1 == id || (r.$2 != null && groupsOfDevice.contains(r.$2)),
  );
}
