part of '../device_detail_screen.dart';

enum _DetailTab { control, energy, history, settings }

class _DeviceDetailPanel extends ConsumerStatefulWidget {
  const _DeviceDetailPanel({required this.device, required this.uptimeInfo});

  final Device device;
  final DeviceUptimeInfo? uptimeInfo;

  @override
  ConsumerState<_DeviceDetailPanel> createState() => _DeviceDetailPanelState();
}

class _DeviceDetailPanelState extends ConsumerState<_DeviceDetailPanel> {
  final _scroll = ScrollController();
  final _summaryKey = GlobalKey();
  var _tab = _DetailTab.control;
  var _hasOpenedHistory = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _selectTab(_DetailTab tab) {
    if (_tab == tab) return;
    final summaryHeight = _summaryKey.currentContext?.size?.height;
    if (_scroll.hasClients &&
        summaryHeight != null &&
        _scroll.offset > summaryHeight) {
      _scroll.jumpTo(summaryHeight);
    }
    setState(() {
      _tab = tab;
      if (tab == _DetailTab.history) _hasOpenedHistory = true;
    });
  }

  Future<void> _toggleFavorite() async {
    final added = await ref
        .read(devicesControllerProvider.notifier)
        .toggleFavorite(widget.device.id);
    if (!mounted || added == null) return;
    final vi = Localizations.localeOf(context).languageCode == 'vi';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            added
                ? (vi ? 'Đã thêm vào thiết bị yêu thích' : 'Added to favorites')
                : (vi
                      ? 'Đã bỏ khỏi thiết bị yêu thích'
                      : 'Removed from favorites'),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final device = widget.device;
    final scheme = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final vi = Localizations.localeOf(context).languageCode == 'vi';
    final accent = device.rgbColor ?? scheme.primary;
    final roomName =
        ref
            .watch(roomsProvider)
            .where((room) => room.id == device.roomId)
            .firstOrNull
            ?.name ??
        l10n.home;
    final statusOnly =
        device.isGate ||
        device.type == DeviceType.sensor ||
        device.type == DeviceType.lock;
    final canToggle =
        device.status == DeviceStatus.online &&
        (device.isOn || device.canPowerOnRemotely);
    final deviceQuery = Uri.encodeQueryComponent(device.id);
    void editWattage() => _showEditWattageDialog(context, ref, device);
    void editDevice() => _showEditDeviceConfigSheet(context, ref, device);

    return Column(
      children: [
        DeviceDetailHeader(
          device: device,
          roomName: roomName,
          onClose: () => context.pop(),
          onEdit: editDevice,
          onToggleFavorite: _toggleFavorite,
          onAssistant: () =>
              context.push('/maintenance/assistant?deviceId=$deviceQuery'),
          onReport: () =>
              context.push('/maintenance/new?deviceId=$deviceQuery'),
        ),
        Expanded(
          child: CustomScrollView(
            controller: _scroll,
            slivers: [
              SliverToBoxAdapter(
                child: KeyedSubtree(
                  key: _summaryKey,
                  child: DeviceDetailSummary(
                    device: device,
                    onTogglePower: canToggle
                        ? () => ref
                              .read(devicesControllerProvider.notifier)
                              .updateDevice(
                                device.id,
                                DeviceCommand(isOn: !device.isOn),
                              )
                        : null,
                    onEditWattage: () => _selectTab(_DetailTab.settings),
                  ),
                ),
              ),
              PinnedHeaderSliver(
                child: Material(
                  color: scheme.surface,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    child: _DeviceDetailTabs(
                      selected: _tab,
                      labels: [
                        vi ? 'Điều khiển' : 'Control',
                        statusOnly
                            ? (vi ? 'Tình trạng' : 'Status')
                            : l10n.energy,
                        vi ? 'Lịch sử' : 'History',
                        l10n.settings,
                      ],
                      statusOnly: statusOnly,
                      onSelect: _selectTab,
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.xl,
                ),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      switch (_tab) {
                        _DetailTab.control => Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _MainControls(device: device, accent: accent),
                            if (device.isGate) ...[
                              const SizedBox(height: AppSpacing.md),
                              _GateInfoCard(canStop: !device.isDoor),
                            ],
                          ],
                        ),
                        _DetailTab.energy => Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (!statusOnly) ...[
                              DeviceDetailEnergy(device: device),
                              const SizedBox(height: AppSpacing.md),
                            ],
                            _DeviceHealthCard(
                              device: device,
                              uptimeInfo: widget.uptimeInfo,
                            ),
                          ],
                        ),
                        _DetailTab.history => const SizedBox.shrink(),
                        _DetailTab.settings => _DeviceDetailSettings(
                          device: device,
                          onEdit: editDevice,
                          onEditWattage: editWattage,
                          onRemove: () =>
                              _confirmRemoveDevice(context, ref, device),
                        ),
                      },
                      if (_hasOpenedHistory)
                        Visibility(
                          maintainState: true,
                          visible: _tab == _DetailTab.history,
                          child: _AuditHistorySection(device: device),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DeviceDetailTabs extends StatelessWidget {
  const _DeviceDetailTabs({
    required this.selected,
    required this.labels,
    required this.statusOnly,
    required this.onSelect,
  });

  final _DetailTab selected;
  final List<String> labels;
  final bool statusOnly;
  final ValueChanged<_DetailTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final icons = [
      Icons.tune_rounded,
      statusOnly ? Icons.monitor_heart_outlined : Icons.bolt_rounded,
      Icons.history_rounded,
      Icons.settings_outlined,
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          children: [
            for (final tab in _DetailTab.values)
              Expanded(
                child: Semantics(
                  selected: selected == tab,
                  child: TextButton(
                    onPressed: () => onSelect(tab),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 3,
                        vertical: AppSpacing.sm,
                      ),
                      minimumSize: const Size(0, 48),
                      backgroundColor: selected == tab
                          ? theme.colorScheme.surface
                          : Colors.transparent,
                      foregroundColor: selected == tab
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icons[tab.index], size: 16),
                        const SizedBox(height: 2),
                        Text(
                          labels[tab.index],
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: selected == tab
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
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
    );
  }
}

class _DeviceDetailSettings extends StatelessWidget {
  const _DeviceDetailSettings({
    required this.device,
    required this.onEdit,
    required this.onEditWattage,
    required this.onRemove,
  });

  final Device device;
  final VoidCallback onEdit;
  final VoidCallback onEditWattage;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final vi = Localizations.localeOf(context).languageCode == 'vi';
    final watts = device.energyWatts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: Text(
                  vi ? 'Tên và phòng thiết bị' : 'Device name and room',
                ),
                subtitle: Text(device.name),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: onEdit,
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.bolt_rounded),
                title: Text(vi ? 'Công suất định mức' : 'Rated wattage'),
                subtitle: watts != null && watts > 0
                    ? Text('${watts.toStringAsFixed(1)} W')
                    : null,
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: onEditWattage,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _ManualOverrideCard(device: device),
        const SizedBox(height: AppSpacing.md),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: scheme.error,
            minimumSize: const Size(0, 48),
          ),
          onPressed: onRemove,
          icon: const Icon(Icons.delete_outline_rounded),
          label: Text(vi ? 'Gỡ thiết bị' : 'Remove device'),
        ),
      ],
    );
  }
}
