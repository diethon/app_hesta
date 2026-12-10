import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/dashboard_theme.dart';
import '../../../devices/data/device_providers.dart';
import '../../../devices/domain/device.dart';
import '../../../rooms/data/room_providers.dart';
import '../../data/device_group_providers.dart';
import '../../domain/device_group.dart';
import '../../domain/device_group_capabilities.dart';

Future<void> showDeviceGroupEditorSheet(
  BuildContext context, {
  DeviceGroup? existingGroup,
}) {
  return showModalBottomSheet<void>(
    useRootNavigator: true,
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => DeviceGroupEditorSheet(existingGroup: existingGroup),
  );
}

class DeviceGroupEditorSheet extends ConsumerStatefulWidget {
  const DeviceGroupEditorSheet({super.key, this.existingGroup});

  final DeviceGroup? existingGroup;

  @override
  ConsumerState<DeviceGroupEditorSheet> createState() =>
      _DeviceGroupEditorSheetState();
}

class _DeviceGroupEditorSheetState
    extends ConsumerState<DeviceGroupEditorSheet> {
  final _nameController = TextEditingController();
  final _searchController = TextEditingController();
  final Set<String> _selectedIds = {};
  GroupDeviceCategory? _selectedCategory;
  String _searchQuery = '';
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingGroup;
    if (existing != null) {
      _nameController.text = existing.name;
      final initialIds = existing.deviceIds.isNotEmpty
          ? existing.deviceIds
          : [for (final d in existing.devices) d.id];
      _selectedIds.addAll(initialIds);

      final availableDevices =
          ref.read(devicesControllerProvider).valueOrNull ?? const <Device>[];
      final availableById = {for (final d in availableDevices) d.id: d};
      final seen = <String>{};
      final initialMembers = <Device>[];
      for (final id in initialIds) {
        final dev = availableById[id];
        if (dev != null && seen.add(id)) {
          initialMembers.add(dev);
        }
      }
      for (final dev in existing.devices) {
        if (initialIds.contains(dev.id) && seen.add(dev.id)) {
          initialMembers.add(dev);
        }
      }
      final selInfo = getSelectionDeviceCategory(initialMembers);
      if (!selInfo.hasMixedCategoryConflict && selInfo.lockedCategory != null) {
        _selectedCategory = selInfo.lockedCategory;
      }
    }
    _nameController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  List<Device> _buildCombinedDevices(List<Device> availableDevices) {
    final seen = <String>{};
    final combined = <Device>[];
    for (final d in availableDevices) {
      if (seen.add(d.id)) combined.add(d);
    }
    final existing = widget.existingGroup;
    if (existing != null) {
      for (final d in existing.devices) {
        if (seen.add(d.id)) combined.add(d);
      }
    }
    return combined;
  }

  void _selectCategory(
    GroupDeviceCategory? nextCategory,
    Map<String, Device> lookup,
  ) {
    setState(() {
      _selectedCategory = nextCategory;
      if (nextCategory != null) {
        _selectedIds.removeWhere((id) {
          final dev = lookup[id];
          return dev == null || getGroupDeviceCategory(dev) != nextCategory;
        });
      }
    });
  }

  void _toggleSelectAll(
    List<Device> eligibleVisible,
    bool areAllVisibleSelected,
  ) {
    final visibleIds = [for (final d in eligibleVisible) d.id];
    if (visibleIds.isEmpty) return;
    setState(() {
      if (areAllVisibleSelected) {
        _selectedIds.removeAll(visibleIds);
      } else {
        _selectedIds.addAll(visibleIds);
      }
    });
  }

  Future<void> _submit(bool hasMixedConflict) async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _showSnack('Vui lòng nhập tên nhóm', isError: true);
      return;
    }
    if (_selectedIds.isEmpty) {
      _showSnack('Vui lòng chọn ít nhất một thiết bị vào nhóm', isError: true);
      return;
    }
    if (hasMixedConflict) {
      _showSnack(
        'Mỗi nhóm chỉ gồm 1 loại thiết bị. Hãy chỉ giữ lại 1 loại.',
        isError: true,
      );
      return;
    }

    setState(() => _isSubmitting = true);
    final existing = widget.existingGroup;
    final notifier = ref.read(deviceGroupsControllerProvider.notifier);
    final success = existing != null
        ? await notifier.updateGroup(
            groupId: existing.id,
            name: name,
            deviceIds: _selectedIds.toList(),
            icon: existing.icon,
          )
        : await notifier.createGroup(
            name: name,
            deviceIds: _selectedIds.toList(),
            icon: 'layers',
          );

    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (success) {
      Navigator.of(context).pop();
      _showSnack(
        existing != null
            ? 'Đã cập nhật nhóm thiết bị thành công'
            : 'Đã tạo nhóm thiết bị thành công',
      );
    } else {
      final err =
          ref.read(deviceGroupsControllerProvider).errorMessage ??
          (existing != null
              ? 'Lỗi khi cập nhật nhóm thiết bị'
              : 'Lỗi khi tạo nhóm thiết bị');
      _showSnack(err, isError: true);
    }
  }

  void _showSnack(String text, {bool isError = false}) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError
            ? const Color(0xFFBE123C)
            : DashboardPalette.accent,
        content: Text(text),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allDevices =
        ref.watch(devicesControllerProvider).valueOrNull ?? const <Device>[];
    final rooms = ref.watch(roomsProvider);
    final roomNameById = {for (final r in rooms) r.id: r.name};

    final combinedDevices = _buildCombinedDevices(allDevices);
    final lookup = {for (final d in combinedDevices) d.id: d};

    final categoryCounts = <GroupDeviceCategory, int>{};
    for (final d in combinedDevices) {
      final cat = getGroupDeviceCategory(d);
      if (cat != GroupDeviceCategory.none) {
        categoryCounts[cat] = (categoryCounts[cat] ?? 0) + 1;
      }
    }
    final availableCategories = [
      for (final cat in kSelectableGroupCategories)
        if ((categoryCounts[cat] ?? 0) > 0 || _selectedCategory == cat)
          (category: cat, count: categoryCounts[cat] ?? 0),
    ];

    final q = normalizeGroupSearchText(_searchQuery);
    final pickerDevices = combinedDevices.where((d) {
      final isSelected = _selectedIds.contains(d.id);
      if (isGroupNonControllable(d) && !isSelected) return false;
      if (_selectedCategory != null &&
          getGroupDeviceCategory(d) != _selectedCategory &&
          !isSelected) {
        return false;
      }
      if (q.isEmpty) return true;
      final nameMatch = normalizeGroupSearchText(d.name).contains(q);
      final roomLabel = roomNameById[d.roomId] ?? d.subtitle ?? '';
      final roomMatch = normalizeGroupSearchText(roomLabel).contains(q);
      final typeMatch = normalizeGroupSearchText(
        d.rawType ?? d.type.name,
      ).contains(q);
      return nameMatch || roomMatch || typeMatch;
    }).toList();

    final selectedMembers = [
      for (final id in _selectedIds)
        if (lookup.containsKey(id)) lookup[id]!,
    ];
    final selectionInfo = getSelectionDeviceCategory(selectedMembers);
    final activeCategory = _selectedCategory ?? selectionInfo.lockedCategory;
    final eligibleVisibleDevices = activeCategory == null
        ? const <Device>[]
        : pickerDevices
              .where((d) => getGroupDeviceCategory(d) == activeCategory)
              .toList();
    final areAllVisibleSelected =
        eligibleVisibleDevices.isNotEmpty &&
        eligibleVisibleDevices.every((d) => _selectedIds.contains(d.id));
    final modalSelectionCaps = analyzeGroupCapabilities(selectedMembers);

    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxSheetHeight = MediaQuery.sizeOf(context).height * 0.9;
    final isEditing = widget.existingGroup != null;
    final canSubmit =
        !_isSubmitting &&
        _selectedIds.isNotEmpty &&
        _nameController.text.trim().isNotEmpty &&
        !selectionInfo.hasMixedCategoryConflict;

    return DashboardTheme(
      child: Builder(
        builder: (themedCtx) {
          final theme = Theme.of(themedCtx);
          return Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxSheetHeight),
              child: Material(
                color: theme.colorScheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                clipBehavior: Clip.antiAlias,
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 10),
                      Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: DashboardPalette.border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 10, 10),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: DashboardPalette.activeTint,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: DashboardPalette.activeBorder,
                                ),
                              ),
                              child: Icon(
                                isEditing
                                    ? Icons.edit_rounded
                                    : Icons.layers_rounded,
                                color: DashboardPalette.accent,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                isEditing
                                    ? 'Chỉnh sửa nhóm thiết bị'
                                    : 'Tạo nhóm thiết bị mới',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: DashboardPalette.ink,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Đóng',
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              icon: const Icon(Icons.close_rounded),
                              onPressed: _isSubmitting
                                  ? null
                                  : () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                      ),
                      Divider(height: 1, color: DashboardPalette.border),
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Tên nhóm',
                                style: theme.textTheme.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: DashboardPalette.ink,
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                controller: _nameController,
                                enabled: !_isSubmitting,
                                textInputAction: TextInputAction.next,
                                decoration: InputDecoration(
                                  hintText: 'Ví dụ: Đèn phòng khách & bếp',
                                  filled: true,
                                  fillColor: Colors.white,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 14,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(
                                      color: DashboardPalette.border,
                                    ),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(
                                      color: DashboardPalette.border,
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(
                                      color: DashboardPalette.accent,
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                              ),
                              if (availableCategories.isNotEmpty) ...[
                                const SizedBox(height: 16),
                                Text(
                                  'Loại thiết bị của nhóm',
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: DashboardPalette.ink,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    _CategoryFilterPill(
                                      label: 'Tất cả',
                                      selected: _selectedCategory == null,
                                      onTap: _isSubmitting
                                          ? null
                                          : () => _selectCategory(null, lookup),
                                    ),
                                    for (final item in availableCategories)
                                      _CategoryFilterPill(
                                        label:
                                            '${kGroupCategoryMeta[item.category]!.shortLabel} (${item.count})',
                                        selected:
                                            _selectedCategory == item.category,
                                        meta: kGroupCategoryMeta[item.category],
                                        onTap: _isSubmitting
                                            ? null
                                            : () => _selectCategory(
                                                item.category,
                                                lookup,
                                              ),
                                      ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Chọn thiết bị thành viên (${_selectedIds.length} đã chọn)',
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: DashboardPalette.ink,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                    ),
                                  ),
                                  if (eligibleVisibleDevices.isNotEmpty &&
                                      !selectionInfo.hasMixedCategoryConflict &&
                                      activeCategory != null)
                                    TextButton.icon(
                                      style: TextButton.styleFrom(
                                        minimumSize: const Size(48, 40),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                        ),
                                      ),
                                      onPressed: _isSubmitting
                                          ? null
                                          : () => _toggleSelectAll(
                                              eligibleVisibleDevices,
                                              areAllVisibleSelected,
                                            ),
                                      icon: Icon(
                                        areAllVisibleSelected
                                            ? Icons
                                                  .check_box_outline_blank_rounded
                                            : Icons.check_box_outlined,
                                        size: 18,
                                      ),
                                      label: Text(
                                        areAllVisibleSelected
                                            ? 'Bỏ chọn tất cả'
                                            : 'Chọn tất cả ${kGroupCategoryMeta[activeCategory]!.shortLabel}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                controller: _searchController,
                                enabled: !_isSubmitting,
                                onChanged: (v) =>
                                    setState(() => _searchQuery = v),
                                decoration: InputDecoration(
                                  hintText:
                                      'Tìm nhanh thiết bị theo tên hoặc phòng...',
                                  prefixIcon: const Icon(
                                    Icons.search_rounded,
                                    size: 20,
                                  ),
                                  suffixIcon: _searchQuery.isNotEmpty
                                      ? IconButton(
                                          tooltip: 'Xóa từ khóa',
                                          onPressed: () {
                                            _searchController.clear();
                                            setState(() => _searchQuery = '');
                                          },
                                          icon: const Icon(
                                            Icons.close_rounded,
                                            size: 18,
                                          ),
                                        )
                                      : null,
                                  isDense: true,
                                  filled: true,
                                  fillColor: DashboardPalette.tint,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(
                                      color: DashboardPalette.border,
                                    ),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(
                                      color: DashboardPalette.border,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              if (selectionInfo.hasMixedCategoryConflict)
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFFBEB),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: const Color(0x73D97706),
                                    ),
                                  ),
                                  child: Text(
                                    'Nhóm đang chọn lẫn nhiều loại thiết bị '
                                    '(${selectionInfo.categoriesPresent.map((c) => kGroupCategoryMeta[c]!.shortLabel).join(', ')}). '
                                    'Hãy chọn lại 1 loại ở trên hoặc bỏ tick thiết bị khác loại trước khi lưu.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: const Color(0xFF92400E),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                )
                              else if (activeCategory != null)
                                Text(
                                  kGroupCategoryMeta[activeCategory]!.hintText,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: DashboardPalette.accent,
                                    fontWeight: FontWeight.w600,
                                  ),
                                )
                              else
                                Text(
                                  'Chọn một loại thiết bị ở trên hoặc tick thiết bị đầu tiên — mỗi nhóm chỉ gồm 1 loại thiết bị.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: DashboardPalette.muted,
                                  ),
                                ),
                              const SizedBox(height: 10),
                              if (pickerDevices.isEmpty)
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 20,
                                    horizontal: 16,
                                  ),
                                  decoration: BoxDecoration(
                                    color: DashboardPalette.tint,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: DashboardPalette.border,
                                    ),
                                  ),
                                  child: Text(
                                    allDevices.isEmpty
                                        ? 'Không có thiết bị nào khả dụng trong nhà.'
                                        : 'Không tìm thấy thiết bị phù hợp.',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: DashboardPalette.muted,
                                    ),
                                  ),
                                )
                              else
                                Container(
                                  decoration: BoxDecoration(
                                    color: DashboardPalette.tint,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: DashboardPalette.border,
                                    ),
                                  ),
                                  padding: const EdgeInsets.all(8),
                                  child: Column(
                                    children: [
                                      for (
                                        var i = 0;
                                        i < pickerDevices.length;
                                        i++
                                      ) ...[
                                        if (i > 0) const SizedBox(height: 6),
                                        _PickerDeviceRow(
                                          device: pickerDevices[i],
                                          roomLabel:
                                              roomNameById[pickerDevices[i]
                                                  .roomId] ??
                                              pickerDevices[i].subtitle ??
                                              pickerDevices[i].rawType ??
                                              '',
                                          isSelected: _selectedIds.contains(
                                            pickerDevices[i].id,
                                          ),
                                          isIncompatible:
                                              !_selectedIds.contains(
                                                pickerDevices[i].id,
                                              ) &&
                                              (selectionInfo
                                                      .hasMixedCategoryConflict ||
                                                  !isDeviceCompatibleWithSelection(
                                                    pickerDevices[i],
                                                    selectedMembers,
                                                  ) ||
                                                  (_selectedCategory != null &&
                                                      getGroupDeviceCategory(
                                                            pickerDevices[i],
                                                          ) !=
                                                          _selectedCategory)),
                                          onToggle: () {
                                            final dev = pickerDevices[i];
                                            final devCat =
                                                getGroupDeviceCategory(dev);
                                            final wasSelected = _selectedIds
                                                .contains(dev.id);
                                            setState(() {
                                              if (wasSelected) {
                                                _selectedIds.remove(dev.id);
                                              } else {
                                                if (_selectedCategory == null &&
                                                    _selectedIds.isEmpty &&
                                                    devCat !=
                                                        GroupDeviceCategory
                                                            .none) {
                                                  _selectedCategory = devCat;
                                                }
                                                _selectedIds.add(dev.id);
                                              }
                                            });
                                          },
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              if (_selectedIds.isNotEmpty) ...[
                                const SizedBox(height: 14),
                                _CapabilityPreviewBox(caps: modalSelectionCaps),
                              ],
                            ],
                          ),
                        ),
                      ),
                      Divider(height: 1, color: DashboardPalette.border),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                        child: Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size.fromHeight(48),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                onPressed: _isSubmitting
                                    ? null
                                    : () => Navigator.of(context).pop(),
                                child: const Text('Hủy'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 2,
                              child: FilledButton(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(48),
                                  backgroundColor: DashboardPalette.accent,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                onPressed: canSubmit
                                    ? () => _submit(
                                        selectionInfo.hasMixedCategoryConflict,
                                      )
                                    : null,
                                child: _isSubmitting
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Text(
                                        isEditing ? 'Lưu thay đổi' : 'Tạo nhóm',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CategoryFilterPill extends StatelessWidget {
  const _CategoryFilterPill({
    required this.label,
    required this.selected,
    this.meta,
    this.onTap,
  });

  final String label;
  final bool selected;
  final GroupCategoryMeta? meta;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bg = selected
        ? (meta?.bgColor ?? DashboardPalette.activeTint)
        : Colors.white;
    final fg = selected
        ? (meta?.fgColor ?? DashboardPalette.accent)
        : DashboardPalette.muted;
    final border = selected
        ? (meta?.fgColor ?? DashboardPalette.accent)
        : DashboardPalette.border;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          constraints: const BoxConstraints(minHeight: 38),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: border),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: fg,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}

class _PickerDeviceRow extends StatelessWidget {
  const _PickerDeviceRow({
    required this.device,
    required this.roomLabel,
    required this.isSelected,
    required this.isIncompatible,
    required this.onToggle,
  });

  final Device device;
  final String roomLabel;
  final bool isSelected;
  final bool isIncompatible;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cat = getGroupDeviceCategory(device);
    final isNonCtrl = cat == GroupDeviceCategory.none;
    final isOnline = device.status == DeviceStatus.online;

    final (badgeLabel, badgeBg, badgeFg, badgeBorder) = isNonCtrl
        ? (
            'Không điều khiển',
            const Color(0xFFFFF1F2),
            const Color(0xFFBE123C),
            const Color(0x66F43F5E),
          )
        : (cat == GroupDeviceCategory.light && isGroupDimmableDevice(device))
        ? (
            'Đèn · Độ sáng',
            kGroupCategoryMeta[cat]!.bgColor,
            kGroupCategoryMeta[cat]!.fgColor,
            kGroupCategoryMeta[cat]!.borderColor,
          )
        : (
            kGroupCategoryMeta[cat]!.shortLabel,
            kGroupCategoryMeta[cat]!.bgColor,
            kGroupCategoryMeta[cat]!.fgColor,
            kGroupCategoryMeta[cat]!.borderColor,
          );

    return Opacity(
      opacity: isIncompatible ? 0.45 : 1,
      child: Material(
        color: isSelected ? DashboardPalette.activeTint : Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: isIncompatible ? null : onToggle,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isSelected
                    ? DashboardPalette.activeBorder
                    : DashboardPalette.border,
              ),
            ),
            child: Row(
              children: [
                Checkbox(
                  value: isSelected,
                  onChanged: isIncompatible ? null : (_) => onToggle(),
                  activeColor: DashboardPalette.accent,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                const SizedBox(width: 4),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isOnline
                        ? const Color(0xFF10B981)
                        : const Color(0xFF94A3B8),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        device.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: DashboardPalette.ink,
                        ),
                      ),
                      if (roomLabel.isNotEmpty)
                        Text(
                          roomLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: DashboardPalette.muted,
                            fontSize: 11,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: badgeBorder),
                  ),
                  child: Text(
                    badgeLabel,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: badgeFg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CapabilityPreviewBox extends StatelessWidget {
  const _CapabilityPreviewBox({required this.caps});

  final GroupCapabilitySummary caps;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: DashboardPalette.tint,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: DashboardPalette.border),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Điều khiển nhóm sẽ có:',
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: DashboardPalette.ink,
            ),
          ),
          if (caps.hasPower)
            _CapPreviewPill(
              label: 'Bật/Tắt (${caps.powerCount})',
              bg: const Color(0xFFECFDF5),
              fg: const Color(0xFF047857),
              border: const Color(0x5910B981),
            ),
          if (caps.hasAperture)
            _CapPreviewPill(
              label: 'Mở/Dừng/Đóng (${caps.apertureCount})',
              bg: const Color(0xFFF5F3FF),
              fg: const Color(0xFF6D28D9),
              border: const Color(0x598B5CF6),
            ),
          if (caps.hasBrightness)
            const _CapPreviewPill(
              label: 'Độ sáng chung',
              bg: Color(0xFFFFFBEB),
              fg: Color(0xFF92400E),
              border: Color(0x66D97706),
            ),
          if (caps.hasColor)
            const _CapPreviewPill(
              label: 'Màu sắc RGB',
              bg: Color(0xFFFDF2F8),
              fg: Color(0xFFBE185D),
              border: Color(0x66EC4899),
            ),
          if (caps.hasFanSpeed)
            const _CapPreviewPill(
              label: 'Tốc độ quạt',
              bg: Color(0xFFECFEFF),
              fg: Color(0xFF0E7490),
              border: Color(0x6606B6D4),
            ),
          if (caps.hasAcControl)
            const _CapPreviewPill(
              label: 'Nhiệt độ & Chế độ điều hòa',
              bg: Color(0xFFF0F9FF),
              fg: Color(0xFF0369A1),
              border: Color(0x660EA5E9),
            ),
          if (caps.dimmableCount > 0 && !caps.hasBrightness)
            Text(
              '(Ẩn độ sáng chung vì nhóm có thiết bị không chỉnh được độ sáng)',
              style: theme.textTheme.labelSmall?.copyWith(
                color: DashboardPalette.muted,
                fontSize: 10,
              ),
            ),
          if (caps.colorCount > 0 && caps.hasBrightness && !caps.hasColor)
            Text(
              '(Ẩn màu RGB vì nhóm có đèn thường)',
              style: theme.textTheme.labelSmall?.copyWith(
                color: DashboardPalette.muted,
                fontSize: 10,
              ),
            ),
          if (!caps.hasPower && !caps.hasAperture)
            Text(
              'Chưa có thiết bị điều khiển được',
              style: theme.textTheme.labelSmall?.copyWith(
                color: const Color(0xFFBE123C),
                fontWeight: FontWeight.w700,
              ),
            ),
        ],
      ),
    );
  }
}

class _CapPreviewPill extends StatelessWidget {
  const _CapPreviewPill({
    required this.label,
    required this.bg,
    required this.fg,
    required this.border,
  });

  final String label;
  final Color bg;
  final Color fg;
  final Color border;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
