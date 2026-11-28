import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/glass/ambient_background.dart';
import '../../core/widgets/glass/glass_bottom_nav.dart';
import '../localization/l10n_extensions.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// Khung chính sau đăng nhập.
///
/// - Tablet (≥ [AppSpacing.tabletBreakpoint]): rail pill dọc bên trái,
///   nội dung chiếm phần còn lại.
/// - Điện thoại: pill nav nổi phía dưới như ảnh mẫu.
class ShellScaffold extends StatelessWidget {
  const ShellScaffold({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  void _onTap(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isTablet =
        MediaQuery.sizeOf(context).width >= AppSpacing.tabletBreakpoint;

    final items = [
      GlassNavItem(
        icon: Icons.home_outlined,
        activeIcon: Icons.home_rounded,
        label: l10n.home,
      ),
      GlassNavItem(
        icon: Icons.grid_view_outlined,
        activeIcon: Icons.grid_view_rounded,
        label: l10n.rooms,
      ),
      GlassNavItem(
        icon: Icons.videocam_outlined,
        activeIcon: Icons.videocam_rounded,
        label: l10n.camera,
      ),
      GlassNavItem(
        icon: Icons.smart_toy_outlined,
        activeIcon: Icons.smart_toy_rounded,
        label: l10n.assistant,
      ),
      GlassNavItem(
        icon: Icons.bolt_outlined,
        activeIcon: Icons.bolt_rounded,
        label: l10n.energy,
      ),
      GlassNavItem(
        icon: Icons.person_outline_rounded,
        activeIcon: Icons.person_rounded,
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
                currentIndex: navigationShell.currentIndex,
                onTap: _onTap,
                header: const _BrandMark(),
              ),
              Expanded(child: navigationShell),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      extendBody: true,
      backgroundColor: Colors.transparent,
      body: AmbientBackground(child: navigationShell),
      bottomNavigationBar: GlassBottomNav(
        items: items,
        currentIndex: navigationShell.currentIndex,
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
