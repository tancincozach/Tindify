import 'package:drift/drift.dart' hide Column;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/money/money.dart';
import '../../../core/time/manila_time.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/ui_helpers.dart';

class ExpensesScreen extends ConsumerWidget {
  const ExpensesScreen({super.key});

  Future<void> _addExpense(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context);
    final db = ref.read(databaseProvider);
    final categories = await ref
        .read(expensesServiceProvider)
        .watchCategories()
        .first;
    final methods = await (db.select(
      db.paymentMethods,
    )..where((t) => t.archivedAt.isNull() & t.kind.isNotValue('credit'))).get();
    if (!context.mounted) return;
    if (categories.isEmpty || methods.isEmpty) return;
    final description = TextEditingController();
    final amount = TextEditingController();
    final note = TextEditingController();
    String categoryId = categories.first.id;
    String methodId =
        methods.where((m) => m.kind == 'cash').map((m) => m.id).firstOrNull ??
        methods.first.id;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(l.addExpense),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: description,
                  autofocus: true,
                  decoration: InputDecoration(labelText: l.description),
                ),
                const SizedBox(height: 8),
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
                  initialValue: categoryId,
                  decoration: InputDecoration(labelText: l.category),
                  items: [
                    for (final c in categories)
                      DropdownMenuItem(value: c.id, child: Text(c.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => categoryId = v);
                  },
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
    if (ok == true && context.mounted) {
      try {
        await ref
            .read(expensesServiceProvider)
            .recordExpense(
              expenseCategoryId: categoryId,
              description: description.text,
              amountCentavos: parsePeso(amount.text).centavos,
              paymentMethodId: methodId,
              note: note.text.trim().isEmpty ? null : note.text.trim(),
            );
      } on AppException catch (e) {
        if (context.mounted) showErrorSnack(context, e);
      } on FormatException {
        if (context.mounted) {
          showErrorSnack(context, ValidationException(l.invalidAmount));
        }
      }
    }
    disposeControllersLater([description, amount, note]);
  }

  Future<void> _voidExpense(
    BuildContext context,
    WidgetRef ref,
    Expense expense,
  ) async {
    final l = AppLocalizations.of(context);
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.voidExpense),
        content: TextField(
          controller: reason,
          autofocus: true,
          decoration: InputDecoration(labelText: l.reason),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.voidAction),
          ),
        ],
      ),
    );
    final text = reason.text;
    disposeControllersLater([reason]);
    if (ok == true) {
      try {
        await ref
            .read(expensesServiceProvider)
            .voidExpense(expenseId: expense.id, reason: text);
      } on AppException catch (e) {
        if (context.mounted) showErrorSnack(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.expenses)),
      body: StreamBuilder<List<Expense>>(
        stream: ref.read(expensesServiceProvider).watchExpenses(),
        builder: (context, snapshot) {
          final rows = snapshot.data ?? [];
          if (rows.isEmpty) return Center(child: Text(l.noExpenses));
          return ListView.builder(
            itemCount: rows.length,
            itemBuilder: (context, i) {
              final e = rows[i];
              return ListTile(
                title: Text(e.description),
                subtitle: Text(
                  '${formatManilaDate(e.occurredAt)}${e.voidedAt != null ? ' · ${l.voided}' : ''}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MoneyText(e.amountCentavos),
                    if (e.voidedAt == null)
                      IconButton(
                        icon: const Icon(Icons.cancel_outlined),
                        tooltip: l.voidExpense,
                        onPressed: () => _voidExpense(context, ref, e),
                      ),
                  ],
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addExpense(context, ref),
        icon: const Icon(Icons.add),
        label: Text(l.addExpense),
      ),
    );
  }
}
