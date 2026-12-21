import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/app_components.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/ui_helpers.dart';
import '../domain/customer_ledger_view.dart';

/// Records a utang payment (bayad). The write is a single transaction in
/// [CustomersService.collectPayment]; cash payments also post to the drawer.
class RecordPaymentScreen extends ConsumerStatefulWidget {
  const RecordPaymentScreen({super.key, required this.customerId});
  final String customerId;

  @override
  ConsumerState<RecordPaymentScreen> createState() =>
      _RecordPaymentScreenState();
}

class _RecordPaymentScreenState extends ConsumerState<RecordPaymentScreen> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late final Stream<Customer?> _customer = ref
      .read(customersServiceProvider)
      .watchCustomer(widget.customerId);
  List<PaymentMethod>? _methods;
  String? _methodId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadMethods();
  }

  Future<void> _loadMethods() async {
    final methods = await ref
        .read(customersServiceProvider)
        .paymentMethods(forCollection: true);
    if (!mounted) return;
    setState(() {
      _methods = methods;
      _methodId =
          methods.where((m) => m.kind == 'cash').firstOrNull?.id ??
          methods.firstOrNull?.id;
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  /// Parsed amount, or `null` when the field is empty or not a number.
  int? get _amountCentavos {
    final t = _amount.text.trim();
    if (t.isEmpty) return null;
    try {
      return parsePeso(t).centavos;
    } on FormatException {
      return null;
    }
  }

  String? _amountError(AppLocalizations l, PaymentPreview p) {
    if (_amount.text.trim().isEmpty) return null;
    if (_amountCentavos == null) return l.invalidAmount;
    if (p.paymentCentavos <= 0) return l.amountMustBePositive;
    if (p.exceedsBalance) return l.amountExceedsBalance;
    return null;
  }

  Future<void> _save(PaymentPreview preview) async {
    final l = AppLocalizations.of(context);
    if (_saving || !preview.isValid || _methodId == null) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(customersServiceProvider)
          .collectPayment(
            customerId: widget.customerId,
            amountCentavos: preview.paymentCentavos,
            paymentMethodId: _methodId!,
            note: _note.text.trim().isEmpty ? null : _note.text.trim(),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.paymentSaved)));
      context.pop();
    } on AppException catch (e) {
      if (mounted) showErrorSnack(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return StreamBuilder<Customer?>(
      stream: _customer,
      builder: (context, snap) {
        final customer = snap.data;
        final balance = customer?.balanceCentavos ?? 0;
        final preview = PaymentPreview(
          previousBalanceCentavos: balance,
          paymentCentavos: _amountCentavos ?? 0,
        );
        final methods = _methods;
        final canSave =
            customer != null &&
            preview.isValid &&
            _methodId != null &&
            !_saving;
        return UnsavedChangesGuard(
          dirty:
              !_saving &&
              (_amount.text.trim().isNotEmpty || _note.text.trim().isNotEmpty),
          child: Scaffold(
            appBar: BrandAppBar(title: Text(l.recordPayment)),
            body: customer == null || methods == null
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.all(Spacing.md),
                    children: [
                      CustomerBalanceHeader(
                        name: customer.name,
                        balanceCentavos: balance,
                        label: l.outstanding,
                      ),
                      if (balance <= 0) ...[
                        const SizedBox(height: Spacing.md),
                        StatusBadge(
                          label: l.noBalanceToCollect,
                          tone: StatusTone.success,
                        ),
                      ],
                      FieldLabel(
                        l.paymentAmount,
                        trailing: TextButton.icon(
                          onPressed: balance > 0
                              ? () => setState(
                                  () =>
                                      _amount.text = Money(balance)
                                          .formatPlain()
                                          .replaceAll(',', ''),
                                )
                              : null,
                          icon: const Icon(Icons.done_all, size: 18),
                          label: Text(l.payFullBalance),
                        ),
                        child: TextField(
                          controller: _amount,
                          enabled: balance > 0,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          decoration: InputDecoration(
                            hintText: '0.00',
                            prefixIcon: const PesoPrefix(),
                            prefixIconConstraints: PesoPrefix.constraints,
                            prefixStyle: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontFamily: 'Inter',
                            ),
                            errorText: _amountError(l, preview),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      FieldLabel(l.paymentMethod),
                      if (methods.isEmpty)
                        Text(l.noData)
                      else
                        Row(
                          children: [
                            for (final (i, m) in methods.indexed) ...[
                              if (i > 0) const SizedBox(width: Spacing.sm),
                              Expanded(
                                child: ChoiceTile(
                                  icon: paymentMethodIcon(m.kind),
                                  iconColor: paymentMethodColor(m.kind),
                                  label: paymentMethodLabel(m, l),
                                  selected: _methodId == m.id,
                                  onTap: () => setState(() => _methodId = m.id),
                                ),
                              ),
                            ],
                          ],
                        ),
                      FieldLabel(
                        l.notesOptional,
                        child: TextField(
                          controller: _note,
                          onChanged: (_) => setState(() {}),
                          minLines: 2,
                          maxLines: 4,
                          textCapitalization: TextCapitalization.sentences,
                        ),
                      ),
                      const SizedBox(height: Spacing.lg),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Spacing.md,
                          vertical: Spacing.xs,
                        ),
                        decoration: BoxDecoration(
                          color: TindifyColors.surfaceAlt,
                          borderRadius: BorderRadius.circular(Radii.input),
                        ),
                        child: Column(
                          children: [
                            _SummaryRow(
                              label: l.previousBalance,
                              centavos: preview.previousBalanceCentavos,
                            ),
                            _SummaryRow(
                              label: l.paymentAmount,
                              centavos: -preview.paymentCentavos,
                              color: TindifyColors.successText,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: Spacing.xs),
                      TotalBar(
                        icon: Icons.account_balance_wallet_outlined,
                        label: l.remainingBalance,
                        centavos: preview.remainingCentavos,
                        tone: preview.remainingCentavos == 0
                            ? StatusTone.success
                            : StatusTone.danger,
                      ),
                    ],
                  ),
            bottomNavigationBar: BottomActionBar(
              child: PrimaryButton(
                icon: Icons.check_rounded,
                onPressed: canSave ? () => _save(preview) : null,
                label: l.savePayment,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.centavos, this.color});

  final String label;
  final int centavos;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyLarge
        ?.copyWith(fontWeight: FontWeight.w500);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.xxs),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          MoneyText(centavos, style: style?.copyWith(color: color)),
        ],
      ),
    );
  }
}
