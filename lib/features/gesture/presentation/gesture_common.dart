import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/state_views.dart';
import '../data/gesture_providers.dart';
import '../domain/gesture_models.dart';
import '../../../core/widgets/app_pull_to_refresh.dart';

/// Page frame shared by the gesture screens: glass app bar, loading / error states, error banner.
class GesturePage extends ConsumerWidget {
  const GesturePage({
    required this.title,
    required this.children,
    this.subtitle,
    this.actions = const [],
    super.key,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final List<Widget> Function(
    GestureSettingsState state,
    GestureCatalog catalog,
  )
  children;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(gestureSettingsControllerProvider);
    final controller = ref.read(gestureSettingsControllerProvider.notifier);
    final catalog = state.catalog;

    Widget body;
    if (state.isLoading && catalog == null) {
      body = const LoadingView();
    } else if (catalog == null || state.home == null) {
      body = ErrorView(
        message: state.errorMessage ?? 'Không thể tải cấu hình cử chỉ.',
        onRetry: controller.load,
      );
    } else {
      body = AppPullToRefresh(
        onRefresh: controller.load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screen,
            AppSpacing.md,
            AppSpacing.screen,
            AppSpacing.navClearance,
          ),
          children: [
            if (state.errorMessage != null) ...[
              GestureErrorBanner(message: state.errorMessage!),
              const SizedBox(height: AppSpacing.sm),
            ],
            if (state.isSaving) ...[
              const LinearProgressIndicator(minHeight: 2),
              const SizedBox(height: AppSpacing.sm),
            ],
            ...children(state, catalog),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          GlassAppBar(
            title: title,
            subtitle: subtitle,
            onBack: () => Navigator.of(context).maybePop(),
            actions: actions,
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class GestureInfoCard extends StatelessWidget {
  const GestureInfoCard({
    required this.text,
    this.icon = Icons.info_outline_rounded,
    super.key,
  });

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassContainer(
      radius: AppRadius.card,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.primary),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.75),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class GestureSectionHeader extends StatelessWidget {
  const GestureSectionHeader({required this.title, this.trailing, super.key});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelSmall?.copyWith(
      letterSpacing: 0.8,
      color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(child: Text(title.toUpperCase(), style: style)),
          if (trailing != null) ...[
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              child: Text(trailing!, style: style, textAlign: TextAlign.end),
            ),
          ],
        ],
      ),
    );
  }
}

/// A glass card holding rows separated by dividers.
class GestureGroupCard extends StatelessWidget {
  const GestureGroupCard({required this.rows, super.key});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final divider = Divider(
      height: 0,
      indent: AppSpacing.md,
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08),
    );
    return GlassContainer(
      radius: AppRadius.card,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) divider,
            rows[i],
          ],
        ],
      ),
    );
  }
}

enum GestureChipStyle { assigned, locked, empty }

/// Pill on the right of a row: the assigned gesture, a locked default gesture or "Chưa gán".
class GestureChip extends StatelessWidget {
  const GestureChip({required this.label, required this.style, super.key});

  final String label;
  final GestureChipStyle style;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);
    final color = switch (style) {
      GestureChipStyle.assigned => primary,
      GestureChipStyle.locked => theme.colorScheme.onSurface.withValues(
        alpha: 0.75,
      ),
      GestureChipStyle.empty => muted,
    };
    return Container(
      constraints: const BoxConstraints(maxWidth: 180),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        color: style == GestureChipStyle.assigned
            ? primary.withValues(alpha: 0.14)
            : theme.colorScheme.onSurface.withValues(alpha: 0.06),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (style == GestureChipStyle.locked) ...[
            Icon(Icons.lock_outline_rounded, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 3,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: style == GestureChipStyle.assigned
                    ? FontWeight.w600
                    : FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One row: icon, title / subtitle and a gesture chip.
class GestureTargetRow extends StatelessWidget {
  const GestureTargetRow({
    required this.icon,
    required this.title,
    required this.chip,
    this.subtitle,
    this.onTap,
    this.leading,
    super.key,
  });

  final IconData icon;

  /// Thay cho [icon] (vd. hình bàn tay đúng cử chỉ).
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget chip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 12,
        ),
        child: Row(
          children: [
            leading ?? Icon(icon, size: 22, color: theme.colorScheme.primary),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.labelMedium?.copyWith(fontSize: 15),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.55,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            chip,
          ],
        ),
      ),
    );
  }
}

class GestureErrorBanner extends StatelessWidget {
  const GestureErrorBanner({required this.message, super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: theme.colorScheme.error.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            color: theme.colorScheme.error,
            size: 18,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<bool> gestureConfirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

void gestureToast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

IconData deviceTypeIcon(String type) => switch (type) {
  'LIGHT' => Icons.lightbulb_outline_rounded,
  'AC' => Icons.ac_unit_rounded,
  'FAN' => Icons.mode_fan_off_outlined,
  'ROLLING_DOOR' => Icons.garage_outlined,
  'CURTAIN' => Icons.curtains_outlined,
  'WATER_PUMP' => Icons.water_drop_outlined,
  'TV' || 'SMART_TV' => Icons.tv_rounded,
  _ => Icons.devices_other_rounded,
};
