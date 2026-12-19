import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../core/database/app_database.dart';
import '../../../core/time/manila_time.dart';
import '../../../core/widgets/money_text.dart';
import '../../reports/data/reports_service.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  int _period = 0;
  late Future<_DashboardData> _future;
  StreamSubscription<void>? _changes;

  @override
  void initState() {
    super.initState();
    _future = _load();
    final db = ref.read(databaseProvider);
    _changes = db
        .customSelect(
          'SELECT 1',
          readsFrom: {
            db.sales,
            db.saleItems,
            db.saleReturns,
            db.saleReturnItems,
            db.expenses,
            db.products,
            db.customers,
            db.cashMovements,
            db.inventoryMovements,
          },
        )
        .watch()
        .listen((_) {
          if (!mounted) return;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              setState(() {
                _future = _load();
              });
            }
          });
        });
  }

  @override
  void dispose() {
    _changes?.cancel();
    super.dispose();
  }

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

  Future<_DashboardData> _load() async {
    final reports = ref.read(reportsServiceProvider);
    final (start, end) = _bounds();
    final summary = await reports.summary(startUtc: start, endUtc: end);
    final best = await reports.bestSellers(startUtc: start, endUtc: end);
    final low = await reports.lowStockProducts();
    final out = await reports.outOfStockProducts();
    return _DashboardData(summary, best, low, out);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l.dashboard),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() {
              _future = _load();
            }),
          ),
        ],
      ),
      body: FutureBuilder<_DashboardData>(
        future: _future,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snapshot.data!;
          final s = data.summary;
          return RefreshIndicator(
            onRefresh: () async {
              setState(() {
                _future = _load();
              });
            },
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                SegmentedButton<int>(
                  segments: [
                    ButtonSegment(value: 0, label: Text(l.day)),
                    ButtonSegment(value: 1, label: Text(l.week)),
                    ButtonSegment(value: 2, label: Text(l.month)),
                  ],
                  selected: {_period},
                  onSelectionChanged: (v) => setState(() {
                    _period = v.first;
                    _future = _load();
                  }),
                ),
                const SizedBox(height: 12),
                _MetricCard(
                  label: l.netSales,
                  centavos: s.netSalesCentavos,
                  emphasized: true,
                ),
                _MetricCard(
                  label: l.transactions,
                  value: '${s.transactionCount}',
                ),
                _MetricCard(
                  label: l.grossProfit,
                  centavos: s.grossProfitCentavos,
                ),
                _MetricCard(
                  label: l.operatingExpenses,
                  centavos: s.operatingExpensesCentavos,
                ),
                _MetricCard(
                  label: l.estimatedNetProfit,
                  centavos: s.estimatedNetProfitCentavos,
                  emphasized: true,
                ),
                _MetricCard(
                  label: l.cashCollected,
                  centavos: s.cashCollectedCentavos,
                ),
                _MetricCard(
                  label: l.receivables,
                  centavos: s.receivablesCentavos,
                ),
                _MetricCard(
                  label: l.inventoryValue,
                  centavos: s.inventoryValueCentavos,
                ),
                const SizedBox(height: 12),
                Text(
                  l.bestSellers,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (data.bestSellers.isEmpty) Text(l.noData),
                if (data.bestSellers.isNotEmpty)
                  SizedBox(
                    height: 150,
                    child: BarChart(_barChartData(context, data.bestSellers)),
                  ),
                for (final b in data.bestSellers.take(5))
                  ListTile(
                    dense: true,
                    title: Text(b.productName),
                    trailing: MoneyText(b.netSalesCentavos),
                  ),
                const SizedBox(height: 12),
                if (data.lowStock.isNotEmpty || data.outOfStock.isNotEmpty) ...[
                  Text(
                    l.lowStock,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final p in data.outOfStock)
                    ListTile(
                      dense: true,
                      title: Text(p.name),
                      trailing: Text(l.outOfStock),
                    ),
                  for (final p in data.lowStock)
                    ListTile(
                      dense: true,
                      title: Text(p.name),
                      subtitle: Text('${l.onHand}: ${p.onHandBaseQty}'),
                      trailing: Text(l.lowStock),
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

BarChartData _barChartData(BuildContext context, List<BestSeller> sellers) {
  final top = sellers.take(5).toList();
  final maxQty = top
      .map((s) => s.netBaseQty < 0 ? 0 : s.netBaseQty)
      .fold<int>(1, (a, b) => a > b ? a : b);
  return BarChartData(
    maxY: maxQty.toDouble(),
    alignment: BarChartAlignment.spaceAround,
    barTouchData: BarTouchData(enabled: false),
    gridData: const FlGridData(show: false),
    borderData: FlBorderData(show: false),
    titlesData: const FlTitlesData(
      leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
      rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
      topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
      bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
    ),
    barGroups: [
      for (var i = 0; i < top.length; i++)
        BarChartGroupData(
          x: i,
          barRods: [
            BarChartRodData(
              toY: (top[i].netBaseQty < 0 ? 0 : top[i].netBaseQty).toDouble(),
              width: 18,
              borderRadius: BorderRadius.circular(4),
              color: Theme.of(context).colorScheme.primary,
            ),
          ],
        ),
    ],
  );
}

class _DashboardData {
  _DashboardData(
    this.summary,
    this.bestSellers,
    this.lowStock,
    this.outOfStock,
  );
  final ReportSummary summary;
  final List<BestSeller> bestSellers;
  final List<Product> lowStock;
  final List<Product> outOfStock;
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    this.centavos,
    this.value,
    this.emphasized = false,
  });
  final String label;
  final int? centavos;
  final String? value;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final style = emphasized
        ? Theme.of(context).textTheme.titleLarge
        : Theme.of(context).textTheme.bodyLarge;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: Text(label)),
            if (centavos != null) MoneyText(centavos!, style: style),
            if (value != null) Text(value!, style: style),
          ],
        ),
      ),
    );
  }
}
