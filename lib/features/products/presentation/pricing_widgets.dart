import 'package:material_ui/material_ui.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/money/money.dart';
import '../domain/pricing.dart';

/// Localized message for a rejected percentage, or null when valid.
String? profitErrorText(ProfitPercentError? error, AppLocalizations l) =>
    switch (error) {
      null => null,
      ProfitPercentError.empty => l.profitErrorEmpty,
      ProfitPercentError.invalid => l.profitErrorInvalid,
      ProfitPercentError.negative => l.profitErrorNegative,
      ProfitPercentError.tooManyDecimals => l.profitErrorDecimals,
      ProfitPercentError.tooHigh => l.profitErrorTooHigh,
    };

/// Validator for an optional product-specific percentage (blank = default).
String? optionalProfitValidator(String? v, AppLocalizations l) {
  if (v == null || v.trim().isEmpty) return null;
  return profitErrorText(parseProfitPercent(v).error, l);
}

/// Live worked example on the Settings screen: cost → profit → price.
class PricingPreviewCard extends StatelessWidget {
  const PricingPreviewCard({
    super.key,
    required this.profitBp,
    this.sampleCostCentavos = 10000,
  });

  /// Null while the typed percentage is invalid.
  final int? profitBp;
  final int sampleCostCentavos;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final bp = profitBp;
    final s = bp == null
        ? null
        : suggestPrice(costCentavos: sampleCostCentavos, profitBp: bp);
    String money(int? c) => c == null ? '—' : Money(c).format();

    Widget row(String label, String value, {bool strong = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.xxs),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: strong
                  ? text.titleSmall
                  : text.bodyMedium?.copyWith(
                      color: TindifyColors.textSecondary,
                    ),
            ),
          ),
          Text(
            value,
            style: strong
                ? text.titleMedium?.copyWith(
                    color: TindifyColors.successText,
                    fontWeight: FontWeight.w700,
                  )
                : text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.all(Spacing.md),
      decoration: BoxDecoration(
        color: TindifyColors.tealSoft,
        borderRadius: BorderRadius.circular(Radii.input),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.pricingExample,
            style: text.labelLarge?.copyWith(color: TindifyColors.tealDark),
          ),
          const SizedBox(height: Spacing.xs),
          row(l.purchaseCost, money(sampleCostCentavos)),
          row(
            l.profitPercentage,
            bp == null ? '—' : '${ProfitPercent.format(bp)}%',
          ),
          row(l.estimatedProfit, money(s?.estimatedProfitCentavos)),
          const Divider(height: Spacing.md),
          row(
            l.suggestedSellingPrice,
            money(s?.suggestedPriceCentavos),
            strong: true,
          ),
        ],
      ),
    );
  }
}

/// One line under a price field: "Suggested ₱103.00 · profit ₱3.00 (3%)"
/// with a "Use suggested" action. Never changes the price by itself.
class SuggestedPriceHint extends StatelessWidget {
  const SuggestedPriceHint({
    super.key,
    required this.suggestion,
    required this.onApply,
  });

  /// Null when there is no usable cost yet.
  final PriceSuggestion? suggestion;
  final ValueChanged<int> onApply;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme.bodySmall;
    final s = suggestion;
    if (s == null) {
      return Padding(
        padding: const EdgeInsets.only(top: Spacing.xxs, left: Spacing.xxs),
        child: Text(
          l.suggestedPriceNeedsCost,
          style: text?.copyWith(color: TindifyColors.textSecondary),
        ),
      );
    }
    return Row(
      children: [
        const Icon(
          Icons.auto_awesome_outlined,
          size: 16,
          color: TindifyColors.tealDark,
        ),
        const SizedBox(width: Spacing.xxs),
        Expanded(
          child: Text(
            l.suggestedPriceLine(
              Money(s.suggestedPriceCentavos).format(),
              Money(s.estimatedProfitCentavos).format(),
              ProfitPercent.format(s.profitBp),
            ),
            style: text?.copyWith(color: TindifyColors.textPrimary),
          ),
        ),
        TextButton(
          onPressed: () => onApply(s.suggestedPriceCentavos),
          child: Text(l.useSuggestedPrice),
        ),
      ],
    );
  }
}

/// Builds a suggestion from raw form text. Returns null whenever an input is
/// missing or invalid (no cost yet, bad quantity, bad percentage, or the store
/// default still loading), so forms simply hide the suggestion.
/// A blank [productProfitText] means "use the store default".
PriceSuggestion? suggestionFromInputs({
  required String costText,
  required String costQtyText,
  required String productProfitText,
  required int? storeBp,
  int factor = 1,
}) {
  final int cost;
  try {
    cost = parsePeso(costText).centavos;
  } on FormatException {
    return null;
  }
  if (cost <= 0) return null;
  final qty = int.tryParse(costQtyText.trim());
  if (qty == null || qty <= 0 || factor <= 0) return null;
  final productBp = productProfitText.trim().isEmpty
      ? null
      : parseProfitPercent(productProfitText).bp;
  // An invalid product percentage means no suggestion, not the default.
  if (productProfitText.trim().isNotEmpty && productBp == null) return null;
  // Product percentage wins; otherwise the store default (once loaded).
  final bp = ProfitPercent.effective(productBp: productBp, storeBp: storeBp);
  if (bp == null) return null;
  return suggestPrice(
    costCentavos: cost,
    costBaseQty: qty,
    factor: factor,
    profitBp: bp,
  );
}

/// Optional product-specific profit percentage; blank uses the store default.
class ProductProfitField extends StatelessWidget {
  const ProductProfitField({
    super.key,
    required this.controller,
    required this.storeBp,
  });

  final TextEditingController controller;
  final int? storeBp;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final bp = storeBp;
    return TextFormField(
      key: const ValueKey('product-profit-field'),
      controller: controller,
      decoration: InputDecoration(
        helperText: bp == null
            ? null
            : l.productProfitHint(ProfitPercent.format(bp)),
        suffixText: '%',
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      validator: (v) => optionalProfitValidator(v, l),
    );
  }
}
