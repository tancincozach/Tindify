import 'package:material_ui/material_ui.dart';

import 'tindify_tokens.dart';

/// Material 3 theme customised to the Tindify brand.
///
/// Colour roles: navy gives structure (app bars, headers), teal marks
/// interaction. Filled controls use dark teal rather than brand teal because
/// white text on #14B8A6 fails WCAG AA contrast (see [TindifyColors]).
class AppTheme {
  static const fontFamily = 'Inter';

  /// Headings and figures, per the brand board; Inter covers the peso sign.
  static const displayFamily = 'Poppins';
  static const _displayFallback = ['Inter'];

  static ThemeData light() {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: TindifyColors.tealDark,
      onPrimary: Colors.white,
      primaryContainer: TindifyColors.tealSoft,
      onPrimaryContainer: TindifyColors.tealDark,
      secondary: TindifyColors.navy,
      onSecondary: Colors.white,
      secondaryContainer: TindifyColors.navySoft,
      onSecondaryContainer: TindifyColors.navy,
      tertiary: TindifyColors.teal,
      onTertiary: TindifyColors.navy,
      error: TindifyColors.dangerText,
      onError: Colors.white,
      errorContainer: TindifyColors.dangerSoft,
      onErrorContainer: TindifyColors.dangerText,
      surface: TindifyColors.surface,
      onSurface: TindifyColors.textPrimary,
      onSurfaceVariant: TindifyColors.textSecondary,
      surfaceContainerLowest: TindifyColors.surface,
      surfaceContainerLow: TindifyColors.background,
      surfaceContainer: TindifyColors.surfaceAlt,
      surfaceContainerHigh: TindifyColors.surfaceAlt,
      surfaceContainerHighest: TindifyColors.border,
      outline: Color(0xFFCBD5E1),
      outlineVariant: TindifyColors.border,
      inverseSurface: TindifyColors.navy,
      onInverseSurface: Colors.white,
    );

    final textTheme = _textTheme();
    final inputRadius = BorderRadius.circular(Radii.input);
    final buttonShape = RoundedRectangleBorder(borderRadius: inputRadius);

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: fontFamily,
      textTheme: textTheme,
      scaffoldBackgroundColor: TindifyColors.background,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      dividerTheme: const DividerThemeData(
        color: TindifyColors.border,
        thickness: 1,
        space: 1,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: const Color(0xFF02284A),
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: Colors.white,
          fontSize: 19,
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
      ),
      cardTheme: CardThemeData(
        color: TindifyColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: Spacing.xxs),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.card),
          side: const BorderSide(color: TindifyColors.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: TindifyColors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Spacing.md,
          vertical: Spacing.sm,
        ),
        labelStyle: textTheme.bodyMedium?.copyWith(
          color: TindifyColors.textSecondary,
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(
          color: TindifyColors.textSecondary,
        ),
        border: OutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: const BorderSide(color: TindifyColors.tealDark, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: const BorderSide(color: TindifyColors.dangerText),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: const BorderSide(
            color: TindifyColors.dangerText,
            width: 2,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: TindifyColors.tealDark,
          foregroundColor: Colors.white,
          disabledBackgroundColor: TindifyColors.border,
          disabledForegroundColor: TindifyColors.textSecondary,
          minimumSize: const Size(64, 52),
          shape: buttonShape,
          textStyle: textTheme.labelLarge?.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: TindifyColors.tealDark,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(64, 52),
          shape: buttonShape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: TindifyColors.navy,
          backgroundColor: TindifyColors.surface,
          minimumSize: const Size(64, 52),
          side: const BorderSide(color: TindifyColors.border),
          shape: buttonShape,
          textStyle: textTheme.labelLarge?.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: TindifyColors.tealDark,
          minimumSize: const Size(48, 48),
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: TindifyColors.tealDark,
        foregroundColor: Colors.white,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.input),
        ),
        extendedTextStyle: textTheme.labelLarge?.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: TindifyColors.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: TindifyColors.tealSoft,
        elevation: 0,
        height: 72,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => textTheme.bodySmall?.copyWith(
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? TindifyColors.tealDark
                : TindifyColors.textSecondary,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 24,
            color: states.contains(WidgetState.selected)
                ? TindifyColors.tealDark
                : TindifyColors.textSecondary,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: TindifyColors.surface,
        selectedColor: TindifyColors.tealSoft,
        side: const BorderSide(color: TindifyColors.border),
        labelStyle: textTheme.labelLarge?.copyWith(
          color: TindifyColors.textPrimary,
        ),
        shape: const StadiumBorder(),
        checkmarkColor: TindifyColors.tealDark,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: TindifyColors.tealSoft,
          selectedForegroundColor: TindifyColors.tealDark,
          foregroundColor: TindifyColors.textPrimary,
          side: const BorderSide(color: TindifyColors.border),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: TindifyColors.navy,
        contentPadding: EdgeInsets.symmetric(horizontal: Spacing.md),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: TindifyColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.card),
        ),
        titleTextStyle: textTheme.titleLarge,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: TindifyColors.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(Radii.sheet),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: TindifyColors.navy,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.input),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: TindifyColors.tealDark,
      ),
    );
  }

  /// Six-step type scale from `design-tokens/typography.json`:
  /// display 32, headline 24, title 20, body 16, label 14, caption 12.
  static TextTheme _textTheme() {
    const primary = TindifyColors.textPrimary;
    const secondary = TindifyColors.textSecondary;
    return const TextTheme(
      displaySmall: TextStyle(
        fontFamily: displayFamily,
        fontFamilyFallback: _displayFallback,
        fontSize: 32,
        fontWeight: FontWeight.w700,
        color: primary,
        height: 1.2,
      ),
      headlineMedium: TextStyle(
        fontFamily: displayFamily,
        fontFamilyFallback: _displayFallback,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: primary,
        height: 1.25,
      ),
      headlineSmall: TextStyle(
        fontFamily: displayFamily,
        fontFamilyFallback: _displayFallback,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: primary,
        height: 1.25,
      ),
      titleLarge: TextStyle(
        fontFamily: displayFamily,
        fontFamilyFallback: _displayFallback,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: primary,
        height: 1.3,
      ),
      // Inter, not Poppins: Material uses titleMedium for field and dropdown
      // values, which should read as body text.
      titleMedium: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: primary,
        height: 1.35,
      ),
      titleSmall: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: primary,
        height: 1.35,
      ),
      bodyLarge: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        color: primary,
        height: 1.45,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: primary,
        height: 1.4,
      ),
      bodySmall: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: secondary,
        height: 1.35,
      ),
      labelLarge: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: primary,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: secondary,
      ),
      labelSmall: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: secondary,
      ),
    );
  }
}
