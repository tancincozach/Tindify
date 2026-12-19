import 'package:drift/drift.dart' hide Column;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/pin_gate.dart';
import '../../../core/widgets/ui_helpers.dart';

class CustomerDetailScreen extends ConsumerStatefulWidget {
  const CustomerDetailScreen({super.key, required this.customerId});
  final String customerId;

  @override
  ConsumerState<CustomerDetailScreen> createState() =>
      _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends ConsumerState<CustomerDetailScreen> {
  Future<void> _edit(Customer customer) async {
    final l = AppLocalizations.of(context);
    final name = TextEditingController(text: customer.name);
    final contact = TextEditingController(text: customer.contact ?? '');
    final notes = TextEditingController(text: customer.notes ?? '');
    final limit = TextEditingController(
      text: customer.creditLimitCentavos == null
          ? ''
          : Money(customer.creditLimitCentavos!).formatPlain(),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.editCustomer),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                autofocus: true,
                decoration: InputDecoration(labelText: l.customerName),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: contact,
                decoration: InputDecoration(labelText: l.contact),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: notes,
                decoration: InputDecoration(labelText: l.note),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: limit,
                decoration: InputDecoration(
                  labelText: l.creditLimit,
                  prefixText: '₱ ',
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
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
            child: Text(l.save),
          ),
        ],
      ),
    );
    final values = (
      name: name.text,
      contact: contact.text,
      notes: notes.text,
      limit: limit.text,
    );
    disposeControllersLater([name, contact, notes, limit]);
    if (ok != true || !mounted) return;
    try {
      final limitText = values.limit.trim();
      await ref
          .read(customersServiceProvider)
          .updateCustomer(
            customer.id,
            name: values.name,
            contact: values.contact.trim().isEmpty
                ? null
                : values.contact.trim(),
            notes: values.notes.trim().isEmpty ? null : values.notes.trim(),
            creditLimitCentavos: limitText.isEmpty
                ? null
                : parsePeso(limitText).centavos,
          );
    } on AppException catch (e) {
      if (mounted) showErrorSnack(context, e);
    } on FormatException {
      if (mounted) {
        showErrorSnack(context, ValidationException(l.invalidAmount));
      }
    }
  }

  Future<void> _collect(Customer customer) async {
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
    if (methods.isEmpty) return;
    final amount = TextEditingController(
      text: Money(customer.balanceCentavos).formatPlain(),
    );
    final note = TextEditingController();
    String methodId =
        methods.where((m) => m.kind == 'cash').map((m) => m.id).firstOrNull ??
        methods.first.id;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(l.collectPayment),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amount,
                decoration: InputDecoration(
                  labelText: l.amount,
                  prefixText: '₱ ',
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: methodId,
                decoration: InputDecoration(labelText: l.paymentMethod),
                items: [
                  for (final m in methods)
                    DropdownMenuItem(value: m.id, child: Text(m.name)),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => methodId = v);
                },
              ),
              const SizedBox(height: 8),
              TextField(
                controller: note,
                decoration: InputDecoration(labelText: l.note),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l.save),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      try {
        await ref
            .read(customersServiceProvider)
            .collectPayment(
              customerId: customer.id,
              amountCentavos: parsePeso(amount.text).centavos,
              paymentMethodId: methodId,
              note: note.text.trim().isEmpty ? null : note.text.trim(),
            );
      } on AppException catch (e) {
        if (mounted) showErrorSnack(context, e);
      } on FormatException {
        if (mounted) {
          showErrorSnack(context, ValidationException(l.invalidAmount));
        }
      }
    }
    disposeControllersLater([amount, note]);
  }

  Future<void> _adjustment(Customer customer) async {
    final l = AppLocalizations.of(context);
    final amount = TextEditingController();
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.adjustment),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amount,
              autofocus: true,
              decoration: InputDecoration(
                labelText: '${l.amount} (+/-)',
                prefixText: '₱ ',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: note,
              decoration: InputDecoration(labelText: l.reason),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.save),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      try {
        await ref
            .read(customersServiceProvider)
            .adjustBalance(
              customerId: customer.id,
              amountCentavos: parsePeso(amount.text).centavos,
              note: note.text,
            );
      } on AppException catch (e) {
        if (mounted) showErrorSnack(context, e);
      } on FormatException {
        if (mounted) {
          showErrorSnack(context, ValidationException(l.invalidAmount));
        }
      }
    }
    disposeControllersLater([amount, note]);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final db = ref.watch(databaseProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(l.ledger),
        actions: [
          StreamBuilder<Customer?>(
            stream:
                (db.select(db.customers)
                      ..where((t) => t.id.equals(widget.customerId)))
                    .watchSingleOrNull(),
            builder: (context, snap) {
              final c = snap.data;
              if (c == null) return const SizedBox.shrink();
              return IconButton(
                icon: const Icon(Icons.edit_outlined),
                tooltip: l.edit,
                onPressed: () => _edit(c),
              );
            },
          ),
          StreamBuilder<Customer?>(
            stream:
                (db.select(db.customers)
                      ..where((t) => t.id.equals(widget.customerId)))
                    .watchSingleOrNull(),
            builder: (context, snap) {
              final c = snap.data;
              if (c == null) return const SizedBox.shrink();
              return IconButton(
                icon: const Icon(Icons.archive_outlined),
                tooltip: l.archiveCustomer,
                onPressed: () async {
                  final ok = await showConfirmDialog(
                    context,
                    title: l.archiveCustomer,
                    message: c.name,
                  );
                  if (!ok) return;
                  if (!context.mounted) return;
                  if (!await requirePinIfEnabled(context, ref)) return;
                  try {
                    await ref
                        .read(customersServiceProvider)
                        .archiveCustomer(c.id);
                    if (context.mounted) context.pop();
                  } on AppException catch (e) {
                    if (context.mounted) showErrorSnack(context, e);
                  }
                },
              );
            },
          ),
        ],
      ),
      body: StreamBuilder<Customer?>(
        stream: (db.select(
          db.customers,
        )..where((t) => t.id.equals(widget.customerId))).watchSingleOrNull(),
        builder: (context, snap) {
          final customer = snap.data;
          if (customer == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return Column(
            children: [
              Card(
                margin: const EdgeInsets.all(12),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            customer.name,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Text(l.balance),
                        ],
                      ),
                      MoneyText(
                        customer.balanceCentavos,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: customer.balanceCentavos > 0
                            ? () => _collect(customer)
                            : null,
                        child: Text(l.collectPayment),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _adjustment(customer),
                        child: Text(l.adjustment),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: StreamBuilder<List<CustomerLedgerData>>(
                  stream: ref
                      .read(customersServiceProvider)
                      .watchLedger(widget.customerId),
                  builder: (context, ledgerSnap) {
                    final rows = ledgerSnap.data ?? [];
                    if (rows.isEmpty) return Center(child: Text(l.noData));
                    return ListView.builder(
                      itemCount: rows.length,
                      itemBuilder: (context, i) {
                        final r = rows[i];
                        return ListTile(
                          dense: true,
                          title: Text(_typeLabel(l, r.type)),
                          subtitle: Text(r.note ?? r.type),
                          trailing: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              MoneyText(r.amountCentavos),
                              Text(
                                'Bal ${Money(r.balanceAfterCentavos).format()}',
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  String _typeLabel(AppLocalizations l, String type) {
    switch (type) {
      case 'OPENING_BALANCE':
        return l.openingBalanceEntry;
      case 'CHARGE':
        return l.charge;
      case 'PAYMENT':
        return l.ledgerPayment;
      case 'RETURN':
        return l.returnEntry;
      default:
        return l.adjustment;
    }
  }
}
