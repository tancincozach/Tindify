import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../core/time/manila_time.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/money_text.dart';
import '../data/reports_service.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  int _period = 0;

  (DateTime, DateTime) _bounds() {
    final now = ref.read(clockProvider).now().toUtc();
    switch (_period) {
      case 1:
        return (startOfManilaWeek(now), startOfNextManilaWeek(now));
      case 2:
        return (startOfManilaMonth(now), startOfNextManilaMonth(now));
      default:
        return (startOfManilaDay(now), startOfNextManilaDay(now));
    }
  }

  Future<(ReportSummary, List<BestSeller>)> _load() async {
    final reports = ref.read(reportsServiceProvider);
    final (start, end) = _bounds();
    final summary = await reports.summary(startUtc: start, endUtc: end);
    final best = await reports.bestSellers(startUtc: start, endUtc: end);
    return (summary, best);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: BrandAppBar(title: Text(l.reports)),
      body: FutureBuilder<(ReportSummary, List<BestSeller>)>(
        future: _load(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final s = snapshot.data!.$1;
          final best = snapshot.data!.$2;
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              SegmentedButton<int>(
                segments: [
                  ButtonSegment(value: 0, label: Text(l.day)),
                  ButtonSegment(value: 1, label: Text(l.week)),
                  ButtonSegment(value: 2, label: Text(l.month)),
                ],
                selected: {_period},
                onSelectionChanged: (v) {
                  setState(() => _period = v.first);
                },
              ),
              const SizedBox(height: 8),
              _row(l.grossSales, s.grossSalesCentavos),
              _row(l.discounts, s.discountsCentavos),
              _row(l.returns, s.returnsCentavos),
              _row(l.netSales, s.netSalesCentavos),
              _row(l.cogs, s.cogsCentavos),
              _row(l.grossProfit, s.grossProfitCentavos),
              _row(l.operatingExpenses, s.operatingExpensesCentavos),
              _row(l.inventoryLosses, s.inventoryLossesCentavos),
              _row(l.estimatedNetProfit, s.estimatedNetProfitCentavos),
              _row(l.transactions, null, value: '${s.transactionCount}'),
              _row(l.cashCollected, s.cashCollectedCentavos),
              _row(l.receivables, s.receivablesCentavos),
              _row(l.inventoryValue, s.inventoryValueCentavos),
              const SizedBox(height: 12),
              Text(
                l.bestSellers,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (best.isEmpty) Text(l.noData),
              for (final b in best)
                ListTile(
                  dense: true,
                  title: Text(b.productName),
                  subtitle: Text('${l.quantity}: ${b.netBaseQty}'),
                  trailing: MoneyText(b.netSalesCentavos),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _row(String label, int? centavos, {String? value}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Text(label)),
          if (centavos != null) MoneyText(centavos),
          if (value != null) Text(value),
        ],
      ),
    );
  }
}
