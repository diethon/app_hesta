import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/widgets/glass/ambient_background.dart';
import '../../core/widgets/glass/glass_bottom_nav.dart';
import '../../features/camera/data/camera_providers.dart';
import '../../features/camera/presentation/widgets/emergency_sos_dialog.dart';
import '../localization/l10n_extensions.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/dashboard_theme.dart';

/// Khung chính sau đăng nhập.
///
/// - Tablet (≥ [AppSpacing.tabletBreakpoint]): rail pill dọc bên trái,
///   nội dung chiếm phần còn lại.
/// - Điện thoại: pill nav nổi phía dưới như ảnh mẫu.
class ShellScaffold extends ConsumerStatefulWidget {
  const ShellScaffold({
    required this.navigationShell,
    this.dashboardStyle = false,
    super.key,
  });

  final StatefulNavigationShell navigationShell;
  final bool dashboardStyle;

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

    Widget backdrop(Widget child) => widget.dashboardStyle
        ? DashboardBackground(child: child)
        : AmbientBackground(child: child);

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
              Expanded(
                child: widget.dashboardStyle
                    ? DashboardBackground(child: widget.navigationShell)
                    : widget.navigationShell,
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      extendBody: true,
      backgroundColor: Colors.transparent,
      body: backdrop(widget.navigationShell),
      bottomNavigationBar: GlassBottomNav(
        items: items,
        currentIndex: widget.navigationShell.currentIndex,
        onTap: _onTap,
      ),
    );
  }
}

/// Logo đầu rail — giống `.brand` + `HestaLogoMark` trên web: ô vuông bo góc
/// màu mực, chữ "H" cách điệu màu trắng.
class _BrandMark extends StatelessWidget {
  const _BrandMark();

  static const _svg =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 800">'
      '<path fill="#FFFFFF" d="M0 0H160V300H320V380H352V80H512V800H352V540'
      'H192V460H160V720H0Z"/></svg>';

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Hesta',
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: AppColors.ink,
          borderRadius: BorderRadius.circular(15),
          boxShadow: [
            BoxShadow(
              color: AppColors.ink.withValues(alpha: 0.28),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: SvgPicture.string(_svg, height: 24),
      ),
    );
  }
}
