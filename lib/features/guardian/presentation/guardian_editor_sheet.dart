import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/exceptions/app_exception.dart';
import '../../../core/widgets/studio.dart';
import '../../automation/domain/rule_options.dart'
    show deviceTypeCode, isControllableDevice;
import '../../devices/data/device_providers.dart';
import '../../devices/domain/device.dart';
import '../../rooms/data/room_providers.dart';
import '../domain/guardian_rule.dart';

const _durationPresets = [15, 30, 45, 60, 90, 120];
const _warningPresets = [1, 3, 5, 10, 15];

/// Opens the guardian rule form; returns the saved rule, or null when closed.
Future<GuardianRule?> showGuardianEditor(
  BuildContext context, {
  required Future<GuardianRule> Function(GuardianRuleInput input) onSave,
  GuardianRule? initialRule,
}) => showModalBottomSheet<GuardianRule>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: StudioColors.of(context).card,
  builder: (_) => Theme(
    data: studioTheme(context),
    child: _GuardianEditor(initialRule: initialRule, onSave: onSave),
  ),
);

/// Web getDeviceTypeLabel (scene/DevicePickerSheet.tsx).
String _typeLabel(Device d) {
  final t = deviceTypeCode(d);
  if (t.contains('LED_RGB')) return 'Đèn RGB';
  if (t.contains('LIGHT') || t.contains('LED') || t.contains('LAMP')) {
    return 'Đèn chiếu sáng';
  }
  if (t.contains('AC') || t.contains('AIR')) return 'Điều hòa';
  if (t.contains('GATE') || t.contains('DOOR')) return 'Cổng tự động';
  if (t.contains('FAN')) return 'Quạt điện';
  if (t.contains('PUMP')) return 'Máy bơm';
  if (t.contains('LOCK')) return 'Khóa thông minh';
  if (t.contains('SOCKET') || t.contains('PLUG')) return 'Ổ cắm điện';
  if (t.contains('CURTAIN') || t.contains('BLIND')) return 'Rèm cửa';
  if (t == 'TV' || t.contains('TELEVISION')) return 'Tivi';
  return t.isEmpty ? 'Thiết bị' : t;
}

bool _looksLikeScreen(Device d) {
  final text = '${deviceTypeCode(d)} ${d.name}'.toLowerCase();
  return const [
    'plug',
    'socket',
    'tv',
    'tivi',
    'máy tính',
    'ổ cắm',
  ].any(text.contains);
}

bool _isCamera(Device d) {
  final text = '${deviceTypeCode(d)} ${d.name}'.toLowerCase();
  return d.type == DeviceType.camera ||
      text.contains('camera') ||
      text.contains('cam ');
}

class _GuardianEditor extends ConsumerStatefulWidget {
  const _GuardianEditor({required this.onSave, this.initialRule});

  final GuardianRule? initialRule;
  final Future<GuardianRule> Function(GuardianRuleInput input) onSave;

  @override
  ConsumerState<_GuardianEditor> createState() => _GuardianEditorState();
}

class _GuardianEditorState extends ConsumerState<_GuardianEditor> {
  late final TextEditingController _name;
  late List<String> _targetIds;
  late bool _useCamera;
  String? _cameraId;
  late int _duration;
  late int _warning;
  late bool _autoLockout;
  String _query = '';
  bool _submitting = false;
  bool _preselected = false;

  @override
  void initState() {
    super.initState();
    final rule = widget.initialRule;
    _name = TextEditingController(
      text: rule?.name ?? 'Giới hạn xem TV khi vắng nhà',
    );
    _targetIds = [...?rule?.targetDevices.map((d) => d.id)];
    _useCamera = rule?.cameraDeviceId != null;
    _cameraId = rule?.cameraDeviceId;
    _duration = rule?.allowedDurationMinutes ?? 45;
    _warning = rule?.warningMinutesBefore ?? 5;
    _autoLockout = rule?.autoLockout ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _warningTooLong => _warning >= _duration;

  Future<void> _submit() async {
    String? error;
    if (_name.text.trim().isEmpty) {
      error = 'Vui lòng nhập tên quy tắc';
    } else if (_targetIds.isEmpty) {
      error = 'Vui lòng chọn ít nhất một thiết bị cần giới hạn';
    } else if (_useCamera && _cameraId == null) {
      error = 'Vui lòng chọn camera nhận diện';
    } else if (_warningTooLong) {
      error = 'Thời gian nhắc phải ngắn hơn thời lượng cho phép';
    }
    if (error != null) {
      showStudioAlert(context, error, success: false);
      return;
    }
    setState(() => _submitting = true);
    try {
      final saved = await widget.onSave(
        GuardianRuleInput(
          name: _name.text.trim(),
          targetDeviceIds: _targetIds,
          cameraDeviceId: _useCamera ? _cameraId : null,
          allowedDurationMinutes: _duration,
          warningMinutesBefore: _warning,
          autoLockout: _autoLockout,
        ),
      );
      if (mounted) Navigator.of(context).pop(saved);
    } catch (e) {
      if (mounted) {
        showStudioAlert(
          context,
          e is AppException ? e.message : 'Lỗi khi lưu quy tắc',
          success: false,
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    final devices =
        ref.watch(devicesControllerProvider).valueOrNull ?? const <Device>[];
    final rooms = {for (final r in ref.watch(roomsProvider)) r.id: r.name};
    final targets = devices.where(isControllableDevice).toList();
    final cameras = devices.where(_isCamera).toList();

    // Preselect the first TV / smart plug for a new rule, like the web.
    if (!_preselected && targets.isNotEmpty) {
      _preselected = true;
      if (_targetIds.isEmpty) {
        final first =
            targets.where(_looksLikeScreen).firstOrNull ?? targets.first;
        _targetIds = [first.id];
      }
    }

    final selected = targets.where((d) => _targetIds.contains(d.id)).toList();
    final q = _query.trim().toLowerCase();
    final shown = q.isEmpty
        ? targets
        : targets
              .where(
                (d) => [
                  d.name,
                  rooms[d.roomId] ?? '',
                  _typeLabel(d),
                ].any((t) => t.toLowerCase().contains(q)),
              )
              .toList();
    final labelStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.4,
      color: c.muted,
    );
    final valueStyle = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      color: c.text,
    );
    final hintStyle = TextStyle(fontSize: 12.5, color: c.faint);

    Widget labelRow(String label, String value) => Row(
      children: [
        Expanded(child: Text(label.toUpperCase(), style: labelStyle)),
        Text(value, style: valueStyle),
      ],
    );

    Widget presets(
      List<int> values,
      int current,
      ValueChanged<int> onPick, {
      int? disableFrom,
    }) => Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final v in values)
          ChoiceChip(
            label: Text('$v′'),
            selected: current == v,
            onSelected: disableFrom != null && v >= disableFrom
                ? null
                : (_) => onPick(v),
          ),
      ],
    );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
              child: Row(
                children: [
                  const StudioIconTile(icon: LucideIcons.shield),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.initialRule != null
                              ? 'Sửa quy tắc giám hộ'
                              : 'Quy tắc giám hộ mới',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: c.text,
                          ),
                        ),
                        Text(
                          'Giới hạn thời gian dùng thiết bị của con khi bố mẹ vắng nhà.',
                          style: TextStyle(fontSize: 12.5, color: c.muted),
                        ),
                      ],
                    ),
                  ),
                  StudioIconButton(
                    icon: LucideIcons.x,
                    tooltip: 'Đóng',
                    kind: StudioButtonKind.ghost,
                    onPressed: _submitting
                        ? null
                        : () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                children: [
                  Text('TÊN QUY TẮC', style: labelStyle),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _name,
                    maxLength: 60,
                    decoration: const InputDecoration(
                      hintText: 'VD: Giới hạn TV phòng khách',
                    ),
                  ),
                  const SizedBox(height: 8),
                  labelRow(
                    'Thiết bị cần giới hạn',
                    '${selected.length} đã chọn',
                  ),
                  const SizedBox(height: 6),
                  if (targets.isEmpty)
                    Text(
                      'Nhà chưa có thiết bị điều khiển được.',
                      style: hintStyle,
                    )
                  else ...[
                    TextField(
                      onChanged: (v) => setState(() => _query = v),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(LucideIcons.search, size: 18),
                        hintText: 'Tìm theo tên, phòng hoặc loại thiết bị…',
                      ),
                    ),
                    if (shown.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'Không có thiết bị nào khớp “$_query”.',
                          style: hintStyle,
                        ),
                      ),
                    for (final d in shown)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _targetIds.contains(d.id),
                        onChanged: (_) => setState(() {
                          _targetIds = _targetIds.contains(d.id)
                              ? _targetIds.where((x) => x != d.id).toList()
                              : [..._targetIds, d.id];
                        }),
                        title: Text(
                          d.name,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: c.text,
                          ),
                        ),
                        subtitle: Text(
                          [_typeLabel(d), ?rooms[d.roomId]].join(' · '),
                          style: TextStyle(fontSize: 12, color: c.muted),
                        ),
                      ),
                  ],
                  Text(
                    'Các thiết bị dùng chung một hạn mức: đồng hồ bắt đầu khi con bật bất kỳ thiết bị nào lúc bố mẹ vắng nhà, hết giờ thì tắt tất cả.',
                    style: hintStyle,
                  ),
                  const SizedBox(height: 18),
                  Text('KHI NÀO COI LÀ VẮNG NHÀ', style: labelStyle),
                  const SizedBox(height: 6),
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: false,
                        label: Text('Tự bấm “Vắng nhà”'),
                      ),
                      ButtonSegment(
                        value: true,
                        icon: Icon(LucideIcons.camera, size: 15),
                        label: Text('Camera nhận diện'),
                      ),
                    ],
                    selected: {_useCamera},
                    onSelectionChanged: (s) =>
                        setState(() => _useCamera = s.first),
                  ),
                  if (_useCamera) ...[
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: cameras.any((d) => d.id == _cameraId)
                          ? _cameraId
                          : null,
                      hint: Text(
                        cameras.isEmpty ? 'Nhà chưa có camera' : 'Chọn camera…',
                      ),
                      items: [
                        for (final d in cameras)
                          DropdownMenuItem(
                            value: d.id,
                            child: Text([d.name, ?rooms[d.roomId]].join(' · ')),
                          ),
                      ],
                      onChanged: (v) => setState(() => _cameraId = v),
                    ),
                  ],
                  const SizedBox(height: 18),
                  labelRow('Thời lượng mỗi lần dùng', '$_duration phút'),
                  const SizedBox(height: 6),
                  presets(
                    _durationPresets,
                    _duration,
                    (v) => setState(() => _duration = v),
                  ),
                  Slider(
                    min: 5,
                    max: 240,
                    divisions: 47,
                    value: _duration.toDouble().clamp(5, 240),
                    semanticFormatterCallback: (v) => '${v.round()} phút',
                    onChanged: (v) => setState(() => _duration = v.round()),
                  ),
                  const SizedBox(height: 8),
                  labelRow('Nhắc trước khi tắt', '$_warning phút'),
                  const SizedBox(height: 6),
                  presets(
                    _warningPresets,
                    _warning,
                    (v) => setState(() => _warning = v),
                    disableFrom: _duration,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _warningTooLong
                        ? 'Thời gian nhắc phải ngắn hơn thời lượng cho phép.'
                        : 'Bạn nhận thông báo khi sắp hết giờ để kịp nhắc con.',
                    style: _warningTooLong
                        ? hintStyle.copyWith(color: c.danger)
                        : hintStyle,
                  ),
                  const SizedBox(height: 14),
                  StudioCard(
                    padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    LucideIcons.lock,
                                    size: 15,
                                    color: c.text,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Chặn bật lại khi hết giờ',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: c.text,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Nếu con bật lại thiết bị trong thời gian khóa, HESTA sẽ tắt ngay và báo cho bạn.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: c.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Semantics(
                          label: 'Chặn bật lại khi hết giờ',
                          child: Switch(
                            value: _autoLockout,
                            onChanged: (v) => setState(() => _autoLockout = v),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: c.border),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text.rich(
                      TextSpan(
                        style: TextStyle(fontSize: 12.5, color: c.muted),
                        children: [
                          const TextSpan(text: 'Khi vắng nhà, '),
                          TextSpan(
                            text: selected.length > 1
                                ? '${selected.length} thiết bị'
                                : selected.firstOrNull?.name ?? 'thiết bị',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: c.text,
                            ),
                          ),
                          const TextSpan(text: ' được dùng chung tối đa '),
                          TextSpan(
                            text: '$_duration phút',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: c.text,
                            ),
                          ),
                          TextSpan(
                            text: _autoLockout
                                ? ' mỗi lần, sau đó bị khóa.'
                                : ' mỗi lần.',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: StudioButton(
                            label: 'Hủy',
                            kind: StudioButtonKind.outline,
                            expand: true,
                            onPressed: _submitting
                                ? null
                                : () => Navigator.of(context).pop(),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: StudioButton(
                            label: _submitting
                                ? 'Đang lưu…'
                                : widget.initialRule != null
                                ? 'Lưu thay đổi'
                                : 'Tạo quy tắc',
                            expand: true,
                            loading: _submitting,
                            onPressed: _submitting || _targetIds.isEmpty
                                ? null
                                : _submit,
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
      ),
    );
  }
}
