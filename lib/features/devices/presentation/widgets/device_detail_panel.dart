part of '../device_detail_screen.dart';

enum _DetailTab { control, energy, history, settings }

class _DeviceDetailPanel extends ConsumerStatefulWidget {
  const _DeviceDetailPanel({
    required this.device,
    required this.uptimeInfo,
    super.key,
  });

  final Device device;
  final DeviceUptimeInfo? uptimeInfo;

  @override
  ConsumerState<_DeviceDetailPanel> createState() => _DeviceDetailPanelState();
}

class _DeviceDetailPanelState extends ConsumerState<_DeviceDetailPanel> {
  final _scroll = ScrollController();
  final _summaryKey = GlobalKey();
  CancelToken _shadowCancellation = CancelToken();
  var _tab = _DetailTab.control;
  var _hasOpenedHistory = false;
  Map<String, dynamic>? _shadow;
  bool _reconcilingShadow = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadShadow());
  }

  @override
  void didUpdateWidget(covariant _DeviceDetailPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.device.id != widget.device.id) {
      _shadowCancellation.cancel();
      _shadowCancellation = CancelToken();
      _shadow = null;
      _reconcilingShadow = false;
      unawaited(_loadShadow());
    }
  }

  @override
  void dispose() {
    _shadowCancellation.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadShadow({bool reconcile = false}) async {
    if (reconcile && _reconcilingShadow) return;
    if (reconcile && mounted) {
      setState(() => _reconcilingShadow = true);
    }
    final client = ref.read(cloudApiClientProvider).dio;
    final path =
        '/api/v1/devices/${Uri.encodeComponent(widget.device.id)}/shadow';
    try {
      final response = reconcile
          ? await client.post<Map<String, dynamic>>(
              '$path/reconcile',
              cancelToken: _shadowCancellation,
            )
          : await client.get<Map<String, dynamic>>(
              path,
              cancelToken: _shadowCancellation,
            );
      if (!mounted) return;
      final result = response.data?['result'];
      setState(() {
        _shadow = result is Map<String, dynamic> ? result : null;
        _reconcilingShadow = false;
      });
    } catch (_) {
      if (!mounted) return;
      if (reconcile) setState(() => _reconcilingShadow = false);
    }
  }

  void _retryConnection() {
    ref.invalidate(deviceDetailInfoProvider(widget.device.id));
    ref.invalidate(devicesControllerProvider);
    unawaited(_loadShadow());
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
    final preserveTvControl =
        device.type == DeviceType.tv && _tab == _DetailTab.control;
    final summaryEnergy = statusOnly || preserveTvControl
        ? null
        : ref
              .watch(
                deviceDetailEnergyProvider((
                  deviceId: device.id,
                  days: 30,
                  wattage: device.energyWatts,
                )),
              )
              .valueOrNull;
    final detailInfo = ref.watch(deviceDetailInfoProvider(device.id)).valueOrNull;
    final lastSeen = DateTime.tryParse('${detailInfo?['lastSeen'] ?? ''}');
    final delta = _shadow?['deltaState'];
    final shadowDeltaCount = delta is Map ? delta.length : 0;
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
                    showEnergyDetails: !preserveTvControl,
                    energyKwh: summaryEnergy?.kwh,
                    energyCostVnd: summaryEnergy?.costVnd,
                    ratedWattage: summaryEnergy?.wattage,
                    lastSeen: lastSeen,
                    shadowDeltaCount: shadowDeltaCount,
                    isReconcilingShadow: _reconcilingShadow,
                    onRetryConnection: _retryConnection,
                    onReconcileShadow: () => _loadShadow(reconcile: true),
                    onTogglePower: canToggle
                        ? () => ref
                              .read(devicesControllerProvider.notifier)
                              .updateDevice(
                                device.id,
                                DeviceCommand(isOn: !device.isOn),
                              )
                        : null,
                    onEditWattage: device.type == DeviceType.tv
                        ? () => _selectTab(_DetailTab.settings)
                        : editWattage,
                  ),
                ),
              ),
              if (device.type != DeviceType.tv && device.isOverrideActive)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.sm,
                      AppSpacing.md,
                      0,
                    ),
                    child: Card(
                      color: scheme.tertiaryContainer,
                      margin: EdgeInsets.zero,
                      child: ListTile(
                        textColor: scheme.onTertiaryContainer,
                        iconColor: scheme.onTertiaryContainer,
                        leading: const Icon(Icons.lock_clock_outlined),
                        title: Text(vi ? 'Ghi đè thủ công' : 'Manual override'),
                        subtitle: Text(device.formattedOverrideTime),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => _selectTab(_DetailTab.settings),
                      ),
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
                            : (vi ? 'Năng lượng' : 'Energy'),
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
                              DeviceDetailEnergy(
                                device: device,
                                onEditWattage: editWattage,
                              ),
                              const SizedBox(height: AppSpacing.md),
                              _DeviceActivityCard(
                                uptimeInfo: widget.uptimeInfo,
                              ),
                              const SizedBox(height: AppSpacing.md),
                            ],
                            if (statusOnly)
                              _DeviceStatusCard(
                                device: device,
                                onEditWattage: editWattage,
                              ),
                            if (device.isGate ||
                                device.healthPercent != null ||
                                device.safetyTripped == true ||
                                device.chatteringWarning == true) ...[
                              if (statusOnly)
                                const SizedBox(height: AppSpacing.md),
                              _DeviceHealthCard(device: device),
                            ],
                          ],
                        ),
                        _DetailTab.history => const SizedBox.shrink(),
                        _DetailTab.settings => _DeviceDetailSettings(
                          device: device,
                          roomName: roomName,
                          initialShadow: _shadow,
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

class _DeviceStatusCard extends ConsumerWidget {
  const _DeviceStatusCard({required this.device, required this.onEditWattage});

  final Device device;
  final VoidCallback onEditWattage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context);
    final vi = locale.languageCode == 'vi';
    final format = NumberFormat('0.#', locale.toLanguageTag());
    final watts = device.energyWatts;
    final cycles = device.switchCycles;
    final health = device.healthPercent;
    final isSensor = device.type == DeviceType.sensor;
    final info = isSensor
        ? ref.watch(deviceDetailInfoProvider(device.id)).valueOrNull
        : null;
    final state = info?['currentState'];
    final battery = state is Map
        ? state['batteryPercent'] ?? state['battery']
        : null;
    final rssi = state is Map ? state['rssi'] : null;
    final metrics = [
      if (device.isGate) ...[
        (vi ? 'Tổng chu kỳ' : 'Total cycles', cycles?.toString() ?? '—'),
        (
          vi ? 'Độ bền ước tính' : 'Estimated lifespan',
          health == null ? '—' : '${format.format(health)}%',
        ),
      ] else if (isSensor) ...[
        (
          vi ? 'Nguồn / Pin' : 'Power / Battery',
          battery == null ? '—' : '$battery%',
        ),
        (
          vi ? 'Tín hiệu sóng' : 'Signal strength',
          rssi == null ? '—' : '$rssi dBm',
        ),
      ] else
        (
          vi ? 'Kết nối' : 'Connection',
          device.status == DeviceStatus.online
              ? l10n.deviceOnline
              : l10n.deviceOffline,
        ),
      (
        vi ? 'Công suất định mức' : 'Rated wattage',
        watts == null ? '—' : '${format.format(watts)} W',
      ),
    ];
    return GlassContainer(
      radius: AppRadius.card,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            vi ? 'Tình trạng thiết bị' : 'Device status',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm,
            children: [
              for (final (label, value) in metrics)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: theme.textTheme.bodySmall),
                    Text(value, style: theme.textTheme.titleSmall),
                  ],
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          TextButton.icon(
            onPressed: onEditWattage,
            icon: const Icon(Icons.edit_outlined, size: 16),
            label: Text(vi ? 'Sửa công suất định mức' : 'Edit rated wattage'),
          ),
        ],
      ),
    );
  }
}

class _DeviceActivityCard extends StatelessWidget {
  const _DeviceActivityCard({required this.uptimeInfo});

  final DeviceUptimeInfo? uptimeInfo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final vi = locale.languageCode == 'vi';
    final format = NumberFormat('0.#', locale.toLanguageTag());
    final info = uptimeInfo;
    final points = {
      for (final point in info?.timelinePoints ?? <UptimeTimelinePoint>[])
        point.hour: point,
    };
    final metrics = [
      (vi ? 'Tổng thời gian' : 'Total time', info?.totalHours),
      (vi ? 'Thời gian bật' : 'Time on', info?.onHours),
      (vi ? 'Thời gian tắt' : 'Time off', info?.offHours),
    ];
    return GlassContainer(
      radius: AppRadius.card,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            vi ? 'Tần suất hoạt động 24h' : '24-hour activity',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm,
            children: [
              for (final (label, value) in metrics)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: theme.textTheme.bodySmall),
                    Text(
                      value == null
                          ? '—'
                          : '${format.format(value)} ${vi ? 'giờ' : 'h'}',
                      style: theme.textTheme.titleSmall,
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            info == null
                ? (vi ? 'Chưa có dữ liệu hoạt động' : 'No activity data')
                : (vi
                      ? '7 ngày qua · ${format.format(info.uptimePercent)}% thời gian bật'
                      : 'Past 7 days · ${format.format(info.uptimePercent)}% time on'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          if (points.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text(vi ? 'Hôm nay' : 'Today', style: theme.textTheme.labelMedium),
            const SizedBox(height: AppSpacing.xs),
            SizedBox(
              height: 24,
              child: Row(
                children: [
                  for (var hour = 0; hour < 24; hour++)
                    _hourBar(hour, points[hour], colors, vi),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final hour in [
                  '00:00',
                  '06:00',
                  '12:00',
                  '18:00',
                  '23:00',
                ])
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: switch (hour) {
                        '00:00' => Alignment.centerLeft,
                        '23:00' => Alignment.centerRight,
                        _ => Alignment.center,
                      },
                      child: Text(hour, style: theme.textTheme.labelSmall),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.xs,
              children: [
                for (final (label, color) in [
                  (vi ? 'Bật' : 'On', colors.primary),
                  (vi ? 'Tắt' : 'Off', colors.surfaceContainerHighest),
                ])
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.square_rounded, size: 10, color: color),
                      const SizedBox(width: AppSpacing.xs),
                      Text(label, style: theme.textTheme.labelSmall),
                    ],
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _hourBar(
    int hour,
    UptimeTimelinePoint? point,
    ColorScheme colors,
    bool vi,
  ) {
    final onSeconds = point?.state.toUpperCase() == 'ON'
        ? point!.durationSeconds.clamp(0, 3600)
        : 0;
    final time = '${hour.toString().padLeft(2, '0')}:00';
    final minutes = (onSeconds / 60).ceil();
    return Expanded(
      child: Tooltip(
        message: point == null
            ? '$time · ${vi ? 'Chưa có dữ liệu' : 'No data'}'
            : '$time · $minutes ${vi ? 'phút bật' : 'min on'}',
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 1),
          decoration: BoxDecoration(
            color: onSeconds > 0
                ? Color.alphaBlend(
                    colors.primary.withValues(
                      alpha: (onSeconds / 3600).clamp(0.25, 1.0),
                    ),
                    colors.surfaceContainerHighest,
                  )
                : colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
        ),
      ),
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
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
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
                          ? theme.colorScheme.primaryContainer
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
                        Icon(icons[tab.index], size: 17),
                        const SizedBox(height: 2),
                        Text(
                          labels[tab.index],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: selected == tab
                                ? FontWeight.w700
                                : FontWeight.w500,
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

class _DeviceDetailSettings extends ConsumerWidget {
  const _DeviceDetailSettings({
    required this.device,
    required this.roomName,
    required this.onEdit,
    required this.onEditWattage,
    required this.onRemove,
    this.initialShadow,
  });

  final Device device;
  final String roomName;
  final Map<String, dynamic>? initialShadow;
  final VoidCallback onEdit;
  final VoidCallback onEditWattage;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final vi = Localizations.localeOf(context).languageCode == 'vi';
    final l10n = context.l10n;
    final watts = device.energyWatts;
    final details = ref.watch(deviceDetailInfoProvider(device.id));
    final info = details.valueOrNull;
    final state = info?['currentState'];
    final settings = info?['settings'];
    String? value(String key) =>
        (info?[key] ??
                (state is Map ? state[key] : null) ??
                (settings is Map ? settings[key] : null))
            ?.toString();
    final lastSeen = DateTime.tryParse(value('lastSeen') ?? '');
    final access = value('accessLevel');
    final readOnly = access == 'VIEW';
    final connection = switch (value('status')) {
      'UNKNOWN' => vi ? 'Không xác định' : 'Unknown',
      'ERROR' => vi ? 'Lỗi kết nối' : 'Connection error',
      'UNCLAIMED' => vi ? 'Chưa kích hoạt' : 'Unclaimed',
      _ =>
        device.status == DeviceStatus.online
            ? l10n.deviceOnline
            : l10n.deviceOffline,
    };
    final infoRows = [
      (vi ? 'Mã thiết bị (ID)' : 'Device ID', device.id, true),
      (
        vi ? 'Loại thiết bị' : 'Device type',
        value('deviceType') ?? device.rawType ?? device.type.name,
        false,
      ),
      (vi ? 'Phòng' : 'Room', roomName, false),
      (
        vi ? 'Quyền tự động hóa' : 'Automation',
        device.isOverrideActive
            ? (vi ? 'Ghi đè thủ công' : 'Manual override')
            : (vi ? 'Tự động hoạt động' : 'Automation active'),
        false,
      ),
      (
        vi ? 'Kiểu máy' : 'Model',
        value('model') ?? 'HESTA Standard',
        false,
      ),
      (
        vi ? 'Số sê-ri' : 'Serial number',
        value('serialNumber') ??
            (device.id.length >= 8
                ? device.id.substring(0, 8).toUpperCase()
                : device.id.toUpperCase()),
        true,
      ),
      (
        vi ? 'Node điều khiển' : 'Controller node',
        value('nodeName') ??
            value('nodeId') ??
            (vi ? 'Gateway trung tâm' : 'Central Gateway'),
        false,
      ),
      if (value('gpioPin') case final pin?) ('GPIO', pin, false),
      if (value('macAddress') case final address?)
        (vi ? 'Địa chỉ MAC' : 'MAC address', address, true),
      if (value('ipAddress') case final address?)
        (vi ? 'Địa chỉ IP' : 'IP address', address, true),
      if (value('firmwareVersion') case final firmware?)
        (vi ? 'Phiên bản phần mềm' : 'Firmware version', firmware, false),
      (vi ? 'Trạng thái kết nối' : 'Connection status', connection, false),
      (
        vi ? 'Cập nhật lần cuối' : 'Last seen',
        lastSeen != null
            ? DateFormat.yMd(
                Localizations.localeOf(context).toLanguageTag(),
              ).add_jm().format(lastSeen.toLocal())
            : (vi ? 'Chưa ghi nhận' : 'Not recorded'),
        false,
      ),
    ];
    final sectionStyle = theme.textTheme.titleSmall?.copyWith(
      color: scheme.onSurfaceVariant,
      fontWeight: FontWeight.w700,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            vi ? 'Cấu hình chung' : 'General settings',
            style: sectionStyle,
          ),
        ),
        Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: scheme.outlineVariant),
          ),
          child: Column(
            children: [
              ListTile(
                minVerticalPadding: 12,
                leading: const Icon(Icons.edit_outlined),
                title: Text(
                  vi ? 'Tên và phòng thiết bị' : 'Device name and room',
                ),
                subtitle: Text('${device.name} · $roomName'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: readOnly ? null : onEdit,
              ),
              const Divider(height: 1, indent: 56),
              ListTile(
                minVerticalPadding: 12,
                leading: const Icon(Icons.bolt_rounded),
                title: Text(vi ? 'Công suất định mức' : 'Rated wattage'),
                subtitle: Text(
                  watts != null && watts > 0
                      ? '${watts.toStringAsFixed(1)} W'
                      : (vi ? 'Chưa cấu hình' : 'Not configured'),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: readOnly ? null : onEditWattage,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            vi ? 'Thông số thiết bị' : 'Device specifications',
            style: sectionStyle,
          ),
        ),
        Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: scheme.outlineVariant),
          ),
          child: ExpansionTile(
            initiallyExpanded: true,
            shape: const Border(),
            collapsedShape: const Border(),
            leading: Icon(DeviceVisuals.iconFor(device)),
            title: Text(vi ? 'Thông tin thiết bị' : 'Device information'),
            children: [
              for (var i = 0; i < infoRows.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  dense: true,
                  title: Text(infoRows[i].$1),
                  subtitle: Text(infoRows[i].$2),
                  trailing: infoRows[i].$3
                      ? IconButton(
                          tooltip: vi
                              ? 'Sao chép ${infoRows[i].$1}'
                              : 'Copy ${infoRows[i].$1}',
                          icon: const Icon(Icons.copy_outlined, size: 18),
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(text: infoRows[i].$2),
                            );
                            ScaffoldMessenger.of(context)
                              ..hideCurrentSnackBar()
                              ..showSnackBar(
                                SnackBar(
                                  content: Text(
                                    vi
                                        ? 'Đã sao chép ${infoRows[i].$1}'
                                        : 'Copied ${infoRows[i].$1}',
                                  ),
                                ),
                              );
                          },
                        )
                      : null,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (!readOnly) ...[
          _ManualOverrideCard(device: device),
          const SizedBox(height: AppSpacing.md),
        ],
        if (info != null || initialShadow != null)
          _DeviceShadowSettings(
            key: ValueKey(device.id),
            deviceId: device.id,
            canReconcile: !readOnly,
            initialShadow: initialShadow,
          ),
        if (!readOnly) ...[
          const SizedBox(height: AppSpacing.md),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: scheme.error,
              side: BorderSide(color: scheme.error.withValues(alpha: 0.45)),
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
            ),
            onPressed: onRemove,
            icon: const Icon(Icons.delete_outline_rounded),
            label: Text(vi ? 'Gỡ thiết bị' : 'Remove device'),
          ),
        ],
      ],
    );
  }
}

class _DeviceShadowSettings extends ConsumerStatefulWidget {
  const _DeviceShadowSettings({
    required this.deviceId,
    required this.canReconcile,
    this.initialShadow,
    super.key,
  });

  final String deviceId;
  final bool canReconcile;
  final Map<String, dynamic>? initialShadow;

  @override
  ConsumerState<_DeviceShadowSettings> createState() =>
      _DeviceShadowSettingsState();
}

class _DeviceShadowSettingsState extends ConsumerState<_DeviceShadowSettings> {
  final _cancellation = CancelToken();
  Map<String, dynamic>? _shadow;
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _shadow = widget.initialShadow;
  }

  @override
  void didUpdateWidget(covariant _DeviceShadowSettings oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_shadow == null && widget.initialShadow != null) {
      _shadow = widget.initialShadow;
    }
  }

  @override
  void dispose() {
    _cancellation.cancel();
    super.dispose();
  }

  Future<void> _load({bool reconcile = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    final client = ref.read(cloudApiClientProvider).dio;
    final path =
        '/api/v1/devices/${Uri.encodeComponent(widget.deviceId)}/shadow';
    try {
      final response = reconcile
          ? await client.post<Map<String, dynamic>>(
              '$path/reconcile',
              cancelToken: _cancellation,
            )
          : await client.get<Map<String, dynamic>>(
              path,
              cancelToken: _cancellation,
            );
      if (!mounted) return;
      final result = response.data?['result'];
      setState(() {
        _shadow = result is Map<String, dynamic> ? result : null;
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context);
    final vi = locale.languageCode == 'vi';
    final theme = Theme.of(context);
    final shadow = _shadow;
    final delta = shadow?['deltaState'];
    final deltaKeys = delta is Map ? delta.keys : const [];
    final inSync = shadow?['inSync'] == true && deltaKeys.isEmpty;
    final dateFormat = DateFormat.jm(locale.toLanguageTag());
    final status = inSync
        ? (vi ? 'Đã khớp hoàn toàn' : 'In sync')
        : deltaKeys.isEmpty
        ? (vi ? 'Chưa đồng bộ' : 'Out of sync')
        : (vi
              ? 'Lệch ${deltaKeys.length} trạng thái'
              : '${deltaKeys.length} pending states');

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Card(
        margin: EdgeInsets.zero,
        child: ExpansionTile(
          leading: const Icon(Icons.layers_outlined),
          title: Text(vi ? 'Kiểm tra đồng bộ thiết bị' : 'Device sync status'),
          subtitle: shadow == null ? null : Text(status),
          onExpansionChanged: (expanded) {
            if (expanded && shadow == null) unawaited(_load());
          },
          childrenPadding: const EdgeInsets.all(AppSpacing.md),
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (shadow != null) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (key, label) in [
                    ('desired', vi ? 'Lệnh trên ứng dụng' : 'Requested state'),
                    ('reported', vi ? 'Thiết bị phản hồi' : 'Reported state'),
                  ])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.sm),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(label, style: theme.textTheme.labelMedium),
                            Text(
                              '${vi ? 'Bản ghi số' : 'Version'} ${shadow['${key}Version'] ?? '—'}',
                            ),
                            if (DateTime.tryParse(
                                  '${shadow['${key}UpdatedAt']}',
                                )
                                case final time?)
                              Text(
                                dateFormat.format(time.toLocal()),
                                style: theme.textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              if (deltaKeys.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  vi
                      ? 'Các trạng thái đang chờ cập nhật'
                      : 'States awaiting update',
                ),
                Wrap(
                  spacing: AppSpacing.sm,
                  children: [
                    for (final key in deltaKeys)
                      Chip(label: Text(key.toString())),
                  ],
                ),
              ],
            ],
            if (_failed || (shadow == null && !_busy))
              Text(
                _failed
                    ? (vi
                          ? 'Không cập nhật được trạng thái đồng bộ.'
                          : 'Could not update sync status.')
                    : (vi ? 'Chưa có dữ liệu đồng bộ.' : 'No sync data yet.'),
              ),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                TextButton.icon(
                  onPressed: _busy ? null : () => _load(),
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(vi ? 'Làm mới' : 'Refresh'),
                ),
                if (shadow != null && !inSync && widget.canReconcile)
                  FilledButton.tonal(
                    onPressed: _busy ? null : () => _load(reconcile: true),
                    child: Text(
                      vi ? 'Gửi lại lệnh đồng bộ' : 'Resend sync command',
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
