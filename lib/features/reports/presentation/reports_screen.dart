import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/money/money.dart';
import '../../../core/time/manila_time.dart';
import '../../../core/widgets/app_components.dart';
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
  late Future<(ReportSummary, List<BestSeller>)> _future = _load();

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
    final theme = Theme.of(context);
    return Scaffold(
      appBar: BrandAppBar(title: Text(l.reports)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Spacing.md,
          Spacing.xs,
          Spacing.md,
          Spacing.xl,
        ),
        children: [
          SegmentedButton<int>(
            showSelectedIcon: false,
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
          const SizedBox(height: Spacing.sm),
          FutureBuilder<(ReportSummary, List<BestSeller>)>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return EmptyState(
                  icon: Icons.error_outline,
                  message: l.errorGeneric,
                );
              }
              if (!snapshot.hasData) {
                return const Padding(
                  padding: EdgeInsets.all(Spacing.xl),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final (s, best) = snapshot.data!;
              final profit = s.estimatedNetProfitCentavos;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Headline: what the owner actually kept.
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.estimatedNetProfit,
                          style: theme.textTheme.titleSmall,
                        ),
                        const SizedBox(height: Spacing.xxs),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: MoneyText(
                            profit,
                            style: theme.textTheme.displaySmall?.copyWith(
                              color: profit < 0
                                  ? TindifyColors.dangerText
                                  : TindifyColors.tealDark,
                            ),
                          ),
                        ),
                        const SizedBox(height: Spacing.xxs),
                        Text(
                          '${l.netSales} ${Money(s.netSalesCentavos).format()}'
                          ' · ${l.salesCount(s.transactionCount)}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: TindifyColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _ReportGroup(
                    title: l.reportSales,
                    rows: [
                      (l.grossSales, s.grossSalesCentavos, false),
                      (l.discounts, -s.discountsCentavos, false),
                      (l.returns, -s.returnsCentavos, false),
                      (l.netSales, s.netSalesCentavos, true),
                    ],
                  ),
                  _ReportGroup(
                    title: l.reportProfit,
                    rows: [
                      (l.netSales, s.netSalesCentavos, false),
                      (l.cogs, -s.cogsCentavos, false),
                      (l.grossProfit, s.grossProfitCentavos, true),
                      (
                        l.operatingExpenses,
                        -s.operatingExpensesCentavos,
                        false,
                      ),
                      (l.inventoryLosses, -s.inventoryLossesCentavos, false),
                      (l.estimatedNetProfit, profit, true),
                    ],
                  ),
                  _ReportGroup(
                    title: l.reportMoney,
                    rows: [
                      (l.cashCollected, s.cashCollectedCentavos, false),
                      (l.receivables, s.receivablesCentavos, false),
                      (l.inventoryValue, s.inventoryValueCentavos, false),
                    ],
                  ),
                  SectionHeader(l.bestSellers),
                  if (best.isEmpty)
                    Text(l.noData, style: theme.textTheme.bodyMedium)
                  else
                    AppCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (final b in best)
                            ListTile(
                              dense: true,
                              title: Text(b.productName),
                              subtitle: Text('${l.quantity}: ${b.netBaseQty}'),
                              trailing: MoneyText(b.netSalesCentavos),
                            ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// A titled block of report lines; subtotal lines are set in bold so each
/// group reads top to bottom like a receipt.
class _ReportGroup extends StatelessWidget {
  const _ReportGroup({required this.title, required this.rows});

  final String title;
  final List<(String, int, bool)> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title),
        AppCard(
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.md,
            vertical: Spacing.xs,
          ),
          child: Column(
            children: [
              for (final (label, centavos, total) in rows) ...[
                if (total) const Divider(height: Spacing.sm),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: Spacing.xxs + 2,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: total
                              ? theme.textTheme.titleSmall
                              : theme.textTheme.bodyMedium,
                        ),
                      ),
                      MoneyText(
                        centavos,
                        style: total
                            ? theme.textTheme.titleSmall
                            : theme.textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
