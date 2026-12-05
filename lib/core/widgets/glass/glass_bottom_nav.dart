import 'dart:ui' show clampDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/glass_tokens.dart';
import 'glass_container.dart';

class GlassNavItem {
  const GlassNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
}

/// Bottom nav dạng pill trắng mờ với nền xanh nhạt cho mục đang chọn.
class GlassBottomNav extends StatelessWidget {
  const GlassBottomNav({
    required this.items,
    required this.currentIndex,
    required this.onTap,
    super.key,
  });

  final List<GlassNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    const padding = 6.0;
    final horizontalInset = clampDouble(
      (MediaQuery.sizeOf(context).width -
              2 * padding -
              items.length * kMinInteractiveDimension) /
          2,
      0,
      AppSpacing.lg,
    );
    return SafeArea(
      top: false,
      minimum: EdgeInsets.fromLTRB(
        horizontalInset,
        0,
        horizontalInset,
        AppSpacing.md,
      ),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: GlassContainer(
            radius: AppRadius.pill,
            blur: GlassTokens.blurLg,
            shadows: GlassTokens.shadowSoft,
            padding: const EdgeInsets.all(padding),
            child: SizedBox(
              height: 58,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final (index, item) in items.indexed)
                    Flexible(
                      child: _NavButton(
                        item: item,
                        selected: index == currentIndex,
                        onTap: () => onTap(index),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Rail điều hướng dọc cho tablet: pill trắng mờ cao, logo phía trên,
/// mục đang chọn có nền xanh nhạt.
class GlassNavRail extends StatelessWidget {
  const GlassNavRail({
    required this.items,
    required this.currentIndex,
    required this.onTap,
    this.header,
    this.footer,
    super.key,
  });

  final List<GlassNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;
  final Widget? header;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      right: false,
      minimum: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        0,
        AppSpacing.md,
      ),
      child: SizedBox(
        width: AppSpacing.railWidth - AppSpacing.md,
        child: GlassContainer(
          radius: AppRadius.pill,
          blur: GlassTokens.blurLg,
          shadows: GlassTokens.shadowSoft,
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          // Màn thấp (bàn phím bật, xoay ngang) thì cho cuộn thay vì báo
          // "overflowed"; đủ cao thì vẫn căn giữa như cũ nhờ Spacer.
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    children: [
                      ?header,
                      const Spacer(),
                      for (final (index, item) in items.indexed)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: _NavButton(
                            item: item,
                            selected: index == currentIndex,
                            onTap: () => onTap(index),
                            showTooltip: true,
                          ),
                        ),
                      const Spacer(),
                      ?footer,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.item,
    required this.selected,
    required this.onTap,
    this.showTooltip = false,
  });

  final GlassNavItem item;
  final bool selected;
  final VoidCallback onTap;
  final bool showTooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final activeFill = isDark ? Colors.white : AppColors.primarySoft;
    final activeIcon = isDark ? AppColors.ink : AppColors.primary;
    final inactive = theme.colorScheme.onSurfaceVariant;

    Widget button = Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: GlassTokens.durationMed,
          curve: GlassTokens.curve,
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: selected
                ? activeFill
                : theme.colorScheme.onSurface.withValues(alpha: 0.04),
            boxShadow: selected && isDark
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: Icon(
            selected ? item.activeIcon : item.icon,
            size: 24,
            color: selected ? activeIcon : inactive,
          ),
        ),
      ),
    );

    if (showTooltip) {
      button = Tooltip(message: item.label, preferBelow: false, child: button);
    }
    return button;
  }
}
