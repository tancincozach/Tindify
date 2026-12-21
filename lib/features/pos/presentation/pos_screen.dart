import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/barcode_scanner.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/app_components.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/ui_helpers.dart';
import '../data/pos_queries.dart';
import '../data/sales_service.dart';
import '../domain/cart_math.dart';
import 'checkout_flow.dart';

class PosScreen extends ConsumerStatefulWidget {
  const PosScreen({super.key});

  @override
  ConsumerState<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends ConsumerState<PosScreen> {
  final _search = TextEditingController();
  final _orderDiscount = TextEditingController(text: '0');
  final List<CartEntry> _cart = [];
  late final Stream<List<SellableUnitView>> _units = watchSellableUnits(
    ref.read(databaseProvider),
  );
  late final Stream<List<Customer>> _customers = ref
      .read(customersServiceProvider)
      .watchCustomers();
  String? _customerId;
  String? _pendingSaleId;

  /// True from opening the payment sheet until checkout finishes, so a double
  /// tap can neither open two sheets nor submit twice.
  bool _submitting = false;
  bool _allowOrderDiscount = true;

  /// Whether the order panel shows its lines; collapsed it is one summary
  /// row so the product grid keeps the screen while the cashier picks items.
  bool _orderOpen = false;

  @override
  void initState() {
    super.initState();
    ref
        .read(databaseProvider)
        .boolSetting('pos.allow_order_discount', defaultValue: true)
        .then((value) {
          if (mounted) setState(() => _allowOrderDiscount = value);
        });
  }

  @override
  void dispose() {
    _search.dispose();
    _orderDiscount.dispose();
    super.dispose();
  }

  int get _orderDiscountCentavos {
    if (!_allowOrderDiscount) return 0;
    final text = _orderDiscount.text.trim();
    if (text.isEmpty) return 0;
    try {
      return parsePeso(text).centavos;
    } on FormatException {
      return 0;
    }
  }

  CartPricing? _pricing() =>
      priceEntries(_cart, orderDiscount: _orderDiscountCentavos);

  Future<void> _editLineDiscount(int index) async {
    final l = AppLocalizations.of(context);
    final entry = _cart[index];
    final controller = TextEditingController(
      text: Money(entry.lineDiscountCentavos).formatPlain(),
    );
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.lineDiscount),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: l.amount,
            prefixIcon: const PesoPrefix(),
            prefixIconConstraints: PesoPrefix.constraints,
          ),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: Text(l.save),
          ),
        ],
      ),
    );
    disposeControllersLater([controller]);
    if (value == null || !mounted) return;
    try {
      final discount = parsePeso(value).centavos;
      if (discount < 0 || discount > entry.grossCentavos) {
        showErrorSnack(context, ValidationException(l.invalidAmount));
        return;
      }
      setState(() {
        _cart[index].lineDiscountCentavos = discount;
        _pendingSaleId = null;
      });
    } on FormatException {
      showErrorSnack(context, ValidationException(l.invalidAmount));
    }
  }

  /// Tap adds one sale unit; weighed or measured units ask for a quantity.
  void _tapUnit(SellableUnitView unit) {
    if (unit.allowsFraction) {
      _promptUnit(unit);
      return;
    }
    setState(() {
      addOneUnit(_cart, unit);
      _pendingSaleId = null;
    });
  }

  /// A scanned code adds its product, like a tap on its tile.
  Future<void> _onScanned(String code) async {
    final unit = await findUnitByBarcode(ref.read(databaseProvider), code);
    if (!mounted) return;
    if (unit == null) {
      final l = AppLocalizations.of(context);
      showErrorSnack(context, ValidationException(l.noProductForBarcode(code)));
      return;
    }
    _tapUnit(unit);
  }

  Future<void> _promptUnit(SellableUnitView unit) async {
    final baseQty = await promptQuantity(context, unit);
    if (baseQty == null || !mounted) return;
    setState(() {
      addBaseQty(_cart, unit, baseQty);
      _pendingSaleId = null;
    });
  }

  void _step(int index, int direction) => setState(() {
    stepEntry(_cart, index, direction);
    _pendingSaleId = null;
  });

  /// Empties the order but keeps a snapshot for the snackbar's Undo, so a
  /// mis-tap next to the order lines never costs the cashier the order.
  /// Pieces in the order, as the cashier counts them: whole units add their
  /// quantity, a weighed or measured line counts once.
  int get _itemCount => _cart.fold(
    0,
    (n, e) =>
        n +
        (e.unit.allowsFraction
            ? 1
            : (e.baseQty ~/ e.unit.factor).clamp(1, 1 << 30)),
  );

  void _clearCartWithUndo() {
    final l = AppLocalizations.of(context);
    final saved = List<CartEntry>.of(_cart);
    final discount = _orderDiscount.text;
    final customer = _customerId;
    setState(() {
      _cart.clear();
      _orderOpen = false;
      _pendingSaleId = null;
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l.cartCleared),
          action: SnackBarAction(
            label: l.undo,
            textColor: TindifyColors.tealAccent,
            onPressed: () {
              if (!mounted) return;
              setState(() {
                _cart
                  ..clear()
                  ..addAll(saved);
                _orderDiscount.text = discount;
                _customerId = customer;
                _pendingSaleId = null;
              });
            },
          ),
        ),
      );
  }

  Future<void> _openPaymentSheet() async {
    final pricing = _pricing();
    if (pricing == null || _submitting) return;
    setState(() => _submitting = true);
    try {
      final methods = await ref.read(customersServiceProvider).paymentMethods();
      if (!mounted || methods.isEmpty) return;
      final cashMethod = methods.where((m) => m.kind == 'cash').firstOrNull;
      final input = await showModalBottomSheet<_PaymentInput>(
        context: context,
        isScrollControlled: true,
        useRootNavigator: true,
        builder: (ctx) => _PaymentSheet(
          totalCentavos: pricing.totalCentavos,
          methods: methods,
          defaultMethodId: cashMethod?.id ?? methods.first.id,
        ),
      );
      if (input == null || !mounted) return;
      await _submitCheckout(pricing, input);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _submitCheckout(CartPricing pricing, _PaymentInput input) async {
    final saleId = _pendingSaleId ??= ref.read(idGeneratorProvider).next();
    final result = await runCheckout(
      context: context,
      service: ref.read(salesServiceProvider),
      onConflict: () => _pendingSaleId = null,
      buildRequest:
          ({required confirmOversell, required overrideCreditLimit}) =>
              CheckoutRequest(
                saleId: saleId,
                lines: [for (final e in _cart) e.toCheckoutLine()],
                orderDiscountCentavos: _orderDiscountCentavos,
                confirmedTotalCentavos: pricing.totalCentavos,
                payments: input.payments,
                cashTenderedCentavos: input.cashTenderedCentavos,
                customerId: _customerId,
                confirmOversell: confirmOversell,
                overrideCreditLimit: overrideCreditLimit,
              ),
    );
    if (result == null || !mounted) return;
    // Clear first, so the order behind the card is already the next one.
    setState(() {
      _cart.clear();
      _orderOpen = false;
      _orderDiscount.text = '0';
      _customerId = null;
      _pendingSaleId = null;
    });
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (ctx) => _SaleCompleteSheet(result: result),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final pricing = _pricing();
    return Scaffold(
      appBar: BrandAppBar(title: Text(l.pos)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Spacing.md, 0, Spacing.md, 0),
            child: Row(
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
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.md,
              Spacing.xs,
              Spacing.md,
              0,
            ),
            child: Text(
              l.tapToAddHint,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ),
          Expanded(
            child: StreamBuilder<List<SellableUnitView>>(
              stream: _units,
              builder: (context, snapshot) {
                final query = _search.text.trim().toLowerCase();
                final units = (snapshot.data ?? [])
                    .where(
                      (u) =>
                          query.isEmpty ||
                          u.productName.toLowerCase().contains(query) ||
                          (u.barcode?.toLowerCase().contains(query) ?? false),
                    )
                    .toList();
                if (units.isEmpty) {
                  // No products at all is a first-run dead end; offer the way
                  // out. A search with no match just says so.
                  final noCatalog = (snapshot.data ?? []).isEmpty;
                  return EmptyState(
                    icon: Icons.inventory_2_outlined,
                    message: noCatalog ? l.noProductsToSell : l.noProductsMatch,
                    action: noCatalog && snapshot.hasData
                        ? FilledButton.icon(
                            onPressed: () => context.go('/products'),
                            icon: const Icon(Icons.add_rounded),
                            label: Text(l.addProduct),
                          )
                        : null,
                  );
                }
                return GridView.builder(
                  padding: const EdgeInsets.fromLTRB(
                    Spacing.md,
                    Spacing.sm,
                    Spacing.md,
                    Spacing.md,
                  ),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 240,
                    mainAxisExtent: 132,
                    crossAxisSpacing: Spacing.sm,
                    mainAxisSpacing: Spacing.sm,
                  ),
                  itemCount: units.length,
                  itemBuilder: (context, i) => _ProductTile(
                    unit: units[i],
                    inCart: _cart
                        .where(
                          (e) => e.unit.productUnitId == units[i].productUnitId,
                        )
                        .firstOrNull
                        ?.quantityLabel,
                    onTap: () => _tapUnit(units[i]),
                    onLongPress: () => _promptUnit(units[i]),
                  ),
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: _OrderPanel(
        lines: [
          if (_cart.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: Spacing.sm),
              child: Row(
                children: [
                  Icon(
                    Icons.shopping_cart_outlined,
                    color: TindifyColors.textSecondary,
                  ),
                  const SizedBox(width: Spacing.xs),
                  Expanded(
                    child: Text(
                      l.orderEmpty,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: TindifyColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    button: true,
                    expanded: _orderOpen,
                    label: _orderOpen ? l.hideOrder : l.showOrder,
                    excludeSemantics: false,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(Radii.input),
                      onTap: () => setState(() => _orderOpen = !_orderOpen),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                '${l.currentOrder} · ${l.itemCount(_itemCount)}',
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontFamily: 'Poppins',
                                  fontFamilyFallback: const ['Inter'],
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: Spacing.xxs),
                            AnimatedRotation(
                              turns: _orderOpen ? 0.5 : 0,
                              duration: const Duration(milliseconds: 200),
                              child: Icon(
                                Icons.keyboard_arrow_up_rounded,
                                color: TindifyColors.tealDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (_orderOpen)
                  TextButton.icon(
                    onPressed: _clearCartWithUndo,
                    style: TextButton.styleFrom(
                      foregroundColor: TindifyColors.dangerText,
                    ),
                    icon: const Icon(Icons.delete_sweep_outlined, size: 20),
                    label: Text(l.clearCart),
                  ),
              ],
            ),
            if (!_orderOpen)
              Padding(
                padding: const EdgeInsets.only(bottom: Spacing.xs),
                child: Text(
                  [
                    for (final e in _cart)
                      '${e.unit.productName} ×${e.quantityLabel}',
                  ].join(', '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            if (_orderOpen) ...[
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 168),
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  itemCount: _cart.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) => _CartLineTile(
                    entry: _cart[i],
                    onDecrement: () => _step(i, -1),
                    onIncrement: () => _step(i, 1),
                    onDiscount: () => _editLineDiscount(i),
                    onRemove: () => setState(() {
                      _cart.removeAt(i);
                      _pendingSaleId = null;
                    }),
                  ),
                ),
              ),
              const Divider(height: Spacing.md),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: StreamBuilder<List<Customer>>(
                      stream: _customers,
                      builder: (context, snap) {
                        final customers = snap.data ?? [];
                        return DropdownButtonFormField<String?>(
                          initialValue: _customerId,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: l.customer,
                            prefixIcon: const Icon(
                              Icons.person_outline_rounded,
                            ),
                          ),
                          items: [
                            DropdownMenuItem(
                              value: null,
                              child: Text(l.walkIn),
                            ),
                            for (final c in customers)
                              DropdownMenuItem(
                                value: c.id,
                                child: Text(
                                  '${c.name} (${Money(c.balanceCentavos).format()})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) => setState(() => _customerId = v),
                        );
                      },
                    ),
                  ),
                  if (_allowOrderDiscount) ...[
                    const SizedBox(width: Spacing.xs),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _orderDiscount,
                        decoration: InputDecoration(
                          labelText: l.orderDiscount,
                          prefixIcon: const PesoPrefix(),
                          prefixIconConstraints: PesoPrefix.constraints,
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) => setState(() => _pendingSaleId = null),
                      ),
                    ),
                  ],
                ],
              ),
              if (pricing != null &&
                  pricing.lineDiscountCentavos + pricing.orderDiscountCentavos >
                      0) ...[
                const SizedBox(height: Spacing.xs),
                _SummaryLine(
                  icon: Icons.receipt_long_outlined,
                  label: l.subtotal,
                  centavos: pricing.grossCentavos,
                ),
                _SummaryLine(
                  icon: Icons.sell_outlined,
                  label: l.discount,
                  centavos:
                      -(pricing.lineDiscountCentavos +
                          pricing.orderDiscountCentavos),
                ),
              ],
            ],
            const SizedBox(height: Spacing.sm),
          ],
        ],
        footer: Row(
          children: [
            Expanded(
              child: Semantics(
                container: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(l.total, style: theme.textTheme.labelLarge),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: MoneyText(
                        pricing?.totalCentavos ?? 0,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontFamily: 'Poppins',
                          fontFamilyFallback: const ['Inter'],
                          fontWeight: FontWeight.w700,
                          color: TindifyColors.tealDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: Spacing.sm),
            PrimaryButton(
              expand: false,
              icon: Icons.shopping_cart_checkout_rounded,
              onPressed: (_cart.isEmpty || _submitting || pricing == null)
                  ? null
                  : _openPaymentSheet,
              label: l.checkout,
            ),
          ],
        ),
      ),
    );
  }
}

/// The order area pinned under the product grid: a raised white sheet with
/// rounded top corners.
class _OrderPanel extends StatelessWidget {
  const _OrderPanel({required this.lines, required this.footer});

  /// Order lines and options; scroll inside the panel when tall.
  final List<Widget> lines;

  /// Total and Checkout, always visible.
  final Widget footer;

  @override
  Widget build(BuildContext context) {
    // At most about half the screen, so the product grid stays usable on
    // small phones and with large text.
    final maxHeight = MediaQuery.sizeOf(context).height * 0.5;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: TindifyColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: TindifyColors.shadow,
            blurRadius: 16,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.md,
            Spacing.sm,
            Spacing.md,
            Spacing.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: lines,
                  ),
                ),
              ),
              footer,
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({
    required this.icon,
    required this.label,
    required this.centavos,
  });

  final IconData icon;
  final String label;
  final int centavos;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(fontWeight: FontWeight.w500);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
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

class _ProductTile extends StatelessWidget {
  const _ProductTile({
    required this.unit,
    required this.onTap,
    required this.onLongPress,
    this.inCart,
  });

  final SellableUnitView unit;

  /// Quantity of this unit already in the order, shown on the tile so the
  /// cashier sees each tap land.
  final String? inCart;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final u = unit;
    final out = u.onHandBaseQty <= 0;
    return Semantics(
      button: true,
      hint: l.tapToAddHint,
      value: inCart == null ? null : '× $inCart',
      child: AppCard(
        onTap: onTap,
        onLongPress: onLongPress,
        borderColor: inCart == null ? null : TindifyColors.tealDark,
        color: inCart == null ? null : TindifyColors.tealSoft,
        padding: const EdgeInsets.all(Spacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ProductThumb(size: 36),
                const SizedBox(width: Spacing.xs),
                Expanded(
                  child: Text(
                    u.productName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                ),
              ],
            ),
            const Spacer(),
            Text(
              out
                  ? '${u.unitName} · ${l.outOfStock}'
                  : '${u.unitName} · ${l.onHand} ${formatQuantity(u.onHandBaseQty, u.factor)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: out ? TindifyColors.dangerText : null,
                fontWeight: out ? FontWeight.w600 : null,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Expanded(
                  child: MoneyText(
                    u.priceCentavos,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontFamily: 'Poppins',
                      fontFamilyFallback: const ['Inter'],
                      fontWeight: FontWeight.w700,
                      color: TindifyColors.tealDark,
                    ),
                  ),
                ),
                if (inCart != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.xs,
                      vertical: 2,
                    ),
                    margin: const EdgeInsets.only(right: Spacing.xxs),
                    decoration: BoxDecoration(
                      color: TindifyColors.tealFill,
                      borderRadius: BorderRadius.circular(Radii.pill),
                    ),
                    child: Text(
                      '× $inCart',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                Icon(
                  // Out-of-stock items can still be sold (oversell is
                  // confirmed at checkout), so the add icon stays, muted.
                  Icons.add_circle,
                  size: 28,
                  color: out
                      ? TindifyColors.textSecondary
                      : TindifyColors.tealDark,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CartLineTile extends StatelessWidget {
  const _CartLineTile({
    required this.entry,
    required this.onDecrement,
    required this.onIncrement,
    required this.onDiscount,
    required this.onRemove,
  });

  final CartEntry entry;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;
  final VoidCallback onDiscount;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final discount = entry.lineDiscountCentavos;
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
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
          '${Money(entry.unit.priceCentavos).format()} · ${entry.unit.unitName}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall,
        ),
        TextButton(
          onPressed: onDiscount,
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: const Size(0, 28),
            tapTargetSize: MaterialTapTargetSize.padded,
            visualDensity: VisualDensity.compact,
            alignment: Alignment.centerLeft,
            textStyle: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          child: Text(
            discount > 0
                ? l.discountAmount('-${Money(discount).format()}')
                : l.addDiscount,
          ),
        ),
      ],
    );
    final stepper = QuantityStepper(
      label: entry.quantityLabel,
      onDecrement: onDecrement,
      onIncrement: onIncrement,
      decrementTooltip: l.decrease,
      incrementTooltip: l.increase,
    );
    final remove = IconButton(
      icon: const Icon(Icons.delete_outline, size: 20),
      tooltip: l.remove,
      color: TindifyColors.dangerText,
      visualDensity: VisualDensity.compact,
      onPressed: onRemove,
    );
    final lineTotal = MoneyText(
      entry.grossCentavos - discount,
      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.xxs),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // One row as on the brand board when there is room; on a small
          // phone or with large text the controls move to a second row.
          final textScale = MediaQuery.textScalerOf(context).scale(1);
          if (constraints.maxWidth >= 340 * textScale) {
            return Row(
              children: [
                const ProductThumb(size: 40),
                const SizedBox(width: Spacing.sm),
                Expanded(child: info),
                stepper,
                const SizedBox(width: Spacing.xxs),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [remove, lineTotal],
                ),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ProductThumb(size: 40),
                  const SizedBox(width: Spacing.sm),
                  Expanded(child: info),
                  remove,
                ],
              ),
              Row(children: [stepper, const Spacer(), lineTotal]),
            ],
          );
        },
      ),
    );
  }
}

class _PaymentRow {
  _PaymentRow({
    required this.methodId,
    required this.amount,
    String reference = '',
  }) : reference = TextEditingController(text: reference);
  String methodId;
  final TextEditingController amount;
  final TextEditingController reference;
}

class _PaymentInput {
  _PaymentInput({required this.payments, this.cashTenderedCentavos});
  final List<PaymentAllocationRequest> payments;
  final int? cashTenderedCentavos;
}

class _PaymentSheet extends StatefulWidget {
  const _PaymentSheet({
    required this.totalCentavos,
    required this.methods,
    required this.defaultMethodId,
  });
  final int totalCentavos;
  final List<PaymentMethod> methods;
  final String defaultMethodId;

  @override
  State<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<_PaymentSheet> {
  late final List<_PaymentRow> _rows;
  final _tendered = TextEditingController();

  @override
  void initState() {
    super.initState();
    _rows = [
      _PaymentRow(
        methodId: widget.defaultMethodId,
        amount: TextEditingController(
          text: Money(widget.totalCentavos).formatPlain(),
        ),
      ),
    ];
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.amount.dispose();
      r.reference.dispose();
    }
    _tendered.dispose();
    super.dispose();
  }

  void _submit() {
    final l = AppLocalizations.of(context);
    try {
      final payments = <PaymentAllocationRequest>[];
      for (final r in _rows) {
        final amount = parsePeso(r.amount.text);
        if (amount.centavos <= 0) {
          throw ValidationException(l.amountMustBePositive);
        }
        payments.add(
          PaymentAllocationRequest(
            paymentMethodId: r.methodId,
            amountCentavos: amount.centavos,
            reference: r.reference.text.trim().isEmpty
                ? null
                : r.reference.text.trim(),
          ),
        );
      }
      int? tendered;
      final cashRows = _rows.where(
        (r) =>
            widget.methods.firstWhere((m) => m.id == r.methodId).kind == 'cash',
      );
      if (cashRows.isNotEmpty && _tendered.text.trim().isNotEmpty) {
        tendered = parsePeso(_tendered.text).centavos;
      }
      Navigator.pop(
        context,
        _PaymentInput(payments: payments, cashTenderedCentavos: tendered),
      );
    } on FormatException {
      showErrorSnack(context, ValidationException(l.invalidAmount));
    } on AppException catch (e) {
      showErrorSnack(context, e);
    }
  }

  bool _split = false;

  void _toggleSplit() => setState(() {
    if (_split) {
      while (_rows.length > 1) {
        final r = _rows.removeLast();
        disposeControllersLater([r.amount, r.reference]);
      }
      _rows.first.amount.text = Money(widget.totalCentavos).formatPlain();
    }
    _split = !_split;
  });

  /// Exact amount plus the usual bills a customer hands over.
  static List<int> _quickCash(int due) {
    int up(int step) => ((due + step - 1) ~/ step) * step;
    final values = <int>{
      due,
      up(10000),
      up(50000),
      up(100000),
      for (final bill in const [5000, 10000, 20000, 50000, 100000])
        if (bill >= due) bill,
    }.toList()..sort();
    return values.take(4).toList();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    PaymentMethod methodOf(_PaymentRow r) =>
        widget.methods.firstWhere((m) => m.id == r.methodId);
    final hasCash = _rows.any((r) => methodOf(r).kind == 'cash');
    int parsed(String text) {
      try {
        return parsePeso(text).centavos;
      } on FormatException {
        return 0;
      }
    }

    final sum = _rows.fold<int>(0, (a, r) => a + parsed(r.amount.text));
    final cashDue = _rows
        .where((r) => methodOf(r).kind == 'cash')
        .fold<int>(0, (a, r) => a + parsed(r.amount.text));
    final tendered = _tendered.text.trim().isEmpty
        ? null
        : parsed(_tendered.text);
    final change = tendered == null ? null : tendered - cashDue;
    final single = _rows.first;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        Spacing.md,
        Spacing.xs,
        Spacing.md,
        MediaQuery.of(context).viewInsets.bottom + Spacing.md,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      l.paymentTitle,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                MoneyText(
                  widget.totalCentavos,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontFamily: 'Poppins',
                    fontFamilyFallback: const ['Inter'],
                    fontWeight: FontWeight.w700,
                    color: TindifyColors.tealDark,
                  ),
                ),
              ],
            ),
            if (!_split) ...[
              FieldLabel(
                l.paymentMethod,
                child: Row(
                  children: [
                    for (final (i, m) in widget.methods.indexed) ...[
                      if (i > 0) const SizedBox(width: Spacing.xs),
                      Expanded(
                        child: ChoiceTile(
                          icon: paymentMethodIcon(m.kind),
                          iconColor: paymentMethodColor(m.kind),
                          label: paymentMethodLabel(m, l),
                          selected: single.methodId == m.id,
                          onTap: () => setState(() => single.methodId = m.id),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (methodOf(single).kind != 'cash')
                FieldLabel(
                  l.note,
                  child: TextField(controller: single.reference),
                ),
            ] else ...[
              const SizedBox(height: Spacing.sm),
              for (var i = 0; i < _rows.length; i++) ...[
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: DropdownButtonFormField<String>(
                        initialValue: _rows[i].methodId,
                        isExpanded: true,
                        items: [
                          for (final m in widget.methods)
                            DropdownMenuItem(
                              value: m.id,
                              child: Text(paymentMethodLabel(m, l)),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _rows[i].methodId = v);
                        },
                      ),
                    ),
                    const SizedBox(width: Spacing.xs),
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _rows[i].amount,
                        decoration: const InputDecoration(
                          prefixIcon: PesoPrefix(),
                          prefixIconConstraints: PesoPrefix.constraints,
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    IconButton(
                      tooltip: l.remove,
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: _rows.length == 1
                          ? null
                          : () => setState(() {
                              final r = _rows.removeAt(i);
                              disposeControllersLater([r.amount, r.reference]);
                            }),
                    ),
                  ],
                ),
                if (methodOf(_rows[i]).kind != 'cash')
                  Padding(
                    padding: const EdgeInsets.only(top: Spacing.xs),
                    child: TextField(
                      controller: _rows[i].reference,
                      decoration: InputDecoration(labelText: l.note),
                    ),
                  ),
                const SizedBox(height: Spacing.xs),
              ],
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() {
                    _rows.add(
                      _PaymentRow(
                        methodId: widget.methods.first.id,
                        amount: TextEditingController(),
                      ),
                    );
                  }),
                  icon: const Icon(Icons.add),
                  label: Text(l.addPayment),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(l.paymentTitle, style: theme.textTheme.titleSmall),
                  MoneyText(
                    sum,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: sum == widget.totalCentavos
                          ? TindifyColors.successText
                          : TindifyColors.dangerText,
                    ),
                  ),
                ],
              ),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _toggleSplit,
                icon: Icon(
                  _split ? Icons.looks_one_outlined : Icons.call_split_rounded,
                  size: 20,
                ),
                label: Text(_split ? l.singlePayment : l.splitPayment),
              ),
            ),
            if (hasCash) ...[
              FieldLabel(
                l.cashTendered,
                child: TextField(
                  controller: _tendered,
                  decoration: const InputDecoration(
                    prefixIcon: PesoPrefix(),
                    prefixIconConstraints: PesoPrefix.constraints,
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              if (cashDue > 0) ...[
                const SizedBox(height: Spacing.xs),
                Semantics(
                  container: true,
                  label: l.quickCash,
                  child: Wrap(
                    spacing: Spacing.xs,
                    runSpacing: Spacing.xs,
                    children: [
                      for (final v in _quickCash(cashDue))
                        ActionChip(
                          label: Text(Money(v).format()),
                          onPressed: () => setState(
                            () => _tendered.text = Money(v).formatPlain(),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              if (change != null) ...[
                const SizedBox(height: Spacing.sm),
                TotalBar(
                  label: change >= 0 ? l.changeDue : l.amountShort,
                  centavos: change.abs(),
                  icon: change >= 0
                      ? Icons.check_circle_outline
                      : Icons.error_outline,
                  tone: change >= 0 ? StatusTone.success : StatusTone.danger,
                ),
              ],
            ],
            const SizedBox(height: Spacing.md),
            PrimaryButton(
              icon: Icons.check_rounded,
              onPressed:
                  sum == widget.totalCentavos && (change == null || change >= 0)
                  ? _submit
                  : null,
              label: l.completeSale,
            ),
          ],
        ),
      ),
    );
  }
}

/// The moment a sale lands: the change to hand over is the biggest thing on
/// screen and stays there until the cashier is done counting, instead of a
/// snackbar that times out mid-count.
class _SaleCompleteSheet extends StatelessWidget {
  const _SaleCompleteSheet({required this.result});

  final CheckoutResult result;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final hasChange = result.changeCentavos > 0;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Spacing.lg,
          0,
          Spacing.lg,
          Spacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.6, end: 1),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 420),
              curve: Curves.easeOutBack,
              builder: (context, t, child) =>
                  Transform.scale(scale: t, child: child),
              child: Center(
                child: CircleAvatar(
                  radius: 32,
                  backgroundColor: TindifyColors.successSoft,
                  child: Icon(
                    Icons.check_rounded,
                    size: 40,
                    color: TindifyColors.successText,
                  ),
                ),
              ),
            ),
            const SizedBox(height: Spacing.sm),
            Semantics(
              liveRegion: true,
              child: Text(
                l.saleSavedTitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
            ),
            Text(
              '${l.receiptNumber(result.receiptNo)} · '
              '${l.total} ${Money(result.totalCentavos).format()}',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: TindifyColors.textSecondary,
              ),
            ),
            const SizedBox(height: Spacing.lg),
            Container(
              padding: const EdgeInsets.all(Spacing.md),
              decoration: BoxDecoration(
                color: hasChange
                    ? TindifyColors.successSoft
                    : TindifyColors.surfaceAlt,
                borderRadius: BorderRadius.circular(Radii.card),
              ),
              child: hasChange
                  ? Column(
                      children: [
                        Text(l.giveChange, style: theme.textTheme.titleSmall),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: MoneyText(
                            result.changeCentavos,
                            style: theme.textTheme.displaySmall?.copyWith(
                              fontSize: 44,
                              color: TindifyColors.successText,
                            ),
                          ),
                        ),
                      ],
                    )
                  : Text(
                      l.noChangeDue,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleSmall,
                    ),
            ),
            const SizedBox(height: Spacing.lg),
            PrimaryButton(
              icon: Icons.add_shopping_cart_rounded,
              label: l.newSale,
              onPressed: () => Navigator.pop(context),
            ),
            const SizedBox(height: Spacing.xs),
            TextButton.icon(
              onPressed: () {
                final router = GoRouter.of(context);
                Navigator.pop(context);
                router.push('/sales/${result.saleId}');
              },
              icon: const Icon(Icons.receipt_long_outlined),
              label: Text(l.viewReceipt),
            ),
          ],
        ),
      ),
    );
  }
}
