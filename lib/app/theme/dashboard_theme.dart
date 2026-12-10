import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Native Material 3 tokens harmonised with the HESTA brand palette (#176586 / #5BC0EB).
abstract final class DashboardPalette {
  static const background = Color(0xFFF4F8FB);
  static const surface = Colors.white;
  static const tint = Color(0xFFEDF4F8);
  static const activeTint = Color(0xFFE6F6FD);
  static const activeBorder = Color(0xFF7CCCEB);
  static const border = Color(0xFFDCE7EE);
  static const ink = Color(0xFF102331);
  static const muted = Color(0xFF526677);
  static const accent = Color(0xFF176586);
  static const accentDark = Color(0xFF0F4C66);
  static const accentSoft = Color(0xFFE3F4FC);
  static const highlight = Color(0xFF2B8CB5);
  static const highlightText = Color(0xFF0F4F6B);
  static const navSelection = Color(0x24176586);
  static const positive = Color(0xFF0D7A56);
  static const positiveSoft = Color(0xFFE7F8F0);
  static const warning = Color(0xFFB45309);
  static const warningSoft = Color(0xFFFEF7E6);
  static const error = Color(0xFFBE123C);
  static const errorSoft = Color(0xFFFFF0F3);
}

class DashboardBackground extends StatelessWidget {
  const DashboardBackground({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: DashboardPalette.background),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment(0, 0.35),
                colors: [Color(0x66DCEFF8), Color(0x00F4F8FB)],
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class DashboardTheme extends StatelessWidget {
  const DashboardTheme({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme.apply(
      bodyColor: DashboardPalette.ink,
      displayColor: DashboardPalette.ink,
    );
    final scheme = theme.colorScheme.copyWith(
      primary: DashboardPalette.accent,
      onPrimary: Colors.white,
      primaryContainer: DashboardPalette.accentSoft,
      onPrimaryContainer: DashboardPalette.highlightText,
      secondary: DashboardPalette.positive,
      surface: DashboardPalette.surface,
      surfaceContainerLow: DashboardPalette.tint,
      onSurface: DashboardPalette.ink,
      onSurfaceVariant: DashboardPalette.muted,
      outlineVariant: DashboardPalette.border,
      error: DashboardPalette.error,
      onError: Colors.white,
      errorContainer: DashboardPalette.errorSoft,
      onErrorContainer: DashboardPalette.error,
    );
    final button = theme.filledButtonTheme.style;
    final textButton = theme.textButtonTheme.style;
    return Theme(
      data: theme.copyWith(
        colorScheme: scheme,
        scaffoldBackgroundColor: DashboardPalette.background,
        dividerColor: DashboardPalette.border,
        textButtonTheme: TextButtonThemeData(
          style: textButton?.copyWith(
            foregroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.disabled)
                  ? textButton.foregroundColor?.resolve(states)
                  : DashboardPalette.highlightText,
            ),
          ),
        ),
        textTheme: text.copyWith(
          displaySmall: text.displaySmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
          headlineMedium: text.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
          headlineSmall: text.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: button?.copyWith(
            backgroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.disabled)
                  ? button.backgroundColor?.resolve(states)
                  : DashboardPalette.accent,
            ),
            foregroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.disabled)
                  ? button.foregroundColor?.resolve(states)
                  : Colors.white,
            ),
          ),
        ),
      ),
      child: child,
    );
  }
}

class DashboardSurface extends StatelessWidget {
  const DashboardSurface({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color = DashboardPalette.surface,
    this.borderColor,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: const BorderRadius.all(Radius.circular(20)),
      side: BorderSide(color: borderColor ?? DashboardPalette.border),
    );
    final content = Padding(padding: padding, child: child);
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: shape,
        shadows: const [
          BoxShadow(
            color: Color(0x08102331),
            blurRadius: 12,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: color,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? content : InkWell(onTap: onTap, child: content),
      ),
    );
  }
}
