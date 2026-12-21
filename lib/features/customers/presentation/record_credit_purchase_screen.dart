import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/database/app_database.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/barcode_scanner.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/app_components.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/ui_helpers.dart';
import '../../../core/errors/app_exception.dart';
import '../../pos/data/pos_queries.dart';
import '../../pos/data/sales_service.dart';
import '../../pos/domain/cart_math.dart';
import '../../pos/presentation/checkout_flow.dart';

/// Records items taken on utang. This is a normal sale paid entirely with the
/// credit method, so it goes through [SalesService.checkout]: stock, the sale,
/// the customer ledger CHARGE and the balance are written in one transaction,
/// and nothing is posted to the cash drawer.
class RecordCreditPurchaseScreen extends ConsumerStatefulWidget {
  const RecordCreditPurchaseScreen({super.key, required this.customerId});
  final String customerId;

  @override
  ConsumerState<RecordCreditPurchaseScreen> createState() =>
      _RecordCreditPurchaseScreenState();
}

class _RecordCreditPurchaseScreenState
    extends ConsumerState<RecordCreditPurchaseScreen> {
  final _search = TextEditingController();
  final _note = TextEditingController();
  final List<CartEntry> _entries = [];
  late final Stream<Customer?> _customer = ref
      .read(customersServiceProvider)
      .watchCustomer(widget.customerId);
  late final Stream<List<SellableUnitView>> _units = watchSellableUnits(
    ref.read(databaseProvider),
  );
  PaymentMethod? _creditMethod;
  bool _methodsLoaded = false;
  String? _pendingSaleId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadCreditMethod();
  }

  Future<void> _loadCreditMethod() async {
    final methods = await ref.read(customersServiceProvider).paymentMethods();
    if (!mounted) return;
    setState(() {
      _creditMethod = methods.where((m) => m.kind == 'credit').firstOrNull;
      _methodsLoaded = true;
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _note.dispose();
    super.dispose();
  }

  void _changed(VoidCallback fn) {
    setState(() {
      fn();
      // A different cart is a different sale.
      _pendingSaleId = null;
    });
  }

  Future<void> _promptAdd(SellableUnitView unit) async {
    final qty = await promptQuantity(context, unit);
    if (qty == null || !mounted) return;
    _changed(() => addBaseQty(_entries, unit, qty));
  }

  Future<void> _save() async {
    final l = AppLocalizations.of(context);
    final method = _creditMethod;
    final pricing = priceEntries(_entries);
    if (_saving || method == null || pricing == null) return;
    if (pricing.totalCentavos <= 0) {
      showErrorSnack(context, ValidationException(l.amountMustBePositive));
      return;
    }
    setState(() => _saving = true);
    final saleId = _pendingSaleId ??= ref.read(idGeneratorProvider).next();
    final note = _note.text.trim();
    final result = await runCheckout(
      context: context,
      service: ref.read(salesServiceProvider),
      onConflict: () => _pendingSaleId = null,
      buildRequest:
          ({required confirmOversell, required overrideCreditLimit}) =>
              CheckoutRequest(
                saleId: saleId,
                lines: [for (final e in _entries) e.toCheckoutLine()],
                confirmedTotalCentavos: pricing.totalCentavos,
                payments: [
                  PaymentAllocationRequest(
                    paymentMethodId: method.id,
                    amountCentavos: pricing.totalCentavos,
                  ),
                ],
                customerId: widget.customerId,
                note: note.isEmpty ? null : note,
                confirmOversell: confirmOversell,
                overrideCreditLimit: overrideCreditLimit,
              ),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (result == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l.creditPurchaseSaved(result.receiptNo))),
    );
    context.pop();
  }

  Future<void> _onScanned(String code) async {
    final unit = await findUnitByBarcode(ref.read(databaseProvider), code);
    if (!mounted) return;
    if (unit == null) {
      final l = AppLocalizations.of(context);
      showErrorSnack(context, ValidationException(l.noProductForBarcode(code)));
      return;
    }
    if (unit.allowsFraction) {
      await _promptAdd(unit);
    } else {
      _changed(() => addOneUnit(_entries, unit));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final pricing = priceEntries(_entries);
    final total = pricing?.totalCentavos ?? 0;
    return StreamBuilder<Customer?>(
      stream: _customer,
      builder: (context, snap) {
        final customer = snap.data;
        final balance = customer?.balanceCentavos ?? 0;
        final limit = customer?.creditLimitCentavos;
        final newBalance = balance + total;
        final overLimit = limit != null && newBalance > limit;
        return UnsavedChangesGuard(
          dirty:
              !_saving && (_entries.isNotEmpty || _note.text.trim().isNotEmpty),
          child: Scaffold(
            appBar: BrandAppBar(title: Text(l.recordCreditPurchase)),
            body: customer == null || !_methodsLoaded
                ? const Center(child: CircularProgressIndicator())
                : _creditMethod == null
                ? EmptyState(icon: Icons.block, message: l.noCreditMethod)
                : ListView(
                    padding: const EdgeInsets.all(Spacing.md),
                    children: [
                      CustomerBalanceHeader(
                        name: customer.name,
                        balanceCentavos: balance,
                        label: l.outstanding,
                      ),
                      FieldLabel(l.addItems),
                      Row(
                        children: [
                          Expanded(
                            child: AppSearchField(
                              controller: _search,
                              hint: l.searchProduct,
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                          const SizedBox(width: Spacing.xs),
                          ScanBarcodeButton(onScanned: _onScanned),
                        ],
                      ),
                      // Suggestions while searching, or to start an empty cart;
                      // once items are in, the cart takes the space.
                      // Kept mounted (only hidden) so its product stream is listened to
                      // once; remounting would re-listen a single-use stream.
                      Visibility(
                        visible:
                            _search.text.trim().isNotEmpty || _entries.isEmpty,
                        maintainState: true,
                        child: Padding(
                          padding: const EdgeInsets.only(top: Spacing.xs),
                          child: _ProductPicker(
                            units: _units,
                            query: _search.text,
                            onTap: (u) {
                              if (u.allowsFraction) {
                                _promptAdd(u);
                              } else {
                                _changed(() => addOneUnit(_entries, u));
                              }
                              _search.clear();
                              FocusScope.of(context).unfocus();
                            },
                            onLongPress: _promptAdd,
                          ),
                        ),
                      ),
                      if (_entries.isNotEmpty) ...[
                        const SizedBox(height: Spacing.sm),
                        for (var i = 0; i < _entries.length; i++) ...[
                          if (i > 0) const Divider(),
                          _CartLine(
                            entry: _entries[i],
                            onDecrement: () =>
                                _changed(() => stepEntry(_entries, i, -1)),
                            onIncrement: () =>
                                _changed(() => stepEntry(_entries, i, 1)),
                            onRemove: () =>
                                _changed(() => _entries.removeAt(i)),
                          ),
                        ],
                      ],
                      FieldLabel(
                        l.notesOptional,
                        child: TextField(
                          controller: _note,
                          onChanged: (_) => setState(() {}),
                          textCapitalization: TextCapitalization.sentences,
                        ),
                      ),
                      const SizedBox(height: Spacing.lg),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Spacing.md,
                          vertical: Spacing.xs,
                        ),
                        decoration: BoxDecoration(
                          color: TindifyColors.surfaceAlt,
                          borderRadius: BorderRadius.circular(Radii.input),
                        ),
                        child: Column(
                          children: [
                            _Row(
                              icon: Icons.receipt_outlined,
                              label: l.subtotal,
                              centavos: pricing?.grossCentavos ?? 0,
                            ),
                            _Row(
                              icon: Icons.discount_outlined,
                              label: l.discount,
                              centavos:
                                  (pricing?.lineDiscountCentavos ?? 0) +
                                  (pricing?.orderDiscountCentavos ?? 0),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: Spacing.xs),
                      TotalBar(
                        label: l.totalUtang,
                        centavos: total,
                        tone: StatusTone.info,
                        valueColor: TindifyColors.dangerText,
                        large: true,
                      ),
                      const SizedBox(height: Spacing.xs),
                      Row(
                        children: [
                          if (overLimit)
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: StatusBadge(
                                  label: l.creditLimitConfirm,
                                  tone: StatusTone.warning,
                                ),
                              ),
                            )
                          else
                            const Spacer(),
                          Text(
                            '${l.newBalance}: ${Money(newBalance).format()}',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: TindifyColors.dangerText,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
            bottomNavigationBar: BottomActionBar(
              child: PrimaryButton(
                icon: Icons.shopping_cart_outlined,
                onPressed:
                    _saving ||
                        _entries.isEmpty ||
                        _creditMethod == null ||
                        customer == null
                    ? null
                    : _save,
                label: l.saveCreditPurchase,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ProductPicker extends StatelessWidget {
  const _ProductPicker({
    required this.units,
    required this.query,
    required this.onTap,
    required this.onLongPress,
  });

  final Stream<List<SellableUnitView>> units;
  final String query;
  final ValueChanged<SellableUnitView> onTap;
  final ValueChanged<SellableUnitView> onLongPress;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return StreamBuilder<List<SellableUnitView>>(
      stream: units,
      builder: (context, snap) {
        final q = query.trim().toLowerCase();
        final all = snap.data ?? const <SellableUnitView>[];
        final matches = all
            .where(
              (u) =>
                  q.isEmpty ||
                  u.productName.toLowerCase().contains(q) ||
                  (u.barcode?.contains(q) ?? false),
            )
            .take(q.isEmpty ? 6 : 20)
            .toList();
        if (matches.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(Spacing.sm),
            child: Text(l.noProducts),
          );
        }
        return AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final u in matches)
                ListTile(
                  title: Text('${u.productName} · ${u.unitName}'),
                  subtitle: Text(
                    '${l.onHand}: ${formatQuantity(u.onHandBaseQty, u.factor)}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      MoneyText(u.priceCentavos),
                      const SizedBox(width: Spacing.xs),
                      Icon(Icons.add_circle, color: TindifyColors.tealDark),
                    ],
                  ),
                  onTap: () => onTap(u),
                  onLongPress: () => onLongPress(u),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _CartLine extends StatelessWidget {
  const _CartLine({
    required this.entry,
    required this.onDecrement,
    required this.onIncrement,
    required this.onRemove,
  });

  final CartEntry entry;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.xxs),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: TindifyColors.warningSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.inventory_2_outlined,
              color: TindifyColors.warningText,
              size: 22,
            ),
          ),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.unit.productName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  Money(entry.unit.priceCentavos).format(),
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
          QuantityStepper(
            label: entry.quantityLabel,
            onDecrement: onDecrement,
            onIncrement: onIncrement,
            decrementTooltip: l.decrease,
            incrementTooltip: l.increase,
          ),
          const SizedBox(width: Spacing.xs),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 20),
                tooltip: l.remove,
                color: TindifyColors.dangerText,
                visualDensity: VisualDensity.compact,
                onPressed: onRemove,
              ),
              MoneyText(
                entry.grossCentavos,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.centavos});

  final IconData icon;
  final String label;
  final int centavos;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyLarge
        ?.copyWith(fontWeight: FontWeight.w500);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.xxs),
      child: Row(
        children: [
          Icon(icon, size: 18, color: TindifyColors.navy),
          const SizedBox(width: Spacing.xs),
          Expanded(child: Text(label, style: style)),
          MoneyText(centavos, style: style),
        ],
      ),
    );
  }
}
