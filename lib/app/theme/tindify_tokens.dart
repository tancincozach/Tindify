import 'package:material_ui/material_ui.dart';

/// One set of surface, ink and status colours. [light] is the original
/// brand board; [dark] keeps the same roles on a deep slate, with the teal
/// and status inks lifted so text still clears WCAG AA on dark surfaces.
@immutable
class TindifyPalette {
  const TindifyPalette({
    required this.brightness,
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.outline,
    required this.textPrimary,
    required this.textSecondary,
    required this.ink,
    required this.tealDark,
    required this.onTeal,
    required this.tealSoft,
    required this.navySoft,
    required this.dangerSoft,
    required this.successSoft,
    required this.warningSoft,
    required this.warningText,
    required this.dangerText,
    required this.successText,
    required this.shadow,
  });

  final Brightness brightness;
  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color border;
  final Color outline;
  final Color textPrimary;
  final Color textSecondary;

  /// Strong neutral for icons and headings (navy on light, near-white on dark).
  final Color ink;

  /// Teal for text, icons and outlines on this palette's surfaces.
  final Color tealDark;

  /// Text on a [tealDark] fill.
  final Color onTeal;
  final Color tealSoft;
  final Color navySoft;
  final Color dangerSoft;
  final Color successSoft;
  final Color warningSoft;
  final Color warningText;
  final Color dangerText;
  final Color successText;
  final Color shadow;

  static const light = TindifyPalette(
    brightness: Brightness.light,
    background: Color(0xFFF8FAFC),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF1F5F9),
    border: Color(0xFFE2E8F0),
    outline: Color(0xFFCBD5E1),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF64748B),
    ink: Color(0xFF0F172A),
    tealDark: Color(0xFF0F766E), // 5.5:1 on white
    onTeal: Color(0xFFFFFFFF),
    tealSoft: Color(0xFFE6FAF7),
    navySoft: Color(0xFFEEF2FF),
    dangerSoft: Color(0xFFFEF2F2),
    successSoft: Color(0xFFF0FDF4),
    warningSoft: Color(0xFFFFFBEB),
    warningText: Color(0xFFB45309), // 5.0:1 on white
    dangerText: Color(0xFFDC2626), // 4.8:1 on white
    successText: Color(0xFF15803D), // 5.0:1 on white
    shadow: Color(0x1A0F172A),
  );

  static const dark = TindifyPalette(
    brightness: Brightness.dark,
    background: Color(0xFF0B1120),
    surface: Color(0xFF131C2E),
    surfaceAlt: Color(0xFF1B2539),
    border: Color(0xFF283449),
    outline: Color(0xFF475569),
    textPrimary: Color(0xFFE5E9F0),
    textSecondary: Color(0xFF9AA8BC), // 7:1 on surface
    ink: Color(0xFFE2E8F0),
    tealDark: Color(0xFF2DD4BF), // 9:1 on surface
    onTeal: Color(0xFF042F2C),
    tealSoft: Color(0xFF0E3533),
    navySoft: Color(0xFF1C2742),
    dangerSoft: Color(0xFF3A1A20),
    successSoft: Color(0xFF10301F),
    warningSoft: Color(0xFF362712),
    warningText: Color(0xFFFBBF24),
    dangerText: Color(0xFFF87171),
    successText: Color(0xFF4ADE80),
    shadow: Color(0x66000000),
  );
}

/// Tindify brand tokens (Deep Navy + Electric Teal), from
/// `Tindify_Brand_Resources/design-tokens/colors.json`.
///
/// Brand constants are fixed; the rest read the active [TindifyPalette],
/// which the app sets from the theme's brightness before the tree builds
/// (see `TindifyApp`).
abstract final class TindifyColors {
  static TindifyPalette _palette = TindifyPalette.light;

  static TindifyPalette get palette => _palette;

  static void use(Brightness brightness) =>
      _palette = brightness == Brightness.dark
      ? TindifyPalette.dark
      : TindifyPalette.light;

  /// Primary from the brand board (#0F172A); headers and snackbars.
  static const navyBrand = Color(0xFF0F172A);
  static const teal = Color(0xFF14B8A6);
  static const tealAccent = Color(0xFF2DD4BF);

  /// Dark teal for fills that carry white content, in either theme.
  static const tealFill = Color(0xFF0F766E);

  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFF59E0B);
  static const danger = Color(0xFFEF4444);

  /// Ink for headings and icons: navy on light, near-white on dark.
  static Color get navy => _palette.ink;
  static Color get tealDark => _palette.tealDark;
  static Color get tealOnLight => _palette.tealDark;
  static Color get background => _palette.background;
  static Color get surface => _palette.surface;
  static Color get surfaceAlt => _palette.surfaceAlt;
  static Color get border => _palette.border;
  static Color get textPrimary => _palette.textPrimary;
  static Color get textSecondary => _palette.textSecondary;
  static Color get dangerSoft => _palette.dangerSoft;
  static Color get successSoft => _palette.successSoft;
  static Color get warningSoft => _palette.warningSoft;
  static Color get tealSoft => _palette.tealSoft;
  static Color get navySoft => _palette.navySoft;
  static Color get warningText => _palette.warningText;
  static Color get dangerText => _palette.dangerText;
  static Color get successText => _palette.successText;
  static Color get shadow => _palette.shadow;
}

/// 4 px spacing grid.
abstract final class Spacing {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 20.0;
  static const xl = 24.0;
  static const xxl = 32.0;
}

abstract final class Radii {
  static const input = 14.0;
  static const card = 18.0;
  static const sheet = 24.0;
  static const pill = 999.0;
}

/// Brand gradients, used sparingly (headers, the promo banner and primary
/// action buttons).
abstract final class TindifyGradients {
  /// Header field, sampled from the brand board: a deep petrol navy that
  /// warms slightly toward the teal wave on the right.
  static const header = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF02284A), Color(0xFF033A5C)],
  );

  /// Primary action buttons: a left-to-right teal sweep like the mockups,
  /// kept in the darker teals so white labels stay readable (the centre,
  /// where the label sits, is tealDark at 5.5:1; the lightest edge 4.2:1).
  static const primaryButton = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFF0F8A7F), TindifyColors.tealFill, Color(0xFF115E59)],
  );

  /// Soft highlight over the top half of a primary button (the "gloss").
  static const buttonGloss = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x33FFFFFF), Color(0x00FFFFFF)],
    stops: [0, 0.5],
  );

  static const banner = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [TindifyColors.navyBrand, TindifyColors.tealFill],
  );
}
