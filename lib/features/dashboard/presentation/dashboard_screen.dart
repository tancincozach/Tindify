import 'dart:async';

import 'package:drift/drift.dart' as drift show TableInfo, Table;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/database/app_database.dart';
import '../../../core/money/money.dart';
import '../../../core/time/manila_time.dart';
import '../../../core/widgets/app_components.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/money_text.dart';
import '../../pos/domain/cart_math.dart';
import '../../reports/data/reports_service.dart';

/// Home: brand header, feature banner, quick access and a period summary built
/// from [ReportsService]. All figures are computed by the service.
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
    _changes = ref.read(reportsServiceProvider).watchChanges().listen((_) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _future = _load();
        });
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
    return switch (_period) {
      1 => (startOfManilaWeek(now), startOfNextManilaWeek(now)),
      2 => (startOfManilaMonth(now), startOfNextManilaMonth(now)),
      _ => (startOfManilaDay(now), startOfNextManilaDay(now)),
    };
  }

  Future<_DashboardData> _load() async {
    final reports = ref.read(reportsServiceProvider);
    final (start, end) = _bounds();
    final summary = await reports.summary(startUtc: start, endUtc: end);
    final best = await reports.bestSellers(startUtc: start, endUtc: end);
    final low = await reports.lowStockProducts();
    final out = await reports.outOfStockProducts();
    final db = ref.read(databaseProvider);
    Future<bool> any(drift.TableInfo<drift.Table, Object?> table) async =>
        (await (db.select(table)..limit(1)).get()).isNotEmpty;
    final setup = _SetupProgress(
      hasProducts: await any(db.products),
      hasSales: await any(db.sales),
      hasCustomers: await any(db.customers),
    );
    return _DashboardData(summary, best, low, out, setup);
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() {
      _future = next;
    });
    await next;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final store = ref.watch(storeProvider).value;
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: BrandHeaderPanel(
                lip: true,
                padding: const EdgeInsets.fromLTRB(
                  Spacing.md,
                  Spacing.xs,
                  Spacing.md,
                  Spacing.md,
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const TindifyMark(size: 40, inverse: true),
                        const SizedBox(width: Spacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Tindify',
                                style: Theme.of(context).textTheme.headlineSmall
                                    ?.copyWith(color: Colors.white),
                              ),
                              if (store != null)
                                Text(
                                  store.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: Colors.white.withValues(
                                          alpha: 0.8,
                                        ),
                                      ),
                                ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.menu),
                          color: Colors.white,
                          tooltip: l.more,
                          onPressed: () => context.push('/more'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.md,
                0,
                Spacing.md,
                Spacing.md,
              ),
              sliver: SliverList.list(
                children: [
                  FutureBuilder<_DashboardData>(
                    future: _future,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return EmptyState(
                          icon: Icons.error_outline,
                          message: l.errorGeneric,
                          action: OutlinedButton.icon(
                            onPressed: _refresh,
                            icon: const Icon(Icons.refresh_rounded),
                            label: Text(l.retry),
                          ),
                        );
                      }
                      final data = snapshot.data;
                      if (data == null) {
                        return const Padding(
                          padding: EdgeInsets.all(Spacing.xl),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      if (!data.setup.ready) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: Spacing.xs),
                            _GettingStartedCard(progress: data.setup),
                            const _QuickAccessGrid(),
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: Spacing.xs),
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
                          _SummarySection(data: data),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickAccessGrid extends StatelessWidget {
  const _QuickAccessGrid();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    // Only places the bottom tabs don't already reach.
    final items = [
      (Icons.layers_outlined, l.inventory, '/inventory'),
      (Icons.receipt_long_outlined, l.expenses, '/expenses'),
      (Icons.account_balance_wallet_outlined, l.cashDrawer, '/cash'),
      (Icons.history_rounded, l.salesHistory, '/sales'),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: Spacing.md),
      // A row rather than a fixed-ratio grid, so tiles grow with large text.
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, (icon, label, path)) in items.indexed) ...[
              if (i > 0) const SizedBox(width: Spacing.xs),
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 84),
                  child: FeatureActionCard(
                    icon: icon,
                    label: label,
                    iconSize: 26,
                    onTap: () => context.push(path),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SummarySection extends StatelessWidget {
  const _SummarySection({required this.data});
  final _DashboardData data;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = data.summary;
    final alerts = [
      for (final p in data.outOfStock) (p, true),
      for (final p in data.lowStock)
        if (!data.outOfStock.any((o) => o.id == p.id)) (p, false),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SalesHero(summary: s),
        const SizedBox(height: Spacing.xs),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SummaryTile(
                  label: l.receivables,
                  icon: Icons.people_outline,
                  centavos: s.receivablesCentavos,
                  tone: s.receivablesCentavos > 0
                      ? StatusTone.danger
                      : StatusTone.neutral,
                ),
              ),
              const SizedBox(width: Spacing.xs),
              Expanded(
                child: SummaryTile(
                  label: l.cashCollected,
                  icon: Icons.payments_outlined,
                  centavos: s.cashCollectedCentavos,
                ),
              ),
            ],
          ),
        ),
        const _QuickAccessGrid(),
        if (alerts.isNotEmpty) ...[
          SectionHeader(l.lowStockAlerts),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (p, out) in alerts.take(8))
                  ListTile(
                    dense: true,
                    title: Text(p.name),
                    subtitle: Text(
                      '${l.onHand}: ${formatQuantity(p.onHandBaseQty, 1)}',
                    ),
                    trailing: StatusBadge(
                      label: out ? l.outOfStock : l.lowStock,
                      tone: out ? StatusTone.danger : StatusTone.warning,
                    ),
                    onTap: () => context.push('/inventory'),
                  ),
              ],
            ),
          ),
        ],
        if (data.bestSellers.isNotEmpty) ...[
          SectionHeader(l.bestSellers),
          AppCard(
            child: Column(
              children: [
                // A chart only says something once there is a comparison.
                if (data.bestSellers.length >= 3)
                  SizedBox(
                    height: 120,
                    child: ExcludeSemantics(
                      child: BarChart(_barChartData(data.bestSellers)),
                    ),
                  ),
                for (final (i, b) in data.bestSellers.take(5).indexed)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      radius: 14,
                      backgroundColor: TindifyColors.tealSoft,
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          color: TindifyColors.tealDark,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    title: Text(b.productName),
                    trailing: MoneyText(b.netSalesCentavos),
                  ),
              ],
            ),
          ),
        ],
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => context.go('/reports'),
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            label: Text(l.seeFullReport),
          ),
        ),
        const SizedBox(height: Spacing.md),
      ],
    );
  }
}

/// The one figure Home leads with: net sales for the period, with the sale
/// count and gross profit as its supporting line.
class _SalesHero extends StatelessWidget {
  const _SalesHero({required this.summary});
  final ReportSummary summary;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = summary;
    return AppCard(
      padding: const EdgeInsets.all(Spacing.md),
      child: Semantics(
        container: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(l.netSales, style: theme.textTheme.titleSmall),
                ),
                StatusBadge(
                  label: l.salesCount(s.transactionCount),
                  tone: StatusTone.info,
                  showIcon: false,
                ),
              ],
            ),
            const SizedBox(height: Spacing.xxs),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: MoneyText(
                s.netSalesCentavos,
                style: theme.textTheme.displaySmall?.copyWith(
                  color: TindifyColors.tealDark,
                ),
              ),
            ),
            const SizedBox(height: Spacing.xxs),
            Text(
              l.grossProfitLine(Money(s.grossProfitCentavos).format()),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: TindifyColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

BarChartData _barChartData(List<BestSeller> sellers) {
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
              width: 22,
              borderRadius: BorderRadius.circular(6),
              color: i == 0 ? TindifyColors.tealDark : TindifyColors.teal,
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
    this.setup,
  );
  final ReportSummary summary;
  final List<BestSeller> bestSellers;
  final List<Product> lowStock;
  final List<Product> outOfStock;
  final _SetupProgress setup;
}

class _SetupProgress {
  const _SetupProgress({
    required this.hasProducts,
    required this.hasSales,
    required this.hasCustomers,
  });

  final bool hasProducts;
  final bool hasSales;
  final bool hasCustomers;

  /// The store has sold something: Home switches to the summary.
  bool get ready => hasProducts && hasSales;
}

/// First-run checklist that stands in for a summary of zeros until the
/// store has a product and a sale. Each step opens the screen that does it;
/// the next step to take is the one highlighted.
class _GettingStartedCard extends StatelessWidget {
  const _GettingStartedCard({required this.progress});

  final _SetupProgress progress;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final steps = [
      (
        l.stepAddProduct,
        l.stepAddProductHint,
        progress.hasProducts,
        () => context.go('/products'),
      ),
      (
        l.stepFirstSale,
        l.stepFirstSaleHint,
        progress.hasSales,
        () => context.go('/pos'),
      ),
      (
        l.stepAddCustomer,
        l.stepAddCustomerHint,
        progress.hasCustomers,
        () => context.go('/customers'),
      ),
    ];
    final next = steps.indexWhere((s) => !s.$3);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(
        Spacing.md,
        Spacing.md,
        Spacing.md,
        Spacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              l.gettingStartedTitle,
              style: theme.textTheme.titleLarge,
            ),
          ),
          const SizedBox(height: Spacing.xxs),
          Text(
            l.gettingStartedSubtitle,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: TindifyColors.textSecondary,
            ),
          ),
          const SizedBox(height: Spacing.sm),
          for (final (i, (title, hint, done, onTap)) in steps.indexed)
            _StepRow(
              number: i + 1,
              title: title,
              hint: hint,
              done: done,
              isNext: i == next,
              doneLabel: l.stepDone,
              onTap: onTap,
            ),
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.number,
    required this.title,
    required this.hint,
    required this.done,
    required this.isNext,
    required this.doneLabel,
    required this.onTap,
  });

  final int number;
  final String title;
  final String hint;
  final bool done;
  final bool isNext;
  final String doneLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final marker = done
        ? const CircleAvatar(
            radius: 14,
            backgroundColor: TindifyColors.tealFill,
            child: Icon(Icons.check_rounded, size: 18, color: Colors.white),
          )
        : CircleAvatar(
            radius: 14,
            backgroundColor: isNext
                ? TindifyColors.tealDark
                : TindifyColors.surfaceAlt,
            child: Text(
              '$number',
              style: theme.textTheme.labelLarge?.copyWith(
                color: isNext ? Colors.white : TindifyColors.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          );
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.xs),
      child: Material(
        color: isNext ? TindifyColors.tealSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(Radii.input),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.input),
          onTap: done ? null : onTap,
          child: Semantics(
            button: !done,
            label: done ? '$title, $doneLabel' : null,
            child: Padding(
              padding: const EdgeInsets.all(Spacing.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(child: marker),
                  const SizedBox(width: Spacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: done
                                ? TindifyColors.textSecondary
                                : TindifyColors.textPrimary,
                            decoration: done
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                        if (!done) ...[
                          const SizedBox(height: 2),
                          Text(hint, style: theme.textTheme.bodySmall),
                        ],
                      ],
                    ),
                  ),
                  if (!done)
                    Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        color: TindifyColors.tealDark,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
