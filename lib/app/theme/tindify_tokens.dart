import 'package:material_ui/material_ui.dart';

/// Tindify brand tokens (Deep Navy + Electric Teal), from
/// `Tindify_Brand_Resources/design-tokens/colors.json`.
abstract final class TindifyColors {
  /// Primary from the brand board (#0F172A).
  static const navy = Color(0xFF0F172A);
  static const teal = Color(0xFF14B8A6);
  static const tealDark = Color(0xFF0F766E);
  static const tealAccent = Color(0xFF2DD4BF);

  static const background = Color(0xFFF8FAFC);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceAlt = Color(0xFFF1F5F9);
  static const border = Color(0xFFE2E8F0);

  static const textPrimary = Color(0xFF0F172A);
  static const textSecondary = Color(0xFF64748B);

  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFF59E0B);
  static const danger = Color(0xFFEF4444);

  /// Tinted backgrounds for status surfaces (outstanding utang, paid, low stock).
  static const dangerSoft = Color(0xFFFEF2F2);
  static const successSoft = Color(0xFFF0FDF4);
  static const warningSoft = Color(0xFFFFFBEB);
  static const tealSoft = Color(0xFFE6FAF7);
  static const navySoft = Color(0xFFEEF2FF);

  /// Text-safe variants. Brand teal (#14B8A6) and warning amber reach only
  /// ~2.5:1 contrast against white, below WCAG AA for normal text, so text,
  /// filled-button backgrounds and icons on light surfaces use these instead.
  static const tealOnLight = tealDark; // 5.5:1 on white
  static const warningText = Color(0xFFB45309); // 5.0:1 on white
  static const dangerText = Color(0xFFDC2626); // 4.8:1 on white
  static const successText = Color(0xFF15803D); // 5.0:1 on white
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
    colors: [Color(0xFF0F8A7F), TindifyColors.tealDark, Color(0xFF115E59)],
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
    colors: [TindifyColors.navy, TindifyColors.tealDark],
  );
}
