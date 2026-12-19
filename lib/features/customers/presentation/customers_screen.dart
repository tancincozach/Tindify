import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/ui_helpers.dart';

class CustomersScreen extends ConsumerWidget {
  const CustomersScreen({super.key});

  Future<void> _addCustomer(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context);
    final name = TextEditingController();
    final contact = TextEditingController();
    final limit = TextEditingController();
    final opening = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.addCustomer),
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
                controller: limit,
                decoration: InputDecoration(
                  labelText: l.creditLimit,
                  prefixText: '₱ ',
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: opening,
                decoration: InputDecoration(
                  labelText: l.openingBalance,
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
    if (ok != true || !context.mounted) return;
    try {
      int? limitCentavos;
      if (limit.text.trim().isNotEmpty) {
        limitCentavos = parsePeso(limit.text).centavos;
      }
      final openingCentavos = opening.text.trim().isEmpty
          ? 0
          : parsePeso(opening.text).centavos;
      await ref
          .read(customersServiceProvider)
          .createCustomer(
            name: name.text,
            contact: contact.text,
            creditLimitCentavos: limitCentavos,
            openingBalanceCentavos: openingCentavos,
          );
    } on AppException catch (e) {
      if (context.mounted) showErrorSnack(context, e);
    } on FormatException {
      if (context.mounted) {
        showErrorSnack(context, ValidationException(l.invalidAmount));
      }
    } finally {
      disposeControllersLater([name, contact, limit, opening]);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.customers)),
      body: StreamBuilder<List<Customer>>(
        stream: ref.read(customersServiceProvider).watchCustomers(),
        builder: (context, snapshot) {
          final customers = snapshot.data ?? [];
          if (customers.isEmpty) {
            return Center(child: Text(l.noCustomers));
          }
          return ListView.builder(
            itemCount: customers.length,
            itemBuilder: (context, i) {
              final c = customers[i];
              return ListTile(
                title: Text(c.name),
                subtitle: c.contact == null ? null : Text(c.contact!),
                trailing: MoneyText(c.balanceCentavos),
                onTap: () => context.push('/customers/${c.id}'),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'customers-fab',
        onPressed: () => _addCustomer(context, ref),
        icon: const Icon(Icons.person_add),
        label: Text(l.addCustomer),
      ),
    );
  }
}
