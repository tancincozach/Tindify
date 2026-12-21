import 'package:drift/drift.dart' hide Column;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/money/money.dart';
import '../../../core/time/manila_time.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/pin_gate.dart';
import '../../../core/widgets/app_components.dart';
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
        builder: (ctx, setState) => ControllersGuard(
          controllers: [description, amount, note],
          child: AlertDialog(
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
                      prefixIcon: const PesoPrefix(),
                      prefixIconConstraints: PesoPrefix.constraints,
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
                        DropdownMenuItem(
                          value: m.id,
                          child: Text(paymentMethodLabel(m, l)),
                        ),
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
      appBar: BrandAppBar(
        title: Text(l.expenses),
        actions: [
          IconButton(
            tooltip: l.categories,
            icon: const Icon(Icons.category),
            onPressed: () async {
              await showDialog<void>(
                context: context,
                builder: (ctx) => const _ExpenseCategoriesDialog(),
              );
            },
          ),
        ],
      ),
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
        heroTag: 'expenses-fab',
        onPressed: () => _addExpense(context, ref),
        icon: const Icon(Icons.add),
        label: Text(l.addExpense),
      ),
    );
  }
}

class _ExpenseCategoriesDialog extends ConsumerStatefulWidget {
  const _ExpenseCategoriesDialog();

  @override
  ConsumerState<_ExpenseCategoriesDialog> createState() =>
      _ExpenseCategoriesDialogState();
}

class _ExpenseCategoriesDialogState
    extends ConsumerState<_ExpenseCategoriesDialog> {
  final _name = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (_name.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      await ref.read(expensesServiceProvider).createExpenseCategory(_name.text);
      _name.clear();
    } on AppException catch (e) {
      if (mounted) showErrorSnack(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l.categories),
      content: SizedBox(
        width: 360,
        height: 320,
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _name,
                    decoration: InputDecoration(labelText: l.category),
                    onSubmitted: (_) => _add(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _busy ? null : _add,
                  child: Text(l.add),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: StreamBuilder<List<ExpenseCategory>>(
                stream: ref.read(expensesServiceProvider).watchAllCategories(),
                builder: (context, snapshot) {
                  final categories = snapshot.data ?? [];
                  if (categories.isEmpty) return Center(child: Text(l.noData));
                  return ListView.builder(
                    itemCount: categories.length,
                    itemBuilder: (context, i) {
                      final c = categories[i];
                      final archived = c.archivedAt != null;
                      return ListTile(
                        dense: true,
                        title: Text(
                          c.name,
                          style: archived
                              ? const TextStyle(
                                  decoration: TextDecoration.lineThrough,
                                )
                              : null,
                        ),
                        trailing: archived
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.archive_outlined),
                                onPressed: () async {
                                  if (!await requirePinIfEnabled(
                                    context,
                                    ref,
                                  )) {
                                    return;
                                  }
                                  await ref
                                      .read(expensesServiceProvider)
                                      .archiveExpenseCategory(c.id);
                                },
                              ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.close),
        ),
      ],
    );
  }
}
