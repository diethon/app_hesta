import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/glass_tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../home/data/home_providers.dart';
import '../../rooms/data/room_providers.dart';
import '../../rooms/domain/room.dart';
import '../data/device_providers.dart';
import '../domain/device_onboarding_models.dart';
import 'onboarding_controller.dart';

/// Thêm thiết bị mới: Quét QR → Xác nhận → Bluetooth → Wi-Fi → Gán phòng.
class AddDeviceScreen extends ConsumerStatefulWidget {
  const AddDeviceScreen({super.key});

  @override
  ConsumerState<AddDeviceScreen> createState() => _AddDeviceScreenState();
}

/// Năm bước hiển thị trên thanh tiến trình.
const _steps = <(IconData, String)>[
  (Icons.qr_code_scanner_rounded, 'Quét QR'),
  (Icons.verified_outlined, 'Xác nhận'),
  (Icons.bluetooth_rounded, 'Bluetooth'),
  (Icons.wifi_rounded, 'Wi-Fi'),
  (Icons.meeting_room_outlined, 'Gán phòng'),
];

int _stepIndex(OnboardingStep step) => switch (step) {
  OnboardingStep.scanQr => 0,
  OnboardingStep.verifyDevice => 1,
  OnboardingStep.bleScanning || OnboardingStep.bleConnected => 2,
  OnboardingStep.wifiProvisioning || OnboardingStep.mqttConnecting => 3,
  OnboardingStep.homeRoomSelection ||
  OnboardingStep.claiming ||
  OnboardingStep.completed => 4,
  OnboardingStep.error => -1,
};

class _AddDeviceScreenState extends ConsumerState<AddDeviceScreen> {
  final TextEditingController _qrInputController = TextEditingController();
  final TextEditingController _ssidController = TextEditingController(
    text: 'Hesta_Home_5G',
  );
  final TextEditingController _wifiPasswordController = TextEditingController(
    text: 'hesta@2026',
  );
  final TextEditingController _deviceNameController = TextEditingController();
  late final MobileScannerController _scannerController;

  bool _obscureWifiPassword = true;

  /// Bước cuối cùng hợp lệ (để thanh tiến trình vẫn đúng khi đang lỗi).
  int _lastStepIndex = 0;

  @override
  void initState() {
    super.initState();
    _scannerController = MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
      facing: CameraFacing.back,
      torchEnabled: false,
    );
  }

  @override
  void dispose() {
    _scannerController.dispose();
    _qrInputController.dispose();
    _ssidController.dispose();
    _wifiPasswordController.dispose();
    _deviceNameController.dispose();
    super.dispose();
  }

  void _handleBack(OnboardingStep step) {
    if (step == OnboardingStep.completed) {
      ref.read(devicesControllerProvider.notifier).refresh();
      context.go('/home');
    } else {
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(onboardingControllerProvider);
    final notifier = ref.read(onboardingControllerProvider.notifier);

    final index = _stepIndex(state.step);
    if (index >= 0) _lastStepIndex = index;
    final isError = state.step == OnboardingStep.error;
    final isDone = state.step == OnboardingStep.completed;

    final subtitle = isError
        ? 'Đã có lỗi xảy ra'
        : isDone
        ? 'Hoàn tất'
        : 'Bước ${_lastStepIndex + 1}/${_steps.length} · ${_steps[_lastStepIndex].$2}';

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AmbientBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              GlassAppBar(
                title: 'Thêm thiết bị',
                subtitle: subtitle,
                onBack: () => _handleBack(state.step),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  AppSpacing.xs,
                  AppSpacing.screen,
                  AppSpacing.sm,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: _StepIndicator(
                    current: _lastStepIndex,
                    completed: isDone,
                    error: isError,
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screen,
                    AppSpacing.md,
                    AppSpacing.screen,
                    AppSpacing.xl,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: AnimatedSwitcher(
                        duration: GlassTokens.durationMed,
                        switchInCurve: GlassTokens.curve,
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween(
                              begin: const Offset(0, 0.03),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        ),
                        child: KeyedSubtree(
                          key: ValueKey(isError ? -1 : (isDone ? 99 : index)),
                          child: _buildStepContent(state, notifier),
                        ),
                      ),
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

  Widget _buildStepContent(
    OnboardingState state,
    OnboardingController notifier,
  ) {
    switch (state.step) {
      case OnboardingStep.scanQr:
        return _buildScanQrStep(state, notifier);
      case OnboardingStep.verifyDevice:
        return _buildVerifyDeviceStep(state, notifier);
      case OnboardingStep.bleScanning:
      case OnboardingStep.bleConnected:
        return _buildBleStep(state, notifier);
      case OnboardingStep.wifiProvisioning:
      case OnboardingStep.mqttConnecting:
        return _buildWifiStep(state, notifier);
      case OnboardingStep.homeRoomSelection:
      case OnboardingStep.claiming:
        return _buildHomeRoomStep(state, notifier);
      case OnboardingStep.completed:
        return _buildCompletedStep(state);
      case OnboardingStep.error:
        return _buildErrorStep(state, notifier);
    }
  }

  // ───────────────────────────────────────────────────────────────────────
  // BƯỚC 1: QUÉT QR
  // ───────────────────────────────────────────────────────────────────────
  Widget _buildScanQrStep(
    OnboardingState state,
    OnboardingController notifier,
  ) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _StepHeader(
          title: 'Quét mã QR thiết bị',
          subtitle: 'Mã QR được in trên thân thiết bị hoặc tem dán kèm hộp.',
        ),
        const SizedBox(height: AppSpacing.lg),
        GlassContainer(
          radius: AppRadius.card,
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: AspectRatio(
            aspectRatio: 1.1,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.card - 6),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: Colors.black,
                    child: MobileScanner(
                      controller: _scannerController,
                      onDetect: (BarcodeCapture capture) {
                        for (final barcode in capture.barcodes) {
                          final raw = barcode.rawValue;
                          if (raw != null && raw.trim().isNotEmpty) {
                            notifier.onQrScanned(raw.trim());
                            break;
                          }
                        }
                      },
                      errorBuilder: (context, error) => _ScannerError(
                        message:
                            'Không mở được camera (${error.errorCode.name}).\n'
                            'Hãy cấp quyền camera hoặc nhập mã bên dưới.',
                      ),
                    ),
                  ),
                  // Khung ngắm 4 góc.
                  const Padding(
                    padding: EdgeInsets.all(40),
                    child: CustomPaint(painter: _ReticlePainter()),
                  ),
                  Positioned(
                    top: AppSpacing.sm + 2,
                    right: AppSpacing.sm + 2,
                    child: Row(
                      children: [
                        _ScannerToolButton(
                          icon: Icons.flip_camera_ios_rounded,
                          tooltip: 'Đổi camera trước/sau',
                          onTap: () => _scannerController.switchCamera(),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        _ScannerToolButton(
                          icon: Icons.flash_on_rounded,
                          tooltip: 'Bật/tắt đèn flash',
                          onTap: () => _scannerController.toggleTorch(),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: AppSpacing.md,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          'Đưa mã QR vào giữa khung',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        const _OrDivider(label: 'hoặc nhập mã thủ công'),
        const SizedBox(height: AppSpacing.lg),
        _Section(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _qrInputController,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: 'Mã token / nội dung QR',
                  hintText: 'syna://device/register?token=...',
                  prefixIcon: const Icon(Icons.qr_code_2_rounded),
                  suffixIcon: IconButton(
                    tooltip: 'Xoá',
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: _qrInputController.clear,
                  ),
                ),
                onSubmitted: (text) {
                  if (text.trim().isNotEmpty && !state.isLoading) {
                    notifier.onQrScanned(text.trim());
                  }
                },
              ),
              const SizedBox(height: AppSpacing.md),
              _PrimaryButton(
                label: state.isLoading ? 'Đang kiểm tra...' : 'Xác thực mã',
                icon: Icons.arrow_forward_rounded,
                busy: state.isLoading,
                onPressed: () {
                  final text = _qrInputController.text.trim();
                  if (text.isNotEmpty) notifier.onQrScanned(text);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ───────────────────────────────────────────────────────────────────────
  // BƯỚC 2: XÁC NHẬN THIẾT BỊ
  // ───────────────────────────────────────────────────────────────────────
  Widget _buildVerifyDeviceStep(
    OnboardingState state,
    OnboardingController notifier,
  ) {
    final preview = state.preview;
    if (preview == null) {
      return const Padding(
        padding: EdgeInsets.only(top: AppSpacing.xxl),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _StepBadge(
          icon: Icons.devices_other_rounded,
          color: AppColors.auroraMint,
        ),
        const SizedBox(height: AppSpacing.md),
        _StepHeader(
          eyebrow: 'Đã tìm thấy thiết bị',
          title: preview.name,
          subtitle:
              'Kiểm tra thông tin bên dưới rồi tiếp tục ghép nối Bluetooth và '
              'cấu hình Wi-Fi.',
        ),
        const SizedBox(height: AppSpacing.lg),
        _Section(
          child: Column(
            children: [
              _InfoRow(
                icon: Icons.category_outlined,
                label: 'Loại thiết bị',
                value: preview.deviceType,
              ),
              const _RowDivider(),
              _InfoRow(
                icon: Icons.memory_rounded,
                label: 'Model',
                value: preview.model ?? '—',
              ),
              if (preview.serialNumber != null) ...[
                const _RowDivider(),
                _InfoRow(
                  icon: Icons.tag_rounded,
                  label: 'Số serial',
                  value: preview.serialNumber!,
                  monospace: true,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Row(
          children: [
            Expanded(
              child: _SecondaryButton(label: 'Huỷ', onPressed: notifier.reset),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              flex: 2,
              child: _PrimaryButton(
                label: 'Tiếp tục',
                icon: Icons.arrow_forward_rounded,
                busy: state.isLoading,
                onPressed: notifier.confirmDevice,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ───────────────────────────────────────────────────────────────────────
  // BƯỚC 3: BLUETOOTH
  // ───────────────────────────────────────────────────────────────────────
  Widget _buildBleStep(OnboardingState state, OnboardingController notifier) {
    final theme = Theme.of(context);
    final target = state.selectedBleDevice;
    final scanning = target == null && state.isLoading;
    final notFound = target == null && !state.isLoading;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: _BluetoothPulse(
            active: scanning || (target != null && state.isLoading),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _StepHeader(
          title: target != null
              ? 'Đã thấy thiết bị'
              : (scanning ? 'Đang tìm thiết bị...' : 'Chưa tìm thấy thiết bị'),
          subtitle:
              'Cấp nguồn cho thiết bị (ESP32) và để điện thoại ở gần '
              '(dưới 2 m).',
        ),
        const SizedBox(height: AppSpacing.lg),
        if (target != null) ...[
          _Section(
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.auroraMint.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: const Icon(
                    Icons.memory_rounded,
                    color: AppColors.auroraMintOnLight,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        target.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        target.id,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                          color: _muted(theme),
                        ),
                      ),
                    ],
                  ),
                ),
                _SignalBadge(rssi: target.rssi),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _PrimaryButton(
            label: state.isLoading ? 'Đang kết nối...' : 'Kết nối Bluetooth',
            icon: Icons.bluetooth_connected_rounded,
            busy: state.isLoading,
            onPressed: () => notifier.connectBleDevice(target),
          ),
        ] else if (notFound) ...[
          _Notice(
            icon: Icons.bluetooth_disabled_rounded,
            color: AppColors.auroraWarning,
            text:
                state.errorMessage ??
                'Không tìm thấy thiết bị (Smart Slug / SYNA-ESP32). Kiểm tra nguồn điện '
                    'và bật Bluetooth trên điện thoại.',
          ),
          const SizedBox(height: AppSpacing.lg),
          _PrimaryButton(
            label: 'Quét lại',
            icon: Icons.refresh_rounded,
            onPressed: notifier.confirmDevice,
          ),
        ],
      ],
    );
  }

  // ───────────────────────────────────────────────────────────────────────
  // BƯỚC 4: WI-FI & MQTT
  // ───────────────────────────────────────────────────────────────────────
  Widget _buildWifiStep(OnboardingState state, OnboardingController notifier) {
    final showProgress =
        state.isLoading ||
        state.step == OnboardingStep.mqttConnecting ||
        state.wifiConnected;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _StepBadge(icon: Icons.wifi_rounded),
        const SizedBox(height: AppSpacing.md),
        const _StepHeader(
          title: 'Kết nối Wi-Fi',
          subtitle:
              'Thiết bị chỉ hỗ trợ Wi-Fi 2.4 GHz. Thông tin được gửi qua '
              'Bluetooth và không lưu trên máy chủ.',
        ),
        const SizedBox(height: AppSpacing.lg),
        _Section(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _ssidController,
                enabled: !state.isLoading,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Tên mạng (SSID)',
                  prefixIcon: Icon(Icons.wifi_outlined),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _wifiPasswordController,
                enabled: !state.isLoading,
                obscureText: _obscureWifiPassword,
                decoration: InputDecoration(
                  labelText: 'Mật khẩu',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    tooltip: _obscureWifiPassword
                        ? 'Hiện mật khẩu'
                        : 'Ẩn mật khẩu',
                    icon: Icon(
                      _obscureWifiPassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 20,
                    ),
                    onPressed: () => setState(
                      () => _obscureWifiPassword = !_obscureWifiPassword,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (showProgress) ...[
          const SizedBox(height: AppSpacing.md),
          _Section(
            child: Column(
              children: [
                const _ChecklistItem(
                  title: 'Gửi thông tin qua Bluetooth',
                  done: true,
                ),
                _ChecklistItem(
                  title: 'Thiết bị kết nối Wi-Fi',
                  done: state.wifiConnected,
                  loading: state.isLoading && !state.wifiConnected,
                ),
                _ChecklistItem(
                  title: 'Tìm máy chủ & kết nối MQTT',
                  done: state.mqttConnected,
                  loading:
                      state.isLoading &&
                      state.wifiConnected &&
                      !state.mqttConnected,
                  last: true,
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        _PrimaryButton(
          label: state.isLoading ? 'Đang cấu hình...' : 'Kết nối thiết bị',
          icon: Icons.send_rounded,
          busy: state.isLoading,
          onPressed: () => notifier.submitWifiCredentials(
            _ssidController.text,
            _wifiPasswordController.text,
          ),
        ),
      ],
    );
  }

  // ───────────────────────────────────────────────────────────────────────
  // BƯỚC 5: TÊN, NHÀ & PHÒNG
  // ───────────────────────────────────────────────────────────────────────
  Widget _buildHomeRoomStep(
    OnboardingState state,
    OnboardingController notifier,
  ) {
    final theme = Theme.of(context);
    final homesAsync = ref.watch(myHomesProvider);
    final homes = homesAsync.valueOrNull ?? [];

    final selectedHomeId = homes.any((h) => h.id == state.selectedHomeId)
        ? state.selectedHomeId
        : (homes.isNotEmpty ? homes.first.id : null);

    if (state.selectedHomeId != selectedHomeId && selectedHomeId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        notifier.updateSelectedHomeAndRoom(homeId: selectedHomeId);
      });
    }

    final roomsAsync = selectedHomeId != null
        ? ref.watch(roomsForHomeProvider(selectedHomeId))
        : null;
    final rooms = roomsAsync?.valueOrNull ?? const <Room>[];

    final selectedRoomId = rooms.any((r) => r.id == state.selectedRoomId)
        ? state.selectedRoomId
        : (rooms.isNotEmpty ? rooms.first.id : null);

    if (state.selectedRoomId != selectedRoomId && selectedRoomId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        notifier.updateSelectedHomeAndRoom(roomId: selectedRoomId);
      });
    }

    if (_deviceNameController.text.isEmpty && state.customDeviceName != null) {
      _deviceNameController.text = state.customDeviceName!;
    }

    final isHomesLoading = homesAsync.isLoading;
    final isRoomsLoading = roomsAsync?.isLoading ?? false;
    final muted = _muted(theme);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _StepBadge(icon: Icons.meeting_room_outlined),
        const SizedBox(height: AppSpacing.md),
        const _StepHeader(
          title: 'Đặt tên & chọn phòng',
          subtitle: 'Thiết bị sẽ hiện trong phòng bạn chọn ở trang chủ.',
        ),
        const SizedBox(height: AppSpacing.lg),
        _Section(
          child: TextField(
            controller: _deviceNameController,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (val) =>
                notifier.updateSelectedHomeAndRoom(customName: val),
            decoration: const InputDecoration(
              labelText: 'Tên thiết bị',
              hintText: 'VD: Đèn phòng khách',
              prefixIcon: Icon(Icons.edit_outlined),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _Section(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _FieldLabel(icon: Icons.home_outlined, label: 'Ngôi nhà'),
              const SizedBox(height: AppSpacing.sm),
              if (isHomesLoading && homes.isEmpty)
                _LoadingLine(text: 'Đang tải danh sách nhà...', color: muted)
              else
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final h in homes)
                      GlassFilterChip(
                        label: h.name,
                        selected: h.id == selectedHomeId,
                        onTap: () => notifier.updateSelectedHomeAndRoom(
                          homeId: h.id,
                          clearRoom: true,
                        ),
                      ),
                    _AddChip(
                      label: 'Nhà mới',
                      onTap: () => _showCreateHomeDialog(notifier),
                    ),
                  ],
                ),
              const SizedBox(height: AppSpacing.lg),
              const _FieldLabel(
                icon: Icons.meeting_room_outlined,
                label: 'Phòng',
              ),
              const SizedBox(height: AppSpacing.sm),
              if (selectedHomeId == null)
                Text(
                  'Chọn hoặc tạo một ngôi nhà trước.',
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                )
              else if (isRoomsLoading && rooms.isEmpty)
                _LoadingLine(text: 'Đang tải danh sách phòng...', color: muted)
              else
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final r in rooms)
                      GlassFilterChip(
                        label: r.name,
                        selected: r.id == selectedRoomId,
                        onTap: () =>
                            notifier.updateSelectedHomeAndRoom(roomId: r.id),
                      ),
                    _AddChip(
                      label: 'Phòng mới',
                      onTap: () =>
                          _showCreateRoomDialog(notifier, selectedHomeId),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        _PrimaryButton(
          label: state.isLoading ? 'Đang lưu thiết bị...' : 'Hoàn tất',
          icon: Icons.check_rounded,
          busy: state.isLoading,
          onPressed: notifier.claimDevice,
        ),
      ],
    );
  }

  Future<String?> _askName({
    required String title,
    required String label,
    required String hint,
    required String confirm,
  }) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: label, hintText: hint),
          onSubmitted: (v) {
            if (v.trim().isNotEmpty) Navigator.of(ctx).pop(v.trim());
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Huỷ'),
          ),
          FilledButton(
            onPressed: () {
              final name = controller.text.trim();
              if (name.isNotEmpty) Navigator.of(ctx).pop(name);
            },
            child: Text(confirm),
          ),
        ],
      ),
    );
    // Hộp thoại còn đang chạy animation đóng → huỷ controller sau đó.
    unawaited(
      Future<void>.delayed(
        const Duration(milliseconds: 600),
        controller.dispose,
      ),
    );
    return result;
  }

  Future<void> _showCreateHomeDialog(OnboardingController notifier) async {
    final created = await _askName(
      title: 'Tạo ngôi nhà mới',
      label: 'Tên nhà',
      hint: 'VD: Nhà riêng, Chung cư...',
      confirm: 'Tạo nhà',
    );
    if (created == null || created.isEmpty) return;
    final newHomeId = await notifier.createHome(created);
    ref.invalidate(myHomesProvider);
    if (newHomeId != null) ref.invalidate(roomsForHomeProvider(newHomeId));
  }

  Future<void> _showCreateRoomDialog(
    OnboardingController notifier,
    String homeId,
  ) async {
    final created = await _askName(
      title: 'Thêm phòng mới',
      label: 'Tên phòng',
      hint: 'VD: Phòng khách, Phòng làm việc...',
      confirm: 'Thêm phòng',
    );
    if (created == null || created.isEmpty) return;
    await notifier.createRoom(homeId, created);
    ref.invalidate(roomsForHomeProvider(homeId));
    ref.invalidate(roomsProvider);
  }

  // ───────────────────────────────────────────────────────────────────────
  // HOÀN TẤT
  // ───────────────────────────────────────────────────────────────────────
  Widget _buildCompletedStep(OnboardingState state) {
    final theme = Theme.of(context);
    final homeId = state.selectedHomeId ?? '';
    final rooms = homeId.isNotEmpty
        ? (ref.watch(roomsForHomeProvider(homeId)).valueOrNull ??
              const <Room>[])
        : const <Room>[];
    final roomName = rooms
        .where((r) => r.id == state.selectedRoomId)
        .map((r) => r.name)
        .firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.md),
        Center(
          child: Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.auroraMint,
              boxShadow: GlassTokens.glow(AppColors.auroraMint, intensity: 0.6),
            ),
            child: const Icon(
              Icons.check_rounded,
              size: 52,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        _StepHeader(
          title: 'Đã thêm thiết bị',
          subtitle: state.customDeviceName?.isNotEmpty == true
              ? state.customDeviceName!
              : 'Hesta Smart Device',
        ),
        const SizedBox(height: AppSpacing.lg),
        _Section(
          child: Column(
            children: [
              _InfoRow(
                icon: Icons.meeting_room_outlined,
                label: 'Phòng',
                value: roomName ?? '—',
              ),
              const _RowDivider(),
              Row(
                children: [
                  Icon(Icons.wifi_rounded, size: 20, color: _muted(theme)),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      'Trạng thái',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: _muted(theme),
                      ),
                    ),
                  ),
                  const GlassStatusPill(
                    label: 'Trực tuyến',
                    color: AppColors.auroraMint,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        _PrimaryButton(
          label: 'Về trang chủ',
          icon: Icons.home_rounded,
          onPressed: () {
            ref.read(devicesControllerProvider.notifier).refresh();
            context.go('/home');
          },
        ),
      ],
    );
  }

  // ───────────────────────────────────────────────────────────────────────
  // LỖI
  // ───────────────────────────────────────────────────────────────────────
  Widget _buildErrorStep(OnboardingState state, OnboardingController notifier) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.md),
        const _StepBadge(
          icon: Icons.error_outline_rounded,
          color: AppColors.auroraError,
        ),
        const SizedBox(height: AppSpacing.md),
        const _StepHeader(
          title: 'Chưa thêm được thiết bị',
          subtitle: 'Kiểm tra lại rồi thử lần nữa.',
        ),
        const SizedBox(height: AppSpacing.lg),
        _Notice(
          icon: Icons.info_outline_rounded,
          color: AppColors.auroraError,
          text:
              state.errorMessage ??
              'Đã xảy ra lỗi không xác định trong quá trình ghép nối.',
        ),
        const SizedBox(height: AppSpacing.lg),
        Row(
          children: [
            Expanded(
              child: _SecondaryButton(
                label: 'Huỷ',
                onPressed: () => context.pop(),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              flex: 2,
              child: _PrimaryButton(
                label: 'Thử lại',
                icon: Icons.refresh_rounded,
                onPressed: notifier.retry,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

Color _muted(ThemeData theme) =>
    theme.colorScheme.onSurface.withValues(alpha: 0.6);

// ─────────────────────────────────────────────────────────────────────────
// Thành phần giao diện dùng chung trong luồng thêm thiết bị
// ─────────────────────────────────────────────────────────────────────────

/// Thanh tiến trình 5 bước: đã xong (xanh + dấu tick), đang làm (mực đậm),
/// chưa tới (mờ).
class _StepIndicator extends StatelessWidget {
  const _StepIndicator({
    required this.current,
    required this.completed,
    required this.error,
  });

  final int current;
  final bool completed;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final line = theme.colorScheme.onSurface.withValues(alpha: 0.1);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < _steps.length; i++)
          Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 2,
                        color: i == 0
                            ? Colors.transparent
                            : (i <= current || completed
                                  ? AppColors.auroraMint
                                  : line),
                      ),
                    ),
                    _StepDot(
                      icon: _steps[i].$1,
                      state: completed || i < current
                          ? _DotState.done
                          : (i == current
                                ? (error ? _DotState.error : _DotState.current)
                                : _DotState.upcoming),
                    ),
                    Expanded(
                      child: Container(
                        height: 2,
                        color: i == _steps.length - 1
                            ? Colors.transparent
                            : (i < current || completed
                                  ? AppColors.auroraMint
                                  : line),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _steps[i].$2,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: i == current && !completed
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: theme.colorScheme.onSurface.withValues(
                      alpha: i <= current || completed ? 0.85 : 0.4,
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

enum _DotState { done, current, upcoming, error }

class _StepDot extends StatelessWidget {
  const _StepDot({required this.icon, required this.state});

  final IconData icon;
  final _DotState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (Color fill, Color fg, List<BoxShadow>? glow) = switch (state) {
      _DotState.done => (AppColors.auroraMint, Colors.white, null),
      _DotState.current => (
        AppColors.ink,
        Colors.white,
        GlassTokens.glow(AppColors.ink, intensity: 0.25),
      ),
      _DotState.error => (AppColors.auroraError, Colors.white, null),
      _DotState.upcoming => (
        theme.colorScheme.onSurface.withValues(alpha: 0.06),
        theme.colorScheme.onSurface.withValues(alpha: 0.35),
        null,
      ),
    };
    return AnimatedContainer(
      duration: GlassTokens.durationMed,
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fill,
        boxShadow: glow,
      ),
      child: Icon(
        state == _DotState.done
            ? Icons.check_rounded
            : (state == _DotState.error ? Icons.priority_high_rounded : icon),
        size: 17,
        color: fg,
      ),
    );
  }
}

/// Tiêu đề bước: dòng nhỏ (tuỳ chọn) + tiêu đề lớn + mô tả, căn giữa.
class _StepHeader extends StatelessWidget {
  const _StepHeader({required this.title, this.subtitle, this.eyebrow});

  final String title;
  final String? subtitle;
  final String? eyebrow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        if (eyebrow != null) ...[
          Text(
            eyebrow!.toUpperCase(),
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.auroraMintOnLight,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 4),
        ],
        Text(
          title,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(
            subtitle!,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: _muted(theme)),
          ),
        ],
      ],
    );
  }
}

/// Biểu tượng tròn lớn đầu mỗi bước.
class _StepBadge extends StatelessWidget {
  const _StepBadge({required this.icon, this.color});

  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? AppColors.ink;
    return Center(
      child: Container(
        width: 76,
        height: 76,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: 0.85),
          border: Border.all(color: tint.withValues(alpha: 0.12)),
          boxShadow: GlassTokens.glow(tint, intensity: 0.25),
        ),
        child: Icon(icon, size: 34, color: tint),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      radius: AppRadius.card,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: child,
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.busy = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: FilledButton.icon(
        onPressed: busy ? null : onPressed,
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
        ),
        icon: busy
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(icon, size: 20),
        label: Text(label),
      ),
    );
  }
}

class _SecondaryButton extends StatelessWidget {
  const _SecondaryButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
        ),
        child: Text(label),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.monospace = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool monospace;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 20, color: _muted(theme)),
        const SizedBox(width: AppSpacing.md),
        Text(
          label,
          style: theme.textTheme.bodyMedium?.copyWith(color: _muted(theme)),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              fontFamily: monospace ? 'monospace' : null,
            ),
          ),
        ),
      ],
    );
  }
}

class _RowDivider extends StatelessWidget {
  const _RowDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm + 4),
      child: Divider(
        height: 1,
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: _muted(theme)),
        const SizedBox(width: AppSpacing.sm),
        Text(
          label,
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

/// Chip "+ Thêm" cùng kích thước với [GlassFilterChip].
class _AddChip extends StatelessWidget {
  const _AddChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.25),
              style: BorderStyle.solid,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.add_rounded, size: 18),
              const SizedBox(width: 4),
              Text(label, style: theme.textTheme.labelLarge),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadingLine extends StatelessWidget {
  const _LoadingLine({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SizedBox.square(
          dimension: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          text,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
        ),
      ],
    );
  }
}

/// Khung thông báo màu (cảnh báo / lỗi).
class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

/// Một dòng trong danh sách tiến trình cấu hình Wi-Fi (có đường nối dọc).
class _ChecklistItem extends StatelessWidget {
  const _ChecklistItem({
    required this.title,
    required this.done,
    this.loading = false,
    this.last = false,
  });

  final String title;
  final bool done;
  final bool loading;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final faint = theme.colorScheme.onSurface.withValues(alpha: 0.3);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                SizedBox.square(
                  dimension: 22,
                  child: loading
                      ? const Padding(
                          padding: EdgeInsets.all(2),
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          done
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 22,
                          color: done ? AppColors.auroraMint : faint,
                        ),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: done
                          ? AppColors.auroraMint.withValues(alpha: 0.5)
                          : theme.colorScheme.onSurface.withValues(alpha: 0.1),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : AppSpacing.md),
              child: Text(
                title,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: done || loading
                      ? FontWeight.w600
                      : FontWeight.w400,
                  color: done || loading ? null : _muted(theme),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Cường độ tín hiệu BLE dạng 3 vạch.
class _SignalBadge extends StatelessWidget {
  const _SignalBadge({required this.rssi});

  final int rssi;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bars = rssi >= -60 ? 3 : (rssi >= -75 ? 2 : 1);
    final label = switch (bars) {
      3 => 'Mạnh',
      2 => 'Khá',
      _ => 'Yếu',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 3; i++)
              Container(
                width: 5,
                height: 7.0 + i * 5,
                margin: const EdgeInsets.only(left: 2),
                decoration: BoxDecoration(
                  color: i < bars
                      ? AppColors.auroraMint
                      : theme.colorScheme.onSurface.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '$label · $rssi dBm',
          style: theme.textTheme.labelSmall?.copyWith(color: _muted(theme)),
        ),
      ],
    );
  }
}

/// Biểu tượng Bluetooth với các vòng sóng lan ra khi đang quét / kết nối.
class _BluetoothPulse extends StatefulWidget {
  const _BluetoothPulse({required this.active});

  final bool active;

  @override
  State<_BluetoothPulse> createState() => _BluetoothPulseState();
}

class _BluetoothPulseState extends State<_BluetoothPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _ctrl.repeat();
  }

  @override
  void didUpdateWidget(covariant _BluetoothPulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!widget.active && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 140,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, child) => CustomPaint(
          painter: _PulsePainter(
            progress: widget.active ? _ctrl.value : 0,
            color: AppColors.ink,
            active: widget.active,
          ),
          child: child,
        ),
        child: Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.ink,
              boxShadow: GlassTokens.glow(AppColors.ink, intensity: 0.3),
            ),
            child: const Icon(
              Icons.bluetooth_searching_rounded,
              color: Colors.white,
              size: 32,
            ),
          ),
        ),
      ),
    );
  }
}

class _PulsePainter extends CustomPainter {
  _PulsePainter({
    required this.progress,
    required this.color,
    required this.active,
  });

  final double progress;
  final Color color;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final maxR = size.shortestSide / 2;
    const minR = 36.0;
    if (!active) {
      canvas.drawCircle(
        center,
        maxR - 8,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = color.withValues(alpha: 0.08),
      );
      return;
    }
    for (var i = 0; i < 3; i++) {
      final t = (progress + i / 3) % 1.0;
      final r = minR + (maxR - minR) * t;
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = color.withValues(alpha: 0.25 * (1 - t)),
      );
    }
  }

  @override
  bool shouldRepaint(_PulsePainter old) =>
      old.progress != progress || old.active != active || old.color != color;
}

/// 4 góc khung ngắm QR.
class _ReticlePainter extends CustomPainter {
  const _ReticlePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final side = math.min(size.width, size.height);
    final rect = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: side,
      height: side,
    );
    const len = 28.0;
    const radius = 14.0;
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;

    void corner(Offset o, double dx, double dy) {
      final path = Path()
        ..moveTo(o.dx, o.dy + dy * len)
        ..lineTo(o.dx, o.dy + dy * radius)
        ..quadraticBezierTo(o.dx, o.dy, o.dx + dx * radius, o.dy)
        ..lineTo(o.dx + dx * len, o.dy);
      canvas.drawPath(path, paint);
    }

    corner(rect.topLeft, 1, 1);
    corner(rect.topRight, -1, 1);
    corner(rect.bottomLeft, 1, -1);
    corner(rect.bottomRight, -1, -1);
  }

  @override
  bool shouldRepaint(_ReticlePainter oldDelegate) => false;
}

class _ScannerToolButton extends StatelessWidget {
  const _ScannerToolButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: 0.45),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox.square(
            dimension: 40,
            child: Icon(icon, color: Colors.white, size: 20),
          ),
        ),
      ),
    );
  }
}

class _ScannerError extends StatelessWidget {
  const _ScannerError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF1B1B1F),
      padding: const EdgeInsets.all(AppSpacing.lg),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.videocam_off_rounded,
            color: Colors.white54,
            size: 40,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

class _OrDivider extends StatelessWidget {
  const _OrDivider({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final line = Expanded(
      child: Divider(
        color: theme.colorScheme.onSurface.withValues(alpha: 0.12),
      ),
    );
    return Row(
      children: [
        line,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(color: _muted(theme)),
          ),
        ),
        line,
      ],
    );
  }
}
