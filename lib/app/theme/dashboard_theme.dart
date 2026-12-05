import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Light dashboard colors from the web home and energy screens.
abstract final class DashboardPalette {
  static const background = Color(0xFFEEF2F7);
  static const surface = Colors.white;
  static const tint = Color(0xFFF3F5F9);
  static const border = Color(0xFFDCE7F0);
  static const ink = Color(0xFF0F172A);
  static const muted = Color(0xFF475569);
  static const accent = Color(0xFF2563EB);
  static const accentSoft = Color(0xFFEFF6FF);
  static const highlight = Color(0xFF3B82F6);
  static const highlightText = Color(0xFF1D4ED8);
  static const navSelection = Color(0x243B82F6);
  static const positive = Color(0xFF047857);
  static const positiveSoft = Color(0xFFECFDF5);
  static const warning = Color(0xFFB45309);
  static const warningSoft = Color(0xFFFFFBEB);
  static const error = Color(0xFFBE123C);
  static const errorSoft = Color(0xFFFFF1F2);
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
              gradient: RadialGradient(
                center: Alignment(-0.72, -1),
                radius: 1.1,
                colors: [Color(0xD9DCE8FF), Color(0x00DCE8FF)],
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(1.2, -0.32),
                radius: 0.9,
                colors: [Color(0xD9F6E9DA), Color(0x00F6E9DA)],
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(-0.12, 1.06),
                radius: 1,
                colors: [Color(0xD9E4F3EE), Color(0x00E4F3EE)],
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
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color color;

  static const _shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(22)),
    side: BorderSide(color: DashboardPalette.border),
  );

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);
    return DecoratedBox(
      decoration: const ShapeDecoration(
        shape: _shape,
        shadows: [
          BoxShadow(
            color: Color(0x0D0F172A),
            blurRadius: 16,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: color,
        shape: _shape,
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? content : InkWell(onTap: onTap, child: content),
      ),
    );
  }
}
