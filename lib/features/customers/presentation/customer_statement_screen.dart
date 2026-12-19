import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/database/app_database.dart';
import '../../../core/money/money.dart';
import '../../../core/time/manila_time.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/app_components.dart';
import '../../../core/widgets/money_text.dart';
import '../domain/customer_ledger_view.dart';
import 'ledger_labels.dart';
import 'statement_pdf.dart';

/// Customer statement for a Manila date range, derived from the ledger.
/// Exported as an A4 PDF or shared as plain text.
class CustomerStatementScreen extends ConsumerStatefulWidget {
  const CustomerStatementScreen({super.key, required this.customerId});
  final String customerId;

  @override
  ConsumerState<CustomerStatementScreen> createState() =>
      _CustomerStatementScreenState();
}

class _CustomerStatementScreenState
    extends ConsumerState<CustomerStatementScreen> {
  late final Stream<Customer?> _customer = ref
      .read(customersServiceProvider)
      .watchCustomer(widget.customerId);
  late final Stream<List<LedgerEntryView>> _entries = ref
      .read(customersServiceProvider)
      .watchLedgerEntries(widget.customerId);

  /// Inclusive Manila start day and exclusive Manila end (UTC instants).
  late DateTime _startUtc;
  late DateTime _endUtc;

  @override
  void initState() {
    super.initState();
    final now = ref.read(clockProvider).now().toUtc();
    _startUtc = startOfManilaMonth(now);
    _endUtc = startOfNextManilaDay(now);
  }

  Future<void> _pickRange() async {
    final startWall = toManilaWall(_startUtc);
    final lastWall = toManilaWall(_endUtc.subtract(const Duration(days: 1)));
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDateRange: DateTimeRange(
        start: DateTime(startWall.year, startWall.month, startWall.day),
        end: DateTime(lastWall.year, lastWall.month, lastWall.day),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _startUtc = fromManilaWall(
        picked.start.year,
        picked.start.month,
        picked.start.day,
      );
      _endUtc = fromManilaWall(
        picked.end.year,
        picked.end.month,
        picked.end.day + 1,
      );
    });
  }

  String get _rangeLabel {
    final last = _endUtc.subtract(const Duration(days: 1));
    final start = toManilaWall(_startUtc);
    final end = toManilaWall(last);
    // "Nov 1 – Dec 18, 2026"; the year shows once unless the range spans two.
    final startText = start.year == end.year
        ? formatManilaMediumDate(_startUtc).split(',').first
        : formatManilaMediumDate(_startUtc);
    return '$startText – ${formatManilaMediumDate(last)}';
  }

  bool _exporting = false;

  /// Builds the PDF in the temp folder and hands it to the share sheet
  /// (save to Files, print, send by Messenger or email).
  Future<void> _exportPdf(Customer customer, CustomerStatement s) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    final l = AppLocalizations.of(context);
    try {
      final store = await ref.read(databaseProvider).currentStore();
      final bytes = await buildStatementPdf(
        l: l,
        storeName: store?.name,
        customer: customer,
        rangeLabel: _rangeLabel,
        statement: s,
        generatedAtUtc: ref.read(clockProvider).now().toUtc(),
      );
      final dir = await getTemporaryDirectory();
      final safeName = customer.name
          .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')
          .replaceAll(RegExp(r'^-|-$'), '');
      final day = toManilaWall(_endUtc.subtract(const Duration(days: 1)));
      final stamp =
          '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
      final file = File(p.join(dir.path, 'statement-$safeName-$stamp.pdf'));
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/pdf')],
          subject: '${l.customerStatement} — ${customer.name}',
        ),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _share(Customer customer, CustomerStatement s) async {
    final l = AppLocalizations.of(context);
    final store = await ref.read(databaseProvider).currentStore();
    final b = StringBuffer();
    if (store != null) b.writeln(store.name);
    b
      ..writeln('${l.customerStatement} — ${customer.name}')
      ..writeln(_rangeLabel)
      ..writeln()
      ..writeln(
        '${l.statementOpening}: ${Money(s.openingBalanceCentavos).format()}',
      );
    for (final v in s.entries) {
      final e = v.entry;
      b.writeln(
        '${formatManilaDate(e.occurredAt)}  ${ledgerTypeLabel(l, e.type)}'
        '${v.receiptNo == null ? '' : ' ${v.receiptNo}'}  '
        '${Money(e.amountCentavos).format()}  '
        '(${Money(e.balanceAfterCentavos).format()})',
      );
    }
    b
      ..writeln()
      ..writeln(
        '${l.totalPurchases}: ${Money(s.totals.purchasesCentavos).format()}',
      )
      ..writeln(
        '${l.totalPayments}: ${Money(s.totals.paymentsCentavos).format()}',
      )
      ..writeln(
        '${l.closingBalance}: ${Money(s.closingBalanceCentavos).format()}',
      );
    await SharePlus.instance.share(
      ShareParams(
        text: b.toString(),
        subject: '${l.customerStatement} — ${customer.name}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return StreamBuilder<Customer?>(
      stream: _customer,
      builder: (context, customerSnap) {
        final customer = customerSnap.data;
        return StreamBuilder<List<LedgerEntryView>>(
          stream: _entries,
          builder: (context, snap) {
            final all = snap.data;
            final statement = all == null
                ? null
                : CustomerStatement.build(
                    all,
                    startUtc: _startUtc,
                    endUtc: _endUtc,
                  );
            return Scaffold(
              appBar: BrandAppBar(title: Text(l.customerStatement)),
              body: customer == null || statement == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.all(Spacing.md),
                      children: [
                        LayoutBuilder(
                          builder: (context, constraints) {
                            // Inline as on the brand board; on a small phone
                            // or with large text the date range drops below
                            // so the name keeps its width.
                            final scale = MediaQuery.textScalerOf(context)
                                .scale(1);
                            final identity = Row(
                              children: [
                                InitialsAvatar(
                                  name: customer.name,
                                  size: 48,
                                  background: const Color(0xFFDCE6FB),
                                  foreground: const Color(0xFF1D4ED8),
                                ),
                                const SizedBox(width: Spacing.sm),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        customer.name,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      if (customer.contact != null)
                                        Text(
                                          customer.contact!,
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                color:
                                                    TindifyColors.textSecondary,
                                              ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                            final dateButton = Semantics(
                              button: true,
                              label: '${l.dateRange}: $_rangeLabel',
                              excludeSemantics: true,
                              child: OutlinedButton(
                                onPressed: _pickRange,
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 44),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: Spacing.sm,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _rangeLabel,
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                            color: TindifyColors.textPrimary,
                                          ),
                                    ),
                                    const SizedBox(width: Spacing.xs),
                                    const Icon(
                                      Icons.calendar_month_outlined,
                                      size: 20,
                                    ),
                                  ],
                                ),
                              ),
                            );
                            if (constraints.maxWidth >= 360 * scale) {
                              return Row(
                                children: [
                                  Expanded(child: identity),
                                  const SizedBox(width: Spacing.xs),
                                  dateButton,
                                ],
                              );
                            }
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                identity,
                                const SizedBox(height: Spacing.sm),
                                dateButton,
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: Spacing.md),
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: _StatTile(
                                  label: l.totalPurchases,
                                  centavos: statement.totals.purchasesCentavos,
                                ),
                              ),
                              const SizedBox(width: Spacing.xs),
                              Expanded(
                                child: _StatTile(
                                  label: l.totalPayments,
                                  centavos: statement.totals.paymentsCentavos,
                                ),
                              ),
                              const SizedBox(width: Spacing.xs),
                              Expanded(
                                child: _StatTile(
                                  label: l.balance,
                                  centavos: statement.closingBalanceCentavos,
                                  color: statement.closingBalanceCentavos > 0
                                      ? TindifyColors.dangerText
                                      : TindifyColors.successText,
                                  caption:
                                      '${l.statementOpening}: '
                                      '${Money(statement.openingBalanceCentavos).format()}',
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: Spacing.md),
                        if (statement.entries.isEmpty)
                          EmptyState(
                            icon: Icons.receipt_long_outlined,
                            message: l.noTransactionsInRange,
                          )
                        else
                          Column(
                            children: [
                              _TableHeader(l: l),
                              for (final v in statement.entries)
                                _StatementRow(view: v),
                            ],
                          ),
                      ],
                    ),
              bottomNavigationBar: customer == null || statement == null
                  ? null
                  : SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.all(Spacing.md),
                        child: Row(
                          children: [
                            Expanded(
                              child: SizedBox(
                                height: 56,
                                child: OutlinedButton.icon(
                                  onPressed: _exporting
                                      ? null
                                      : () => _exportPdf(customer, statement),
                                  icon: _exporting
                                      ? const SizedBox.square(
                                          dimension: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.picture_as_pdf_outlined,
                                          color: TindifyColors.tealDark,
                                        ),
                                  label: Text(l.exportPdf),
                                ),
                              ),
                            ),
                            const SizedBox(width: Spacing.sm),
                            Expanded(
                              child: SizedBox(
                                height: 56,
                                child: OutlinedButton.icon(
                                  onPressed: () => _share(customer, statement),
                                  icon: const Icon(
                                    Icons.share_outlined,
                                    color: TindifyColors.tealDark,
                                  ),
                                  label: Text(l.shareStatement),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            );
          },
        );
      },
    );
  }
}

/// Summary figure on a soft teal tile, as on the brand board's statement.
class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.centavos,
    this.color,
    this.caption,
  });

  final String label;
  final int centavos;
  final Color? color;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(Spacing.sm),
      decoration: BoxDecoration(
        color: const Color(0xFFEFFAF8),
        borderRadius: BorderRadius.circular(Radii.input),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WordFitText(
            label,
            alignment: WrapAlignment.start,
            style: theme.textTheme.labelMedium?.copyWith(
              color: TindifyColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: Spacing.xxs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: MoneyText(
              centavos,
              style: theme.textTheme.titleMedium?.copyWith(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: color ?? TindifyColors.textPrimary,
              ),
            ),
          ),
          if (caption != null) ...[
            const Spacer(),
            Text(
              caption!,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }
}

class _TableHeader extends StatelessWidget {
  const _TableHeader({required this.l});
  final AppLocalizations l;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleSmall
        ?.copyWith(fontWeight: FontWeight.w700);
    return Container(
      decoration: BoxDecoration(
        color: TindifyColors.surfaceAlt,
        borderRadius: BorderRadius.circular(Radii.input),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.sm,
        vertical: Spacing.sm,
      ),
      child: Row(
        children: [
          Expanded(flex: 2, child: Text(l.dateLabel, style: style)),
          Expanded(flex: 4, child: Text(l.description, style: style)),
          Expanded(
            flex: 4,
            child: Text(l.amount, style: style, textAlign: TextAlign.end),
          ),
        ],
      ),
    );
  }
}

class _StatementRow extends StatelessWidget {
  const _StatementRow({required this.view});
  final LedgerEntryView view;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final e = view.entry;
    final isCredit = e.amountCentavos < 0;
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: TindifyColors.border)),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.sm,
        vertical: Spacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              formatManilaShortDate(e.occurredAt),
              style: theme.textTheme.bodyMedium,
            ),
          ),
          Expanded(
            flex: 4,
            child: Text(
              ledgerTypeLabel(l, e.type),
              style: theme.textTheme.bodyMedium,
            ),
          ),
          Expanded(
            flex: 4,
            child: Text(
              '${isCredit ? '' : '+'}${Money(e.amountCentavos).format()}',
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: isCredit
                    ? TindifyColors.successText
                    : TindifyColors.dangerText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
