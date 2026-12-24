// Pengaturan palet warna 2-warna (Putih & Hijau), fisika scroll halus bergaya Lenis, dan tema Material 3.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

/// Fisika scroll inersia halus terinspirasi Lenis (smooth momentum + spring overscroll),
/// otomatis menghormati preferensi Reduced Motion sistem.
class LenisScrollPhysics extends BouncingScrollPhysics {
  const LenisScrollPhysics({super.parent});

  @override
  LenisScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return LenisScrollPhysics(parent: buildParent(ancestor));
  }

  @override
  SpringDescription get spring => const SpringDescription(
        mass: 0.9,
        stiffness: 150.0,
        damping: 21.0,
      );

  @override
  double frictionFactor(double overscrollFraction) {
    return 0.42 * (1.0 - overscrollFraction * 0.75).clamp(0.12, 1.0);
  }
}

/// ScrollBehavior global yang mengaktifkan LenisScrollPhysics kecuali Reduced Motion aktif.
class LenisScrollBehavior extends MaterialScrollBehavior {
  const LenisScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      return const ClampingScrollPhysics();
    }
    return const LenisScrollPhysics(parent: AlwaysScrollableScrollPhysics());
  }
}

/// PageTransitionsBuilder dengan kurva Spring saat masuk & Exit animation halus saat keluar,
/// serta otomatis instan bila Reduced Motion aktif.
class SpringExitPageTransitionsBuilder extends PageTransitionsBuilder {
  const SpringExitPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      return FadeTransition(opacity: animation, child: child);
    }

    final enterCurve = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutBack,
      reverseCurve: Curves.easeInCubic,
    );
    final fadeCurve = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeIn,
    );
    final secondaryOut = CurvedAnimation(
      parent: secondaryAnimation,
      curve: Curves.easeOutCubic,
    );

    return AnimatedBuilder(
      animation: Listenable.merge([animation, secondaryAnimation]),
      builder: (context, _) {
        final double enterOffset = (1.0 - enterCurve.value) * 26.0;
        final double bgScale = 1.0 - (secondaryOut.value * 0.035);
        return Transform.scale(
          scale: bgScale,
          child: Transform.translate(
            offset: Offset(0, enterOffset),
            child: FadeTransition(
              opacity: fadeCurve,
              child: child,
            ),
          ),
        );
      },
    );
  }
}

class AppTheme {
  // ─── Strict 2-Color Palette: Pure White & Forest Emerald Green ──────
  static const Color primary = Color(0xFF14532D);
  static const Color primaryLight = Color(0xFF166534);
  static const Color primaryDark = Color(0xFF0A2E18);
  static const Color secondary = Color(0xFF15803D);
  static const Color accentGold = Color(0xFF15803D); // Selaras hijau modern
  static const Color softGreen = Color(0xFFECFDF5);
  static const Color softGreenBorder = Color(0xFFD1FAE5);
  static const Color background = Color(0xFFFFFFFF);
  static const Color surface = Colors.white;
  static const Color surfaceSubtle = Color(0xFFF6FBF8);
  static const Color textDark = Color(0xFF0A2E18);
  static const Color textBody = Color(0xFF1F3A2A);
  static const Color textMuted = Color(0xFF5B7564);
  static const Color divider = Color(0xFFE3EFE7);
  static const Color error = Color(0xFFB91C1C);

  // ─── Spacing Scale ────────────────────────────────────────
  static const double spaceXXS = 2.0;
  static const double spaceXS = 4.0;
  static const double spaceSM = 8.0;
  static const double spaceMD = 16.0;
  static const double spaceLG = 24.0;
  static const double spaceXL = 32.0;
  static const double spaceXXL = 48.0;

  // ─── Border Radii ─────────────────────────────────────────
  static const double radiusSM = 10.0;
  static const double radiusMD = 14.0;
  static const double radiusLG = 18.0;
  static const double radiusXL = 24.0;
  static const double radiusFull = 100.0;

  // ─── Elevation ────────────────────────────────────────────
  static const double elevationXS = 0.0;
  static const double elevationSM = 1.0;
  static const double elevationMD = 3.0;

  // ─── Animation Durations ──────────────────────────────────
  static const Duration durationFast = Duration(milliseconds: 160);
  static const Duration durationNormal = Duration(milliseconds: 280);
  static const Duration durationSlow = Duration(milliseconds: 440);

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Roboto',
      colorScheme: const ColorScheme.light(
        primary: primary,
        onPrimary: Colors.white,
        primaryContainer: softGreen,
        onPrimaryContainer: primaryDark,
        secondary: secondary,
        onSecondary: Colors.white,
        surface: surface,
        onSurface: textDark,
        error: error,
        onError: Colors.white,
      ),
      scaffoldBackgroundColor: background,

      // ─── AppBar ──────────────────────────────────────────
      appBarTheme: const AppBarTheme(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          color: Colors.white,
          fontSize: 17.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
        ),
      ),

      // ─── Typography ──────────────────────────────────────
      textTheme: const TextTheme(
        displayLarge: TextStyle(fontSize: 54, fontWeight: FontWeight.w800, color: textDark, height: 1.12, letterSpacing: -0.5),
        displayMedium: TextStyle(fontSize: 42, fontWeight: FontWeight.w800, color: textDark, height: 1.16),
        displaySmall: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, color: textDark, height: 1.2),
        headlineLarge: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: textDark, height: 1.25, letterSpacing: -0.3),
        headlineMedium: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: textDark, height: 1.3),
        headlineSmall: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800, color: textDark, height: 1.3, letterSpacing: -0.2),
        titleLarge: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: textDark, height: 1.38),
        titleMedium: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: textDark, height: 1.4),
        titleSmall: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: textBody, height: 1.42),
        bodyLarge: TextStyle(fontSize: 15, fontWeight: FontWeight.w400, color: textBody, height: 1.55),
        bodyMedium: TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: textBody, height: 1.55),
        bodySmall: TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: textMuted, height: 1.48),
        labelLarge: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: textDark, height: 1.4),
        labelMedium: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: textMuted, height: 1.33),
        labelSmall: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: textMuted, height: 1.4),
      ),

      // ─── Elevated Button (Hijau Solid + Teks Putih + Tactile Ripple) ──────
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ButtonStyle(
          splashFactory: InkRipple.splashFactory,
          backgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.disabled)) return softGreen;
            if (states.contains(WidgetState.pressed)) return primaryDark;
            if (states.contains(WidgetState.hovered)) return primaryLight;
            return primary;
          }),
          foregroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.disabled)) return textMuted;
            return Colors.white;
          }),
          overlayColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.pressed)) {
              return Colors.white.withValues(alpha: 0.22);
            }
            if (states.contains(WidgetState.hovered)) {
              return Colors.white.withValues(alpha: 0.08);
            }
            return null;
          }),
          shadowColor: WidgetStateProperty.all(primaryDark.withValues(alpha: 0.28)),
          elevation: WidgetStateProperty.resolveWith<double?>((states) {
            if (states.contains(WidgetState.disabled)) return 0;
            if (states.contains(WidgetState.pressed)) return 0;
            return 1.5;
          }),
          padding: WidgetStateProperty.all(
            const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          ),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusMD)),
          ),
          textStyle: WidgetStateProperty.all(
            const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          animationDuration: const Duration(milliseconds: 110),
          enableFeedback: true,
        ),
      ),

      // ─── Outlined Button (Putih + Garis Hijau + Tactile Ripple) ───────────
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          splashFactory: InkRipple.splashFactory,
          backgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.pressed)) return softGreen;
            return Colors.white;
          }),
          foregroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.pressed)) return primaryDark;
            return primary;
          }),
          overlayColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.pressed)) {
              return primary.withValues(alpha: 0.14);
            }
            return null;
          }),
          side: WidgetStateProperty.resolveWith<BorderSide?>((states) {
            if (states.contains(WidgetState.pressed)) return const BorderSide(color: primaryDark, width: 2.0);
            return const BorderSide(color: primary, width: 1.4);
          }),
          padding: WidgetStateProperty.all(
            const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          ),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusMD)),
          ),
          textStyle: WidgetStateProperty.all(
            const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
          animationDuration: const Duration(milliseconds: 110),
          enableFeedback: true,
        ),
      ),

      // ─── Text Button (Tactile Green Tint on Press) ────────────────────────
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          splashFactory: InkRipple.splashFactory,
          foregroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.pressed)) return primaryDark;
            return primary;
          }),
          overlayColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.pressed)) {
              return primary.withValues(alpha: 0.12);
            }
            return null;
          }),
          textStyle: WidgetStateProperty.all(
            const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
          animationDuration: const Duration(milliseconds: 110),
          enableFeedback: true,
        ),
      ),

      // ─── Input Decoration ────────────────────────────────
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceSubtle,
        contentPadding: const EdgeInsets.symmetric(horizontal: spaceMD, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMD),
          borderSide: const BorderSide(color: divider, width: 1.2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMD),
          borderSide: const BorderSide(color: divider, width: 1.2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMD),
          borderSide: const BorderSide(color: primary, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMD),
          borderSide: const BorderSide(color: error, width: 1.4),
        ),
        labelStyle: const TextStyle(color: textMuted, fontSize: 13.5),
        hintStyle: const TextStyle(color: textMuted, fontSize: 13.5),
      ),

      // ─── Card (Putih bersih + border hijau lembut) ───────
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLG),
          side: const BorderSide(color: divider, width: 1.1),
        ),
        clipBehavior: Clip.antiAlias,
      ),

      // ─── Chip (Putih & Hijau) ────────────────────────────
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white,
        selectedColor: primary,
        secondarySelectedColor: primary,
        checkmarkColor: Colors.white,
        side: const BorderSide(color: divider, width: 1.2),
        labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: primary),
        secondaryLabelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white),
        padding: const EdgeInsets.symmetric(horizontal: spaceSM + 2, vertical: spaceXS + 1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusFull)),
      ),

      // ─── NavigationBar ───────────────────────────────────
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        elevation: 0,
        indicatorColor: softGreen,
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: primary);
          }
          return const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: textMuted);
        }),
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData>((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: primary, size: 23);
          }
          return const IconThemeData(color: textMuted, size: 22);
        }),
      ),

      dividerTheme: const DividerThemeData(color: divider, thickness: 1, space: 1),

      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: spaceMD, vertical: spaceXS),
        minLeadingWidth: 32,
      ),

      snackBarTheme: SnackBarThemeData(
        backgroundColor: primaryDark,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusMD)),
        contentTextStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Colors.white),
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusXL)),
        elevation: 6,
        titleTextStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: textDark),
        contentTextStyle: const TextStyle(fontSize: 14, color: textBody, height: 1.5),
      ),

      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusMD)),
      ),

      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: SpringExitPageTransitionsBuilder(),
          TargetPlatform.iOS: SpringExitPageTransitionsBuilder(),
          TargetPlatform.linux: SpringExitPageTransitionsBuilder(),
          TargetPlatform.windows: SpringExitPageTransitionsBuilder(),
          TargetPlatform.macOS: SpringExitPageTransitionsBuilder(),
        },
      ),
    );
  }
}
