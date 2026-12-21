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

  static ThemeData light() => _build(TindifyPalette.light);

  static ThemeData dark() => _build(TindifyPalette.dark);

  static ThemeData _build(TindifyPalette p) {
    final scheme = ColorScheme(
      brightness: p.brightness,
      primary: p.tealDark,
      onPrimary: p.onTeal,
      primaryContainer: p.tealSoft,
      onPrimaryContainer: p.tealDark,
      secondary: p.ink,
      onSecondary: p.surface,
      secondaryContainer: p.navySoft,
      onSecondaryContainer: p.ink,
      tertiary: TindifyColors.teal,
      onTertiary: TindifyColors.navyBrand,
      error: p.dangerText,
      onError: Colors.white,
      errorContainer: p.dangerSoft,
      onErrorContainer: p.dangerText,
      surface: p.surface,
      onSurface: p.textPrimary,
      onSurfaceVariant: p.textSecondary,
      surfaceContainerLowest: p.surface,
      surfaceContainerLow: p.background,
      surfaceContainer: p.surfaceAlt,
      surfaceContainerHigh: p.surfaceAlt,
      surfaceContainerHighest: p.border,
      outline: p.outline,
      outlineVariant: p.border,
      inverseSurface: TindifyColors.navyBrand,
      onInverseSurface: Colors.white,
    );

    final textTheme = _textTheme(p);
    final inputRadius = BorderRadius.circular(Radii.input);
    final buttonShape = RoundedRectangleBorder(borderRadius: inputRadius);

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: fontFamily,
      textTheme: textTheme,
      scaffoldBackgroundColor: p.background,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: Color(0xFF02284A),
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: Colors.white,
          fontSize: 19,
        ),
        iconTheme: IconThemeData(color: Colors.white),
        actionsIconTheme: IconThemeData(color: Colors.white),
      ),
      cardTheme: CardThemeData(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.symmetric(vertical: Spacing.xxs),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.card),
          side: BorderSide(color: p.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surface,
        contentPadding: EdgeInsets.symmetric(
          horizontal: Spacing.md,
          vertical: Spacing.sm,
        ),
        labelStyle: textTheme.bodyMedium?.copyWith(color: p.textSecondary),
        hintStyle: textTheme.bodyMedium?.copyWith(color: p.textSecondary),
        border: OutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: BorderSide(color: p.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: BorderSide(color: p.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: BorderSide(color: p.tealDark, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: BorderSide(color: p.dangerText),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: BorderSide(color: p.dangerText, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: TindifyColors.tealFill,
          foregroundColor: Colors.white,
          disabledBackgroundColor: p.border,
          disabledForegroundColor: p.textSecondary,
          minimumSize: Size(64, 52),
          shape: buttonShape,
          textStyle: textTheme.labelLarge?.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: TindifyColors.tealFill,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: Size(64, 52),
          shape: buttonShape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.ink,
          backgroundColor: p.surface,
          minimumSize: Size(64, 52),
          side: BorderSide(color: p.border),
          shape: buttonShape,
          textStyle: textTheme.labelLarge?.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.tealDark,
          minimumSize: Size(48, 48),
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(minimumSize: Size(48, 48)),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: TindifyColors.tealFill,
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
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: p.tealSoft,
        elevation: 0,
        height: 72,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => textTheme.bodySmall?.copyWith(
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? p.tealDark
                : p.textSecondary,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 24,
            color: states.contains(WidgetState.selected)
                ? p.tealDark
                : p.textSecondary,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.surface,
        selectedColor: p.tealSoft,
        side: BorderSide(color: p.border),
        labelStyle: textTheme.labelLarge?.copyWith(color: p.textPrimary),
        shape: StadiumBorder(),
        checkmarkColor: p.tealDark,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: p.tealSoft,
          selectedForegroundColor: p.tealDark,
          foregroundColor: p.textPrimary,
          side: BorderSide(color: p.border),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: p.ink,
        contentPadding: EdgeInsets.symmetric(horizontal: Spacing.md),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.card),
        ),
        titleTextStyle: textTheme.titleLarge,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(Radii.sheet),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.brightness == Brightness.dark
            ? Color(0xFF26324A)
            : TindifyColors.navyBrand,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.input),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: p.tealDark),
    );
  }

  /// Six-step type scale from `design-tokens/typography.json`:
  /// display 32, headline 24, title 20, body 16, label 14, caption 12.
  static TextTheme _textTheme(TindifyPalette p) {
    final primary = p.textPrimary;
    final secondary = p.textSecondary;
    return TextTheme(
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
