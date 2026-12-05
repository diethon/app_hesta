import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons_500.dart';

import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/network/error_mapper.dart' show readBackendError;
import '../../../core/widgets/glass/glass_app_bar.dart';
import '../../../core/widgets/studio.dart';
import '../../../core/widgets/glass/glass_toggle.dart';
import '../../devices/data/device_providers.dart';
import '../../automation/domain/automation_models.dart' show RuleSchedule;
import '../../automation/domain/rule_options.dart'
    show
        ActionOption,
        ActionValueKind,
        acFanSpeeds,
        acModes,
        deviceActions,
        isControllableDevice;
import '../../automation/presentation/rule_editor_parts.dart'
    show ScheduleSection, TemplateGrid;
import '../../devices/domain/device.dart';
import '../../home/data/home_providers.dart';
import '../../rooms/data/room_providers.dart';
import '../../rooms/domain/room.dart';
import '../data/scene_providers.dart';
import '../domain/scene.dart';
import 'scene_icons.dart';
import 'scene_format.dart';
import 'scene_templates.dart';

class SceneEditorScreen extends ConsumerStatefulWidget {
  const SceneEditorScreen({this.scene, this.quickStart, super.key});

  final Scene? scene;

  /// Quick create from the empty list (web handleQuickCreate): prefills only the name and icon.
  final SceneTemplate? quickStart;

  @override
  ConsumerState<SceneEditorScreen> createState() => _SceneEditorScreenState();
}

class _SceneEditorScreenState extends ConsumerState<SceneEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _descController;
  late String _selectedIcon;
  late bool _enabled;
  late List<SceneAction> _actions;
  bool _isSaving = false;

  // Like the web, a new scene starts from the template picker.
  late bool _showTemplates = widget.scene == null && widget.quickStart == null;

  // Run times, edited locally and synced on save (same flow as the web scene editor).
  List<RuleSchedule> _schedules = [];
  List<RuleSchedule> _initialSchedules = [];
  Set<String> _savedScheduleIds = {};
  bool _loadingSchedules = false;

  bool _showAllIcons = false;

  List<String> get _visibleIcons => visibleSceneIcons(
    _availableIcons,
    _selectedIcon,
    expanded: _showAllIcons,
  );

  final List<String> _availableIcons = [
    'home',
    'sun',
    'moon',
    'bed',
    'movie',
    'tv',
    'coffee',
    'music',
    'book',
    'work',
    'shield',
    'utensils',
    'zap',
    'party',
    'exit',
    'sparkles',
  ];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.scene?.name ?? widget.quickStart?.name ?? '',
    );
    _descController = TextEditingController(
      text: widget.scene?.description ?? '',
    );
    _selectedIcon = widget.scene?.icon ?? widget.quickStart?.icon ?? 'home';
    _enabled = widget.scene?.enabled ?? true;
    _actions = List.of(widget.scene?.actions ?? []);
    if (widget.scene != null) _loadSchedules(widget.scene!.id);
  }

  Future<void> _loadSchedules(String sceneId) async {
    final homeId = ref.read(currentHomeIdProvider);
    if (homeId == null) return;
    setState(() => _loadingSchedules = true);
    try {
      final saved = await ref
          .read(sceneRepositoryProvider)
          .getSchedules(homeId, sceneId);
      if (!mounted) return;
      setState(() {
        _schedules = [
          for (final s in saved)
            RuleSchedule(
              id: s.id,
              time: s.time,
              repeatDays: s.repeatDays,
              active: s.enabled,
            ),
        ];
        _initialSchedules = _schedules;
        _savedScheduleIds = {for (final s in saved) s.id};
      });
    } catch (_) {
      // The editor still works without the saved times; they just are not shown.
    } finally {
      if (mounted) setState(() => _loadingSchedules = false);
    }
  }

  Future<void> _syncSchedules(String homeId, String sceneId) async {
    final repo = ref.read(sceneRepositoryProvider);
    final kept = {
      for (final s in _schedules)
        if (s.id != null) s.id!,
    };
    for (final id in _savedScheduleIds.difference(kept)) {
      await repo.deleteSchedule(homeId, sceneId, id);
    }
    for (final s in _schedules) {
      await repo.saveSchedule(
        homeId,
        sceneId,
        scheduleId: s.id,
        time: s.time,
        repeatDays: [...s.repeatDays]..sort(),
        enabled: s.active,
      );
    }
    ref.invalidate(sceneSchedulesProvider(sceneId));
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      // The name field may be scrolled off screen; bring it back and say why.
      unawaited(
        Scrollable.ensureVisible(
          _formKey.currentContext!,
          duration: const Duration(milliseconds: 250),
        ),
      );
      showStudioAlert(context, 'Nhập tên kịch bản', success: false);
      return;
    }

    if (_actions.isEmpty) {
      showStudioAlert(context, 'Thêm ít nhất 1 hành động', success: false);
      return;
    }

    final homeId = ref.read(currentHomeIdProvider);
    if (homeId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng chọn ngôi nhà trước khi lưu.')),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final repo = ref.read(sceneRepositoryProvider);
      final String sceneId;
      if (widget.scene == null) {
        final created = await repo.createScene(
          homeId,
          name: _nameController.text.trim(),
          icon: _selectedIcon,
          description: _descController.text.trim().isEmpty
              ? null
              : _descController.text.trim(),
          enabled: _enabled,
          actions: _actions,
        );
        sceneId = created.id;
      } else {
        sceneId = widget.scene!.id;
        await repo.updateScene(
          homeId,
          widget.scene!.id,
          name: _nameController.text.trim(),
          icon: _selectedIcon,
          description: _descController.text.trim().isEmpty
              ? null
              : _descController.text.trim(),
          enabled: _enabled,
          actions: _actions,
        );
      }

      await _syncSchedules(homeId, sceneId);

      if (mounted) {
        Navigator.of(context).pop(true);
        showStudioAlert(
          context,
          widget.scene == null
              ? 'Đã tạo kịch bản "${_nameController.text.trim()}"'
              : 'Đã cập nhật kịch bản "${_nameController.text.trim()}"',
        );
      }
    } catch (e) {
      if (mounted) {
        final reason = e is DioException
            ? readBackendError(e.response?.data).message
            : null;
        showStudioAlert(
          context,
          reason == null
              ? 'Không thể lưu · Thử lại'
              : 'Không thể lưu · Thử lại\n$reason',
          success: false,
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _applyTemplate(SceneTemplate? t) {
    setState(() {
      _showTemplates = false;
      if (t == null) return;
      final devices = ref.read(devicesControllerProvider).valueOrNull ?? [];
      _nameController.text = t.name;
      _descController.text = t.description;
      _selectedIcon = t.icon;
      _actions = buildSceneTemplateActions(t.key, devices);
    });
  }

  /// Adds a step, or edits the step at [index].
  void _showAddActionModal({int? index}) {
    // Sensors and cameras cannot run an action, same as the web picker.
    final devices = (ref.read(devicesControllerProvider).valueOrNull ?? [])
        .where(isControllableDevice)
        .toList();
    final rooms = ref.read(roomsProvider);
    final theme = studioTheme(context);

    showModalBottomSheet<SceneAction>(
      useRootNavigator: true,
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Theme(
        data: theme,
        child: _AddActionSheet(
          devices: devices,
          rooms: rooms,
          currentOrder: index ?? _actions.length,
          initial: index == null ? null : _actions[index],
        ),
      ),
    ).then((action) {
      if (action == null || !mounted) return;
      setState(
        () => index == null ? _actions.add(action) : _actions[index] = action,
      );
    });
  }

  bool get _isDirty {
    final s = widget.scene;
    final initialActions = s?.actions ?? const <SceneAction>[];
    return _nameController.text.trim() != (s?.name ?? '') ||
        _descController.text.trim() != (s?.description ?? '').trim() ||
        _selectedIcon != (s?.icon ?? 'home') ||
        _enabled != (s?.enabled ?? true) ||
        _actions.length != initialActions.length ||
        [
          for (var i = 0; i < _actions.length; i++)
            !identical(_actions[i], initialActions[i]),
        ].any((changed) => changed) ||
        !identical(_schedules, _initialSchedules);
  }

  Future<void> _confirmDiscard() async {
    final discard = await showStudioConfirm(
      context,
      title: 'Bỏ thay đổi?',
      message: 'Các thay đổi trong kịch bản chưa được lưu sẽ bị mất.',
      confirmLabel: 'Bỏ thay đổi',
      cancelLabel: 'Tiếp tục chỉnh sửa',
      destructive: true,
      icon: LucideIcons500.triangleAlert,
    );
    if (discard && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(
      roomsProvider,
    ); // keeps rooms (with floors) loaded for the add-action sheet
    final theme = Theme.of(context);
    final accent = StudioColors.of(context).accent;

    return PopScope(
      canPop: !_isDirty || _isSaving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        bottomNavigationBar: _showTemplates
            ? null
            : SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: StudioButton(
                    label: _isSaving
                        ? 'Đang lưu…'
                        : widget.scene == null
                        ? 'Tạo kịch bản'
                        : 'Lưu kịch bản',
                    icon: LucideIcons500.check,
                    loading: _isSaving,
                    expand: true,
                    onPressed: _save,
                  ),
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
                  title: widget.scene == null
                      ? 'Tạo kịch bản mới'
                      : 'Chỉnh sửa kịch bản',
                  subtitle: widget.scene == null
                      ? 'Kịch bản mới'
                      : '${_actions.length} hành động · ${_enabled ? 'Đang dùng' : 'Tạm dừng'}',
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
                  AppSpacing.lg,
                ),
                sliver: SliverToBoxAdapter(
                  child: _showTemplates
                      ? TemplateGrid(
                          items: [
                            for (final t in sceneTemplates)
                              (
                                icon: SceneIcons.getIcon(t.icon),
                                name: t.name,
                                description: t.summary,
                              ),
                          ],
                          onSelect: (i) => _applyTemplate(sceneTemplates[i]),
                          onBlank: () => _applyTemplate(null),
                          subtitle:
                              'Chọn một mẫu kịch bản thường dùng hoặc tự tạo kịch bản trống',
                          blankTitle: 'Tạo kịch bản trống',
                          blankDescription:
                              'Thiết lập hành động thủ công từ đầu',
                        )
                      : Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Basic Info Card
                              StudioCard(
                                padding: const EdgeInsets.all(AppSpacing.lg),
                                radius: AppRadius.card,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Thông tin',
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                    const SizedBox(height: AppSpacing.md),
                                    TextFormField(
                                      controller: _nameController,
                                      decoration: const InputDecoration(
                                        labelText: 'Tên kịch bản',
                                        hintText: 'Tên kịch bản...',
                                      ),
                                      validator: (v) {
                                        if (v == null || v.trim().isEmpty) {
                                          return 'Nhập tên kịch bản';
                                        }
                                        return null;
                                      },
                                    ),
                                    const SizedBox(height: AppSpacing.md),
                                    TextFormField(
                                      controller: _descController,
                                      maxLines: 2,
                                      decoration: const InputDecoration(
                                        labelText: 'Mô tả',
                                        hintText: 'Mô tả mục đích kịch bản...',
                                      ),
                                    ),
                                    const SizedBox(height: AppSpacing.md),

                                    // Enabled Switch
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Dùng kịch bản này',
                                                style: theme
                                                    .textTheme
                                                    .bodyMedium
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: StudioColors.of(
                                                        context,
                                                      ).text,
                                                    ),
                                              ),
                                              Text(
                                                _enabled
                                                    ? 'Chạy được bằng tay và theo lịch'
                                                    : 'Tạm dừng, kể cả theo lịch',
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  color: StudioColors.of(
                                                    context,
                                                  ).muted,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Semantics(
                                          label: 'Dùng kịch bản này',
                                          child: GlassToggle(
                                            activeColor: StudioColors.of(
                                              context,
                                            ).on,
                                            value: _enabled,
                                            onChanged: (val) =>
                                                setState(() => _enabled = val),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: AppSpacing.lg),

                              // Icon Selector Card
                              StudioCard(
                                padding: const EdgeInsets.all(AppSpacing.lg),
                                radius: AppRadius.card,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      'Chọn biểu tượng',
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                    const SizedBox(height: AppSpacing.md),
                                    AnimatedSize(
                                      duration: const Duration(
                                        milliseconds: 200,
                                      ),
                                      alignment: Alignment.topCenter,
                                      child: Wrap(
                                        spacing: 4,
                                        runSpacing: 12,
                                        children: [
                                          for (final iconName in _visibleIcons)
                                            _IconChoice(
                                              atmosphere:
                                                  SceneIcons.getAtmosphere(
                                                    iconName,
                                                  ),
                                              selected:
                                                  _selectedIcon == iconName,
                                              onTap: () {
                                                HapticFeedback.selectionClick();
                                                setState(
                                                  () =>
                                                      _selectedIcon = iconName,
                                                );
                                              },
                                            ),
                                          _MoreIconsToggle(
                                            expanded: _showAllIcons,
                                            onTap: () => setState(
                                              () => _showAllIcons =
                                                  !_showAllIcons,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: AppSpacing.lg),

                              // Actions List Card
                              StudioCard(
                                padding: const EdgeInsets.all(AppSpacing.lg),
                                radius: AppRadius.card,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'Hành động (${_actions.length})',
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.bold,
                                              ),
                                        ),
                                        InkWell(
                                          onTap: _showAddActionModal,
                                          borderRadius: BorderRadius.circular(
                                            AppRadius.sm,
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.all(4.0),
                                            child: Row(
                                              children: [
                                                Icon(
                                                  Icons
                                                      .add_circle_outline_rounded,
                                                  size: 18,
                                                  color: accent,
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  'Thêm hành động',
                                                  style: TextStyle(
                                                    color: accent,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: AppSpacing.sm),

                                    if (_actions.isEmpty)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 20,
                                        ),
                                        child: Center(
                                          child: Text(
                                            'Chưa có hành động nào',
                                            textAlign: TextAlign.center,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  color: StudioColors.of(
                                                    context,
                                                  ).faint,
                                                ),
                                          ),
                                        ),
                                      )
                                    else
                                      ReorderableListView.builder(
                                        shrinkWrap: true,
                                        physics:
                                            const NeverScrollableScrollPhysics(),
                                        buildDefaultDragHandles: false,
                                        itemCount: _actions.length,
                                        onReorder: (from, to) => setState(() {
                                          if (to > from) to--;
                                          _actions.insert(
                                            to,
                                            _actions.removeAt(from),
                                          );
                                        }),
                                        itemBuilder: (context, index) {
                                          final act = _actions[index];
                                          final c = StudioColors.of(context);
                                          return Material(
                                            key: ObjectKey(act),
                                            color: Colors.transparent,
                                            child: InkWell(
                                              onTap: () => _showAddActionModal(
                                                index: index,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    AppRadius.sm,
                                                  ),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      vertical: 6,
                                                    ),
                                                child: Row(
                                                  children: [
                                                    Container(
                                                      width: 28,
                                                      height: 28,
                                                      alignment:
                                                          Alignment.center,
                                                      decoration: BoxDecoration(
                                                        shape: BoxShape.circle,
                                                        color: c.accentSoft,
                                                      ),
                                                      child: Text(
                                                        '${index + 1}',
                                                        style: TextStyle(
                                                          color: accent,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          fontSize: 12,
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(
                                                      width: AppSpacing.md,
                                                    ),
                                                    Expanded(
                                                      child: Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          Text(
                                                            act.targetDeviceName,
                                                            style: theme
                                                                .textTheme
                                                                .bodyMedium
                                                                ?.copyWith(
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600,
                                                                ),
                                                          ),
                                                          Text(
                                                            formatSceneAction(
                                                              act,
                                                            ),
                                                            style: theme
                                                                .textTheme
                                                                .bodySmall
                                                                ?.copyWith(
                                                                  color:
                                                                      c.muted,
                                                                ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                    IconButton(
                                                      tooltip: 'Xóa hành động',
                                                      icon: Icon(
                                                        Icons
                                                            .delete_outline_rounded,
                                                        size: 20,
                                                        color: c.danger,
                                                      ),
                                                      onPressed: () => setState(
                                                        () => _actions.removeAt(
                                                          index,
                                                        ),
                                                      ),
                                                    ),
                                                    if (_actions.length > 1)
                                                      ReorderableDragStartListener(
                                                        index: index,
                                                        child: Tooltip(
                                                          message:
                                                              'Kéo để đổi vị trí',
                                                          child: Padding(
                                                            padding:
                                                                const EdgeInsets.all(
                                                                  8,
                                                                ),
                                                            child: Icon(
                                                              Icons
                                                                  .drag_indicator_rounded,
                                                              color: c.faint,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: AppSpacing.lg),

                              // Run times card (giờ : phút : giây)
                              StudioCard(
                                padding: const EdgeInsets.all(AppSpacing.lg),
                                radius: AppRadius.card,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      'Lịch chạy',
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                    Text(
                                      'Tự chạy kịch bản vào giờ cố định',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: StudioColors.of(context).muted,
                                      ),
                                    ),
                                    const SizedBox(height: AppSpacing.md),
                                    ScheduleSection(
                                      schedules: _schedules,
                                      loading: _loadingSchedules,
                                      emptyText: '',
                                      onChanged: (next) =>
                                          setState(() => _schedules = next),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddActionSheet extends StatefulWidget {
  const _AddActionSheet({
    required this.devices,
    required this.rooms,
    required this.currentOrder,
    this.initial,
  });

  final List<Device> devices;
  final List<Room> rooms;
  final int currentOrder;

  /// Set when editing an existing step.
  final SceneAction? initial;

  @override
  State<_AddActionSheet> createState() => _AddActionSheetState();
}

class _AddActionSheetState extends State<_AddActionSheet> {
  Device? _selectedDevice;
  int? _floor; // null = tất cả tầng
  String? _roomId; // null = tất cả phòng
  String _selectedAction = 'TURN_ON';

  List<int> get _floors => {
    for (final r in widget.rooms)
      if (r.floor != null) r.floor!,
  }.toList()..sort();

  List<Room> get _visibleRooms => [
    for (final r in widget.rooms)
      if (_floor == null || r.floor == _floor) r,
  ];

  List<Device> get _visibleDevices {
    final roomIds = {for (final r in _visibleRooms) r.id};
    return [
      for (final d in widget.devices)
        if ((_roomId == null || d.roomId == _roomId) &&
            (_floor == null || roomIds.contains(d.roomId)))
          d,
    ];
  }

  void _applyFilter({int? floor, String? roomId}) {
    setState(() {
      _floor = floor;
      _roomId = roomId;
      final visible = _visibleDevices;
      if (!visible.contains(_selectedDevice)) {
        _selectedDevice = visible.isEmpty ? null : visible.first;
      }
      _syncAction();
    });
  }

  // shortcut: colour / JSON steps need their own inputs; the web editor covers them.
  List<ActionOption> get _options => _selectedDevice == null
      ? const []
      : deviceActions(_selectedDevice!)
            .where(
              (o) =>
                  o.kind == ActionValueKind.none ||
                  o.kind == ActionValueKind.percentage ||
                  o.kind == ActionValueKind.number ||
                  _textChoices(o.code) != null,
            )
            .toList();

  /// Máy lạnh: tốc độ quạt gió và chế độ là chữ (AUTO, COOL…), chọn từ danh sách firmware nhận.
  static List<(String, String)>? _textChoices(String code) => switch (code) {
    'SET_FAN' => acFanSpeeds,
    'SET_MODE' => acModes,
    _ => null,
  };

  void _selectAction(String code) {
    _selectedAction = code;
    _actionValue = switch (code) {
      'SET_SPEED' => 2,
      'SET_ANGLE' => 90,
      'SET_TEMPERATURE' => 26,
      _ => 50,
    };
    _textValue = _textChoices(code)?.first.$1 ?? '';
  }

  ActionOption? get _option {
    for (final o in _options) {
      if (o.code == _selectedAction) return o;
    }
    return null;
  }

  /// Keeps the chosen action valid for the chosen device.
  void _syncAction() {
    final options = _options;
    if (options.isNotEmpty && !options.any((o) => o.code == _selectedAction)) {
      _selectAction(options.first.code);
    }
  }

  ({double min, double max, String label, String unit}) get _range =>
      switch (_selectedAction) {
        'SET_TEMPERATURE' => (min: 16, max: 30, label: 'Nhiệt độ', unit: '°C'),
        // Quạt chỉ có số 1–3; cửa servo mở 0–90°.
        'SET_SPEED' => (min: 1, max: 3, label: 'Tốc độ quạt: số', unit: ''),
        'SET_ANGLE' => (min: 0, max: 90, label: 'Góc mở', unit: '°'),
        _ => (min: 1, max: 100, label: 'Độ sáng', unit: '%'),
      };

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    final c = StudioColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        selectedColor: c.accent,
        labelStyle: TextStyle(
          color: selected ? Colors.white : c.text,
          fontSize: 13,
        ),
        backgroundColor: c.card,
        side: BorderSide(color: selected ? c.accent : c.border),
        showCheckmark: false,
      ),
    );
  }

  double _actionValue = 50;
  String _textValue = '';

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial != null) {
      for (final d in widget.devices) {
        if (d.id == initial.targetDeviceId) _selectedDevice = d;
      }
      _selectedAction = initial.action.toUpperCase();
      final v = initial.value;
      if (v is num) _actionValue = v.toDouble();
      if (v is String) _textValue = v.toUpperCase();
    }
    _selectedDevice ??= widget.devices.isEmpty ? null : widget.devices.first;
    _syncAction();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: EdgeInsets.only(
        top: AppSpacing.lg,
        left: AppSpacing.screen,
        right: AppSpacing.screen,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.xl,
      ),
      decoration: BoxDecoration(
        color: StudioColors.of(context).card,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.hero),
        ),
        border: Border.all(color: StudioColors.of(context).border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: StudioColors.of(context).border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            widget.initial == null ? 'Thêm hành động' : 'Sửa hành động',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Floor filter (only for multi-floor homes) then room filter, like the web picker.
          if (_floors.length > 1) ...[
            Text('Tầng', style: theme.textTheme.labelMedium),
            const SizedBox(height: AppSpacing.xs),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _chip('Tất cả tầng', _floor == null, () => _applyFilter()),
                  for (final f in _floors)
                    _chip('Tầng $f', _floor == f, () => _applyFilter(floor: f)),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (widget.rooms.isNotEmpty) ...[
            Text('Phòng', style: theme.textTheme.labelMedium),
            const SizedBox(height: AppSpacing.xs),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _chip(
                    'Tất cả',
                    _roomId == null,
                    () => _applyFilter(floor: _floor),
                  ),
                  for (final r in _visibleRooms)
                    _chip(
                      r.name,
                      _roomId == r.id,
                      () => _applyFilter(floor: _floor, roomId: r.id),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],

          // Select Device Dropdown
          Text('Chọn thiết bị', style: theme.textTheme.labelMedium),
          const SizedBox(height: AppSpacing.xs),
          DropdownButtonFormField<Device>(
            key: ValueKey('$_floor/$_roomId'),
            initialValue: _selectedDevice,
            dropdownColor: StudioColors.of(context).card,
            items: _visibleDevices
                .map((d) => DropdownMenuItem(value: d, child: Text(d.name)))
                .toList(),
            onChanged: (d) => setState(() {
              _selectedDevice = d;
              _syncAction();
            }),
            decoration: const InputDecoration(
              contentPadding: EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
            ),
          ),
          if (_selectedDevice?.status == DeviceStatus.offline) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Thiết bị đang ngoại tuyến, lệnh sẽ không chạy được.',
              style: TextStyle(
                fontSize: 12.5,
                color: StudioColors.of(context).warn,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),

          // Select Action
          Text('Lệnh thực thi', style: theme.textTheme.labelMedium),
          const SizedBox(height: AppSpacing.xs),
          DropdownButtonFormField<String>(
            // Rebuild when the device changes so the list matches that device.
            key: ValueKey('action/${_selectedDevice?.id}'),
            initialValue: _option?.code,
            dropdownColor: StudioColors.of(context).card,
            items: [
              for (final o in _options)
                DropdownMenuItem(
                  value: o.code,
                  child: Text(sceneActionLabel(o.code)),
                ),
            ],
            onChanged: (a) {
              if (a != null) setState(() => _selectAction(a));
            },
            decoration: const InputDecoration(
              contentPadding: EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
            ),
          ),

          if (_textChoices(_selectedAction) case final choices?) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              _selectedAction == 'SET_FAN' ? 'Tốc độ quạt gió' : 'Chế độ',
              style: theme.textTheme.labelMedium,
            ),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              runSpacing: 6,
              children: [
                for (final (code, label) in choices)
                  _chip(
                    label,
                    _textValue == code,
                    () => setState(() => _textValue = code),
                  ),
              ],
            ),
          ] else if (_option != null &&
              _option!.kind != ActionValueKind.none) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              '${_range.label}: ${_actionValue.clamp(_range.min, _range.max).round()}${_range.unit}',
              style: theme.textTheme.labelMedium,
            ),
            Slider(
              value: _actionValue.clamp(_range.min, _range.max),
              min: _range.min,
              max: _range.max,
              divisions: (_range.max - _range.min).round(),
              onChanged: (v) => setState(() => _actionValue = v),
            ),
          ],

          const SizedBox(height: AppSpacing.xl),
          StudioButton(
            expand: true,
            label: widget.initial == null ? 'Thêm' : 'Lưu',
            onPressed: _selectedDevice == null || _option == null
                ? null
                : () {
                    final action = SceneAction(
                      id:
                          widget.initial?.id ??
                          'temp-${DateTime.now().millisecondsSinceEpoch}',
                      targetDeviceId: _selectedDevice!.id,
                      targetDeviceName: _selectedDevice!.name,
                      action: _selectedAction,
                      value: _option!.kind == ActionValueKind.none
                          ? null
                          : _textChoices(_selectedAction) != null
                          ? _textValue
                          : _actionValue.clamp(_range.min, _range.max).round(),
                      order: widget.currentOrder,
                    );
                    Navigator.of(context).pop(action);
                  },
          ),
        ],
      ),
    );
  }
}

const _collapsedIconCount = 7;

/// Icons the picker shows; collapsed keeps the first few plus the current choice.
@visibleForTesting
List<String> visibleSceneIcons(
  List<String> all,
  String selected, {
  required bool expanded,
}) {
  if (expanded) return all;
  final shown = all.take(_collapsedIconCount).toList();
  if (!shown.contains(selected) && all.contains(selected)) {
    shown[shown.length - 1] = selected;
  }
  return shown;
}

/// "Thêm" opens the full icon list; tapping again ("Thu gọn") collapses it.
class _MoreIconsToggle extends StatelessWidget {
  const _MoreIconsToggle({required this.expanded, required this.onTap});

  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    final label = expanded ? 'Thu gọn' : 'Thêm';
    return Semantics(
      button: true,
      expanded: expanded,
      label: expanded ? 'Thu gọn danh sách biểu tượng' : 'Xem thêm biểu tượng',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          width: 74,
          child: Column(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: c.border, width: 1.5),
                ),
                child: Icon(
                  expanded ? LucideIcons500.chevronUp : LucideIcons500.ellipsis,
                  size: 22,
                  color: c.text,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: c.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IconChoice extends StatelessWidget {
  const _IconChoice({
    required this.atmosphere,
    required this.selected,
    required this.onTap,
  });

  final SceneAtmosphere atmosphere;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: 'Biểu tượng ${atmosphere.vietnameseLabel}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          width: 74,
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? c.accentSoft : c.soft,
                  border: Border.all(
                    color: selected ? c.accent : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: Icon(
                  atmosphere.icon,
                  size: 22,
                  color: selected ? c.accent : c.muted,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                atmosphere.vietnameseLabel,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? c.accent : c.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
