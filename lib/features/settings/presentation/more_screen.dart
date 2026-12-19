import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final store = ref.watch(storeProvider).value;
    final tiles = [
      (Icons.inventory, l.inventory, '/inventory'),
      (Icons.receipt_long, l.salesHistory, '/sales'),
      (Icons.payments, l.expenses, '/expenses'),
      (Icons.account_balance_wallet, l.cashDrawer, '/cash'),
      (Icons.bar_chart, l.reports, '/reports'),
      (Icons.settings, l.settings, '/settings'),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(store?.name ?? l.more)),
      body: ListView(
        children: [
          if (store != null)
            ListTile(
              leading: const Icon(Icons.store),
              title: Text(store.name),
              subtitle: Text(store.ownerName),
            ),
          const Divider(),
          for (final t in tiles)
            ListTile(
              leading: Icon(t.$1),
              title: Text(t.$2),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(t.$3),
            ),
        ],
      ),
    );
  }
}
