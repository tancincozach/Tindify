import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/database/app_database.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/app_components.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/money_text.dart';
import '../domain/customer_ledger_view.dart';

/// Utang (customer credit) list: search, balance filters and account cards.
class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  final _search = TextEditingController();
  CustomerFilter _filter = CustomerFilter.all;
  late final Stream<List<Customer>> _customers = ref
      .read(customersServiceProvider)
      .watchCustomers();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      body: StreamBuilder<List<Customer>>(
        stream: _customers,
        builder: (context, snapshot) {
          final all = snapshot.data ?? const <Customer>[];
          final searched = filterCustomers(all, query: _search.text);
          final withBalance = searched
              .where((c) => c.balanceCentavos != 0)
              .length;
          final visible = filterCustomers(searched, filter: _filter);
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: BrandHeaderPanel(
                  lip: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          l.utangTitle,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: Spacing.xxs),
                      Text(
                        l.utangSubtitle,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Spacing.md,
                    0,
                    Spacing.md,
                    0,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: AppSearchField(
                          controller: _search,
                          hint: l.searchCustomer,
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: Spacing.xs),
                      SizedBox.square(
                        dimension: 52,
                        child: IconButton.filled(
                          tooltip: l.addCustomer,
                          style: IconButton.styleFrom(
                            backgroundColor: TindifyColors.tealDark,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(Radii.input),
                            ),
                          ),
                          onPressed: () => context.push('/customers/new'),
                          icon: const Icon(Icons.add_rounded, size: 28),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(
                    Spacing.md,
                    Spacing.md,
                    Spacing.md,
                    Spacing.xs,
                  ),
                  child: Row(
                    children: [
                      for (final (f, label) in [
                        (CustomerFilter.all, l.filterAll(searched.length)),
                        (
                          CustomerFilter.withBalance,
                          l.filterWithBalance(withBalance),
                        ),
                        (
                          CustomerFilter.settled,
                          l.filterSettled(searched.length - withBalance),
                        ),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: Spacing.xs),
                          child: ChoiceChip(
                            label: Text(label),
                            showCheckmark: false,
                            selected: _filter == f,
                            selectedColor: TindifyColors.tealDark,
                            side: BorderSide(
                              color: _filter == f
                                  ? TindifyColors.tealDark
                                  : TindifyColors.border,
                            ),
                            labelStyle: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: _filter == f
                                  ? Colors.white
                                  : TindifyColors.textPrimary,
                            ),
                            onSelected: (_) => setState(() => _filter = f),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (visible.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    icon: Icons.people_outline,
                    message: all.isEmpty ? l.noCustomers : l.noCustomersMatch,
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    Spacing.md,
                    Spacing.xs,
                    Spacing.md,
                    96,
                  ),
                  sliver: DecoratedSliver(
                    decoration: BoxDecoration(
                      color: TindifyColors.surface,
                      borderRadius: BorderRadius.circular(Radii.card),
                      border: Border.all(color: TindifyColors.border),
                    ),
                    sliver: SliverList.separated(
                      itemCount: visible.length,
                      separatorBuilder: (_, _) => const Divider(
                        indent: Spacing.md,
                        endIndent: Spacing.md,
                      ),
                      itemBuilder: (context, i) =>
                          _CustomerRow(customer: visible[i]),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
      floatingActionButton: PrimaryButton(
        expand: false,
        icon: Icons.person_add_alt_1_outlined,
        onPressed: () => context.push('/customers/new'),
        label: l.addCustomer,
      ),
    );
  }
}

class _CustomerRow extends StatelessWidget {
  const _CustomerRow({required this.customer});
  final Customer customer;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final c = customer;
    final owes = c.balanceCentavos > 0;
    final settled = c.balanceCentavos == 0;
    final limit = c.creditLimitCentavos;
    return Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.card),
        onTap: () => context.push('/customers/${c.id}'),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.md,
            vertical: Spacing.sm,
          ),
          child: Row(
            children: [
              InitialsAvatar(name: c.name, size: 48),
              const SizedBox(width: Spacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      limit == null
                          ? l.noLimit
                          : l.limitLabel(Money(limit).format()),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Spacing.xs),
              MoneyText(
                c.balanceCentavos,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: owes
                      ? TindifyColors.dangerText
                      : TindifyColors.successText,
                ),
              ),
              const SizedBox(width: Spacing.xs),
              if (settled)
                Tooltip(
                  message: l.settled,
                  child: const Icon(
                    Icons.check_circle,
                    size: 20,
                    color: TindifyColors.success,
                  ),
                )
              else
                const Icon(
                  Icons.chevron_right,
                  color: TindifyColors.textPrimary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
