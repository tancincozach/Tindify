import 'package:drift/drift.dart' hide Column;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/money/money.dart';
import '../../../core/time/manila_time.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/ui_helpers.dart';
import '../data/sales_return_service.dart';

class SaleDetailScreen extends ConsumerStatefulWidget {
  const SaleDetailScreen({super.key, required this.saleId});
  final String saleId;

  @override
  ConsumerState<SaleDetailScreen> createState() => _SaleDetailScreenState();
}

class _SaleDetailScreenState extends ConsumerState<SaleDetailScreen> {
  late Future<_SaleDetailData?> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_SaleDetailData?> _load() async {
    final db = ref.read(databaseProvider);
    final sale = await (db.select(
      db.sales,
    )..where((t) => t.id.equals(widget.saleId))).getSingleOrNull();
    if (sale == null) return null;
    final items =
        await (db.select(db.saleItems)
              ..where((t) => t.saleId.equals(widget.saleId))
              ..orderBy([(t) => OrderingTerm.asc(t.lineNo)]))
            .get();
    final payments = await (db.select(
      db.payments,
    )..where((t) => t.saleId.equals(widget.saleId))).get();
    final methods = await (db.select(db.paymentMethods)).get();
    if (!mounted) throw StateError('disposed');
    final l = AppLocalizations.of(context);
    final methodById = {
      for (final m in methods) m.id: paymentMethodLabel(m, l),
    };
    final returnedByItem = <String, int>{};
    for (final item in items) {
      returnedByItem[item.id] = await ref
          .read(salesReturnServiceProvider)
          .returnedQtyForSaleItem(item.id);
    }
    return _SaleDetailData(
      sale: sale,
      items: items,
      payments: payments,
      methodById: methodById,
      returnedByItem: returnedByItem,
    );
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _returnItem(_SaleDetailData data) async {
    final l = AppLocalizations.of(context);
    final db = ref.read(databaseProvider);
    final methods =
        await (db.select(db.paymentMethods)..where(
              (t) =>
                  t.archivedAt.isNull() &
                  t.kind.isNotValue('credit') &
                  t.archivedAt.isNull(),
            ))
            .get();
    if (!mounted) return;
    final returnableItems = data.items
        .where((i) => i.baseQty - (data.returnedByItem[i.id] ?? 0) > 0)
        .toList();
    if (returnableItems.isEmpty) {
      showErrorSnack(context, const ValidationException('All items returned.'));
      return;
    }
    String itemId = returnableItems.first.id;
    String disposition = 'RESTOCK';
    String? refundMethodId =
        methods.where((m) => m.kind == 'cash').map((m) => m.id).firstOrNull ??
        (methods.isEmpty ? null : methods.first.id);
    final qty = TextEditingController();
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final item = data.items.firstWhere((i) => i.id == itemId);
          final remaining = item.baseQty - (data.returnedByItem[item.id] ?? 0);
          return AlertDialog(
            title: Text(l.returnSale),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: itemId,
                    decoration: InputDecoration(labelText: l.items),
                    items: [
                      for (final i in returnableItems)
                        DropdownMenuItem(
                          value: i.id,
                          child: Text('${i.productName} (${i.baseQty})'),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => itemId = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: qty,
                    decoration: InputDecoration(
                      labelText: '${l.quantity} (max $remaining)',
                    ),
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: disposition,
                    decoration: InputDecoration(labelText: l.returnDisposition),
                    items: [
                      DropdownMenuItem(
                        value: 'RESTOCK',
                        child: Text(l.restockLine),
                      ),
                      DropdownMenuItem(
                        value: 'DISCARD',
                        child: Text(l.discardLine),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => disposition = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String?>(
                    initialValue: refundMethodId,
                    decoration: InputDecoration(labelText: l.refundMethod),
                    items: [
                      for (final m in methods)
                        DropdownMenuItem(
                          value: m.id,
                          child: Text(paymentMethodLabel(m, l)),
                        ),
                    ],
                    onChanged: (v) => setState(() => refundMethodId = v),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: reason,
                    decoration: InputDecoration(labelText: l.returnReason),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l.confirmReturn),
              ),
            ],
          );
        },
      ),
    );
    final qtyText = qty.text.trim();
    final reasonText = reason.text;
    disposeControllersLater([qty, reason]);
    if (ok != true || !mounted) return;
    try {
      final n = int.tryParse(qtyText);
      if (n == null || n <= 0) {
        throw const ValidationException('Invalid quantity.');
      }
      await ref
          .read(salesReturnServiceProvider)
          .createReturn(
            returnId: ref.read(idGeneratorProvider).next(),
            saleId: widget.saleId,
            reason: reasonText,
            refundPaymentMethodId: refundMethodId,
            lines: [
              ReturnLineRequest(
                saleItemId: itemId,
                baseQty: n,
                disposition: disposition,
              ),
            ],
          );
      _reload();
    } on AppException catch (e) {
      if (mounted) showErrorSnack(context, e);
    }
  }

  Future<void> _shareReceipt(_SaleDetailData data) async {
    final l = AppLocalizations.of(context);
    final store = await ref.read(databaseProvider).currentStore();
    final sale = data.sale;
    final buffer = StringBuffer()
      ..writeln(store?.name ?? l.appTitle)
      ..writeln('${l.receipt} ${sale.receiptNo}')
      ..writeln(formatManilaDateTime(sale.occurredAt))
      ..writeln()
      ..writeln(l.items);
    for (final item in data.items) {
      buffer.writeln(
        '${item.productName} ${item.unitName} x${item.baseQty}  ${Money(item.netCentavos).format()}',
      );
    }
    buffer
      ..writeln()
      ..writeln('${l.total}: ${Money(sale.totalCentavos).format()}');
    if (sale.cashTenderedCentavos != null) {
      buffer
        ..writeln(
          '${l.cashTendered}: ${Money(sale.cashTenderedCentavos!).format()}',
        )
        ..writeln('${l.change}: ${Money(sale.changeCentavos).format()}');
    }
    buffer.writeln(l.paymentTitle);
    for (final p in data.payments) {
      buffer.writeln(
        '${data.methodById[p.paymentMethodId] ?? ''}  ${Money(p.amountCentavos).format()}',
      );
    }
    await SharePlus.instance.share(
      ShareParams(
        text: buffer.toString(),
        subject: '${l.receipt} ${sale.receiptNo}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: BrandAppBar(title: Text(l.receipt)),
      body: FutureBuilder<_SaleDetailData?>(
        future: _future,
        builder: (context, snapshot) {
          if (!snapshot.hasData &&
              snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snapshot.data;
          if (data == null) return Center(child: Text(l.noData));
          final sale = data.sale;
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sale.receiptNo,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(formatManilaDateTime(sale.occurredAt)),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(l.total),
                          MoneyText(
                            sale.totalCentavos,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ],
                      ),
                      if (sale.cashTenderedCentavos != null) ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(l.cashTendered),
                            MoneyText(sale.cashTenderedCentavos!),
                          ],
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(l.change),
                            MoneyText(sale.changeCentavos),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Text(l.items, style: Theme.of(context).textTheme.titleMedium),
              for (final item in data.items)
                ListTile(
                  title: Text(item.productName),
                  subtitle: Text(
                    '${item.unitName} x${item.baseQty} · ${l.returnedQty}: ${data.returnedByItem[item.id] ?? 0}',
                  ),
                  trailing: MoneyText(item.netCentavos),
                ),
              const SizedBox(height: 8),
              Text(
                l.paymentTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final p in data.payments)
                ListTile(
                  dense: true,
                  title: Text(data.methodById[p.paymentMethodId] ?? ''),
                  trailing: MoneyText(p.amountCentavos),
                ),
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: () => _returnItem(data),
                child: Text(l.returnSale),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => _shareReceipt(data),
                icon: const Icon(Icons.share),
                label: Text(l.shareReceipt),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SaleDetailData {
  _SaleDetailData({
    required this.sale,
    required this.items,
    required this.payments,
    required this.methodById,
    required this.returnedByItem,
  });
  final Sale sale;
  final List<SaleItem> items;
  final List<Payment> payments;
  final Map<String, String> methodById;
  final Map<String, int> returnedByItem;
}
