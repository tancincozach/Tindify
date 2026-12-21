import 'package:material_ui/material_ui.dart';

import '../../app/theme/tindify_tokens.dart';
import 'money_text.dart';

/// White rounded card with a subtle border and consistent padding.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Spacing.md),
    this.color,
    this.borderColor,
    this.onTap,
    this.onLongPress,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(Radii.card);
    return Material(
      color: color ?? TindifyColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: borderColor ?? TindifyColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: Spacing.md, bottom: Spacing.xs),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          if (trailing != null) Semantics(container: true, child: trailing),
        ],
      ),
    );
  }
}

enum StatusTone { success, warning, danger, neutral, info }

extension StatusToneColors on StatusTone {
  Color get background => switch (this) {
    StatusTone.success => TindifyColors.successSoft,
    StatusTone.warning => TindifyColors.warningSoft,
    StatusTone.danger => TindifyColors.dangerSoft,
    StatusTone.neutral => TindifyColors.surfaceAlt,
    StatusTone.info => TindifyColors.tealSoft,
  };

  Color get foreground => switch (this) {
    StatusTone.success => TindifyColors.successText,
    StatusTone.warning => TindifyColors.warningText,
    StatusTone.danger => TindifyColors.dangerText,
    StatusTone.neutral => TindifyColors.textSecondary,
    StatusTone.info => TindifyColors.tealDark,
  };

  IconData get icon => switch (this) {
    StatusTone.success => Icons.check_circle,
    StatusTone.warning => Icons.warning_amber_rounded,
    StatusTone.danger => Icons.error_outline,
    StatusTone.neutral => Icons.circle_outlined,
    StatusTone.info => Icons.info_outline,
  };
}

/// Small pill with an icon and text, so status is never conveyed by colour
/// alone.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.tone,
    this.showIcon = true,
  });

  /// Off for neutral counts, where a status glyph would imply a warning.
  final bool showIcon;

  final String label;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.xs,
        vertical: Spacing.xxs,
      ),
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showIcon) ...[
            Icon(tone.icon, size: 14, color: tone.foreground),
            const SizedBox(width: Spacing.xxs),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: tone.foreground, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// Circle with up to two initials, used for customers.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({
    super.key,
    required this.name,
    this.size = 44,
    this.background,
    this.foreground,
  });

  final String name;
  final double size;
  final Color? background;
  final Color? foreground;

  static String initialsOf(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    // First letters of the first two names, as on the brand board
    // ("Juan Dela Cruz" -> JD).
    final first = parts.first.characters.first;
    final second = parts.length > 1 ? parts[1].characters.first : '';
    return (first + second).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: background ?? TindifyColors.tealSoft,
          shape: BoxShape.circle,
        ),
        child: Text(
          initialsOf(name),
          style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: size * 0.36,
            fontWeight: FontWeight.w600,
            color: foreground ?? TindifyColors.tealDark,
          ),
        ),
      ),
    );
  }
}

/// Labelled financial figure (outstanding, credit limit, totals, sales…).
class SummaryTile extends StatelessWidget {
  const SummaryTile({
    super.key,
    required this.label,
    required this.icon,
    this.centavos,
    this.value,
    this.tone = StatusTone.neutral,
    this.large = false,
    this.caption,
  }) : assert(centavos != null || value != null);

  /// Optional small line under the figure (e.g. available credit).

  final String label;
  final IconData icon;
  final int? centavos;
  final String? value;

  /// [StatusTone.danger] for outstanding utang, [StatusTone.success] for paid.
  final StatusTone tone;
  final bool large;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final emphasised = tone == StatusTone.danger || tone == StatusTone.success;
    final baseStyle = large
        ? theme.textTheme.headlineSmall
        : theme.textTheme.titleLarge;
    final valueStyle = baseStyle?.copyWith(
      fontWeight: FontWeight.w700,
      color: emphasised ? tone.foreground : TindifyColors.textPrimary,
    );
    return Container(
      padding: const EdgeInsets.all(Spacing.sm),
      decoration: BoxDecoration(
        color: emphasised ? tone.background : TindifyColors.surfaceAlt,
        borderRadius: BorderRadius.circular(Radii.input),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                icon,
                size: 18,
                color: emphasised ? tone.foreground : TindifyColors.navy,
              ),
              const SizedBox(width: Spacing.xs),
              Expanded(
                child: WordFitText(
                  label,
                  alignment: WrapAlignment.start,
                  style: theme.textTheme.labelLarge,
                ),
              ),
            ],
          ),
          const SizedBox(height: Spacing.xxs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: centavos != null
                ? MoneyText(centavos!, style: valueStyle)
                : Text(value!, style: valueStyle),
          ),
          if (caption != null)
            Text(
              caption!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}

/// Tappable tile with an icon and a label (quick access, account actions).
class FeatureActionCard extends StatelessWidget {
  const FeatureActionCard({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
    this.tinted = false,
    this.iconSize = 28,
  });

  final double iconSize;

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;

  /// Teal-washed tile with a teal border and label (account actions on the
  /// brand board) instead of the plain white card.
  final bool tinted;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: AppCard(
        onTap: onTap,
        color: tinted ? TindifyColors.tealSoft : null,
        borderColor: tinted
            ? TindifyColors.tealDark.withValues(alpha: 0.35)
            : null,
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.xs,
          vertical: Spacing.sm,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color ?? TindifyColors.tealDark, size: iconSize),
            const SizedBox(height: Spacing.xs),
            WordFitText(
              label,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
                color: tinted ? TindifyColors.tealDark : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A short label that never breaks a word in half: large text on a small
/// phone turned "Imbentaryo" into "Imbentar / yo". Words wrap as usual and
/// only a word too long for the line shrinks to fit.
///
/// Built from a Wrap of FittedBoxes, not a LayoutBuilder, because these
/// labels sit in IntrinsicHeight rows.
class WordFitText extends StatelessWidget {
  const WordFitText(
    this.text, {
    super.key,
    this.style,
    this.alignment = WrapAlignment.center,
  });

  final String text;
  final TextStyle? style;
  final WrapAlignment alignment;

  @override
  Widget build(BuildContext context) {
    final resolved = DefaultTextStyle.of(context).style.merge(style);
    final words = text.trim().split(RegExp(r'\s+'));
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: Wrap(
        alignment: alignment,
        spacing: (resolved.fontSize ?? 14) * 0.28,
        children: [
          for (final word in words)
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(word, maxLines: 1, style: resolved),
            ),
        ],
      ),
    );
  }
}

/// − value + control with 48 dp touch targets.
class QuantityStepper extends StatelessWidget {
  const QuantityStepper({
    super.key,
    required this.label,
    required this.onDecrement,
    required this.onIncrement,
    required this.decrementTooltip,
    required this.incrementTooltip,
  });

  final String label;
  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;
  final String decrementTooltip;
  final String incrementTooltip;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: TindifyColors.border),
        borderRadius: BorderRadius.circular(Radii.input),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.remove, size: 20),
            tooltip: decrementTooltip,
            onPressed: onDecrement,
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 28),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add, size: 20),
            tooltip: incrementTooltip,
            onPressed: onIncrement,
          ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Spacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(Spacing.md),
              decoration: BoxDecoration(
                color: TindifyColors.tealSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 36, color: TindifyColors.tealDark),
            ),
            const SizedBox(height: Spacing.md),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge
                  ?.copyWith(color: TindifyColors.textSecondary),
            ),
            if (action != null) ...[
              const SizedBox(height: Spacing.md),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// White, rounded search field for use on navy headers and light surfaces.
class AppSearchField extends StatelessWidget {
  const AppSearchField({
    super.key,
    required this.controller,
    required this.hint,
    this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.input),
          borderSide: BorderSide(color: TindifyColors.border),
        ),
      ),
    );
  }
}

/// The main call to action on a screen (Save Payment, Save Credit Purchase,
/// Add Customer...): a glossy teal gradient with a soft shadow and an
/// optional leading icon, as in the brand mockups. Built on [FilledButton],
/// so focus, ripple, semantics and the disabled state behave like any other
/// button; disabled buttons drop the gradient and shadow.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expand = true,
    this.height = 56,
    this.radius = Radii.input,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// Fill the available width (bottom-bar buttons); false for FAB-style pills.
  final bool expand;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );
    final button = FilledButton(
      onPressed: onPressed,
      style:
          FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            foregroundColor: Colors.white,
            disabledBackgroundColor: TindifyColors.border,
            disabledForegroundColor: TindifyColors.textSecondary,
            shadowColor: Colors.transparent,
            minimumSize: Size(expand ? double.infinity : 64, height),
            padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
            shape: shape,
            textStyle: Theme.of(context).textTheme.labelLarge
                ?.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
          ).copyWith(
            backgroundBuilder: (context, states, child) {
              if (states.contains(WidgetState.disabled)) return child!;
              return DecoratedBox(
                decoration: BoxDecoration(
                  gradient: TindifyGradients.primaryButton,
                  borderRadius: BorderRadius.circular(radius),
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: TindifyGradients.buttonGloss,
                    borderRadius: BorderRadius.circular(radius),
                  ),
                  child: child,
                ),
              );
            },
          ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 24),
            const SizedBox(width: Spacing.sm),
          ],
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: enabled
            ? const [
                BoxShadow(
                  color: Color(0x400F766E),
                  blurRadius: 14,
                  offset: Offset(0, 6),
                ),
              ]
            : const [],
      ),
      child: button,
    );
  }
}

/// Tinted customer strip at the top of the utang forms, as on the brand
/// board: avatar, name, and "Outstanding: ₱300.00".
class CustomerBalanceHeader extends StatelessWidget {
  const CustomerBalanceHeader({
    super.key,
    required this.name,
    required this.balanceCentavos,
    required this.label,
  });

  final String name;
  final int balanceCentavos;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(Spacing.sm),
      decoration: BoxDecoration(
        color: TindifyColors.surfaceAlt,
        borderRadius: BorderRadius.circular(Radii.card),
      ),
      child: Row(
        children: [
          InitialsAvatar(name: name, size: 52),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontFamily: 'Poppins',
                    fontFamilyFallback: const ['Inter'],
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(
                    text: '$label: ',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: TindifyColors.textSecondary,
                    ),
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.baseline,
                        baseline: TextBaseline.alphabetic,
                        child: MoneyText(
                          balanceCentavos,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: balanceCentavos > 0
                                ? TindifyColors.dangerText
                                : TindifyColors.successText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Bold label above a form field, as on the brand board. [requiredMark]
/// adds a red asterisk (announced as "Required").
class FieldLabel extends StatelessWidget {
  const FieldLabel(
    this.text, {
    super.key,
    this.requiredMark = false,
    this.requiredLabel = 'Required',
    this.trailing,
    this.child,
  });

  final String text;
  final bool requiredMark;
  final String requiredLabel;
  final Widget? trailing;

  /// The field this labels. Given here, the field carries the label as its
  /// accessible name (the visible label is then not read separately).
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w700,
      color: TindifyColors.textPrimary,
    );
    final spoken = requiredMark ? '$text, $requiredLabel' : text;
    final label = Padding(
      padding: const EdgeInsets.only(top: Spacing.md, bottom: Spacing.xs),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              label: spoken,
              excludeSemantics: true,
              child: Text.rich(
                TextSpan(
                  text: text,
                  children: [
                    if (requiredMark)
                      TextSpan(
                        text: ' *',
                        style: TextStyle(color: TindifyColors.dangerText),
                      ),
                  ],
                ),
                style: style,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
    if (child == null) return label;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(child: label),
        Semantics(label: spoken, child: child),
      ],
    );
  }
}

/// Full-width tinted bar for the figure a screen is about (remaining
/// balance, total utang, current balance).
class TotalBar extends StatelessWidget {
  const TotalBar({
    super.key,
    required this.label,
    required this.centavos,
    this.icon,
    this.tone = StatusTone.danger,
    this.large = false,
    this.valueColor,
  });

  final String label;
  final int centavos;
  final IconData? icon;
  final StatusTone tone;

  /// Overrides the figure's colour (defaults to the tone's foreground).
  final Color? valueColor;

  /// Larger type for a screen's main total.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg =
        valueColor ??
        (tone == StatusTone.neutral
            ? TindifyColors.textPrimary
            : tone.foreground);
    return Semantics(
      container: true,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: Spacing.md,
          vertical: large ? Spacing.md : Spacing.sm,
        ),
        decoration: BoxDecoration(
          color: tone == StatusTone.neutral
              ? TindifyColors.surfaceAlt
              : tone.background,
          borderRadius: BorderRadius.circular(Radii.input),
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 24, color: TindifyColors.navy),
              const SizedBox(width: Spacing.sm),
            ],
            Expanded(
              child: Text(
                label,
                style:
                    (large
                            ? theme.textTheme.titleLarge
                            : theme.textTheme.titleMedium)
                        ?.copyWith(
                          fontFamily: 'Poppins',
                          fontFamilyFallback: const ['Inter'],
                          fontWeight: FontWeight.w700,
                        ),
              ),
            ),
            MoneyText(
              centavos,
              style:
                  (large
                          ? theme.textTheme.headlineSmall
                          : theme.textTheme.titleLarge)
                      ?.copyWith(fontWeight: FontWeight.w700, color: fg),
            ),
          ],
        ),
      ),
    );
  }
}

/// Selectable tile with an icon over a label, and a check badge when chosen
/// (payment methods on the brand board).
class ChoiceTile extends StatelessWidget {
  const ChoiceTile({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.iconColor,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(Radii.input);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Material(
            color: selected ? TindifyColors.tealSoft : TindifyColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: BorderSide(
                color: selected ? TindifyColors.tealDark : TindifyColors.border,
                width: selected ? 2 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox(
                height: 76,
                width: double.infinity,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      icon,
                      size: 28,
                      color: iconColor ?? TindifyColors.navy,
                    ),
                    const SizedBox(height: Spacing.xxs),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (selected)
            Positioned(
              top: -7,
              right: -7,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: TindifyColors.success,
                  shape: BoxShape.circle,
                  border: Border.all(color: TindifyColors.surface, width: 2),
                ),
                child: const Icon(Icons.check, size: 13, color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }
}

/// Square product placeholder used in product rows and cart lines (products
/// have no photos yet).
class ProductThumb extends StatelessWidget {
  const ProductThumb({super.key, this.size = 44});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: TindifyColors.warningSoft,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          Icons.inventory_2_outlined,
          color: TindifyColors.warningText,
          size: size / 2,
        ),
      ),
    );
  }
}

/// Icon for a payment method kind (`cash`, `ewallet`, `credit`, …).
IconData paymentMethodIcon(String kind) => switch (kind) {
  'cash' => Icons.payments_outlined,
  'ewallet' => Icons.account_balance_wallet_rounded,
  'credit' => Icons.menu_book_rounded,
  _ => Icons.more_horiz_rounded,
};

/// Accent colour for a payment method kind.
Color paymentMethodColor(String kind) => switch (kind) {
  'cash' => TindifyColors.tealDark,
  'ewallet' => const Color(0xFF1D64D8),
  'credit' => TindifyColors.warningText,
  _ => TindifyColors.navy,
};

/// Peso sign for money fields. A prefix icon, unlike `prefixText`, stays
/// visible while the field is empty and unfocused, so a blank amount still
/// reads as money.
class PesoPrefix extends StatelessWidget {
  const PesoPrefix({super.key});

  static const constraints = BoxConstraints(minWidth: 40, minHeight: 48);

  @override
  Widget build(BuildContext context) {
    return Center(
      widthFactor: 1,
      child: Padding(
        padding: const EdgeInsets.only(left: Spacing.md, right: Spacing.xxs),
        child: Text(
          '₱',
          style: Theme.of(context).textTheme.bodyLarge
              ?.copyWith(color: TindifyColors.textSecondary),
        ),
      ),
    );
  }
}

/// Header that shows or hides a form's optional fields ("More details"),
/// with a one-line summary of what is inside so nothing is hidden blindly.
class MoreDetailsToggle extends StatelessWidget {
  const MoreDetailsToggle({
    super.key,
    required this.open,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final bool open;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      expanded: open,
      child: Material(
        color: TindifyColors.surfaceAlt,
        borderRadius: BorderRadius.circular(Radii.input),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.input),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Spacing.md,
                vertical: Spacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: theme.textTheme.titleSmall),
                        if (!open) ...[
                          const SizedBox(height: 2),
                          Text(subtitle, style: theme.textTheme.bodySmall),
                        ],
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: TindifyColors.tealDark,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Action buttons pinned to the bottom of a form screen (Save, Cancel).
///
/// A Scaffold leaves `bottomNavigationBar` under the on-screen keyboard, so
/// this bar adds the keyboard's height below itself and the buttons stay
/// reachable while typing. Inside a Dialog the keyboard inset is already
/// removed, so it adds nothing there.
class BottomActionBar extends StatelessWidget {
  const BottomActionBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Padding(padding: const EdgeInsets.all(Spacing.md), child: child),
      ),
    );
  }
}
