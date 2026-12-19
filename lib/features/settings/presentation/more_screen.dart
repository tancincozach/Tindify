import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/widgets/app_components.dart';
import '../../../core/widgets/brand.dart';

/// Everything that is not a bottom-navigation tab.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final store = ref.watch(storeProvider).value;
    final tiles = [
      (Icons.inventory_2_outlined, l.inventory, '/inventory'),
      (Icons.receipt_long_outlined, l.salesHistory, '/sales'),
      (Icons.receipt_outlined, l.expenses, '/expenses'),
      (Icons.account_balance_wallet_outlined, l.cashDrawer, '/cash'),
      (Icons.bar_chart, l.reports, '/reports'),
      (Icons.settings_outlined, l.settings, '/settings'),
    ];
    return Scaffold(
      appBar: BrandAppBar(title: Text(l.more)),
      body: ListView(
        padding: const EdgeInsets.all(Spacing.md),
        children: [
          if (store != null)
            AppCard(
              child: Row(
                children: [
                  const TindifyMark(size: 44),
                  const SizedBox(width: Spacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          store.name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          store.ownerName,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: Spacing.sm),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (i, t) in tiles.indexed) ...[
                  if (i > 0) const Divider(height: 1),
                  ListTile(
                    leading: Icon(t.$1, color: TindifyColors.tealDark),
                    title: Text(t.$2),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => t.$3 == '/reports'
                        ? context.go(t.$3)
                        : context.push(t.$3),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
