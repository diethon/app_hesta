import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/localization/l10n_extensions.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/glass_tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/state_views.dart';
import '../data/device_providers.dart';
import 'device_visuals.dart';
import 'widgets/device_stage.dart';
import 'widgets/tv_remote_panel.dart';

/// Màn Remote TV toàn màn hình.
///
/// Tablet: TV 3D bên trái (có OSD phản hồi phím bấm), remote bên phải.
/// Điện thoại: TV thu nhỏ phía trên, remote cuộn phía dưới.
class TvRemoteScreen extends ConsumerStatefulWidget {
  const TvRemoteScreen({required this.deviceId, super.key});

  final String deviceId;

  @override
  ConsumerState<TvRemoteScreen> createState() => _TvRemoteScreenState();
}

class _TvRemoteScreenState extends ConsumerState<TvRemoteScreen> {
  String? _osd;
  Timer? _osdTimer;

  void _showOsd(String text) {
    _osdTimer?.cancel();
    setState(() => _osd = text);
    _osdTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _osd = null);
    });
  }

  @override
  void dispose() {
    _osdTimer?.cancel();
    super.dispose();
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  @override
  Widget build(BuildContext context) {
    final devices = ref.watch(devicesControllerProvider).valueOrNull ?? [];
    final device = devices.where((d) => d.id == widget.deviceId).firstOrNull;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AmbientBackground(
        child: SafeArea(
          child: device == null
              ? Center(child: EmptyView(message: context.l10n.emptyTitle))
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final stage = DeviceStage(
                      device: device,
                      accent: DeviceVisuals.accent(
                        device.type,
                        Brightness.light,
                      ),
                      onBack: _back,
                      onMore: () => context.push('/home/devices/${device.id}'),
                      overlay: _Osd(text: _osd),
                    );
                    final remote = TvRemotePanel(
                      device: device,
                      onFeedback: _showOsd,
                    );

                    if (constraints.maxWidth >= 840) {
                      return Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(flex: 6, child: stage),
                            const SizedBox(width: AppSpacing.lg),
                            SizedBox(
                              width: 440,
                              child: SingleChildScrollView(child: remote),
                            ),
                          ],
                        ),
                      );
                    }

                    return ListView(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      children: [
                        SizedBox(height: 340, child: stage),
                        const SizedBox(height: AppSpacing.md),
                        remote,
                      ],
                    );
                  },
                ),
        ),
      ),
    );
  }
}

/// OSD kiểu màn hình TV: pill mực đen hiện giữa sân khấu rồi mờ dần.
class _Osd extends StatelessWidget {
  const _Osd({required this.text});

  final String? text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Align(
      alignment: const Alignment(0, -0.35),
      child: AnimatedSwitcher(
        duration: GlassTokens.durationMed,
        child: text == null
            ? const SizedBox.shrink()
            : Container(
                key: ValueKey(text),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.ink.withValues(alpha: 0.82),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  text!,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                  ),
                ),
              ),
      ),
    );
  }
}
