import 'dart:ui';

import 'package:flutter/material.dart';

/// Deep Navy-Glass & Neon Cyan/Emerald Material 3 design system for Amirvpn.
class AppTheme {
  AppTheme._();

  static const Color emeraldPrimary = Color(0xFF10B981);
  static const Color emeraldDark = Color(0xFF059669);
  static const Color emeraldDeep = Color(0xFF047857);
  static const Color emeraldLight = Color(0xFF34D399);
  static const Color emeraldSoft = Color(0xFFD1FAE5);

  static const Color cyanNeon = Color(0xFF22D3EE);
  static const Color cyanAccent = Color(0xFF06B6D4);
  static const Color blueNeon = Color(0xFF2563EB);
  static const Color goldAccent = Color(0xFFF59E0B);

  static const Color lightBackground = Color(0xFFF3F8F6);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceVariant = Color(0xFFE6F1EC);

  static const Color darkBackground = Color(0xFF060C1A);
  static const Color darkSurface = Color(0xFF0E1A2E);
  static const Color darkSurfaceVariant = Color(0xFF152540);

  static const Color warningAmber = Color(0xFFF59E0B);
  static const Color dangerRed = Color(0xFFEF4444);

  static ThemeData light() {
    const colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: emeraldDark,
      onPrimary: Colors.white,
      primaryContainer: emeraldSoft,
      onPrimaryContainer: Color(0xFF022C22),
      secondary: cyanAccent,
      onSecondary: Colors.white,
      secondaryContainer: Color(0xFFCFFAFE),
      onSecondaryContainer: Color(0xFF164E63),
      tertiary: Color(0xFF14B8A6),
      onTertiary: Colors.white,
      error: dangerRed,
      onError: Colors.white,
      surface: lightSurface,
      onSurface: Color(0xFF0F1F1A),
      surfaceContainerHighest: lightSurfaceVariant,
      onSurfaceVariant: Color(0xFF4B635B),
      outline: Color(0xFFCADCD4),
      outlineVariant: Color(0xFFDCEAE4),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: Colors.transparent,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: Color(0xFF0F1F1A),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: lightSurface.withAlpha(235),
        indicatorColor: emeraldSoft,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: emeraldDeep);
          }
          return const IconThemeData(color: Color(0xFF5A736A));
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: emeraldDark,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: emeraldDeep,
          side: const BorderSide(color: Color(0xFFB8D8CA)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: lightSurfaceVariant,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: emeraldDark, width: 1.5),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0xFFE2ECE7),
        thickness: 1,
      ),
    );
  }

  static ThemeData dark() {
    const colorScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: cyanNeon,
      onPrimary: Color(0xFF031824),
      primaryContainer: Color(0xFF0D2E42),
      onPrimaryContainer: Color(0xFFCFFAFE),
      secondary: emeraldLight,
      onSecondary: Color(0xFF032219),
      secondaryContainer: Color(0xFF0B3B2E),
      onSecondaryContainer: emeraldSoft,
      tertiary: Color(0xFF38BDF8),
      onTertiary: Color(0xFF061B2E),
      error: Color(0xFFF87171),
      onError: Color(0xFF450A0A),
      surface: darkSurface,
      onSurface: Color(0xFFF0F9FF),
      surfaceContainerHighest: darkSurfaceVariant,
      onSurfaceVariant: Color(0xFF94A9C4),
      outline: Color(0xFF284163),
      outlineVariant: Color(0xFF1F3352),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: Colors.transparent,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: Color(0xFFF0F9FF),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF0B1528).withAlpha(220),
        indicatorColor: cyanAccent.withAlpha(48),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: cyanNeon);
          }
          return const IconThemeData(color: Color(0xFF8AA1BF));
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: cyanAccent,
          foregroundColor: const Color(0xFF031824),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: cyanNeon,
          side: BorderSide(color: cyanNeon.withAlpha(90)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF13223A).withAlpha(190),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white.withAlpha(24)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white.withAlpha(24)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: cyanNeon, width: 1.5),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: Colors.white.withAlpha(22),
        thickness: 1,
      ),
    );
  }
}

/// Deep navy-black gradient backdrop with subtle ambient blue and emerald glows
/// in dark mode, and soft emerald-mist gradient in light mode.
class AmbientBackground extends StatelessWidget {
  const AmbientBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (!isDark) {
      return DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              Color(0xFFF3FAF7),
              Color(0xFFEAF5F2),
              Color(0xFFF6FBF9),
            ],
          ),
        ),
        child: child,
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[
                Color(0xFF050A18),
                Color(0xFF081428),
                Color(0xFF071C24),
              ],
            ),
          ),
        ),
        // Subtle top-center cyan/blue radial aura behind the connect button.
        IgnorePointer(
          child: Align(
            alignment: const Alignment(0, -0.78),
            child: Container(
              width: 460,
              height: 460,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: <Color>[
                    AppTheme.blueNeon.withAlpha(52),
                    AppTheme.cyanAccent.withAlpha(22),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
        // Bottom-left emerald-teal ambient glow.
        IgnorePointer(
          child: Align(
            alignment: const Alignment(-0.85, 0.95),
            child: Container(
              width: 520,
              height: 420,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: <Color>[
                    AppTheme.emeraldDark.withAlpha(56),
                    AppTheme.cyanAccent.withAlpha(18),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
        // Mid-right deep blue glow.
        IgnorePointer(
          child: Align(
            alignment: const Alignment(0.75, 0.1),
            child: Container(
              width: 440,
              height: 440,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: <Color>[
                    const Color(0xFF1D4ED8).withAlpha(42),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// Frosted glassmorphism card using Material directly so ListTile / SwitchListTile
/// children render splashes cleanly without Flutter 3.50 DecoratedBox assertions.
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.margin = EdgeInsets.zero,
    this.borderRadius = 20,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;
    final radius = BorderRadius.circular(borderRadius);

    final bgColor = isDark
        ? const Color(0xFF111E34).withAlpha(168)
        : scheme.surface.withAlpha(235);
    final borderColor = isDark
        ? Colors.white.withAlpha(42)
        : scheme.outlineVariant;

    return Padding(
      padding: margin,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: isDark
              ? <BoxShadow>[
                  BoxShadow(
                    color: Colors.black.withAlpha(85),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ]
              : <BoxShadow>[
                  BoxShadow(
                    color: const Color(0xFF064E3B).withAlpha(14),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Material(
              color: bgColor,
              shape: RoundedRectangleBorder(
                borderRadius: radius,
                side: BorderSide(color: borderColor, width: 1),
              ),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: padding,
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
