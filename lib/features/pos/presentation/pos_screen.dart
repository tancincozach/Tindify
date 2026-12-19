import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/money/money.dart';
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
          decoration: InputDecoration(labelText: l.amount, prefixText: '₱ '),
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
    final l = AppLocalizations.of(context);
    final change = result.changeCentavos > 0
        ? ' · ${l.changeDue}: ${Money(result.changeCentavos).format()}'
        : '';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${l.saleComplete(result.receiptNo)}$change'),
        duration: const Duration(seconds: 6),
      ),
    );
    setState(() {
      _cart.clear();
      _orderDiscount.text = '0';
      _customerId = null;
      _pendingSaleId = null;
    });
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
            child: AppSearchField(
              controller: _search,
              hint: l.searchProduct,
              onChanged: (_) => setState(() {}),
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
                  return EmptyState(
                    icon: Icons.inventory_2_outlined,
                    message: l.noProducts,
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
                    onTap: () => _tapUnit(units[i]),
                    onLongPress: () => _promptUnit(units[i]),
                  ),
                );
              },
            ),
          ),
          _OrderPanel(
            children: [
              if (_cart.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: Spacing.sm),
                  child: Row(
                    children: [
                      const Icon(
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
                        header: true,
                        child: Text(
                          '${l.currentOrder} (${_cart.length})',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontFamily: 'Poppins',
                            fontFamilyFallback: const ['Inter'],
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _cart.clear();
                        _pendingSaleId = null;
                      }),
                      style: TextButton.styleFrom(
                        foregroundColor: TindifyColors.dangerText,
                      ),
                      icon: const Icon(Icons.delete_sweep_outlined, size: 20),
                      label: Text(l.clearCart),
                    ),
                  ],
                ),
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
                            prefixText: '₱ ',
                          ),
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) =>
                              setState(() => _pendingSaleId = null),
                        ),
                      ),
                    ],
                  ],
                ),
                if (pricing != null &&
                    pricing.lineDiscountCentavos +
                            pricing.orderDiscountCentavos >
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
                const SizedBox(height: Spacing.sm),
              ],
              Row(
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
            ],
          ),
        ],
      ),
    );
  }
}

/// The order area pinned under the product grid: a raised white sheet with
/// rounded top corners.
class _OrderPanel extends StatelessWidget {
  const _OrderPanel({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: TindifyColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Color(0x1A0F172A),
            blurRadius: 16,
            offset: Offset(0, -4),
          ),
        ],
      ),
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
          children: children,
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
  });

  final SellableUnitView unit;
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
      child: AppCard(
        onTap: onTap,
        onLongPress: onLongPress,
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.xxs),
      child: Row(
        children: [
          const ProductThumb(size: 40),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Column(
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
            ),
          ),
          QuantityStepper(
            label: entry.quantityLabel,
            onDecrement: onDecrement,
            onIncrement: onIncrement,
            decrementTooltip: l.decrease,
            incrementTooltip: l.increase,
          ),
          const SizedBox(width: Spacing.xxs),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 20),
                tooltip: l.remove,
                color: TindifyColors.dangerText,
                visualDensity: VisualDensity.compact,
                onPressed: onRemove,
              ),
              MoneyText(
                entry.grossCentavos - discount,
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

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final hasCash = _rows.any(
      (r) =>
          widget.methods.firstWhere((m) => m.id == r.methodId).kind == 'cash',
    );
    int parsed(String text) {
      try {
        return parsePeso(text).centavos;
      } on FormatException {
        return 0;
      }
    }

    final sum = _rows.fold<int>(0, (a, r) => a + parsed(r.amount.text));
    final cashDue = _rows
        .where(
          (r) =>
              widget.methods.firstWhere((m) => m.id == r.methodId).kind ==
              'cash',
        )
        .fold<int>(0, (a, r) => a + parsed(r.amount.text));
    final tendered = _tendered.text.trim().isEmpty
        ? null
        : parsed(_tendered.text);
    final change = tendered == null ? null : tendered - cashDue;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  l.paymentTitle,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                MoneyText(widget.totalCentavos),
              ],
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < _rows.length; i++) ...[
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<String>(
                      initialValue: _rows[i].methodId,
                      items: [
                        for (final m in widget.methods)
                          DropdownMenuItem(value: m.id, child: Text(m.name)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _rows[i].methodId = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _rows[i].amount,
                      decoration: const InputDecoration(prefixText: '₱ '),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  IconButton(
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
              if (widget.methods
                      .firstWhere((m) => m.id == _rows[i].methodId)
                      .kind !=
                  'cash')
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextField(
                    controller: _rows[i].reference,
                    decoration: InputDecoration(labelText: l.note),
                  ),
                ),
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
              children: [Text(l.paymentTitle), MoneyText(sum)],
            ),
            if (hasCash) ...[
              const SizedBox(height: 8),
              TextField(
                controller: _tendered,
                decoration: InputDecoration(
                  labelText: l.cashTendered,
                  prefixText: '₱ ',
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (change != null) ...[
                const SizedBox(height: Spacing.xs),
                Container(
                  padding: const EdgeInsets.all(Spacing.sm),
                  decoration: BoxDecoration(
                    color: change >= 0
                        ? TindifyColors.successSoft
                        : TindifyColors.dangerSoft,
                    borderRadius: BorderRadius.circular(Radii.input),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        change >= 0 ? Icons.check_circle : Icons.error_outline,
                        color: change >= 0
                            ? TindifyColors.successText
                            : TindifyColors.dangerText,
                      ),
                      const SizedBox(width: Spacing.xs),
                      Expanded(
                        child: Text(
                          change >= 0 ? l.changeDue : l.amountShort,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      MoneyText(
                        change.abs(),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: change >= 0
                              ? TindifyColors.successText
                              : TindifyColors.dangerText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
            const SizedBox(height: 12),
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
