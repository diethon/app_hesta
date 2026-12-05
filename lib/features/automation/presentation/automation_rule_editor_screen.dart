// Trình soạn quy tắc IF/THEN — bản Flutter của RuleEditorPanel trên web.
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons_500.dart';

import '../../../core/network/error_mapper.dart';
import '../../../core/utils/time_format.dart';
import '../../../core/widgets/glass/glass_app_bar.dart';
import '../../../core/widgets/glass/glass_toggle.dart';
import '../../../core/widgets/studio.dart';
import '../../devices/data/device_providers.dart';
import '../../devices/domain/device.dart';
import '../../groups/domain/device_group.dart';
import '../../home/data/home_providers.dart';
import '../../recommendation/data/recommendation_providers.dart';
import '../../recommendation/domain/recommendation_models.dart';
import '../../rooms/data/room_providers.dart';
import '../../scene/data/scene_providers.dart';
import '../../scene/domain/scene.dart';
import '../data/automation_providers.dart';
import '../domain/automation_models.dart';
import '../domain/rule_options.dart';
import 'rule_editor_parts.dart';

class AutomationRuleEditorScreen extends ConsumerStatefulWidget {
  const AutomationRuleEditorScreen({
    this.rule,
    this.openHistory = false,
    this.recommendation,
    super.key,
  });

  final AutomationRule? rule;

  /// Tạo mới từ gợi ý (như web "Chi tiết"): điền sẵn, lưu = chấp nhận gợi ý với quy tắc đã sửa.
  final Recommendation? recommendation;

  /// Mở thẳng tab "Lịch sử" (menu "Xem lịch sử" ở danh sách).
  final bool openHistory;

  @override
  ConsumerState<AutomationRuleEditorScreen> createState() =>
      _AutomationRuleEditorScreenState();
}

class _AutomationRuleEditorScreenState
    extends ConsumerState<AutomationRuleEditorScreen> {
  late final TextEditingController _name;
  late final TextEditingController _desc;
  late bool _showDesc;
  // Description text that came from a template; dropped if the trigger type changes and it is untouched.
  String? _templateDesc;
  late String _trigger;
  late bool _enabled;
  late List<RuleCondition> _conditions;
  late List<RuleAction> _actions;

  /// Chỉ chạy khi điều kiện đúng liên tục bấy nhiêu giây (0 = chạy ngay).
  late int _hold;
  List<RuleSchedule> _schedules = [];
  late String _logicalOp;
  late bool _mixedOps;
  bool _loadingSchedules = false;
  bool _saving = false;
  late bool _showTemplates;
  late int _tab;

  /// Wizard: 0 = Khi nào, 1 = Làm gì, 2 = Xem lại & lưu.
  int _step = 0;

  /// Bước xa nhất đã tới; chỉ cho bấm nhảy tới các bước này.
  late int _reached;
  int? _openCond;
  int? _openAct;
  String _snapshot = '';

  bool get _isEdit => widget.rule != null;

  @override
  void initState() {
    super.initState();
    final r = widget.rule;
    _name = TextEditingController(text: r?.name ?? '');
    _desc = TextEditingController(text: r?.description ?? '');
    _showDesc = (r?.description ?? '').isNotEmpty;
    _trigger = r?.triggerType.toUpperCase() ?? 'SENSOR';
    _enabled = r?.enabled ?? true;
    _conditions = [...?r?.conditions]
      ..sort((a, b) => a.order.compareTo(b.order));
    _actions = [...?r?.actions]..sort((a, b) => a.order.compareTo(b.order));
    _hold = r?.holdSeconds ?? 0;
    // Điều kiện đầu không nối với gì nên lấy toán tử của điều kiện thứ 2 (giống ruleToDraft).
    final ops = _conditions
        .skip(1)
        .map((c) => c.logicalOperator.toUpperCase())
        .toSet();
    _logicalOp = ops.length == 1 ? ops.first : 'AND';
    _mixedOps = ops.length > 1;
    _showTemplates = r == null;
    _tab = widget.openHistory && r != null ? 1 : 0;
    _reached = r == null ? 0 : 2;
    _name.addListener(() => setState(() {}));
    _desc.addListener(() => setState(() {}));
    if (r != null && _trigger == 'SCHEDULE') _loadSchedules(r.id);
    final rec = widget.recommendation;
    if (r == null && rec != null) _prefillFrom(rec);
    _snapshot = _draftJson();
  }

  /// Giống web RuleEditorPanel khi mở từ gợi ý.
  void _prefillFrom(Recommendation rec) {
    final action = rec.proposedAction.action;
    final time = displayTime(rec.triggerCondition.time);
    final verb = switch (action) {
      'TURN_ON' => 'Bật',
      'TURN_OFF' => 'Tắt',
      _ => action,
    };
    // Thông số học được chỉ dùng khi bật; "power" đã nằm trong hành động (giống backend).
    final kept = action == 'TURN_ON'
        ? {
            for (final e in rec.proposedAction.parameters.entries)
              if (e.key.toLowerCase() != 'power') e.key: e.value,
          }
        : <String, dynamic>{};
    _name.text = '$verb ${rec.deviceName ?? 'thiết bị'} $time';
    _desc.text = rec.explanation;
    _showDesc = true;
    _trigger = 'SCHEDULE';
    _actions = [
      RuleAction(
        deviceId: rec.proposedAction.deviceId,
        deviceName: rec.deviceName,
        action: action,
        parameters: kept,
      ),
    ];
    _schedules = [
      RuleSchedule(
        time: formatHms(rec.triggerCondition.time),
        repeatDays: rec.triggerCondition.repeatDays,
      ),
    ];
    _showTemplates = false;
    _reached = 2;
    _step = 2;
  }

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _loadSchedules(String ruleId) async {
    final homeId = ref.read(currentHomeIdProvider);
    if (homeId == null) return;
    setState(() => _loadingSchedules = true);
    try {
      final list = await ref
          .read(automationRepositoryProvider)
          .getSchedules(homeId, ruleId);
      if (!mounted) return;
      setState(() => _schedules = list);
      _snapshot = _draftJson();
    } catch (_) {
      // Không tải được giờ chạy: để trống, người dùng vẫn thấy cảnh báo "Thêm ít nhất 1 giờ chạy".
    } finally {
      if (mounted) setState(() => _loadingSchedules = false);
    }
  }

  // ── Dữ liệu gửi đi ──

  List<RuleCondition> get _payloadConditions => _trigger == 'SCHEDULE'
      ? const []
      : [
          for (final (i, c) in _conditions.indexed)
            c.copyWith(order: i, logicalOperator: _logicalOp),
        ];

  List<RuleAction> get _payloadActions => [
    for (final (i, a) in _actions.indexed) a.copyWith(order: i),
  ];

  String _draftJson() => jsonEncode({
    'n': _name.text.trim(),
    'd': _desc.text.trim(),
    't': _trigger,
    'e': _enabled,
    'c': _payloadConditions.map((c) => c.toJson()).toList(),
    'a': _payloadActions.map((a) => a.toJson()).toList(),
    'h': _payloadHold,
    's': _trigger == 'SCHEDULE'
        ? _schedules.map((s) => s.toJson()).toList()
        : [],
  });

  int get _payloadHold => _trigger == 'SCHEDULE' ? 0 : _hold;

  bool get _dirty => !_showTemplates && _draftJson() != _snapshot;

  String? get _error => _validate(name: _name.text);

  /// Lỗi chặn từng bước của wizard: bước 1 bỏ qua hành động, bước 1–2 bỏ qua tên.
  String? _stepError(int step) => switch (step) {
    0 => _validate(skipActions: true),
    1 => _validate(),
    _ => _error,
  };

  String? _validate({String name = '-', bool skipActions = false}) =>
      _validateDraft(name: name, skipActions: skipActions) ??
      findRuleConflict(_conditions, skipActions ? const [] : _actions);

  String? _validateDraft({required String name, required bool skipActions}) =>
      validateRuleDraft(
        name: name,
        triggerType: _trigger,
        conditions: [
          for (final c in _conditions)
            (
              deviceId: c.deviceId,
              groupId: c.groupId,
              expectedValue: c.expectedValue,
            ),
        ],
        actions: skipActions
            ? const [
                (
                  action: 'TURN_ON',
                  deviceId: '-',
                  sceneId: null,
                  groupId: null,
                  seconds: null,
                ),
              ]
            : [
                for (final a in _actions)
                  (
                    action: a.action,
                    deviceId: a.deviceId,
                    sceneId: a.sceneId,
                    groupId: a.groupId,
                    seconds: a.parameters['seconds'],
                  ),
              ],
        activeScheduleCount: _schedules.where((s) => s.active).length,
      );

  void _goTo(int step) {
    setState(() {
      // Tên gợi ý từ hành động đầu tiên, người dùng vẫn sửa được.
      if (step == 2 && _name.text.trim().isEmpty) _name.text = _suggestName();
      _step = step;
      if (step > _reached) _reached = step;
    });
  }

  String _suggestName() {
    final a = _actions.where((a) => a.action != kDelayAction).firstOrNull;
    if (a == null) return '';
    final scene = _scenes.where((s) => s.id == a.sceneId).firstOrNull;
    final text = capitalize(actionSentence(a, _device(a.deviceId), scene));
    return text.length > 40 ? text.substring(0, 40).trimRight() : text;
  }

  // ── Thao tác ──

  List<Device> get _devices =>
      ref.read(devicesControllerProvider).valueOrNull ?? const [];
  List<Scene> get _scenes =>
      ref.read(scenesListProvider).valueOrNull ?? const [];
  Map<String, String> get _roomNames => {
    for (final r in ref.read(roomsProvider)) r.id: r.name,
  };

  Device? _device(String? id) => _devices.where((d) => d.id == id).firstOrNull;
  List<DeviceGroup> get _groups =>
      ref.read(automationGroupsProvider).valueOrNull ?? const [];

  Future<DeviceGroup?> _pickGroup(String? selectedId) async {
    final groups = _groups;
    if (groups.isEmpty) {
      showStudioAlert(
        context,
        'Nhà chưa có nhóm thiết bị. Tạo nhóm ở trang Thiết bị.',
        success: false,
      );
      return null;
    }
    return showGroupPicker(context, groups: groups, selectedId: selectedId);
  }

  Future<void> _pickConditionGroup(int i) async {
    final g = await _pickGroup(_conditions[i].groupId);
    if (g == null || !mounted) return;
    setState(
      () => _conditions[i] = _conditions[i].copyWith(
        clearDevice: true,
        groupId: g.id,
        groupName: g.name,
      ),
    );
  }

  Future<void> _pickActionGroup(int i) async {
    final g = await _pickGroup(_actions[i].groupId);
    if (g == null || !mounted) return;
    setState(
      () =>
          _actions[i] = _actions[i].copyWith(groupId: g.id, groupName: g.name),
    );
  }

  List<Device> _membersOf(String? groupId) {
    final ids =
        _groups.where((g) => g.id == groupId).firstOrNull?.deviceIds ??
        const [];
    return _devices.where((d) => ids.contains(d.id)).toList();
  }

  void _applyTemplate(AutomationTemplate? t) {
    final devices = _devices;
    Device? firstOf(String type) =>
        devices.where((d) => deviceTypeCode(d).contains(type)).firstOrNull;
    setState(() {
      _showTemplates = false;
      _step = 0;
      _reached = 0;
      _schedules = [];
      if (t == null) {
        _trigger = 'SENSOR';
        _conditions = [];
        _actions = [];
        _snapshot = _draftJson();
        return;
      }
      _name.text = t.name;
      _desc.text = t.description;
      _templateDesc = t.description;
      _showDesc = true;
      _trigger = t.triggerType;
      switch (t.id) {
        case 'motion-light':
          final sensor = devices
              .where(
                (d) =>
                    isSensorDevice(d) &&
                    attributesFor(d).any((a) => a.key == 'motion'),
              )
              .firstOrNull;
          _conditions = [
            RuleCondition(
              deviceId: sensor?.id,
              attribute: 'motion',
              operator: 'EQ',
              expectedValue: true,
            ),
          ];
        case 'door-ac':
          _conditions = [
            const RuleCondition(
              attribute: 'eventType',
              operator: 'EQ',
              expectedValue: 'EVENT',
            ),
          ];
        default:
          _conditions = [];
          _schedules = [const RuleSchedule(time: '18:00')];
      }
      final target = t.id == 'door-ac' ? firstOf('AC') : firstOf('LIGHT');
      _actions = [
        RuleAction(
          deviceId: target?.id,
          deviceName: target?.name,
          action: t.action,
        ),
      ];
      _openAct = target == null ? 0 : null;
      _openCond = _trigger == 'SENSOR' && _conditions.first.deviceId == null
          ? 0
          : null;
      // Mẫu chưa lưu cũng tính là thay đổi, để "Đóng" hỏi lại.
      _snapshot = '';
    });
  }

  void _setTrigger(String t) {
    if (_isEdit || t == _trigger) return;
    setState(() {
      _trigger = t;
      _openCond = null;
      if (_templateDesc != null && _desc.text == _templateDesc) {
        _desc.clear();
        _showDesc = false;
      }
      _templateDesc = null;
      if (t == 'EVENT') {
        _conditions = [
          const RuleCondition(
            attribute: 'eventType',
            operator: 'EQ',
            expectedValue: 'MOTION_DETECTED',
          ),
        ];
      } else {
        _conditions = [];
      }
    });
  }

  Future<void> _pickConditionDevice(int i) async {
    final cond = _conditions[i];
    final d = await showDevicePicker(
      context,
      devices: _devices,
      roomNames: _roomNames,
      // Cảm biến, hoặc đèn/ổ cắm… để chạy khi chúng bật / tắt.
      mode: DevicePickMode.all,
      title: 'Chọn thiết bị nguồn',
      selectedId: cond.deviceId,
    );
    if (d == null) return;
    final attrs = attributesFor(d);
    final keep = attrs.any((a) => a.key == cond.attribute.toLowerCase());
    final attr = keep ? null : attrs.first;
    setState(() {
      _conditions[i] = cond.copyWith(
        deviceId: d.id,
        operator: attr?.isBool == true ? 'EQ' : null,
        attribute: attr?.key,
        expectedValue: attr == null
            ? null
            : attr.isBool
            ? true
            : attr.key == 'temperature'
            ? 28
            : attr.key == 'humidity'
            ? 60
            : 100,
      );
    });
  }

  Future<void> _pickActionDevice(int i) async {
    final act = _actions[i];
    final d = await showDevicePicker(
      context,
      devices: _devices,
      roomNames: _roomNames,
      mode: DevicePickMode.actionableOnly,
      title: 'Chọn thiết bị điều khiển',
      selectedId: act.deviceId,
    );
    if (d == null) return;
    final options = deviceActions(d);
    final keep = options.any((o) => o.code == act.action);
    setState(() {
      _actions[i] = act.copyWith(
        deviceId: d.id,
        deviceName: d.name,
        action: keep ? null : options.first.code,
        parameters: keep ? null : defaultParamsFor(options.first.code),
      );
    });
  }

  Future<void> _pickActionScene(int i) async {
    final act = _actions[i];
    final s = await showScenePicker(
      context,
      scenes: _scenes,
      selectedId: act.sceneId,
    );
    if (s == null) return;
    setState(
      () => _actions[i] = act.copyWith(sceneId: s.id, sceneName: s.name),
    );
  }

  Future<void> _pickEvent() async {
    final current = _conditions.firstOrNull;
    final code = await showEventPicker(
      context,
      selected: '${current?.expectedValue ?? ''}',
    );
    if (code == null) return;
    setState(() {
      _conditions = [
        (current ??
                const RuleCondition(
                  attribute: 'eventType',
                  operator: 'EQ',
                  expectedValue: '',
                ))
            .copyWith(
              attribute: 'eventType',
              operator: 'EQ',
              expectedValue: code,
            ),
      ];
    });
  }

  Future<void> _pickEventSource() async {
    final current = _conditions.firstOrNull;
    if (current == null) return;
    final d = await showDevicePicker(
      context,
      devices: _devices,
      roomNames: _roomNames,
      mode: DevicePickMode.all,
      title: 'Chọn thiết bị phát sinh sự kiện',
      selectedId: current.deviceId,
    );
    if (d != null) {
      setState(() => _conditions[0] = current.copyWith(deviceId: d.id));
    }
  }

  void _moveAction(int from, int to) => setState(() {
    final a = _actions.removeAt(from);
    _actions.insert(to, a);
    if (_openAct == from) _openAct = to;
  });

  Future<bool> _confirm(
    String title,
    String body,
    String ok, {
    bool danger = false,
    String cancel = 'Hủy',
  }) async {
    return showStudioConfirm(
      context,
      title: title,
      message: body,
      confirmLabel: ok,
      cancelLabel: cancel,
      destructive: danger,
    );
  }

  Future<void> _close() async {
    if (_dirty &&
        !await _confirm(
          'Bỏ thay đổi?',
          'Bạn có các thay đổi chưa được lưu trong quy tắc này. Bạn có chắc chắn muốn thoát mà không lưu?',
          'Bỏ thay đổi',
          cancel: 'Tiếp tục chỉnh sửa',
          danger: true,
        )) {
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final rule = widget.rule!;
    if (!await _confirm(
      'Xóa quy tắc tự động',
      'Bạn có chắc chắn muốn xóa quy tắc “${rule.name}”? Hành động này không thể hoàn tác.',
      'Xóa quy tắc',
      danger: true,
    )) {
      return;
    }
    final deleted = await ref
        .read(automationRulesListProvider.notifier)
        .deleteRule(rule.id);
    if (!mounted) return;
    if (!deleted) {
      showStudioAlert(context, 'Không thể xóa quy tắc', success: false);
      return;
    }
    Navigator.of(context).pop(true);
    showStudioAlert(context, 'Đã xóa quy tắc');
  }

  Future<void> _duplicate() async {
    try {
      await ref
          .read(automationRulesListProvider.notifier)
          .duplicateRule(widget.rule!);
      if (mounted) {
        Navigator.of(context).pop(true);
        showStudioAlert(
          context,
          'Đã nhân bản quy tắc\nĐã tạo bản sao cho “${widget.rule!.name}”',
        );
      }
    } catch (e) {
      if (mounted) {
        showStudioAlert(context, 'Không thể nhân bản quy tắc', success: false);
      }
    }
  }

  /// The backend's message when it sent one (the web shows err.message), else null.
  String? _reason(Object e) =>
      e is DioException ? readBackendError(e.response?.data).message : null;

  Future<void> _save() async {
    if (_error != null) return;
    final homeId = ref.read(currentHomeIdProvider);
    if (homeId == null) {
      showStudioAlert(
        context,
        'Vui lòng chọn ngôi nhà trước khi lưu.',
        success: false,
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final repo = ref.read(automationRepositoryProvider);
      final desc = _desc.text.trim();
      final schedules = _trigger == 'SCHEDULE'
          ? _schedules.map((s) => s.toJson()).toList()
          : null;
      if (_isEdit) {
        await repo.updateRule(
          homeId,
          widget.rule!.id,
          name: _name.text.trim(),
          description: desc.isEmpty ? null : desc,
          triggerType: _trigger,
          enabled: _enabled,
          conditions: _payloadConditions,
          actions: _payloadActions,
          schedules: schedules,
          holdSeconds: _payloadHold,
        );
      } else if (widget.recommendation case final rec?) {
        await repo.approveRecommendation(
          homeId,
          rec.id,
          name: _name.text.trim(),
          description: desc.isEmpty ? null : desc,
          triggerType: _trigger,
          enabled: _enabled,
          conditions: _payloadConditions,
          actions: _payloadActions,
          schedules: schedules,
          holdSeconds: _payloadHold,
        );
        ref.invalidate(recommendationsListProvider);
      } else {
        await repo.createRule(
          homeId,
          name: _name.text.trim(),
          description: desc.isEmpty ? null : desc,
          triggerType: _trigger,
          enabled: _enabled,
          conditions: _payloadConditions,
          actions: _payloadActions,
          schedules: schedules,
          holdSeconds: _payloadHold,
        );
      }
      await ref.read(automationRulesListProvider.notifier).refresh();
      if (mounted) {
        Navigator.of(context).pop(true);
        showStudioAlert(
          context,
          _isEdit ? 'Đã cập nhật quy tắc' : 'Đã tạo quy tắc thành công',
        );
      }
    } catch (e) {
      if (mounted) {
        showStudioAlert(
          context,
          _reason(e) ?? 'Không thể lưu quy tắc',
          success: false,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ── Giao diện ──

  @override
  Widget build(BuildContext context) {
    // Theo dõi để danh sách thiết bị/kịch bản/phòng có dữ liệu khi mở bảng chọn.
    final devices =
        ref.watch(devicesControllerProvider).valueOrNull ?? const <Device>[];
    final scenes = ref.watch(scenesListProvider).valueOrNull ?? const <Scene>[];
    final rooms = {for (final r in ref.watch(roomsProvider)) r.id: r.name};
    ref.watch(automationGroupsProvider); // tải sẵn để bảng chọn nhóm có dữ liệu

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: StudioBackground(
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
                    title: _showTemplates
                        ? 'Tạo quy tắc'
                        : (_isEdit ? 'Chỉnh sửa quy tắc' : 'Quy tắc mới'),
                    subtitle: _isEdit
                        ? '${switch (_trigger) {
                            'SENSOR' => 'Cảm biến',
                            'EVENT' => 'Sự kiện',
                            _ => 'Lịch giờ',
                          }} · ${_enabled ? 'Đang bật' : 'Đang tắt'}'
                        : null,
                    onBack: _close,
                    actions: [
                      if (_isEdit)
                        PopupMenuButton<VoidCallback>(
                          tooltip: 'Thao tác khác',
                          icon: Icon(LucideIcons500.ellipsis, color: c.text),
                          onSelected: (fn) => fn(),
                          itemBuilder: (ctx) => [
                            menuItem(
                              ctx,
                              LucideIcons500.copy,
                              'Nhân bản',
                              _duplicate,
                            ),
                            menuItem(
                              ctx,
                              LucideIcons500.trash2,
                              'Xóa quy tắc',
                              _delete,
                              danger: true,
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              body: _showTemplates
                  ? ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                      children: [
                        TemplateGrid(
                          items: [
                            for (final t in automationTemplates)
                              (
                                icon: t.icon,
                                name: t.name,
                                description: t.description,
                              ),
                          ],
                          onSelect: (i) =>
                              _applyTemplate(automationTemplates[i]),
                          onBlank: () => _applyTemplate(null),
                          subtitle:
                              'Chọn một mẫu có sẵn hoặc bắt đầu với quy tắc trống',
                          blankTitle: 'Tạo quy tắc trống',
                          blankDescription:
                              'Tự thiết lập điều kiện và hành động tùy ý',
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        if (_isEdit)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                            child: SegmentedButton<int>(
                              showSelectedIcon: false,
                              segments: const [
                                ButtonSegment(
                                  value: 0,
                                  label: Text('Thiết lập'),
                                ),
                                ButtonSegment(value: 1, label: Text('Lịch sử')),
                              ],
                              selected: {_tab},
                              onSelectionChanged: (s) =>
                                  setState(() => _tab = s.first),
                            ),
                          ),
                        if (_tab == 0)
                          _StepBar(
                            current: _step,
                            reached: _reached,
                            onTap: _goTo,
                          ),
                        Expanded(
                          child: _tab == 1
                              ? _History(
                                  ruleId: widget.rule!.id,
                                  actionCount: widget.rule!.actions.length,
                                )
                              : ListView(
                                  key: ValueKey('step$_step'),
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    4,
                                    16,
                                    32,
                                  ),
                                  children: switch (_step) {
                                    0 => _stepWhen(c, rooms),
                                    1 => _stepDo(scenes, rooms),
                                    _ => _stepReview(c, devices, scenes),
                                  },
                                ),
                        ),
                      ],
                    ),
              bottomNavigationBar: _showTemplates || _tab == 1
                  ? null
                  : _footer(c),
            );
          },
        ),
      ),
    );
  }

  List<Widget> _stepWhen(StudioColors c, Map<String, String> rooms) {
    const triggers = [
      (
        'SENSOR',
        LucideIcons500.radio,
        'Theo cảm biến',
        'VD: có người đi qua, nhiệt độ trên 30°C',
      ),
      (
        'EVENT',
        LucideIcons500.zap,
        'Khi có sự kiện',
        'VD: cửa được mở, chuông cửa reo',
      ),
      (
        'SCHEDULE',
        LucideIcons500.clock,
        'Theo giờ hẹn',
        'VD: 18:00 mỗi ngày, 7:00 các ngày đi làm',
      ),
    ];
    return [
      _StepTitle(
        'Khi nào quy tắc sẽ chạy?',
        _isEdit
            ? 'Không thể đổi loại kích hoạt sau khi tạo. Hãy tạo quy tắc mới.'
            : 'Chọn một kiểu kích hoạt, rồi điền chi tiết bên dưới.',
      ),
      for (final (type, icon, title, hint) in triggers)
        if (!_isEdit || type == _trigger)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _ChoiceCard(
              icon: icon,
              title: title,
              hint: hint,
              selected: _trigger == type,
              onTap: _isEdit ? null : () => _setTrigger(type),
            ),
          ),
      const SizedBox(height: 12),
      ...switch (_trigger) {
        'SCHEDULE' => [
          ScheduleSection(
            schedules: _schedules,
            loading: _loadingSchedules,
            onChanged: (s) => setState(() => _schedules = s),
          ),
        ],
        'EVENT' => _eventView(c, rooms),
        _ => _sensorView(c, rooms),
      },
    ];
  }

  List<Widget> _stepDo(List<Scene> scenes, Map<String, String> rooms) {
    return [
      const _StepTitle(
        'Khi đó, nhà sẽ làm gì?',
        'Thêm một hoặc nhiều việc. Chúng chạy lần lượt từ trên xuống.',
      ),
      for (final (i, a) in _actions.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: ActionStepCard(
            key: ValueKey('act$i'),
            action: a,
            index: i,
            total: _actions.length,
            device: _device(a.deviceId),
            scene: scenes.where((s) => s.id == a.sceneId).firstOrNull,
            roomName: rooms[_device(a.deviceId)?.roomId],
            expanded: _openAct == i,
            onToggle: () => setState(() => _openAct = _openAct == i ? null : i),
            onChanged: (n) => setState(() => _actions[i] = n),
            onMoveUp: () => _moveAction(i, i - 1),
            onMoveDown: () => _moveAction(i, i + 1),
            onDuplicate: () => setState(() {
              _actions.insert(i + 1, a.copyWith());
              _openAct = i + 1;
            }),
            onDelete: () => setState(() {
              _actions.removeAt(i);
              _openAct = null;
            }),
            onPickDevice: () => _pickActionDevice(i),
            onPickScene: () => _pickActionScene(i),
            onPickGroup: () => _pickActionGroup(i),
            groupDevices: _membersOf(a.groupId),
          ),
        ),
      if (_actions.isNotEmpty) const SizedBox(height: 6),
      Text(
        _actions.isEmpty ? 'Chọn việc đầu tiên' : 'Thêm việc khác',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: StudioColors.of(context).muted,
        ),
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: _AddButton(
              icon: LucideIcons500.monitorSmartphone,
              label: 'Điều khiển thiết bị',
              onTap: () => setState(() {
                _actions.add(const RuleAction(action: 'TURN_ON'));
                _openAct = _actions.length - 1;
              }),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _AddButton(
              icon: LucideIcons500.sparkles,
              label: 'Chạy kịch bản',
              onTap: () => setState(() {
                _actions.add(const RuleAction(action: 'EXECUTE_SCENE'));
                _openAct = _actions.length - 1;
              }),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: _AddButton(
              icon: LucideIcons500.layoutGrid,
              label: 'Điều khiển cả nhóm',
              onTap: () {
                setState(() {
                  _actions.add(
                    const RuleAction(action: 'TURN_ON', groupId: ''),
                  );
                  _openAct = _actions.length - 1;
                });
                _pickActionGroup(_actions.length - 1);
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _AddButton(
              icon: LucideIcons500.hourglass,
              label: 'Chờ một lúc',
              onTap: () => setState(() {
                _actions.add(
                  const RuleAction(
                    action: kDelayAction,
                    parameters: {'seconds': 30},
                  ),
                );
                _openAct = _actions.length - 1;
              }),
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _stepReview(
    StudioColors c,
    List<Device> devices,
    List<Scene> scenes,
  ) {
    return [
      const _StepTitle(
        'Xem lại và đặt tên',
        'Kiểm tra câu mô tả bên dưới. Bấm vào bước 1 hoặc 2 ở trên để sửa.',
      ),
      RuleSummaryCard(
        triggerType: _trigger,
        conditions: _conditions,
        actions: _actions,
        devices: devices,
        scenes: scenes,
        schedules: _schedules,
        logicalOp: _logicalOp,
      ),
      const SizedBox(height: 20),
      TextField(
        controller: _name,
        maxLength: 40,
        decoration: const InputDecoration(
          labelText: 'Tên quy tắc',
          hintText: 'Nhập tên quy tắc (vd: Bật đèn khi về nhà)...',
        ),
      ),
      if (_showDesc)
        TextField(
          controller: _desc,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Mô tả',
            hintText: 'Mô tả mục đích hoặc ghi chú cho quy tắc này...',
          ),
        )
      else
        Align(
          alignment: Alignment.centerLeft,
          child: StudioButton(
            onPressed: () => setState(() => _showDesc = true),
            icon: LucideIcons500.plus,
            label: 'Thêm mô tả',
            kind: StudioButtonKind.ghost,
            small: true,
          ),
        ),
      const SizedBox(height: 12),
      StudioCard(
        padding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Kích hoạt quy tắc',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: c.text,
                    ),
                  ),
                  Text(
                    _enabled
                        ? 'Đang bật · Nhấn để tắt'
                        : 'Đang tắt · Nhấn để bật',
                    style: TextStyle(fontSize: 12.5, color: c.muted),
                  ),
                ],
              ),
            ),
            GlassToggle(
              activeColor: StudioColors.of(context).on,
              value: _enabled,
              onChanged: (v) => setState(() => _enabled = v),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _sensorView(StudioColors c, Map<String, String> rooms) {
    return [
      if (_conditions.length >= 2) ...[
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 'AND', label: Text('Tất cả điều kiện (VÀ)')),
            ButtonSegment(value: 'OR', label: Text('Bất kỳ điều kiện (HOẶC)')),
          ],
          selected: {_logicalOp},
          onSelectionChanged: (s) => setState(() {
            _logicalOp = s.first;
            _mixedOps = false;
          }),
        ),
        const SizedBox(height: 10),
      ],
      if (_mixedOps)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: StudioCard(
            color: c.warn.withValues(alpha: 0.08),
            borderColor: c.warn.withValues(alpha: 0.4),
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Quy tắc dùng điều kiện kết hợp nâng cao. Chọn lại VÀ/HOẶC sẽ áp dụng đồng nhất.',
                  style: TextStyle(fontSize: 13, color: c.text),
                ),
                const SizedBox(height: 8),
                StudioButton(
                  onPressed: () => setState(() => _mixedOps = false),
                  label:
                      'Áp dụng toán tử kết hợp (${_logicalOp == 'OR' ? 'HOẶC' : 'VÀ'})',
                  kind: StudioButtonKind.outline,
                  small: true,
                ),
              ],
            ),
          ),
        ),
      for (final (i, cond) in _conditions.indexed) ...[
        if (i > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Center(
              child: StudioTag(
                label: _logicalOp == 'OR' ? 'HOẶC' : 'VÀ',
                color: c.accent,
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: ConditionCard(
            key: ValueKey('cond$i'),
            condition: cond,
            device: _device(cond.deviceId),
            roomName: rooms[_device(cond.deviceId)?.roomId],
            expanded: _openCond == i,
            onToggle: () =>
                setState(() => _openCond = _openCond == i ? null : i),
            onChanged: (n) => setState(() => _conditions[i] = n),
            onDuplicate: () => setState(() {
              _conditions.insert(i + 1, cond.copyWith());
              _openCond = i + 1;
            }),
            onDelete: () => setState(() {
              _conditions.removeAt(i);
              _openCond = null;
            }),
            onPickDevice: () => _pickConditionDevice(i),
            onPickGroup: () => _pickConditionGroup(i),
          ),
        ),
      ],
      const SizedBox(height: 4),
      _AddButton(
        icon: LucideIcons500.plus,
        label: 'Thêm điều kiện',
        onTap: () => setState(() {
          _conditions.add(
            RuleCondition(
              attribute: 'temperature',
              operator: 'GT',
              expectedValue: 30,
              logicalOperator: _logicalOp,
            ),
          );
          _openCond = _conditions.length - 1;
        }),
      ),
      const SizedBox(height: 10),
      // Bỏ qua số đo chỉ vượt ngưỡng trong chốc lát.
      StudioCard(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                'Chỉ chạy khi điều kiện đúng liên tục',
                style: TextStyle(fontSize: 13.5, color: c.text),
              ),
              value: _hold > 0,
              onChanged: (on) => setState(() => _hold = on ? 60 : 0),
            ),
            if (_hold > 0) ...[
              DurationField(
                label: 'Đúng liên tục trong',
                seconds: _hold,
                max: kMaxHoldSeconds,
                onChanged: (s) => setState(() => _hold = s),
              ),
              const SizedBox(height: 4),
              Text(
                'Quy tắc chạy sau ${formatDuration(_hold)} nếu trong lúc đó điều kiện không bị sai.',
                style: TextStyle(fontSize: 12, color: c.faint),
              ),
            ],
          ],
        ),
      ),
    ];
  }

  List<Widget> _eventView(StudioColors c, Map<String, String> rooms) {
    final cond = _conditions.firstOrNull;
    final code = '${cond?.expectedValue ?? ''}';
    final known = systemEvents.where((e) => e.code == code).firstOrNull;
    final src = _device(cond?.deviceId);
    return [
      const FieldLabel('Sự kiện hệ thống'),
      PickerField(
        icon: known?.icon ?? LucideIcons500.zap,
        label: code.isEmpty
            ? 'Chọn sự kiện'
            : (known?.name ?? eventLabel(code)),
        caption: code.isEmpty
            ? 'Nhấn để chọn sự kiện kích hoạt'
            : (known?.description ?? 'Sự kiện khác'),
        hasError: code.isEmpty,
        onTap: _pickEvent,
      ),
      const SizedBox(height: 14),
      FieldLabel(
        'Chỉ khi từ thiết bị (tùy chọn)',
        trailing: src == null
            ? null
            : GestureDetector(
                onTap: () => setState(
                  () => _conditions[0] = cond!.copyWith(clearDevice: true),
                ),
                child: Text(
                  'Xóa chọn thiết bị',
                  style: TextStyle(fontSize: 12, color: c.danger),
                ),
              ),
      ),
      PickerField(
        icon: deviceIconFor(src),
        label: src?.name ?? 'Mọi thiết bị',
        caption: src == null ? 'Để trống = mọi thiết bị' : 'Thiết bị đã chọn',
        online: src == null ? null : src.status == DeviceStatus.online,
        onTap: _pickEventSource,
      ),
    ];
  }

  Widget _footer(StudioColors c) {
    final err = _stepError(_step);
    final last = _step == 2;
    final busy = _saving;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        decoration: BoxDecoration(
          color: c.card,
          border: Border(top: BorderSide(color: c.border)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (err != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Icon(LucideIcons500.info, size: 16, color: c.warn),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        err,
                        style: TextStyle(fontSize: 12.5, color: c.warn),
                      ),
                    ),
                  ],
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: StudioButton(
                    onPressed: busy
                        ? null
                        : _step == 0
                        ? _close
                        : () => _goTo(_step - 1),
                    label: _step == 0 ? 'Đóng' : 'Quay lại',
                    kind: StudioButtonKind.outline,
                    expand: true,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: StudioButton(
                    onPressed: err != null
                        ? null
                        : last
                        ? _save
                        : () => _goTo(_step + 1),
                    loading: busy,
                    icon: last ? LucideIcons500.check : null,
                    label: !last
                        ? 'Tiếp tục'
                        : busy
                        ? 'Đang lưu quy tắc...'
                        : _isEdit
                        ? 'Lưu quy tắc'
                        : 'Tạo quy tắc',
                    expand: true,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Thanh 3 bước của wizard; bấm vào bước đã qua để quay lại sửa.
class _StepBar extends StatelessWidget {
  const _StepBar({
    required this.current,
    required this.reached,
    required this.onTap,
  });

  final int current;
  final int reached;
  final ValueChanged<int> onTap;

  static const _labels = ['Khi nào', 'Làm gì', 'Xem lại'];

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Row(
        children: [
          for (final (i, label) in _labels.indexed) ...[
            if (i > 0)
              Expanded(
                child: Container(
                  height: 2,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  color: i <= reached ? c.accent : c.border,
                ),
              ),
            Semantics(
              button: i <= reached,
              selected: i == current,
              label: 'Bước ${i + 1}: $label',
              excludeSemantics: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: i <= reached && i != current ? () => onTap(i) : null,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 13,
                        backgroundColor: i == current
                            ? c.accent
                            : i <= reached
                            ? c.accentSoft
                            : c.soft,
                        child: i < current
                            ? Icon(
                                LucideIcons500.check,
                                size: 15,
                                color: c.accent,
                              )
                            : Text(
                                '${i + 1}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: i == current ? Colors.white : c.muted,
                                ),
                              ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: i == current
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: i == current ? c.text : c.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StepTitle extends StatelessWidget {
  const _StepTitle(this.title, this.hint);

  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: c.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(hint, style: TextStyle(fontSize: 13, color: c.muted)),
        ],
      ),
    );
  }
}

/// Thẻ chọn kiểu kích hoạt: icon, tên, ví dụ; viền xanh khi đang chọn.
class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.icon,
    required this.title,
    required this.hint,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String hint;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    return Semantics(
      selected: selected,
      child: StudioCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        color: selected ? c.accentSoft : null,
        borderColor: selected ? c.accent : null,
        child: Row(
          children: [
            StudioIconTile(icon: icon, size: 40, active: selected),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: c.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(hint, style: TextStyle(fontSize: 12.5, color: c.muted)),
                ],
              ),
            ),
            Icon(
              selected ? LucideIcons500.circleDot : LucideIcons500.circle,
              color: selected ? c.accent : c.faint,
            ),
          ],
        ),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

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

/// Same content as the web RuleHistoryPanel: status chips, test runs hidden unless
/// "Hiện lần kiểm tra", runs grouped by day, each run expandable to its steps.
class _History extends ConsumerStatefulWidget {
  const _History({required this.ruleId, required this.actionCount});

  final String ruleId;

  /// Fallback step count when a run has no detail (web: rule.actions.length).
  final int actionCount;

  @override
  ConsumerState<_History> createState() => _HistoryState();
}

class _HistoryState extends ConsumerState<_History> {
  static const _filters = [
    ('ALL', 'Tất cả'),
    ('SUCCESS', 'Thành công'),
    ('ERROR', 'Có lỗi'),
    ('SKIPPED', 'Đã bỏ qua'),
  ];

  String _filter = 'ALL';
  bool _showTests = false;
  String? _expandedId;

  bool _matches(AutomationExecution log) {
    if (!_showTests && log.isTest) return false;
    final status = log.status.toUpperCase();
    return switch (_filter) {
      'SUCCESS' => status == 'SUCCESS',
      'ERROR' => status == 'FAILED' || status == 'PARTIAL',
      'SKIPPED' => status == 'SKIPPED',
      _ => true,
    };
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String _dayLabel(DateTime d) {
    final now = DateTime.now();
    final day = DateTime(d.year, d.month, d.day);
    final today = DateTime(now.year, now.month, now.day);
    if (day == today) return 'Hôm nay';
    if (day == today.subtract(const Duration(days: 1))) return 'Hôm qua';
    return '${_two(d.day)}/${_two(d.month)}/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    final provider = automationRuleExecutionsProvider(widget.ruleId);
    return ref
        .watch(provider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Không thể tải lịch sử chạy quy tắc. Vui lòng thử lại.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.danger),
                ),
                const SizedBox(height: 8),
                StudioButton(
                  label: 'Thử lại',
                  kind: StudioButtonKind.outline,
                  small: true,
                  onPressed: () => ref.invalidate(provider),
                ),
              ],
            ),
          ),
          data: (all) {
            final logs = all.where(_matches).toList();
            final groups = <String, List<AutomationExecution>>{};
            for (final log in logs) {
              groups.putIfAbsent(_dayLabel(log.executedAt), () => []).add(log);
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final (id, label) in _filters)
                      ChoiceChip(
                        label: Text(label),
                        selected: _filter == id,
                        onSelected: (_) => setState(() => _filter = id),
                      ),
                  ],
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(
                    'Hiện lần kiểm tra',
                    style: TextStyle(fontSize: 13, color: c.muted),
                  ),
                  value: _showTests,
                  onChanged: (v) => setState(() => _showTests = v ?? false),
                ),
                if (logs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: Column(
                      children: [
                        Text(
                          all.isEmpty
                              ? 'Chưa có lần chạy nào cho quy tắc này.'
                              : 'Không có kết quả phù hợp với bộ lọc hiện tại.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: c.muted),
                        ),
                        if (all.isNotEmpty && _filter != 'ALL') ...[
                          const SizedBox(height: 8),
                          StudioButton(
                            label: 'Xóa bộ lọc',
                            kind: StudioButtonKind.ghost,
                            small: true,
                            onPressed: () => setState(() {
                              _filter = 'ALL';
                              _showTests = true;
                            }),
                          ),
                        ],
                      ],
                    ),
                  )
                else ...[
                  for (final MapEntry(key: day, value: items)
                      in groups.entries) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 12, bottom: 6),
                      child: Text(
                        day.toUpperCase(),
                        style: TextStyle(
                          fontSize: 11,
                          letterSpacing: 0.6,
                          fontWeight: FontWeight.w700,
                          color: c.faint,
                        ),
                      ),
                    ),
                    for (final log in items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _HistoryRow(
                          log: log,
                          actionCount: widget.actionCount,
                          expanded: _expandedId == log.id,
                          onTap: () => setState(
                            () => _expandedId = _expandedId == log.id
                                ? null
                                : log.id,
                          ),
                        ),
                      ),
                  ],
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Hiển thị tối đa 100 lần chạy gần nhất',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11, color: c.faint),
                    ),
                  ),
                ],
              ],
            );
          },
        );
  }
}

class _HistoryRow extends ConsumerWidget {
  const _HistoryRow({
    required this.log,
    required this.actionCount,
    required this.expanded,
    required this.onTap,
  });

  final AutomationExecution log;
  final int actionCount;
  final bool expanded;
  final VoidCallback onTap;

  static String _trigger(String? raw) => switch (raw?.toUpperCase()) {
    'SCHEDULE' => 'Lịch hẹn giờ',
    'SENSOR' => 'Dữ liệu cảm biến',
    'EVENT' => 'Sự kiện thiết bị',
    'MANUAL_OVERRIDE' => 'Ghi đè thủ công',
    _ => 'Tự động',
  };

  static String _actionName(AutomationStepResult step) {
    if (step.sceneId != null || step.action == 'EXECUTE_SCENE') {
      return 'Chạy kịch bản';
    }
    return switch (step.action) {
      'TURN_ON' => 'Bật thiết bị',
      'TURN_OFF' => 'Tắt thiết bị',
      'TOGGLE' => 'Đổi bật ⇄ tắt',
      'SET_BRIGHTNESS' => 'Đặt độ sáng',
      'SET_COLOR' => 'Đổi màu đèn',
      'SET_TEMPERATURE' => 'Đặt nhiệt độ',
      'SET_SPEED' => 'Đặt tốc độ quạt',
      'OPEN_GATE' => 'Mở cổng',
      'CLOSE_GATE' => 'Đóng cổng',
      _ => step.action,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = StudioColors.of(context);
    final (icon, color, label) = switch (log.status.toUpperCase()) {
      'SUCCESS' => (LucideIcons500.check, c.on, 'Thành công'),
      'PARTIAL' => (LucideIcons500.triangleAlert, c.warn, 'Một phần'),
      'FAILED' => (LucideIcons500.x, c.danger, 'Thất bại'),
      'PENDING' => (LucideIcons500.clock, c.accent, 'Đang chạy (có bước chờ)'),
      _ => (LucideIcons500.clock, c.faint, 'Bỏ qua'),
    };
    final passed = log.steps.where((s) => s.success).length;
    final total = log.steps.isNotEmpty ? log.steps.length : actionCount;
    final t = log.executedAt;
    String two(int n) => n.toString().padLeft(2, '0');

    String targetName(AutomationStepResult step) {
      if (step.action == 'DELAY') {
        return 'Chờ ${formatDuration(step.seconds ?? 0)}';
      }
      if (step.sceneId != null) {
        return (ref.read(scenesListProvider).valueOrNull ?? const <Scene>[])
                .where((s) => s.id == step.sceneId)
                .firstOrNull
                ?.name ??
            'Kịch bản đã bị xóa';
      }
      if (step.deviceId != null) {
        return (ref.read(devicesControllerProvider).valueOrNull ??
                    const <Device>[])
                .where((d) => d.id == step.deviceId)
                .firstOrNull
                ?.name ??
            'Thiết bị đã bị xóa';
      }
      return 'Thiết bị';
    }

    return StudioCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${two(t.hour)}:${two(t.minute)}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: c.text,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Icon(icon, size: 14, color: color),
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: color,
                          ),
                        ),
                        if (log.isTest) const StudioTag(label: 'Kiểm tra'),
                      ],
                    ),
                    Text(
                      _trigger(log.triggerSource),
                      style: TextStyle(fontSize: 11.5, color: c.muted),
                    ),
                  ],
                ),
              ),
              Text(
                '$passed/$total hành động',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: c.muted,
                ),
              ),
              Icon(
                expanded
                    ? LucideIcons500.chevronUp
                    : LucideIcons500.chevronDown,
                size: 16,
                color: c.faint,
              ),
            ],
          ),
          if (expanded) ...[
            Divider(height: 16, color: c.border),
            if (log.steps.isEmpty)
              Text(
                'Không có dữ liệu chi tiết cho lần chạy này.',
                style: TextStyle(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: c.faint,
                ),
              ),
            for (final step in log.steps)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            targetName(step),
                            style: TextStyle(fontSize: 12.5, color: c.text),
                          ),
                          Text(
                            _actionName(step),
                            style: TextStyle(fontSize: 11.5, color: c.muted),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      step.success ? LucideIcons500.check : LucideIcons500.x,
                      size: 13,
                      color: step.success ? c.on : c.danger,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      step.success ? 'Thành công' : 'Thất bại',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: step.success ? c.on : c.danger,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
