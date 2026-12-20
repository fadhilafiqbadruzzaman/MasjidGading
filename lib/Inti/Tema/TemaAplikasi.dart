// Pengaturan palet warna, tipografi, dan tema Material aplikasi Masjid Gading.
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

class AppTheme {
  // ─── Islamic Green Palette ────────────────────────────────
  static const Color primary = Color(0xFF1B5E20);
  static const Color primaryLight = Color(0xFF388E3C);
  static const Color primaryDark = Color(0xFF0D3311);
  static const Color secondary = Color(0xFF2E7D32);
  static const Color accentGold = Color(0xFFB8972A);
  static const Color background = Color(0xFFF5F7F5);
  static const Color surface = Colors.white;
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textBody = Color(0xFF3D3D3D);
  static const Color textMuted = Color(0xFF757575);
  static const Color divider = Color(0xFFE8EDE8);
  static const Color error = Color(0xFFB71C1C);

  // ─── Spacing Scale ────────────────────────────────────────
  static const double spaceXXS = 2.0;
  static const double spaceXS = 4.0;
  static const double spaceSM = 8.0;
  static const double spaceMD = 16.0;
  static const double spaceLG = 24.0;
  static const double spaceXL = 32.0;
  static const double spaceXXL = 48.0;

  // ─── Border Radii ─────────────────────────────────────────
  static const double radiusSM = 8.0;
  static const double radiusMD = 12.0;
  static const double radiusLG = 16.0;
  static const double radiusXL = 24.0;
  static const double radiusFull = 100.0;

  // ─── Elevation ────────────────────────────────────────────
  static const double elevationXS = 1.0;
  static const double elevationSM = 2.0;
  static const double elevationMD = 4.0;

  // ─── Animation Durations ──────────────────────────────────
  static const Duration durationFast = Duration(milliseconds: 150);
  static const Duration durationNormal = Duration(milliseconds: 250);
  static const Duration durationSlow = Duration(milliseconds: 400);

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Roboto',
      colorScheme: ColorScheme.fromSeed(
        seedColor: primary,
        primary: primary,
        secondary: secondary,
        surface: surface,
        error: error,
      ),
      scaffoldBackgroundColor: background,

      // ─── AppBar ──────────────────────────────────────────
      appBarTheme: const AppBarTheme(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        scrolledUnderElevation: 2,
        shadowColor: Color(0x33000000),
        titleTextStyle: TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.15,
        ),
      ),

      // ─── Typography / Font Hierarchy ─────────────────────
      textTheme: const TextTheme(
        // Display
        displayLarge: TextStyle(fontSize: 57, fontWeight: FontWeight.w700, color: textDark, height: 1.12, letterSpacing: -0.25),
        displayMedium: TextStyle(fontSize: 45, fontWeight: FontWeight.w700, color: textDark, height: 1.16),
        displaySmall: TextStyle(fontSize: 36, fontWeight: FontWeight.w600, color: textDark, height: 1.22),
        // Headline
        headlineLarge: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: textDark, height: 1.25, letterSpacing: 0.0),
        headlineMedium: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: textDark, height: 1.3),
        headlineSmall: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: textDark, height: 1.33),
        // Title
        titleLarge: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: textDark, height: 1.4, letterSpacing: 0.15),
        titleMedium: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: textDark, height: 1.45, letterSpacing: 0.15),
        titleSmall: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: textBody, height: 1.45, letterSpacing: 0.1),
        // Body
        bodyLarge: TextStyle(fontSize: 15, fontWeight: FontWeight.w400, color: textBody, height: 1.55, letterSpacing: 0.15),
        bodyMedium: TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: textBody, height: 1.55, letterSpacing: 0.25),
        bodySmall: TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: textMuted, height: 1.5, letterSpacing: 0.4),
        // Label
        labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: textDark, height: 1.43, letterSpacing: 0.1),
        labelMedium: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: textMuted, height: 1.33, letterSpacing: 0.5),
        labelSmall: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: textMuted, height: 1.45, letterSpacing: 0.5),
      ),

      // ─── Elevated Button ─────────────────────────────────
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.disabled)) return Colors.grey.shade300;
            if (states.contains(WidgetState.pressed)) return primaryDark;
            if (states.contains(WidgetState.hovered)) return primaryLight;
            return primary;
          }),
          foregroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.disabled)) return Colors.grey.shade600;
            return Colors.white;
          }),
          padding: WidgetStateProperty.all(
            const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          ),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusMD)),
          ),
          textStyle: WidgetStateProperty.all(
            const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, letterSpacing: 0.1),
          ),
          elevation: WidgetStateProperty.resolveWith<double?>((states) {
            if (states.contains(WidgetState.pressed)) return 0;
            return elevationXS;
          }),
          animationDuration: durationFast,
          enableFeedback: true,
        ),
      ),

      // ─── Outlined Button ─────────────────────────────────
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.pressed)) return primaryDark;
            return primary;
          }),
          side: WidgetStateProperty.resolveWith<BorderSide?>((states) {
            if (states.contains(WidgetState.pressed)) return const BorderSide(color: primaryDark, width: 2);
            return const BorderSide(color: primary, width: 1.5);
          }),
          padding: WidgetStateProperty.all(
            const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          ),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusMD)),
          ),
          textStyle: WidgetStateProperty.all(
            const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          ),
          animationDuration: durationFast,
        ),
      ),

      // ─── Text Button ─────────────────────────────────────
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.all(primary),
          textStyle: WidgetStateProperty.all(
            const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          ),
          animationDuration: durationFast,
        ),
      ),

      // ─── Input Decoration ────────────────────────────────
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: spaceMD, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMD),
          borderSide: const BorderSide(color: divider, width: 1.5),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMD),
          borderSide: const BorderSide(color: divider, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMD),
          borderSide: const BorderSide(color: primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMD),
          borderSide: const BorderSide(color: error, width: 1.5),
        ),
        labelStyle: const TextStyle(color: textMuted, fontSize: 14),
        hintStyle: const TextStyle(color: textMuted, fontSize: 14),
      ),

      // ─── Card ─────────────────────────────────────────────
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: elevationXS,
        shadowColor: const Color(0x1A000000),
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLG),
        ),
        clipBehavior: Clip.antiAlias,
      ),

      // ─── Chip ─────────────────────────────────────────────
      chipTheme: ChipThemeData(
        backgroundColor: primary.withOpacity(0.1),
        labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: primary),
        padding: const EdgeInsets.symmetric(horizontal: spaceSM, vertical: spaceXS),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusFull)),
      ),

      // ─── NavigationBar ───────────────────────────────────
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        elevation: 8,
        shadowColor: const Color(0x1A000000),
        indicatorColor: primary.withOpacity(0.12),
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: primary);
          }
          return const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: textMuted);
        }),
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData>((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: primary, size: 24);
          }
          return const IconThemeData(color: textMuted, size: 24);
        }),
      ),

      // ─── Divider ─────────────────────────────────────────
      dividerTheme: const DividerThemeData(
        color: divider,
        thickness: 1,
        space: 1,
      ),

      // ─── ListTile ────────────────────────────────────────
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: spaceMD, vertical: spaceXS),
        minLeadingWidth: 32,
      ),

      // ─── SnackBar ────────────────────────────────────────
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusMD)),
        contentTextStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
      ),

      // ─── Dialog ──────────────────────────────────────────
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusXL)),
        elevation: 8,
        titleTextStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: textDark),
        contentTextStyle: const TextStyle(fontSize: 14, color: textBody, height: 1.5),
      ),

      // ─── FloatingActionButton ────────────────────────────
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        elevation: elevationMD,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusMD)),
      ),

      // ─── Page Transitions ────────────────────────────────
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }
}
