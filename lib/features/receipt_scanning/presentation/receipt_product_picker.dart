import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/money/money.dart';
import '../../products/data/catalog_service.dart';
import '../../products/presentation/products_screen.dart';
import '../../purchases/domain/purchase_draft.dart';
import '../domain/product_match.dart';
import '../domain/product_matcher.dart';
import '../domain/receipt_draft_state.dart';

/// What the owner chose for a receipt line.
sealed class ProductPick {
  const ProductPick();
}

class ExistingProductPick extends ProductPick {
  const ExistingProductPick({required this.productId, required this.name});
  final String productId;
  final String name;
}

class NewProductPick extends ProductPick {
  const NewProductPick(this.input);
  final NewProductInput input;
}

/// Lets the owner choose an existing product, reuse a new product already
/// requested on this receipt, or create one (near matches are shown first so
/// duplicates are not created by accident). Returns null when cancelled.
Future<ProductPick?> pickProductForLine(
  BuildContext context,
  WidgetRef ref, {
  required ReceiptDraftState state,
  required DraftLine line,
}) async {
  final matcher = await ref
      .read(productMatchingServiceProvider)
      .loadMatcher(supplierName: state.supplierName.value);
  if (!context.mounted) return null;
  final pending = <String, NewProductInput>{
    for (final other in state.lines)
      if (other.newProduct != null && other.id != line.id)
        other.newProduct!.key: other.newProduct!,
  };
  final choice = await showModalBottomSheet<_PickerChoice>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _ProductPickerSheet(
      matcher: matcher,
      suggestions: line.candidates,
      pending: pending.values.toList(),
    ),
  );
  if (choice == null || !context.mounted) return null;
  return switch (choice) {
    _ExistingChoice(:final candidate) => ExistingProductPick(
      productId: candidate.productId,
      name: candidate.productName,
    ),
    _PendingChoice(:final input) => NewProductPick(input),
    _CreateChoice() => createProductForLine(
      context,
      ref,
      line: line,
      matcher: matcher,
    ),
  };
}

/// Shows near matches, then the standard product form in deferred mode. The
/// product is created later, inside the purchase confirmation transaction.
Future<ProductPick?> createProductForLine(
  BuildContext context,
  WidgetRef ref, {
  required DraftLine line,
  ProductMatcher? matcher,
}) async {
  final l = AppLocalizations.of(context);
  final description = line.description.value?.trim() ?? '';
  final loaded =
      matcher ?? await ref.read(productMatchingServiceProvider).loadMatcher();
  if (!context.mounted) return null;
  final near = description.isEmpty
      ? const <MatchCandidate>[]
      : loaded.nearMatches(description);
  if (near.isNotEmpty) {
    final picked = await showDialog<_PickerChoice>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.nearMatchesTitle),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: [
              Text(l.nearMatchesMessage),
              const SizedBox(height: Spacing.sm),
              for (final candidate in near)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(candidate.productName),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pop(ctx, _ExistingChoice(candidate)),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, const _CreateChoice()),
            child: Text(l.nearMatchesCreateAnyway),
          ),
        ],
      ),
    );
    if (picked == null || !context.mounted) return null;
    if (picked case _ExistingChoice(:final candidate)) {
      return ExistingProductPick(
        productId: candidate.productId,
        name: candidate.productName,
      );
    }
  }
  final stock = line.stockQuantity;
  final total = line.lineTotalCentavos.value;
  final draft = await showDeferredProductForm(
    context,
    ref,
    DeferredProductRequest(
      name: description,
      // Cost per stock unit from this receipt, as the product's reference
      // cost. Rounded half up like the purchase unit cost.
      referenceCostCentavos: stock != null && stock > 0 && total != null
          ? roundHalfAwayFromZero(total, stock)
          : null,
    ),
  );
  if (draft == null) return null;
  // A fresh key per creation: lines share a new product only when the owner
  // deliberately picks a pending one, never by reusing a line id.
  final key = 'new:${ref.read(idGeneratorProvider).next()}';
  return NewProductPick(newProductInputFromDraft(draft, key: key));
}

/// Converts the product form's draft into the purchase's new-product input.
NewProductInput newProductInputFromDraft(
  ProductDraft draft, {
  required String key,
}) {
  final sku = draft.sku?.trim();
  return NewProductInput(
    key: key,
    name: draft.name.trim(),
    categoryId: draft.categoryId,
    sku: sku == null || sku.isEmpty ? null : sku,
    referenceCostCentavos: draft.referenceCostCentavos,
    referenceCostBaseQty: draft.referenceCostBaseQty,
    lowStockBaseQty: draft.lowStockBaseQty,
    profitPercentBp: draft.profitPercentBp,
    units: [
      for (final u in draft.units)
        NewProductUnitInput(
          unitId: u.unitId,
          factor: u.factor,
          priceCentavos: u.priceCentavos,
          barcode: u.barcode,
          isBase: u.isBase,
          isDefaultSale: u.isDefaultSale,
          allowsFraction: u.allowsFraction,
        ),
    ],
  );
}

sealed class _PickerChoice {
  const _PickerChoice();
}

class _ExistingChoice extends _PickerChoice {
  const _ExistingChoice(this.candidate);
  final MatchCandidate candidate;
}

class _PendingChoice extends _PickerChoice {
  const _PendingChoice(this.input);
  final NewProductInput input;
}

class _CreateChoice extends _PickerChoice {
  const _CreateChoice();
}

class _ProductPickerSheet extends StatefulWidget {
  const _ProductPickerSheet({
    required this.matcher,
    required this.suggestions,
    required this.pending,
  });

  final ProductMatcher matcher;
  final List<MatchCandidate> suggestions;
  final List<NewProductInput> pending;

  @override
  State<_ProductPickerSheet> createState() => _ProductPickerSheetState();
}

class _ProductPickerSheetState extends State<_ProductPickerSheet> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final query = _query.text.trim();
    final results = widget.matcher.search(query);
    final showExtras = query.isEmpty;
    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(
        Spacing.md,
        Spacing.sm,
        Spacing.md,
        Spacing.xxs,
      ),
      child: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(
          color: TindifyColors.textSecondary,
        ),
      ),
    );
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.8,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
                child: TextField(
                  controller: _query,
                  autofocus: widget.suggestions.isEmpty,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: l.productPickerSearch,
                    prefixIcon: const Icon(Icons.search),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              Expanded(
                child: ListView(
                  children: [
                    if (showExtras && widget.suggestions.isNotEmpty) ...[
                      header(l.productPickerSuggestions),
                      for (final c in widget.suggestions)
                        ListTile(
                          leading: const Icon(Icons.auto_awesome_outlined),
                          title: Text(c.productName),
                          onTap: () =>
                              Navigator.pop(context, _ExistingChoice(c)),
                        ),
                    ],
                    if (showExtras && widget.pending.isNotEmpty) ...[
                      header(l.productPickerPending),
                      for (final p in widget.pending)
                        ListTile(
                          leading: const Icon(Icons.fiber_new_outlined),
                          title: Text(p.name),
                          onTap: () =>
                              Navigator.pop(context, _PendingChoice(p)),
                        ),
                    ],
                    header(l.productPickerAll),
                    if (results.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(Spacing.md),
                        child: Text(l.productPickerEmpty),
                      ),
                    for (final c in results)
                      ListTile(
                        title: Text(c.productName),
                        onTap: () => Navigator.pop(context, _ExistingChoice(c)),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(Spacing.md),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        Navigator.pop(context, const _CreateChoice()),
                    icon: const Icon(Icons.add),
                    label: Text(l.productPickerCreate),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
