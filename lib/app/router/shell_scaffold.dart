import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/widgets/glass/ambient_background.dart';
import '../../core/widgets/glass/glass_bottom_nav.dart';
import '../../features/camera/data/camera_providers.dart';
import '../../features/camera/presentation/widgets/emergency_sos_dialog.dart';
import '../localization/l10n_extensions.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// Khung chính sau đăng nhập.
///
/// - Tablet (≥ [AppSpacing.tabletBreakpoint]): rail pill dọc bên trái,
///   nội dung chiếm phần còn lại.
/// - Điện thoại: pill nav nổi phía dưới như ảnh mẫu.
class ShellScaffold extends ConsumerStatefulWidget {
  const ShellScaffold({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<ShellScaffold> createState() => _ShellScaffoldState();
}

class _ShellScaffoldState extends ConsumerState<ShellScaffold> {
  BuildContext? _sosDialogContext;
  bool _isSosDialogShowing = false;

  void _onTap(int index) {
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isTablet =
        MediaQuery.sizeOf(context).width >= AppSpacing.tabletBreakpoint;

    ref.listen<ActiveFallState>(activeFallControllerProvider, (prev, next) {
      if (next.hasActiveAlert && !_isSosDialogShowing) {
        _isSosDialogShowing = true;
        unawaited(
          showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (dialogCtx) {
              _sosDialogContext = dialogCtx;
              return Consumer(
                builder: (context, ref, _) {
                  final current = ref.watch(activeFallControllerProvider);
                  if (!current.hasActiveAlert || current.incident == null) {
                    return const SizedBox.shrink();
                  }
                  return EmergencySosDialog(
                    incident: current.incident!,
                    countdown: current.countdown,
                  );
                },
              );
            },
          ).whenComplete(() {
            _sosDialogContext = null;
            _isSosDialogShowing = false;
          }),
        );
      } else if (!next.hasActiveAlert && _isSosDialogShowing) {
        final dialogCtx = _sosDialogContext;
        if (dialogCtx != null && dialogCtx.mounted) {
          Navigator.of(dialogCtx, rootNavigator: true).pop();
        }
        _sosDialogContext = null;
        _isSosDialogShowing = false;
      }
    });

    final items = [
      GlassNavItem(
        icon: LucideIcons.house,
        activeIcon: LucideIcons.house,
        label: l10n.home,
      ),
      GlassNavItem(
        icon: LucideIcons.layoutGrid,
        activeIcon: LucideIcons.layoutGrid,
        label: l10n.rooms,
      ),
      GlassNavItem(
        icon: LucideIcons.cctv,
        activeIcon: LucideIcons.cctv,
        label: l10n.camera,
      ),
      GlassNavItem(
        icon: LucideIcons.layers,
        activeIcon: LucideIcons.layers,
        label: l10n.scenes,
      ),
      GlassNavItem(
        icon: LucideIcons.zap,
        activeIcon: LucideIcons.zap,
        label: l10n.energy,
      ),
      GlassNavItem(
        icon: LucideIcons.user,
        activeIcon: LucideIcons.user,
        label: l10n.profile,
      ),
    ];

    if (isTablet) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        // Không co cả khung (kể cả rail) khi bật bàn phím — từng màn con tự
        // nhường chỗ cho bàn phím bằng Scaffold riêng của nó.
        resizeToAvoidBottomInset: false,
        body: AmbientBackground(
          child: Row(
            children: [
              GlassNavRail(
                items: items,
                currentIndex: widget.navigationShell.currentIndex,
                onTap: _onTap,
                header: const _BrandMark(),
              ),
              Expanded(child: widget.navigationShell),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      extendBody: true,
      backgroundColor: Colors.transparent,
      body: AmbientBackground(child: widget.navigationShell),
      bottomNavigationBar: GlassBottomNav(
        items: items,
        currentIndex: widget.navigationShell.currentIndex,
        onTap: _onTap,
      ),
    );
  }
}

/// Logo tròn cam ở đầu rail.
class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primaryContainer, AppColors.primary],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.35),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: const Icon(Icons.blur_on_rounded, color: Colors.white, size: 26),
    );
  }
}
