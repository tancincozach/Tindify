import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/money/money.dart';
import '../../../core/time/manila_time.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/app_components.dart';
import '../../../core/widgets/pin_gate.dart';
import '../../../core/widgets/ui_helpers.dart';
import '../domain/customer_ledger_view.dart';
import 'ledger_labels.dart';

/// Customer account: balance summary, quick actions and ledger history.
class CustomerDetailScreen extends ConsumerStatefulWidget {
  const CustomerDetailScreen({super.key, required this.customerId});
  final String customerId;

  @override
  ConsumerState<CustomerDetailScreen> createState() =>
      _CustomerDetailScreenState();
}

enum _MenuAction { edit, adjustment, archive }

class _CustomerDetailScreenState extends ConsumerState<CustomerDetailScreen> {
  late final Stream<Customer?> _customer = ref
      .read(customersServiceProvider)
      .watchCustomer(widget.customerId);
  late final Stream<List<LedgerEntryView>> _ledger = ref
      .read(customersServiceProvider)
      .watchLedgerEntries(widget.customerId);
  LedgerFilter _filter = LedgerFilter.all;

  Future<void> _adjustment(Customer customer) async {
    final l = AppLocalizations.of(context);
    final amount = TextEditingController();
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.adjustment),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amount,
              autofocus: true,
              decoration: InputDecoration(
                labelText: '${l.amount} (+/-)',
                prefixText: '₱ ',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
            ),
            const SizedBox(height: Spacing.xs),
            TextField(
              controller: note,
              decoration: InputDecoration(labelText: l.reason),
            ),
          ],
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
    final values = (amount: amount.text, note: note.text);
    disposeControllersLater([amount, note]);
    if (ok != true || !mounted) return;
    try {
      await ref
          .read(customersServiceProvider)
          .adjustBalance(
            customerId: customer.id,
            amountCentavos: parsePeso(values.amount).centavos,
            note: values.note,
          );
    } on AppException catch (e) {
      if (mounted) showErrorSnack(context, e);
    } on FormatException {
      if (mounted) {
        showErrorSnack(context, ValidationException(l.invalidAmount));
      }
    }
  }

  Future<void> _archive(Customer c) async {
    final l = AppLocalizations.of(context);
    final ok = await showConfirmDialog(
      context,
      title: l.archiveCustomer,
      message: c.name,
    );
    if (!ok || !mounted) return;
    if (!await requirePinIfEnabled(context, ref)) return;
    try {
      await ref.read(customersServiceProvider).archiveCustomer(c.id);
      if (mounted) context.pop();
    } on AppException catch (e) {
      if (mounted) showErrorSnack(context, e);
    }
  }

  void _onMenu(_MenuAction action, Customer c) {
    switch (action) {
      case _MenuAction.edit:
        context.push('/customers/${c.id}/edit');
      case _MenuAction.adjustment:
        _adjustment(c);
      case _MenuAction.archive:
        _archive(c);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return StreamBuilder<Customer?>(
      stream: _customer,
      builder: (context, snap) {
        final customer = snap.data;
        return Scaffold(
          appBar: BrandAppBar(
            title: Text(l.customerAccount),
            actions: [
              if (customer != null)
                PopupMenuButton<_MenuAction>(
                  icon: const Icon(Icons.more_horiz_rounded),
                  onSelected: (a) => _onMenu(a, customer),
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: _MenuAction.edit,
                      child: ListTile(
                        leading: const Icon(Icons.edit_outlined),
                        title: Text(l.editCustomer),
                      ),
                    ),
                    PopupMenuItem(
                      value: _MenuAction.adjustment,
                      child: ListTile(
                        leading: const Icon(Icons.tune),
                        title: Text(l.adjustment),
                      ),
                    ),
                    PopupMenuItem(
                      value: _MenuAction.archive,
                      child: ListTile(
                        leading: const Icon(Icons.archive_outlined),
                        title: Text(l.archiveCustomer),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          body: customer == null
              ? const Center(child: CircularProgressIndicator())
              : StreamBuilder<List<LedgerEntryView>>(
                  stream: _ledger,
                  builder: (context, ledgerSnap) => _AccountBody(
                    customer: customer,
                    entries: ledgerSnap.data,
                    filter: _filter,
                    onFilter: (f) => setState(() => _filter = f),
                    onEdit: () => _onMenu(_MenuAction.edit, customer),
                  ),
                ),
          bottomNavigationBar: customer == null
              ? null
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Spacing.md,
                      Spacing.xs,
                      Spacing.md,
                      Spacing.md,
                    ),
                    child: TotalBar(
                      icon: Icons.balance_rounded,
                      label: l.currentBalance,
                      centavos: customer.balanceCentavos,
                      tone: customer.balanceCentavos > 0
                          ? StatusTone.danger
                          : StatusTone.success,
                      large: true,
                    ),
                  ),
                ),
        );
      },
    );
  }
}

class _AccountBody extends StatelessWidget {
  const _AccountBody({
    required this.customer,
    required this.entries,
    required this.filter,
    required this.onFilter,
    required this.onEdit,
  });

  final Customer customer;
  final List<LedgerEntryView>? entries;
  final LedgerFilter filter;
  final ValueChanged<LedgerFilter> onFilter;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final c = customer;
    final totals = LedgerTotals.of(
      (entries ?? const <LedgerEntryView>[]).map((v) => v.entry),
    );
    final limit = c.creditLimitCentavos;
    final available = limit == null ? null : limit - c.balanceCentavos;
    final visible = (entries ?? const <LedgerEntryView>[])
        .where((v) => ledgerFilterMatches(filter, v))
        .toList();
    final filters = [
      (LedgerFilter.all, l.filterAll(entries?.length ?? 0)),
      (LedgerFilter.purchases, l.filterPurchases),
      (LedgerFilter.payments, l.filterPayments),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Spacing.md,
        Spacing.xs,
        Spacing.md,
        Spacing.md,
      ),
      children: [
        Row(
          children: [
            InitialsAvatar(
              name: c.name,
              size: 60,
              background: const Color(0xFF6F80D8),
              foreground: Colors.white,
            ),
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.name,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (c.contact != null)
                    Row(
                      children: [
                        const Icon(
                          Icons.phone_outlined,
                          size: 16,
                          color: Color(0xFF1D64D8),
                        ),
                        const SizedBox(width: Spacing.xxs),
                        Text(c.contact!, style: theme.textTheme.bodyMedium),
                      ],
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: l.editCustomer,
              onPressed: onEdit,
              icon: const Icon(
                Icons.edit_outlined,
                color: TindifyColors.tealDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: Spacing.md),
        _TileRow(
          left: SummaryTile(
            label: l.outstanding,
            large: true,
            icon: Icons.account_balance_wallet_outlined,
            centavos: c.balanceCentavos,
            tone: c.balanceCentavos > 0
                ? StatusTone.danger
                : StatusTone.success,
          ),
          right: limit == null
              ? SummaryTile(
                  label: l.creditLimitLabel,
                  large: true,
                  icon: Icons.credit_score_outlined,
                  value: l.noLimit,
                )
              : SummaryTile(
                  label: l.creditLimitLabel,
                  large: true,
                  icon: Icons.credit_score_outlined,
                  centavos: limit,
                  caption: l.availableAmount(Money(available!).format()),
                ),
        ),
        const SizedBox(height: Spacing.xs),
        _TileRow(
          left: SummaryTile(
            label: l.totalPurchases,
            large: true,
            icon: Icons.shopping_cart_outlined,
            centavos: totals.purchasesCentavos,
          ),
          right: SummaryTile(
            label: l.totalPayments,
            large: true,
            icon: Icons.payments_outlined,
            centavos: totals.paymentsCentavos,
          ),
        ),
        const SizedBox(height: Spacing.md),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: FeatureActionCard(
                  tinted: true,
                  icon: Icons.add_shopping_cart,
                  label: l.recordPurchase,
                  onTap: () => context.push('/customers/${c.id}/purchase'),
                ),
              ),
              const SizedBox(width: Spacing.xs),
              Expanded(
                child: FeatureActionCard(
                  tinted: true,
                  icon: Icons.payments_outlined,
                  label: l.recordPayment,
                  onTap: c.balanceCentavos > 0
                      ? () => context.push('/customers/${c.id}/payment')
                      : null,
                ),
              ),
              const SizedBox(width: Spacing.xs),
              Expanded(
                child: FeatureActionCard(
                  tinted: true,
                  icon: Icons.description_outlined,
                  label: l.statement,
                  onTap: () => context.push('/customers/${c.id}/statement'),
                ),
              ),
            ],
          ),
        ),
        SectionHeader(
          l.transactionHistory,
          trailing: PopupMenuButton<LedgerFilter>(
            initialValue: filter,
            onSelected: onFilter,
            itemBuilder: (context) => [
              for (final (f, label) in filters)
                CheckedPopupMenuItem(
                  value: f,
                  checked: filter == f,
                  child: Text(label),
                ),
            ],
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: Spacing.sm,
                vertical: Spacing.xs,
              ),
              decoration: BoxDecoration(
                color: TindifyColors.surface,
                border: Border.all(color: TindifyColors.border),
                borderRadius: BorderRadius.circular(Radii.pill),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    filters.firstWhere((e) => e.$1 == filter).$2,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                ],
              ),
            ),
          ),
        ),
        if (entries == null)
          const Padding(
            padding: EdgeInsets.all(Spacing.lg),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (visible.isEmpty)
          EmptyState(icon: Icons.receipt_long_outlined, message: l.noData)
        else
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (i, v) in visible.indexed) ...[
                  if (i > 0)
                    const Divider(indent: Spacing.md, endIndent: Spacing.md),
                  _LedgerTile(view: v),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _TileRow extends StatelessWidget {
  const _TileRow({required this.left, required this.right});
  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: left),
          const SizedBox(width: Spacing.xs),
          Expanded(child: right),
        ],
      ),
    );
  }
}

class _LedgerTile extends StatelessWidget {
  const _LedgerTile({required this.view});
  final LedgerEntryView view;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final e = view.entry;
    final isCredit = e.amountCentavos < 0;
    final details = <String>[
      if (view.itemCount > 0)
        l.itemsSummary(view.itemCount, view.itemNames.join(', ')),
      if (view.paymentMethodName != null) view.paymentMethodName!,
      if (e.note != null && e.note!.isNotEmpty) e.note!,
    ];
    final amountColor = isCredit
        ? TindifyColors.successText
        : TindifyColors.dangerText;
    return InkWell(
      onTap: e.saleId == null ? null : () => context.push('/sales/${e.saleId}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.md,
          vertical: Spacing.sm,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                view.isPayment
                    ? Icons.credit_card_rounded
                    : view.isPurchase
                    ? Icons.shopping_cart_outlined
                    : Icons.tune,
                size: 22,
                color: const Color(0xFF1D64D8),
              ),
            ),
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${formatManilaMediumDate(e.occurredAt)} · '
                    '${ledgerTypeLabel(l, e.type)}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (details.isNotEmpty)
                    Text(
                      details.join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                ],
              ),
            ),
            const SizedBox(width: Spacing.xs),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${isCredit ? '' : '+'}${Money(e.amountCentavos).format()}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: amountColor,
                  ),
                ),
                Text(
                  '${l.balance}: ${Money(e.balanceAfterCentavos).format()}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
