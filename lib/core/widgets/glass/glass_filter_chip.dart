import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/glass_tokens.dart';
import 'glass_container.dart';

/// Chip lọc kính; active → pill trắng đặc + chữ mực, animate mượt.
class GlassFilterChip extends StatelessWidget {
  const GlassFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.activeColor,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  /// Có giá trị → chip đang chọn tô đặc màu này (chữ trắng) thay cho pill trắng.
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = activeColor;
    final foreground = selected
        ? (accent != null
              ? Colors.white
              : (isDark ? Colors.black : AppColors.ink))
        : theme.colorScheme.onSurface.withValues(alpha: 0.6);

    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: GlassContainer(
          radius: AppRadius.pill,
          blur: GlassTokens.blurSm,
          fill: selected
              ? (accent ?? Colors.white)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.white.withValues(alpha: 0.38)),
          shadows: selected
              ? (accent != null
                    ? GlassTokens.glow(accent, intensity: 0.6)
                    : GlassTokens.shadowSoft)
              : null,
          child: AnimatedContainer(
            duration: GlassTokens.durationFast,
            curve: GlassTokens.curve,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md + 4,
              vertical: AppSpacing.sm + 3,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: foreground),
                  const SizedBox(width: AppSpacing.xs),
                ],
                AnimatedDefaultTextStyle(
                  duration: GlassTokens.durationFast,
                  style: theme.textTheme.labelMedium!.copyWith(
                    color: foreground,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                  child: Text(label),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
