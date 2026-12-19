import 'package:drift/drift.dart' show OrderingTerm;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/ui_helpers.dart';
import '../data/pos_queries.dart';
import '../data/sales_service.dart';
import '../domain/cart_math.dart';

class _CartEntry {
  _CartEntry({required this.unit, required this.baseQty});
  final SellableUnitView unit;
  int baseQty;
  int lineDiscountCentavos = 0;
}

class PosScreen extends ConsumerStatefulWidget {
  const PosScreen({super.key});

  @override
  ConsumerState<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends ConsumerState<PosScreen> {
  final _search = TextEditingController();
  final _orderDiscount = TextEditingController(text: '0');
  final List<_CartEntry> _cart = [];
  String? _customerId;
  String? _pendingSaleId;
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

  CartPricing? _pricing() {
    if (_cart.isEmpty) return null;
    try {
      return priceCart(
        lines: [
          for (final e in _cart)
            CartLineInput(
              productUnitId: e.unit.productUnitId,
              unitFactor: e.unit.factor,
              unitPriceCentavos: e.unit.priceCentavos,
              baseQty: e.baseQty,
              lineDiscountCentavos: e.lineDiscountCentavos,
              allowsFraction: e.unit.allowsFraction,
            ),
        ],
        orderDiscountCentavos: _orderDiscountCentavos,
      );
    } on ArgumentError {
      return null;
    }
  }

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
      if (discount < 0 || discount > _lineGross(entry)) {
        showErrorSnack(context, const ValidationException('Invalid discount.'));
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

  Future<void> _addUnit(SellableUnitView unit) async {
    final l = AppLocalizations.of(context);
    final qtyController = TextEditingController(text: '1');
    final input = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${unit.productName} (${unit.unitName})'),
        content: TextField(
          controller: qtyController,
          autofocus: true,
          decoration: InputDecoration(labelText: l.quantity),
          keyboardType: TextInputType.numberWithOptions(
            decimal: unit.allowsFraction,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, qtyController.text),
            child: Text(l.add),
          ),
        ],
      ),
    );
    disposeControllersLater([qtyController]);
    if (input == null) return;
    final baseQty = parseQuantityToBaseQty(
      input,
      unitFactor: unit.factor,
      allowsFraction: unit.allowsFraction,
    );
    if (baseQty == null || baseQty <= 0) {
      if (mounted) {
        showErrorSnack(context, const ValidationException('Invalid quantity.'));
      }
      return;
    }
    setState(() {
      final index = _cart.indexWhere(
        (e) => e.unit.productUnitId == unit.productUnitId,
      );
      if (index >= 0) {
        _cart[index].baseQty += baseQty;
      } else {
        _cart.add(_CartEntry(unit: unit, baseQty: baseQty));
      }
      _pendingSaleId = null;
    });
  }

  Future<void> _openPaymentSheet() async {
    final pricing = _pricing();
    if (pricing == null) return;
    final db = ref.read(databaseProvider);
    final methods =
        await (db.select(db.paymentMethods)
              ..where((t) => t.archivedAt.isNull())
              ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
            .get();
    if (!mounted) return;
    final cashMethod = methods.where((m) => m.kind == 'cash').firstOrNull;
    final result = await showModalBottomSheet<_PaymentInput>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _PaymentSheet(
        totalCentavos: pricing.totalCentavos,
        methods: methods,
        defaultMethodId: cashMethod?.id ?? methods.first.id,
      ),
    );
    if (result == null || !mounted) return;
    await _submitCheckout(
      pricing,
      methods,
      result,
      confirmOversell: false,
      overrideCredit: false,
    );
  }

  Future<void> _submitCheckout(
    CartPricing pricing,
    List<PaymentMethod> methods,
    _PaymentInput input, {
    required bool confirmOversell,
    required bool overrideCredit,
  }) async {
    final l = AppLocalizations.of(context);
    if (_submitting) return;
    setState(() => _submitting = true);
    final saleId = _pendingSaleId ??= ref.read(idGeneratorProvider).next();
    try {
      final result = await ref
          .read(salesServiceProvider)
          .checkout(
            CheckoutRequest(
              saleId: saleId,
              lines: [
                for (final e in _cart)
                  CheckoutLineRequest(
                    productUnitId: e.unit.productUnitId,
                    baseQty: e.baseQty,
                    lineDiscountCentavos: e.lineDiscountCentavos,
                  ),
              ],
              orderDiscountCentavos: _orderDiscountCentavos,
              confirmedTotalCentavos: pricing.totalCentavos,
              payments: [
                for (final p in input.payments)
                  PaymentAllocationRequest(
                    paymentMethodId: p.paymentMethodId,
                    amountCentavos: p.amountCentavos,
                    reference: p.reference,
                  ),
              ],
              cashTenderedCentavos: input.cashTenderedCentavos,
              customerId: _customerId,
              confirmOversell: confirmOversell,
              overrideCreditLimit: overrideCredit,
            ),
          );
      if (!mounted) return;
      final l = AppLocalizations.of(context);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l.saleComplete(result.receiptNo))));
      setState(() {
        _cart.clear();
        _orderDiscount.text = '0';
        _customerId = null;
        _pendingSaleId = null;
      });
    } on ConflictException catch (e) {
      _pendingSaleId = null;
      if (mounted) showErrorSnack(context, e);
    } on BusinessRuleException catch (e) {
      if (!mounted) return;
      if (e.invariant == 'INV-06' &&
          e.message.contains('Confirm overselling')) {
        final ok = await showConfirmDialog(
          context,
          title: l.sellAnyway,
          message: e.message,
        );
        if (ok) {
          setState(() => _submitting = false);
          await _submitCheckout(
            pricing,
            methods,
            input,
            confirmOversell: true,
            overrideCredit: overrideCredit,
          );
          return;
        }
      } else if (e.invariant == 'credit-limit') {
        final ok = await showConfirmDialog(
          context,
          title: l.creditLimit,
          message: l.creditLimitConfirm,
        );
        if (ok) {
          setState(() => _submitting = false);
          await _submitCheckout(
            pricing,
            methods,
            input,
            confirmOversell: confirmOversell,
            overrideCredit: true,
          );
          return;
        }
      } else {
        showErrorSnack(context, e);
      }
    } on AppException catch (e) {
      if (mounted) showErrorSnack(context, e);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final db = ref.watch(databaseProvider);
    final pricing = _pricing();
    return Scaffold(
      appBar: AppBar(title: Text(l.pos)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                labelText: l.search,
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<SellableUnitView>>(
              stream: watchSellableUnits(db),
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
                  return Center(child: Text(l.noProducts));
                }
                return GridView.builder(
                  padding: const EdgeInsets.all(8),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 1.9,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: units.length,
                  itemBuilder: (context, i) {
                    final u = units[i];
                    return Card(
                      child: InkWell(
                        onTap: () => _addUnit(u),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                u.productName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                '${u.unitName} · on hand ${u.onHandBaseQty}',
                              ),
                              MoneyText(u.priceCentavos),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          const Divider(height: 1),
          Container(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_cart.isNotEmpty)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 140),
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (var i = 0; i < _cart.length; i++)
                          ListTile(
                            dense: true,
                            title: Text(
                              '${_cart[i].unit.productName} (${formatQuantity(_cart[i].baseQty, _cart[i].unit.factor)} ${_cart[i].unit.unitName})',
                            ),
                            subtitle: MoneyText(
                              _lineGross(_cart[i]) -
                                  _cart[i].lineDiscountCentavos,
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.remove_circle_outline),
                                  onPressed: () => setState(() {
                                    _cart[i].baseQty -= _cart[i].unit.factor;
                                    if (_cart[i].baseQty <= 0) {
                                      _cart.removeAt(i);
                                    }
                                    _pendingSaleId = null;
                                  }),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.add_circle_outline),
                                  onPressed: () => setState(() {
                                    _cart[i].baseQty += _cart[i].unit.factor;
                                    _pendingSaleId = null;
                                  }),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.percent),
                                  tooltip: l.lineDiscount,
                                  onPressed: () => _editLineDiscount(i),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () => setState(() {
                                    _cart.removeAt(i);
                                    _pendingSaleId = null;
                                  }),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                Row(
                  children: [
                    if (_allowOrderDiscount)
                      Expanded(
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
                      )
                    else
                      const Spacer(),
                    const SizedBox(width: 8),
                    if (_cart.isNotEmpty)
                      TextButton(
                        onPressed: () => setState(() {
                          _cart.clear();
                          _pendingSaleId = null;
                        }),
                        child: Text(l.clearCart),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: StreamBuilder<List<Customer>>(
                        stream: ref
                            .read(customersServiceProvider)
                            .watchCustomers(),
                        builder: (context, snap) {
                          final customers = snap.data ?? [];
                          return DropdownButtonFormField<String?>(
                            initialValue: _customerId,
                            decoration: InputDecoration(labelText: l.customer),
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
                                  ),
                                ),
                            ],
                            onChanged: (v) => setState(() => _customerId = v),
                          );
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      l.total,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    MoneyText(
                      pricing?.totalCentavos ?? 0,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: (_cart.isEmpty || _submitting || pricing == null)
                      ? null
                      : _openPaymentSheet,
                  child: Text(l.checkout),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  int _lineGross(_CartEntry e) =>
      roundHalfAwayFromZero(e.unit.priceCentavos * e.baseQty, e.unit.factor);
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
          throw const ValidationException('Payment amount must be positive.');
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
    final sum = _rows.fold<int>(0, (a, r) {
      try {
        return a + parsePeso(r.amount.text).centavos;
      } on FormatException {
        return a;
      }
    });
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
              ),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: sum == widget.totalCentavos ? _submit : null,
              child: Text(l.completeSale),
            ),
          ],
        ),
      ),
    );
  }
}
