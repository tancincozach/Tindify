import 'package:drift/drift.dart' show OrderingTerm;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../core/database/app_database.dart';
import '../../../core/time/manila_time.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/money_text.dart';

class SalesScreen extends ConsumerWidget {
  const SalesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final db = ref.watch(databaseProvider);
    return Scaffold(
      appBar: BrandAppBar(title: Text(l.salesHistory)),
      body: StreamBuilder<List<Sale>>(
        stream:
            (db.select(db.sales)
                  ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)])
                  ..limit(200))
                .watch(),
        builder: (context, snapshot) {
          final sales = snapshot.data ?? [];
          if (sales.isEmpty) return Center(child: Text(l.noData));
          return ListView.builder(
            itemCount: sales.length,
            itemBuilder: (context, i) {
              final s = sales[i];
              return ListTile(
                title: Text(s.receiptNo),
                subtitle: Text(formatManilaDateTime(s.occurredAt)),
                trailing: MoneyText(s.totalCentavos),
                onTap: () => context.push('/sales/${s.id}'),
              );
            },
          );
        },
      ),
    );
  }
}
