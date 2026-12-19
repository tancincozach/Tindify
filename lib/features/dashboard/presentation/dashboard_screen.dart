import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/database/app_database.dart';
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
    return _DashboardData(summary, best, low, out);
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
                          icon: const Icon(Icons.settings_outlined),
                          color: Colors.white,
                          tooltip: l.settings,
                          onPressed: () => context.push('/settings'),
                        ),
                        IconButton(
                          icon: const Icon(Icons.menu),
                          color: Colors.white,
                          tooltip: l.more,
                          onPressed: () => context.push('/more'),
                        ),
                      ],
                    ),
                    const SizedBox(height: Spacing.md),
                    const _PromoBanner(),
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
                  const _QuickAccessGrid(),
                  SectionHeader(l.todaysSummary),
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
                  FutureBuilder<_DashboardData>(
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
                      return _SummarySection(data: snapshot.data!);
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

/// "Your Store. Smarter." banner inside the header, with the store scene
/// from the onboarding art, as on the brand board's home screen.
class _PromoBanner extends StatelessWidget {
  const _PromoBanner();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.06),
            TindifyColors.teal.withValues(alpha: 0.28),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        borderRadius: BorderRadius.circular(Radii.card),
      ),
      padding: const EdgeInsets.fromLTRB(
        Spacing.md,
        Spacing.md,
        Spacing.xs,
        Spacing.md,
      ),
      child: Row(
        children: [
          Expanded(
            flex: 11,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.tagline,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: Spacing.xxs),
                Text(
                  l.bannerSubtitle,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 9,
            child: ExcludeSemantics(
              child: SvgPicture.asset(
                'assets/branding/onboarding/intro-store.svg',
                height: 104,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAccessGrid extends StatelessWidget {
  const _QuickAccessGrid();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    // Tabs use go() so the shell switches branches; the rest are pushed.
    // Sales history, the cash drawer and the rest live under More (header).
    final items = [
      (
        Icons.shopping_cart_outlined,
        l.navBenta,
        TindifyColors.tealDark,
        () => context.go('/pos'),
      ),
      (
        Icons.inventory_2_outlined,
        l.navProdukto,
        const Color(0xFFEA7A12),
        () => context.go('/products'),
      ),
      (
        Icons.layers_outlined,
        l.inventory,
        const Color(0xFF1D64D8),
        () => context.push('/inventory'),
      ),
      (
        Icons.people_outline,
        l.navUtang,
        TindifyColors.tealDark,
        () => context.go('/customers'),
      ),
      (
        Icons.receipt_long_outlined,
        l.expenses,
        const Color(0xFF7C3AED),
        () => context.push('/expenses'),
      ),
      (
        Icons.bar_chart_rounded,
        l.reports,
        const Color(0xFF1D4ED8),
        () => context.go('/reports'),
      ),
    ];
    // Rows rather than a fixed-ratio grid, so tiles grow with large text.
    final tiles = [
      for (final (icon, label, color, onTap) in items)
        FeatureActionCard(
          icon: icon,
          label: label,
          color: color,
          iconSize: 34,
          onTap: onTap,
        ),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: Spacing.xs),
      child: Column(
        children: [
          for (var r = 0; r < tiles.length; r += 3) ...[
            if (r > 0) const SizedBox(height: Spacing.sm),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var c = r; c < r + 3 && c < tiles.length; c++) ...[
                    if (c > r) const SizedBox(width: Spacing.sm),
                    Expanded(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 96),
                        child: tiles[c],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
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
    final tiles = [
      (l.netSales, Icons.trending_up, s.netSalesCentavos, null),
      (l.transactions, Icons.receipt_outlined, null, '${s.transactionCount}'),
      (l.grossProfit, Icons.savings_outlined, s.grossProfitCentavos, null),
      (
        l.estimatedNetProfit,
        Icons.account_balance_outlined,
        s.estimatedNetProfitCentavos,
        null,
      ),
      (
        l.operatingExpenses,
        Icons.receipt_long,
        s.operatingExpensesCentavos,
        null,
      ),
      (l.cashCollected, Icons.payments_outlined, s.cashCollectedCentavos, null),
      (l.receivables, Icons.people_outline, s.receivablesCentavos, null),
      (
        l.inventoryValue,
        Icons.inventory_2_outlined,
        s.inventoryValueCentavos,
        null,
      ),
    ];
    final alerts = [
      for (final p in data.outOfStock) (p, true),
      for (final p in data.lowStock)
        if (!data.outOfStock.any((o) => o.id == p.id)) (p, false),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SummaryTile(
                  label: l.netSales,
                  icon: Icons.trending_up,
                  centavos: s.netSalesCentavos,
                  tone: StatusTone.success,
                  large: true,
                ),
              ),
              const SizedBox(width: Spacing.xs),
              Expanded(
                child: SummaryTile(
                  label: l.transactions,
                  icon: Icons.receipt_outlined,
                  value: '${s.transactionCount}',
                  large: true,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Spacing.xs),
        // Rows, not a fixed-ratio grid: labels may wrap with large text.
        for (final (i, row) in _pairs(tiles.skip(2).toList()).indexed) ...[
          if (i > 0) const SizedBox(height: Spacing.xs),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (k, (label, icon, centavos, value))
                    in row.indexed) ...[
                  if (k > 0) const SizedBox(width: Spacing.xs),
                  Expanded(
                    child: SummaryTile(
                      label: label,
                      icon: icon,
                      centavos: centavos,
                      value: value,
                    ),
                  ),
                ],
                if (row.length == 1) ...[
                  const SizedBox(width: Spacing.xs),
                  const Expanded(child: SizedBox()),
                ],
              ],
            ),
          ),
        ],
        SectionHeader(l.lowStockAlerts),
        if (alerts.isEmpty)
          StatusBadge(label: l.inStock, tone: StatusTone.success)
        else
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
        SectionHeader(l.bestSellers),
        if (data.bestSellers.isEmpty)
          Text(l.noData)
        else
          AppCard(
            child: Column(
              children: [
                SizedBox(
                  height: 140,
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
                        style: const TextStyle(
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
        const SizedBox(height: Spacing.lg),
      ],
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
  );
  final ReportSummary summary;
  final List<BestSeller> bestSellers;
  final List<Product> lowStock;
  final List<Product> outOfStock;
}

/// Splits [items] into rows of two.
List<List<T>> _pairs<T>(List<T> items) => [
  for (var i = 0; i < items.length; i += 2)
    items.sublist(i, i + 2 > items.length ? items.length : i + 2),
];
