import 'package:material_ui/material_ui.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/app_components.dart';
import '../domain/receipt_review.dart';
import '../domain/review_reason.dart';

/// Shared pieces of the receipt review, line editor and confirmation screens.

String formatCentavos(int centavos) => Money(centavos).format();

extension LineStatusPresentation on LineStatus {
  StatusTone get tone => switch (this) {
    LineStatus.matched => StatusTone.success,
    LineStatus.needsReview => StatusTone.warning,
    LineStatus.unmatched => StatusTone.danger,
    LineStatus.manuallyCorrected => StatusTone.info,
    LineStatus.skipped => StatusTone.neutral,
  };

  IconData get icon => switch (this) {
    LineStatus.matched => Icons.check_circle,
    LineStatus.needsReview => Icons.warning_amber_rounded,
    LineStatus.unmatched => Icons.help_outline,
    LineStatus.manuallyCorrected => Icons.edit_outlined,
    LineStatus.skipped => Icons.remove_circle_outline,
  };

  String label(AppLocalizations l) => switch (this) {
    LineStatus.matched => l.lineStatusMatched,
    LineStatus.needsReview => l.lineStatusNeedsReview,
    LineStatus.unmatched => l.lineStatusUnmatched,
    LineStatus.manuallyCorrected => l.lineStatusManual,
    LineStatus.skipped => l.lineStatusSkipped,
  };
}

/// Plain-language explanation of a review reason.
String reviewReasonText(AppLocalizations l, ReviewReason reason) =>
    switch (reason) {
      ReviewReason.arithmeticMismatch => l.reasonArithmeticMismatch,
      ReviewReason.derivedValue => l.reasonDerivedValue,
      ReviewReason.missingQuantity => l.reasonMissingQuantity,
      ReviewReason.missingUnitPrice => l.reasonMissingUnitPrice,
      ReviewReason.missingLineTotal => l.reasonMissingLineTotal,
      ReviewReason.lowOcrConfidence => l.reasonLowOcrConfidence,
      ReviewReason.normalizedDigits => l.reasonNormalizedDigits,
      ReviewReason.fuzzyMatch => l.reasonFuzzyMatch,
      ReviewReason.multipleCandidates => l.reasonMultipleCandidates,
      ReviewReason.unmatched => l.reasonUnmatched,
      ReviewReason.zeroPrice => l.reasonZeroPrice,
      ReviewReason.ambiguousDate => l.reasonAmbiguousDate,
      ReviewReason.futureDate => l.reasonFutureDate,
      ReviewReason.missingDate => l.reasonMissingDate,
      ReviewReason.totalMismatch => l.reasonTotalMismatch,
      ReviewReason.possibleDuplicate => l.reasonPossibleDuplicate,
      ReviewReason.vatAddedOnTop => l.reasonVatAddedOnTop,
      ReviewReason.aliasProductArchived => l.reasonAliasProductArchived,
    };

String blockingIssueText(AppLocalizations l, BlockingIssue issue) {
  final n = issue.lineNumber ?? 0;
  return switch (issue.kind) {
    BlockingKind.noItemLines => l.blockNoItems,
    BlockingKind.noConfirmedProduct => l.blockNoProduct(n),
    BlockingKind.invalidQuantity => l.blockQuantity(n),
    BlockingKind.missingLineTotal => l.blockLineTotal(n),
    BlockingKind.invalidPackSize => l.blockPackSize(n),
    BlockingKind.discountTooLarge => l.blockDiscount,
  };
}

String reviewWarningText(AppLocalizations l, ReviewWarning warning) {
  String money(int? value) => formatCentavos(value ?? 0);
  return switch (warning.kind) {
    WarningKind.arithmeticMismatch => l.warningArithmetic(
      warning.lineNumber ?? 0,
      money(warning.actualCentavos),
      money(warning.expectedCentavos),
    ),
    WarningKind.zeroPrice => l.warningZeroPrice(warning.lineNumber ?? 0),
    WarningKind.subtotalMismatch => l.warningSubtotal(
      money(warning.actualCentavos),
      money(warning.expectedCentavos),
    ),
    WarningKind.totalMismatch => l.warningTotal(
      money(warning.actualCentavos),
      money(warning.expectedCentavos),
    ),
    WarningKind.vatAddedOnTop => l.warningVatOnTop,
    WarningKind.missingDate => l.warningMissingDate,
    WarningKind.futureDate => l.warningFutureDate,
    WarningKind.ambiguousDate => l.warningAmbiguousDate,
    WarningKind.possibleDuplicate => l.warningDuplicate(
      warning.purchaseNumbers.join(', '),
    ),
  };
}

/// Status chip: icon plus label on a soft fill. The label stays in the
/// primary text colour; only the icon carries the tone colour, so status is
/// never colour-only and warning/danger colours are never used for text.
class LineStatusChip extends StatelessWidget {
  const LineStatusChip({super.key, required this.status, this.onTap});

  final LineStatus status;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tone = status.tone;
    final chip = Container(
      constraints: const BoxConstraints(minHeight: 32),
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.sm,
        vertical: Spacing.xxs,
      ),
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(status.icon, size: 16, color: tone.foreground),
          const SizedBox(width: Spacing.xxs),
          Flexible(
            child: Text(
              status.label(l),
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: TindifyColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: Spacing.xxs),
            Icon(
              Icons.info_outline,
              size: 14,
              color: TindifyColors.textSecondary,
            ),
          ],
        ],
      ),
    );
    if (onTap == null) return chip;
    return Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.pill),
        onTap: onTap,
        child: chip,
      ),
    );
  }
}

/// Bottom sheet listing why a line needs attention, in plain language.
Future<void> showLineReasonsSheet(
  BuildContext context, {
  required LineStatus status,
  required Set<ReviewReason> reasons,
  List<Widget> actions = const [],
}) {
  final l = AppLocalizations.of(context);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Spacing.md,
          0,
          Spacing.md,
          Spacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l.lineReasonsTitle,
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                ),
                LineStatusChip(status: status),
              ],
            ),
            const SizedBox(height: Spacing.sm),
            if (reasons.isEmpty)
              Text(l.lineReasonsNone)
            else
              for (final reason in ReviewReason.values)
                if (reasons.contains(reason))
                  NoticeRow(
                    tone: StatusTone.warning,
                    text: reviewReasonText(l, reason),
                  ),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: Spacing.sm),
              ...actions,
            ],
          ],
        ),
      ),
    ),
  );
}

/// One message line: tone icon plus primary-colour text.
class NoticeRow extends StatelessWidget {
  const NoticeRow({super.key, required this.tone, required this.text});

  final StatusTone tone;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.xxs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(tone.icon, size: 20, color: tone.foreground),
          const SizedBox(width: Spacing.sm),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

/// A soft-filled card for errors and warnings: icon in the tone colour,
/// text in the primary text colour (readable outdoors, never colour-only).
class NoticeCard extends StatelessWidget {
  const NoticeCard({
    super.key,
    required this.tone,
    required this.messages,
    this.title,
    this.action,
  });

  final StatusTone tone;
  final String? title;
  final List<String> messages;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Spacing.md),
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(Radii.input),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Row(
              children: [
                Icon(tone.icon, color: tone.foreground),
                const SizedBox(width: Spacing.sm),
                Expanded(
                  child: Text(
                    title!,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: TindifyColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Spacing.xs),
          ],
          for (final message in messages)
            title == null
                ? NoticeRow(tone: tone, text: message)
                : Padding(
                    padding: const EdgeInsets.symmetric(vertical: Spacing.xxs),
                    child: Text(
                      '• $message',
                      style: TextStyle(color: TindifyColors.textPrimary),
                    ),
                  ),
          if (action != null) ...[const SizedBox(height: Spacing.sm), action!],
        ],
      ),
    );
  }
}
