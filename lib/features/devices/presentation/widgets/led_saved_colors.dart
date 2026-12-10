part of 'led_rgb_controls.dart';

typedef _LedPreset = ({String id, String name, Color color});

class _SavedLedColors extends ConsumerStatefulWidget {
  const _SavedLedColors({
    required this.device,
    required this.currentColor,
    required this.onApply,
  });

  final Device device;
  final Color currentColor;
  final ValueChanged<Color> onApply;

  @override
  ConsumerState<_SavedLedColors> createState() => _SavedLedColorsState();
}

class _SavedLedColorsState extends ConsumerState<_SavedLedColors> {
  bool _saving = false;
  static const _maxPresets = 12;

  Color? _parseColor(Object? value) {
    if (value is! String) return null;
    final hex = value.trim().replaceFirst('#', '');
    if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(hex)) return null;
    return Color(0xFF000000 | int.parse(hex, radix: 16));
  }

  String _hex(Color color) =>
      '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  Future<void> _save(List<_LedPreset> presets, {Color? apply}) async {
    if (_saving) return;
    final vi = Localizations.localeOf(context).languageCode == 'vi';
    setState(() => _saving = true);
    try {
      final response = await ref
          .read(cloudApiClientProvider)
          .put<Map<String, dynamic>>(
            '/api/v1/devices/${Uri.encodeComponent(widget.device.id)}',
            data: {
              'settings': {
                'customColors': [
                  for (final preset in presets)
                    {
                      'id': preset.id,
                      'name': preset.name,
                      'hex': _hex(preset.color),
                      'rgb': [
                        (preset.color.r * 255).round(),
                        (preset.color.g * 255).round(),
                        (preset.color.b * 255).round(),
                      ],
                    },
                ],
              },
            },
          );
      final code = response.data?['code'];
      if (code != null && code != 1000) {
        throw StateError('Preset update failed');
      }
      if (!mounted) return;
      ref.invalidate(deviceDetailInfoProvider(widget.device.id));
      if (apply != null && widget.device.status == DeviceStatus.online) {
        widget.onApply(apply);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              vi
                  ? 'Không lưu được bảng màu.'
                  : 'Could not save the color presets.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _edit(List<_LedPreset> presets, [_LedPreset? original]) async {
    final vi = Localizations.localeOf(context).languageCode == 'vi';
    final form = GlobalKey<FormState>();
    var name = original?.name ?? '';
    var hex = _hex(original?.color ?? widget.currentColor);
    final edited = await showDialog<_LedPreset>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(
          original == null
              ? (vi ? 'Thêm màu' : 'Add color')
              : (vi ? 'Sửa màu' : 'Edit color'),
        ),
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: name,
                maxLength: 40,
                decoration: InputDecoration(
                  labelText: vi ? 'Tên màu' : 'Color name',
                ),
                onChanged: (value) => name = value,
                validator: (value) => (value ?? '').trim().isEmpty
                    ? (vi ? 'Nhập tên màu' : 'Enter a color name')
                    : null,
              ),
              TextFormField(
                initialValue: hex,
                decoration: const InputDecoration(labelText: 'HEX'),
                onChanged: (value) => hex = value,
                validator: (value) => _parseColor(value) == null
                    ? (vi
                          ? 'Nhập mã màu dạng #RRGGBB'
                          : 'Enter a #RRGGBB color')
                    : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(vi ? 'Hủy' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              Navigator.pop(dialogContext, (
                id:
                    original?.id ??
                    'app-${DateTime.now().microsecondsSinceEpoch}',
                name: name.trim(),
                color: _parseColor(hex)!,
              ));
            },
            child: Text(vi ? 'Lưu' : 'Save'),
          ),
        ],
      ),
    );
    if (!mounted || edited == null) return;
    await _save([
      for (final preset in presets) preset.id == edited.id ? edited : preset,
      if (original == null) edited,
    ], apply: edited.color);
  }

  @override
  Widget build(BuildContext context) {
    final vi = Localizations.localeOf(context).languageCode == 'vi';
    final source = deviceDetailInfoProvider(widget.device.id);
    final details = ref.watch(source);
    final info = details.valueOrNull;
    final settings = info?['settings'];
    final stored = settings is Map ? settings['customColors'] : null;
    final presets = <_LedPreset>[
      if (stored is List)
        for (final (index, item) in stored.indexed)
          if (item is Map)
            if ((_parseColor(item['hex']) ?? _parseRgb(item['rgb']))
                case final color?)
              (
                id: item['id']?.toString() ?? 'preset-$index',
                name:
                    item['name']?.toString() ??
                    (vi ? 'Màu tùy chỉnh' : 'Custom color'),
                color: color,
              ),
    ];
    final enabled =
        info != null &&
        !_saving &&
        !details.isLoading &&
        info['accessLevel'] != 'VIEW' &&
        widget.device.status == DeviceStatus.online;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                vi ? 'Màu đã lưu' : 'Saved colors',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Text('${presets.length}/$_maxPresets'),
          ],
        ),
        if (details.isLoading || _saving)
          const LinearProgressIndicator()
        else if (details.hasError)
          TextButton.icon(
            onPressed: () => ref.invalidate(source),
            icon: const Icon(Icons.refresh_rounded),
            label: Text(vi ? 'Tải lại màu đã lưu' : 'Reload saved colors'),
          )
        else if (presets.isEmpty)
          Text(vi ? 'Chưa có màu nào được lưu' : 'No saved colors'),
        for (final preset in presets)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.circle, color: preset.color),
            title: Text(preset.name),
            onTap: enabled ? () => widget.onApply(preset.color) : null,
            trailing: PopupMenuButton<String>(
              enabled: enabled,
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'edit',
                  child: Text(vi ? 'Sửa màu' : 'Edit color'),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: Text(vi ? 'Xóa màu' : 'Delete color'),
                ),
              ],
              onSelected: (action) {
                if (action == 'edit') {
                  _edit(presets, preset);
                } else {
                  _confirmDelete(presets, preset);
                }
              },
            ),
          ),
        TextButton.icon(
          onPressed: enabled && presets.length < _maxPresets
              ? () => _edit(presets)
              : null,
          icon: const Icon(Icons.add_rounded),
          label: Text(vi ? 'Thêm màu' : 'Add color'),
        ),
      ],
    );
  }

  Color? _parseRgb(Object? value) {
    if (value is! List ||
        value.length != 3 ||
        value.any((part) => part is! int || part < 0 || part > 255)) {
      return null;
    }
    return Color.fromARGB(255, value[0], value[1], value[2]);
  }

  Future<void> _confirmDelete(List<_LedPreset> presets, _LedPreset item) async {
    final vi = Localizations.localeOf(context).languageCode == 'vi';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(vi ? 'Xóa màu ${item.name}?' : 'Delete ${item.name}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(vi ? 'Hủy' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(vi ? 'Xóa' : 'Delete'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _save([
      for (final preset in presets)
        if (preset.id != item.id) preset,
    ]);
  }
}
