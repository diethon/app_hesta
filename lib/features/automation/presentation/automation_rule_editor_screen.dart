// Trình soạn quy tắc IF/THEN — bản Flutter của RuleEditorPanel trên web.
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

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
      title: 'Chọn thiết bị',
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
      title: 'Chỉ khi từ thiết bị',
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
  }) async {
    return showStudioConfirm(
      context,
      title: title,
      message: body,
      confirmLabel: ok,
      destructive: danger,
    );
  }

  Future<void> _close() async {
    if (_dirty &&
        !await _confirm(
          'Bỏ thay đổi?',
          'Những thay đổi chưa lưu sẽ bị mất.',
          'Bỏ thay đổi',
          danger: true,
        )) {
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final rule = widget.rule!;
    if (!await _confirm(
      'Xoá quy tắc?',
      '"${rule.name}" sẽ ngừng chạy và bị xoá vĩnh viễn.',
      'Xoá',
      danger: true,
    )) {
      return;
    }
    final deleted = await ref
        .read(automationRulesListProvider.notifier)
        .deleteRule(rule.id);
    if (!mounted) return;
    if (!deleted) {
      showStudioAlert(
        context,
        'Không xoá được quy tắc. Thử lại sau.',
        success: false,
      );
      return;
    }
    Navigator.of(context).pop(true);
    showStudioAlert(context, 'Đã xoá "${rule.name}"');
  }

  Future<void> _duplicate() async {
    try {
      await ref
          .read(automationRulesListProvider.notifier)
          .duplicateRule(widget.rule!);
      if (mounted) {
        Navigator.of(context).pop(true);
        showStudioAlert(context, 'Đã tạo bản sao (đang tắt)');
      }
    } catch (e) {
      if (mounted) {
        showStudioAlert(
          context,
          'Không nhân bản được: ${_reason(e)}',
          success: false,
        );
      }
    }
  }

  String _reason(Object e) => e is DioException
      ? readBackendError(e.response?.data).message ?? e.message ?? 'Lỗi mạng'
      : e.toString();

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
        showStudioAlert(context, _isEdit ? 'Đã lưu quy tắc' : 'Đã tạo quy tắc');
      }
    } catch (e) {
      if (mounted) {
        showStudioAlert(
          context,
          'Lưu quy tắc thất bại: ${_reason(e)}',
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
                        : (_isEdit ? 'Sửa quy tắc' : 'Quy tắc mới'),
                    onBack: _close,
                    actions: [
                      if (_isEdit)
                        PopupMenuButton<VoidCallback>(
                          tooltip: 'Tuỳ chọn',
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
                              ? _History(ruleId: widget.rule!.id)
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
        LucideIcons.radio,
        'Theo cảm biến',
        'VD: có người đi qua, nhiệt độ trên 30°C',
      ),
      (
        'EVENT',
        LucideIcons.zap,
        'Khi có sự kiện',
        'VD: cửa được mở, chuông cửa reo',
      ),
      (
        'SCHEDULE',
        LucideIcons.clock,
        'Theo giờ hẹn',
        'VD: 18:00 mỗi ngày, 7:00 các ngày đi làm',
      ),
    ];
    return [
      _StepTitle(
        'Khi nào quy tắc sẽ chạy?',
        _isEdit
            ? 'Không thể đổi kiểu kích hoạt sau khi đã tạo.'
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
              icon: LucideIcons.monitorSmartphone,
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
              icon: LucideIcons.sparkles,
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
              icon: LucideIcons.layoutGrid,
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
              icon: LucideIcons.hourglass,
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
          hintText: 'VD: Bật đèn khi có người',
        ),
      ),
      if (_showDesc)
        TextField(
          controller: _desc,
          maxLines: 2,
          decoration: const InputDecoration(labelText: 'Ghi chú (tuỳ chọn)'),
        )
      else
        Align(
          alignment: Alignment.centerLeft,
          child: StudioButton(
            onPressed: () => setState(() => _showDesc = true),
            icon: LucideIcons.plus,
            label: 'Thêm ghi chú',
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
                    'Bật quy tắc',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: c.text,
                    ),
                  ),
                  Text(
                    _enabled
                        ? 'Quy tắc chạy ngay sau khi lưu'
                        : 'Lưu lại nhưng chưa cho chạy',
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
                  'Quy tắc cũ này dùng lẫn VÀ / HOẶC. Khi lưu, mọi điều kiện sẽ dùng chung một toán tử.',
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
        icon: LucideIcons.plus,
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
        icon: known?.icon ?? LucideIcons.zap,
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
                  'Xoá chọn thiết bị',
                  style: TextStyle(fontSize: 12, color: c.danger),
                ),
              ),
      ),
      PickerField(
        icon: deviceIconFor(src),
        label: src?.name ?? 'Mọi thiết bị',
        caption: src == null
            ? 'Để trống = mọi thiết bị'
            : rooms[src.roomId] ?? 'Thiết bị',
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
                    Icon(LucideIcons.info, size: 16, color: c.warn),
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
                    icon: last ? LucideIcons.check : null,
                    label: !last
                        ? 'Tiếp tục'
                        : _isEdit
                        ? 'Lưu thay đổi'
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
                            ? Icon(LucideIcons.check, size: 15, color: c.accent)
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
              selected ? LucideIcons.circleDot : LucideIcons.circle,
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

/// Same filters as the web RuleHistoryPanel: status chips, and test runs hidden unless "Hiện lần kiểm tra".
class _History extends ConsumerStatefulWidget {
  const _History({required this.ruleId});

  final String ruleId;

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

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    return ref
        .watch(automationRuleExecutionsProvider(widget.ruleId))
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: Text(
              'Không tải được lịch sử',
              style: TextStyle(color: c.faint),
            ),
          ),
          data: (all) {
            if (all.isEmpty) {
              return Center(
                child: Text(
                  'Quy tắc này chưa chạy lần nào.',
                  style: TextStyle(color: c.faint),
                ),
              );
            }
            final logs = all.where(_matches).toList();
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
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                    'Hiện lần kiểm tra',
                    style: TextStyle(fontSize: 13, color: c.muted),
                  ),
                  value: _showTests,
                  onChanged: (v) => setState(() => _showTests = v),
                ),
                if (logs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: Center(
                      child: Text(
                        'Không có lần chạy nào khớp bộ lọc.',
                        style: TextStyle(color: c.faint),
                      ),
                    ),
                  ),
                for (final log in logs)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _HistoryRow(log: log),
                  ),
              ],
            );
          },
        );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.log});

  final AutomationExecution log;

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    final (icon, color, fallback) = switch (log.status.toUpperCase()) {
      'SUCCESS' => (LucideIcons.circleCheck, c.on, 'Chạy thành công'),
      'SKIPPED' => (LucideIcons.circleMinus, c.faint, 'Đã bỏ qua'),
      _ => (LucideIcons.circleAlert, c.danger, 'Chạy không thành công'),
    };
    return StudioCard(
      padding: const EdgeInsets.all(12),
      radius: 16,
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              log.details ?? fallback,
              style: TextStyle(fontSize: 13.5, color: c.text),
            ),
          ),
          Text(
            describeWhen(log.executedAt),
            style: TextStyle(fontSize: 12, color: c.faint),
          ),
        ],
      ),
    );
  }
}
