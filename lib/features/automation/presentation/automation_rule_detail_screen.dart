import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/widgets/glass/ambient_background.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/glass/glass_app_bar.dart';
import '../../../core/widgets/glass/glass_toggle.dart';
import '../../../core/widgets/studio.dart';
import '../data/automation_providers.dart';
import '../domain/automation_models.dart';
import 'automation_rule_editor_screen.dart';
import '../domain/rule_options.dart' show eventFriendlyNames, formatDuration;
import 'rule_editor_parts.dart'
    show
        actionSentence,
        capitalize,
        conditionSentence,
        menuItem,
        scheduleSentence;

/// Số lần chạy hiện sẵn; phần còn lại xem ở tab Lịch sử của editor.
const _recentRuns = 5;

class AutomationRuleDetailScreen extends ConsumerStatefulWidget {
  const AutomationRuleDetailScreen({required this.rule, super.key});

  final AutomationRule rule;

  @override
  ConsumerState<AutomationRuleDetailScreen> createState() =>
      _AutomationRuleDetailScreenState();
}

class _AutomationRuleDetailScreenState
    extends ConsumerState<AutomationRuleDetailScreen> {
  late AutomationRule _rule;

  @override
  void initState() {
    super.initState();
    _rule = widget.rule;
  }

  Future<void> _deleteRule() async {
    final confirmed = await showStudioConfirm(
      context,
      title: 'Xoá quy tắc?',
      message: '"${_rule.name}" sẽ ngừng chạy và bị xoá vĩnh viễn.',
      confirmLabel: 'Xoá quy tắc',
      destructive: true,
    );

    if (confirmed && mounted) {
      final deleted = await ref
          .read(automationRulesListProvider.notifier)
          .deleteRule(_rule.id);
      if (!mounted) return;
      if (!deleted) {
        showStudioAlert(
          context,
          'Không xoá được quy tắc. Thử lại sau.',
          success: false,
        );
        return;
      }
      Navigator.of(context).pop();
      showStudioAlert(context, 'Đã xoá "${_rule.name}"');
    }
  }

  Future<void> _duplicate() async {
    try {
      await ref.read(automationRulesListProvider.notifier).duplicateRule(_rule);
      if (mounted) showStudioAlert(context, 'Đã tạo bản sao (đang tắt)');
    } catch (_) {
      if (mounted) {
        showStudioAlert(context, 'Không nhân bản được quy tắc', success: false);
      }
    }
  }

  Future<void> _toggle() async {
    final ok = await ref
        .read(automationRulesListProvider.notifier)
        .toggleRule(_rule.id);
    if (!mounted) return;
    if (!ok) {
      showStudioAlert(
        context,
        'Không đổi được trạng thái quy tắc. Thử lại sau.',
        success: false,
      );
      return;
    }
    setState(() => _rule = _rule.copyWith(enabled: !_rule.enabled));
    showStudioAlert(
      context,
      _rule.enabled ? 'Đã bật quy tắc' : 'Đã tắt quy tắc',
    );
  }

  Future<void> _openEditor({bool history = false}) async {
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AmbientBackground(
          child: AutomationRuleEditorScreen(rule: _rule, openHistory: history),
        ),
      ),
    );
    if (updated == true && mounted) {
      await ref.read(automationRulesListProvider.notifier).refresh();
      if (mounted) closeStudioScreen(context);
    }
  }

  IconData get _triggerIcon => switch (_rule.triggerType.toUpperCase()) {
    'SCHEDULE' => LucideIcons.clock,
    'EVENT' => LucideIcons.zap,
    _ => LucideIcons.radio,
  };

  List<String> get _whenLines {
    if (_rule.triggerType.toUpperCase() == 'SCHEDULE') {
      return [scheduleSentence(_rule.schedules)];
    }
    if (_rule.conditions.isEmpty) return ['Mỗi khi có sự kiện xảy ra'];
    if (_rule.triggerType.toUpperCase() == 'EVENT') {
      final c = _rule.conditions.first;
      final ev =
          eventFriendlyNames['${c.expectedValue}'] ?? 'thiết bị báo có sự kiện';
      return [
        capitalize('$ev${c.deviceName != null ? ' từ ${c.deviceName}' : ''}'),
      ];
    }
    final join =
        _rule.conditions
            .skip(1)
            .any((c) => c.logicalOperator.toUpperCase() == 'OR')
        ? 'hoặc '
        : 'và ';
    return [
      for (final (i, cond) in _rule.conditions.indexed)
        i == 0
            ? capitalize(conditionSentence(cond, null))
            : '$join${conditionSentence(cond, null)}',
      if (_rule.holdSeconds > 0)
        'Đúng liên tục ${formatDuration(_rule.holdSeconds)} mới chạy',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final executionsAsync = ref.watch(
      automationRuleExecutionsProvider(_rule.id),
    );
    final actions = [..._rule.actions]
      ..sort((a, b) => a.order.compareTo(b.order));
    final canEnable = actions.isNotEmpty || _rule.enabled;

    return StudioBackground(
      child: Builder(
        builder: (context) {
          final c = StudioColors.of(context);
          return Scaffold(
            backgroundColor: Colors.transparent,
            bottomNavigationBar: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: StudioButton(
                  onPressed: _openEditor,
                  icon: LucideIcons.pencil,
                  label: 'Chỉnh sửa quy tắc',
                  expand: true,
                ),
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
                    title: 'Quy tắc',
                    onBack: () => Navigator.of(context).maybePop(),
                    actions: [
                      PopupMenuButton<VoidCallback>(
                        tooltip: 'Tuỳ chọn quy tắc',
                        icon: Icon(LucideIcons.ellipsis, color: c.text),
                        onSelected: (fn) => fn(),
                        itemBuilder: (ctx) => [
                          menuItem(
                            ctx,
                            LucideIcons.copy,
                            'Nhân bản',
                            _duplicate,
                          ),
                          menuItem(
                            ctx,
                            LucideIcons.trash2,
                            'Xoá quy tắc',
                            _deleteRule,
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
                    AppSpacing.lg,
                  ),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      // Đầu trang: tên + công tắc có nhãn rõ ràng.
                      StudioCard(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                StudioIconTile(
                                  icon: _triggerIcon,
                                  size: 48,
                                  active: _rule.enabled,
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _rule.name,
                                        style: TextStyle(
                                          fontSize: 20,
                                          height: 1.25,
                                          fontWeight: FontWeight.w700,
                                          color: c.text,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      StudioTag(
                                        label: describeTrigger(
                                          _rule.triggerType,
                                        ),
                                        color: c.accent,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (_rule.description?.isNotEmpty == true) ...[
                              const SizedBox(height: 12),
                              Text(
                                _rule.description!,
                                style: TextStyle(
                                  fontSize: 14,
                                  height: 1.4,
                                  color: c.muted,
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.fromLTRB(
                                14,
                                10,
                                10,
                                10,
                              ),
                              decoration: BoxDecoration(
                                color: _rule.enabled
                                    ? c.on.withValues(alpha: 0.08)
                                    : c.soft,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    _rule.enabled
                                        ? LucideIcons.circleCheck
                                        : LucideIcons.circlePause,
                                    size: 20,
                                    color: _rule.enabled ? c.on : c.off,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      !canEnable
                                          ? 'Thêm hành động trước khi bật'
                                          : _rule.enabled
                                          ? 'Đang bật, sẽ tự chạy'
                                          : 'Đang tắt, sẽ không chạy',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: c.text,
                                      ),
                                    ),
                                  ),
                                  Semantics(
                                    label: _rule.enabled
                                        ? 'Tắt quy tắc'
                                        : 'Bật quy tắc',
                                    child: GlassToggle(
                                      activeColor: StudioColors.of(context).on,
                                      value: _rule.enabled,
                                      onChanged: canEnable
                                          ? (_) => _toggle()
                                          : null,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      const _SectionTitle('Cách quy tắc hoạt động'),
                      StudioCard(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                        child: Column(
                          children: [
                            _FlowStep(
                              icon: _triggerIcon,
                              label: 'KHI',
                              lines: _whenLines,
                              showConnector: true,
                            ),
                            _FlowStep(
                              icon: LucideIcons.play,
                              label: 'THÌ',
                              lines: actions.isEmpty
                                  ? const ['Chưa có hành động']
                                  : [
                                      for (final (i, a) in actions.indexed)
                                        actions.length == 1
                                            ? capitalize(
                                                actionSentence(a, null, null),
                                              )
                                            : '${i + 1}. ${capitalize(actionSentence(a, null, null))}',
                                    ],
                              warn: actions.isEmpty,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      executionsAsync.when(
                        data: (all) => _Runs(
                          logs: all.where((l) => !l.isTest).toList(),
                          onSeeAll: () => _openEditor(history: true),
                        ),
                        loading: () => const Center(
                          child: Padding(
                            padding: EdgeInsets.all(16),
                            child: CircularProgressIndicator(),
                          ),
                        ),
                        error: (_, __) => Text(
                          'Không tải được lịch sử chạy.',
                          style: TextStyle(color: c.faint),
                        ),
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
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: StudioColors.of(context).text,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Một nút của luồng KHI → THÌ: icon tròn, nhãn nhỏ, các dòng mô tả,
/// và vạch nối xuống bước sau.
class _FlowStep extends StatelessWidget {
  const _FlowStep({
    required this.icon,
    required this.label,
    required this.lines,
    this.showConnector = false,
    this.warn = false,
  });

  final IconData icon;
  final String label;
  final List<String> lines;
  final bool showConnector;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              StudioIconTile(icon: icon, size: 36),
              if (showConnector)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: c.accent.withValues(alpha: 0.25),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: showConnector ? 18 : 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 2),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11.5,
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w700,
                      color: c.accent,
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (final line in lines)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        line,
                        style: TextStyle(
                          fontSize: 14.5,
                          height: 1.35,
                          fontWeight: FontWeight.w600,
                          color: warn ? c.warn : c.text,
                        ),
                      ),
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

/// Tóm tắt số lần chạy + vài lần gần nhất.
class _Runs extends StatelessWidget {
  const _Runs({required this.logs, required this.onSeeAll});

  final List<AutomationExecution> logs;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    bool ok(AutomationExecution l) => l.status.toUpperCase() == 'SUCCESS';
    final failed = logs
        .where((l) => !ok(l) && l.status.toUpperCase() != 'SKIPPED')
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(
          'Hoạt động gần đây',
          trailing: logs.length > _recentRuns
              ? StudioButton(
                  onPressed: onSeeAll,
                  label: 'Xem tất cả (${logs.length})',
                  kind: StudioButtonKind.ghost,
                  small: true,
                )
              : null,
        ),
        if (logs.isEmpty)
          StudioCard(
            child: Center(
              child: Text(
                'Quy tắc này chưa chạy lần nào.',
                style: TextStyle(color: c.faint),
              ),
            ),
          )
        else ...[
          Row(
            children: [
              Expanded(
                child: _Stat(value: '${logs.length}', label: 'lần đã chạy'),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Stat(
                  value: describeWhen(logs.first.executedAt),
                  label: 'lần gần nhất',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Stat(
                  value: '$failed',
                  label: 'lần bị lỗi',
                  color: failed > 0 ? c.danger : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          StudioCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              children: [
                for (final (i, log) in logs.take(_recentRuns).indexed) ...[
                  if (i > 0) Divider(height: 1, color: c.border),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    child: Row(
                      children: [
                        Icon(
                          ok(log)
                              ? LucideIcons.circleCheck
                              : log.status.toUpperCase() == 'SKIPPED'
                              ? LucideIcons.circleMinus
                              : LucideIcons.circleAlert,
                          size: 18,
                          color: ok(log)
                              ? c.on
                              : log.status.toUpperCase() == 'SKIPPED'
                              ? c.faint
                              : c.danger,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            ok(log)
                                ? 'Chạy thành công'
                                : log.status.toUpperCase() == 'SKIPPED'
                                ? 'Đã bỏ qua'
                                : (log.details ?? 'Chạy không thành công'),
                            style: TextStyle(fontSize: 13.5, color: c.text),
                          ),
                        ),
                        Text(
                          describeWhen(log.executedAt),
                          style: TextStyle(fontSize: 12, color: c.faint),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, this.color});

  final String value;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    return StudioCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: color ?? c.text,
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 12, color: c.muted)),
        ],
      ),
    );
  }
}
