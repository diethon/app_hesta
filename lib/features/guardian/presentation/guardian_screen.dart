import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/exceptions/app_exception.dart';
import '../../../core/widgets/glass/glass_app_bar.dart';
import '../../../core/widgets/studio.dart';
import '../../home/data/home_providers.dart';
import '../data/guardian_repository.dart';
import '../domain/guardian_rule.dart';
import 'guardian_editor_sheet.dart';

const _extendMinutes = 15;
const _maxNodes = 3;

String _errorText(Object e, String fallback) =>
    e is AppException ? e.message : fallback;

String _mmss(int seconds) =>
    '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';

/// Same page as the web ParentalGuardianPage: filters, rule cards, editor and logs.
class GuardianScreen extends ConsumerStatefulWidget {
  const GuardianScreen({super.key});

  @override
  ConsumerState<GuardianScreen> createState() => _GuardianScreenState();
}

class _GuardianScreenState extends ConsumerState<GuardianScreen> {
  List<GuardianRule> _rules = const [];
  bool _loading = true;
  String _status = 'Tất cả';
  bool _awayOnly = false;
  Timer? _poll;

  String? get _homeId => ref.read(currentHomeIdProvider);
  GuardianRepository get _repo => ref.read(guardianRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _fetch(silent: false);
    // Refresh every 10 s so countdowns follow the server, like the web.
    _poll = Timer.periodic(const Duration(seconds: 10), (_) => _fetch());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _fetch({bool silent = true}) async {
    final homeId = _homeId;
    if (homeId == null) {
      setState(() => _loading = false);
      return;
    }
    try {
      final rules = await _repo.list(homeId);
      if (mounted) setState(() => _rules = rules);
    } catch (_) {
      if (mounted && !silent) {
        showStudioAlert(
          context,
          'Không thể tải danh sách quy tắc giám hộ',
          success: false,
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _replace(GuardianRule updated) => setState(
    () => _rules = [for (final r in _rules) r.id == updated.id ? updated : r],
  );

  Future<void> _run(
    Future<GuardianRule> Function(String homeId) call,
    String Function(GuardianRule updated) success,
    String failure,
  ) async {
    final homeId = _homeId;
    if (homeId == null) return;
    try {
      final updated = await call(homeId);
      if (!mounted) return;
      _replace(updated);
      showStudioAlert(context, success(updated));
    } catch (e) {
      if (mounted) {
        showStudioAlert(context, _errorText(e, failure), success: false);
      }
    }
  }

  void _toggleEnabled(GuardianRule rule) => _run(
    (h) => _repo.setEnabled(h, rule.id, !rule.enabled),
    (u) => u.enabled ? 'Đã bật quy tắc' : 'Đã tắt quy tắc',
    'Lỗi khi cập nhật trạng thái',
  );

  void _toggleAway(GuardianRule rule) => _run(
    (h) => _repo.setParentAway(h, rule.id, !rule.parentAway),
    (u) => u.parentAway
        ? 'Đã bật chế độ Vắng nhà (Kích hoạt giám hộ)'
        : 'Đã chuyển sang chế độ Ở nhà (Tạm ngưng giám hộ)',
    'Lỗi khi đổi chế độ vắng nhà',
  );

  void _extend(GuardianRule rule) => _run(
    (h) => _repo.extend(h, rule.id, _extendMinutes),
    (_) => 'Đã gia hạn thêm $_extendMinutes phút',
    'Lỗi khi gia hạn',
  );

  void _unlock(GuardianRule rule) => _run(
    (h) => _repo.unlock(h, rule.id),
    (_) => 'Đã mở khóa thiết bị thành công',
    'Lỗi khi mở khóa',
  );

  Future<void> _delete(GuardianRule rule) async {
    final homeId = _homeId;
    if (homeId == null) return;
    final ok = await showStudioConfirm(
      context,
      title: 'Xóa quy tắc "${rule.name}"?',
      message: 'Quy tắc giám sát này sẽ ngừng áp dụng ngay.',
      confirmLabel: 'Xóa quy tắc',
      destructive: true,
    );
    if (!ok) return;
    try {
      await _repo.delete(homeId, rule.id);
      if (!mounted) return;
      setState(() => _rules = _rules.where((r) => r.id != rule.id).toList());
      showStudioAlert(context, 'Đã xóa quy tắc');
    } catch (e) {
      if (mounted) {
        showStudioAlert(
          context,
          _errorText(e, 'Lỗi khi xóa quy tắc'),
          success: false,
        );
      }
    }
  }

  Future<void> _openEditor([GuardianRule? rule]) async {
    final homeId = _homeId;
    if (homeId == null) return;
    final saved = await showGuardianEditor(
      context,
      initialRule: rule,
      onSave: (input) => rule == null
          ? _repo.create(homeId, input)
          : _repo.update(homeId, rule.id, input, enabled: rule.enabled),
    );
    if (saved == null || !mounted) return;
    setState(() {
      _rules = rule == null
          ? [saved, ..._rules]
          : [for (final r in _rules) r.id == saved.id ? saved : r];
    });
    showStudioAlert(
      context,
      rule == null ? 'Đã tạo quy tắc giám hộ mới' : 'Đã cập nhật quy tắc',
    );
  }

  void _openLogs(GuardianRule rule) {
    final homeId = _homeId;
    if (homeId == null) return;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: StudioColors.of(context).card,
      builder: (_) => Theme(
        data: studioTheme(context),
        child: _LogsSheet(rule: rule, logs: _repo.logs(homeId, rule.id)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final active = _rules.where((r) => r.enabled).length;
    final away = _rules.where((r) => r.parentAway).length;
    final locked = _rules.where((r) => r.isLocked).length;
    final visible = _rules.where((r) {
      if (_status == 'Đang bật' && !r.enabled) return false;
      if (_status == 'Đang tắt' && r.enabled) return false;
      if (_awayOnly && !r.parentAway) return false;
      return true;
    }).toList();
    final caption = _loading && _rules.isEmpty
        ? 'Đang tải quy tắc...'
        : '${_rules.length} quy tắc · $active đang bật · $away vắng nhà'
              '${locked > 0 ? ' · $locked đang khóa' : ''}';

    return StudioBackground(
      child: Builder(
        builder: (context) {
          final c = StudioColors.of(context);
          return Scaffold(
            backgroundColor: Colors.transparent,
            appBar: PreferredSize(
              preferredSize: const Size.fromHeight(68),
              child: SafeArea(
                bottom: false,
                child: GlassAppBar(
                  title: 'Giám hộ con trẻ',
                  subtitle: caption,
                  onBack: () => Navigator.of(context).maybePop(),
                  actions: [
                    StudioIconButton(
                      icon: LucideIcons.zap,
                      tooltip: 'Tự động hóa',
                      kind: StudioButtonKind.ghost,
                      onPressed: () => context.push('/automation-rules'),
                    ),
                  ],
                ),
              ),
            ),
            floatingActionButton: _rules.isEmpty
                ? null
                : FloatingActionButton.extended(
                    onPressed: _openEditor,
                    icon: const Icon(LucideIcons.plus),
                    label: const Text('Tạo quy tắc giám hộ'),
                  ),
            body: RefreshIndicator(
              onRefresh: _fetch,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                children: [
                  Text(
                    'Giới hạn thời gian con dùng TV, máy tính hoặc ổ cắm khi bố mẹ vắng nhà.',
                    style: TextStyle(fontSize: 13.5, color: c.muted),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final s in const ['Tất cả', 'Đang bật', 'Đang tắt'])
                        ChoiceChip(
                          label: Text(s),
                          selected: _status == s,
                          onSelected: (_) => setState(() => _status = s),
                        ),
                      ChoiceChip(
                        label: const Text('Mọi chế độ'),
                        selected: !_awayOnly,
                        onSelected: (_) => setState(() => _awayOnly = false),
                      ),
                      ChoiceChip(
                        label: const Text('Đang vắng nhà'),
                        selected: _awayOnly,
                        onSelected: (_) => setState(() => _awayOnly = true),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.only(top: 48),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (visible.isEmpty)
                    _empty(c)
                  else
                    for (final rule in visible)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _GuardianRuleCard(
                          rule: rule,
                          onEdit: () => _openEditor(rule),
                          onToggleEnabled: () => _toggleEnabled(rule),
                          onToggleAway: () => _toggleAway(rule),
                          onExtend: () => _extend(rule),
                          onUnlock: () => _unlock(rule),
                          onOpenLogs: () => _openLogs(rule),
                          onDelete: () => _delete(rule),
                        ),
                      ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _empty(StudioColors c) {
    final none = _rules.isEmpty;
    return Padding(
      padding: const EdgeInsets.only(top: 40),
      child: Column(
        children: [
          StudioIconTile(icon: none ? LucideIcons.shield : LucideIcons.search),
          const SizedBox(height: 12),
          Text(
            none ? 'Chưa có quy tắc giám hộ nào' : 'Chưa có quy tắc phù hợp',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: c.text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            none
                ? 'Đặt hạn mức dùng TV, máy tính hoặc ổ cắm cho con khi bố mẹ vắng nhà. Hết giờ, HESTA tự ngắt nguồn và chặn bật lại.'
                : 'Thử đổi bộ lọc trạng thái hoặc chế độ.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, color: c.muted),
          ),
          const SizedBox(height: 14),
          if (none)
            StudioButton(
              icon: LucideIcons.plus,
              label: 'Tạo quy tắc đầu tiên',
              onPressed: _openEditor,
            )
          else
            StudioButton(
              label: 'Xóa bộ lọc',
              kind: StudioButtonKind.outline,
              onPressed: () => setState(() {
                _status = 'Tất cả';
                _awayOnly = false;
              }),
            ),
        ],
      ),
    );
  }
}

class _GuardianRuleCard extends StatefulWidget {
  const _GuardianRuleCard({
    required this.rule,
    required this.onEdit,
    required this.onToggleEnabled,
    required this.onToggleAway,
    required this.onExtend,
    required this.onUnlock,
    required this.onOpenLogs,
    required this.onDelete,
  });

  final GuardianRule rule;
  final VoidCallback onEdit;
  final VoidCallback onToggleEnabled;
  final VoidCallback onToggleAway;
  final VoidCallback onExtend;
  final VoidCallback onUnlock;
  final VoidCallback onOpenLogs;
  final VoidCallback onDelete;

  @override
  State<_GuardianRuleCard> createState() => _GuardianRuleCardState();
}

class _GuardianRuleCardState extends State<_GuardianRuleCard> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(_GuardianRuleCard old) {
    super.didUpdateWidget(old);
    _syncTimer();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  /// Ticks every second only while a session is counting down.
  void _syncTimer() {
    if (widget.rule.isCounting) {
      _tick ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    } else {
      _tick?.cancel();
      _tick = null;
    }
  }

  int get _remaining {
    final expires = widget.rule.sessionExpiresAt;
    if (expires == null) return widget.rule.remainingSeconds;
    final left = expires.difference(DateTime.now()).inMilliseconds / 1000;
    return left <= 0 ? 0 : left.round();
  }

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    final rule = widget.rule;
    final trigger =
        '${rule.cameraDeviceName != null ? 'Camera ${rule.cameraDeviceName} thấy bố mẹ vắng nhà' : 'Khi bố mẹ báo vắng nhà'}'
        ' · tối đa ${rule.allowedDurationMinutes} phút';
    final devices = rule.targetDevices;
    final dot = rule.isLocked
        ? c.danger
        : rule.enabled
        ? c.on
        : c.off;

    return StudioCard(
      onTap: widget.onEdit,
      color: rule.enabled ? null : c.soft,
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            button: true,
            label: 'Quy tắc giám hộ ${rule.name}',
            excludeSemantics: true,
            child: Text(
              rule.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: c.text,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${rule.enabled ? 'Đang bật' : 'Đang tắt'} · ${rule.parentAway ? 'Bố mẹ vắng nhà' : 'Bố mẹ ở nhà'}',
                  style: TextStyle(fontSize: 12.5, color: c.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(LucideIcons.shield, size: 16, color: c.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  trigger,
                  style: TextStyle(fontSize: 13, color: c.text),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (devices.isEmpty)
                StudioTag(label: 'Thiếu thiết bị', color: c.danger)
              else ...[
                for (final d in devices.take(_maxNodes))
                  StudioTag(label: d.name, icon: LucideIcons.power),
                if (devices.length > _maxNodes)
                  StudioTag(label: '+${devices.length - _maxNodes}'),
              ],
              if (rule.status == GuardianStatus.countdown)
                StudioTag(label: 'Còn ${_mmss(_remaining)}', color: c.accent),
              if (rule.status == GuardianStatus.warning)
                StudioTag(
                  label: 'Sắp hết giờ · ${_mmss(_remaining)}',
                  color: c.warn,
                ),
              if (rule.isLocked) StudioTag(label: 'Đã khóa', color: c.danger),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              if (rule.isLocked)
                StudioButton(
                  icon: LucideIcons.lock,
                  label: 'Mở khóa',
                  kind: StudioButtonKind.outline,
                  small: true,
                  onPressed: widget.onUnlock,
                )
              else
                Tooltip(
                  message: rule.parentAway
                      ? 'Tạm ngưng giám hộ vì bố mẹ đã về'
                      : 'Bắt đầu giám hộ khi bố mẹ ra ngoài',
                  child: StudioButton(
                    icon: rule.parentAway
                        ? LucideIcons.house
                        : LucideIcons.shield,
                    label: rule.parentAway ? 'Đã về nhà' : 'Vắng nhà',
                    kind: StudioButtonKind.outline,
                    small: true,
                    onPressed: widget.onToggleAway,
                  ),
                ),
              const Spacer(),
              Tooltip(
                message: rule.enabled ? 'Tắt quy tắc' : 'Bật quy tắc',
                child: Semantics(
                  label: rule.enabled
                      ? 'Tắt quy tắc ${rule.name}'
                      : 'Bật quy tắc ${rule.name}',
                  child: Switch(
                    value: rule.enabled,
                    onChanged: (_) => widget.onToggleEnabled(),
                  ),
                ),
              ),
              PopupMenuButton<VoidCallback>(
                tooltip: 'Thao tác khác',
                icon: Icon(LucideIcons.ellipsisVertical, color: c.muted),
                onSelected: (fn) => fn(),
                itemBuilder: (_) => [
                  _item(LucideIcons.pencil, 'Chỉnh sửa', widget.onEdit, c),
                  if (rule.isCounting || rule.isLocked)
                    _item(
                      LucideIcons.clock,
                      'Cho thêm $_extendMinutes phút',
                      widget.onExtend,
                      c,
                    ),
                  if (rule.isLocked)
                    _item(
                      LucideIcons.house,
                      rule.parentAway
                          ? 'Đánh dấu đã về nhà'
                          : 'Bật chế độ vắng nhà',
                      widget.onToggleAway,
                      c,
                    ),
                  _item(LucideIcons.clock, 'Xem nhật ký', widget.onOpenLogs, c),
                  const PopupMenuDivider(),
                  _item(
                    LucideIcons.trash2,
                    'Xóa quy tắc',
                    widget.onDelete,
                    c,
                    danger: true,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  PopupMenuItem<VoidCallback> _item(
    IconData icon,
    String label,
    VoidCallback onTap,
    StudioColors c, {
    bool danger = false,
  }) => PopupMenuItem(
    value: onTap,
    child: Row(
      children: [
        Icon(icon, size: 18, color: danger ? c.danger : c.muted),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(color: danger ? c.danger : c.text)),
      ],
    ),
  );
}

class _LogsSheet extends StatelessWidget {
  const _LogsSheet({required this.rule, required this.logs});

  final GuardianRule rule;
  final Future<List<GuardianLog>> logs;

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    String two(int n) => n.toString().padLeft(2, '0');
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Nhật ký giám hộ',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: c.text,
                ),
              ),
              Text(rule.name, style: TextStyle(color: c.muted)),
              const SizedBox(height: 12),
              Flexible(
                child: FutureBuilder<List<GuardianLog>>(
                  future: logs,
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done) {
                      return Text(
                        'Đang tải nhật ký...',
                        style: TextStyle(color: c.muted),
                      );
                    }
                    if (snap.hasError) {
                      return Text(
                        'Không thể tải nhật ký',
                        style: TextStyle(color: c.danger),
                      );
                    }
                    final items = snap.data ?? const [];
                    if (items.isEmpty) {
                      return Text(
                        'Chưa có sự kiện nào.',
                        style: TextStyle(color: c.muted),
                      );
                    }
                    return ListView.separated(
                      shrinkWrap: true,
                      itemCount: items.length,
                      separatorBuilder: (_, _) => Divider(color: c.border),
                      itemBuilder: (_, i) {
                        final log = items[i];
                        final t = log.recordedAt;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    log.eventType,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: c.accent,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${two(t.hour)}:${two(t.minute)}:${two(t.second)} ${two(t.day)}/${two(t.month)}/${t.year}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: c.faint,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              log.message,
                              style: TextStyle(fontSize: 13.5, color: c.text),
                            ),
                          ],
                        );
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              StudioButton(
                label: 'Đóng',
                kind: StudioButtonKind.outline,
                expand: true,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
