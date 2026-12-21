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
import '../../../core/widgets/ui_helpers.dart';

/// Add or edit a customer. The opening balance is only offered when adding:
/// afterwards the balance changes only through ledger entries.
class CustomerFormScreen extends ConsumerStatefulWidget {
  const CustomerFormScreen({super.key, this.customerId});

  /// `null` to add a new customer.
  final String? customerId;

  @override
  ConsumerState<CustomerFormScreen> createState() => _CustomerFormScreenState();
}

class _CustomerFormScreenState extends ConsumerState<CustomerFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _contact = TextEditingController();
  final _limit = TextEditingController();
  final _opening = TextEditingController();
  final _notes = TextEditingController();
  bool _loaded = false;
  bool _saving = false;
  bool _dirty = false;

  bool get _isEdit => widget.customerId != null;

  @override
  void initState() {
    super.initState();
    if (_isEdit) {
      _load();
    } else {
      _loaded = true;
    }
  }

  Future<void> _load() async {
    final c = await ref
        .read(customersServiceProvider)
        .watchCustomer(widget.customerId!)
        .first;
    if (!mounted) return;
    if (c != null) _fill(c);
    setState(() => _loaded = true);
  }

  void _fill(Customer c) {
    _name.text = c.name;
    _contact.text = c.contact ?? '';
    _notes.text = c.notes ?? '';
    _limit.text = c.creditLimitCentavos == null
        ? ''
        : Money(c.creditLimitCentavos!).formatPlain();
  }

  @override
  void dispose() {
    for (final c in [_name, _contact, _limit, _opening, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _optional(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  String? _validateMoney(String? v, AppLocalizations l) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return null;
    try {
      if (parsePeso(t).centavos < 0) return l.invalidAmount;
    } on FormatException {
      return l.invalidAmount;
    }
    return null;
  }

  Future<void> _save() async {
    final l = AppLocalizations.of(context);
    if (_saving) return;
    if (!_formKey.currentState!.validate()) {
      revealFirstFormError(context);
      return;
    }
    setState(() => _saving = true);
    final service = ref.read(customersServiceProvider);
    try {
      final limitText = _optional(_limit);
      final limit = limitText == null ? null : parsePeso(limitText).centavos;
      if (_isEdit) {
        await service.updateCustomer(
          widget.customerId!,
          name: _name.text,
          contact: _optional(_contact),
          notes: _optional(_notes),
          creditLimitCentavos: limit,
        );
      } else {
        final openingText = _optional(_opening);
        await service.createCustomer(
          name: _name.text,
          contact: _optional(_contact),
          notes: _optional(_notes),
          creditLimitCentavos: limit,
          openingBalanceCentavos: openingText == null
              ? 0
              : parsePeso(openingText).centavos,
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.customerSaved)));
      context.pop();
    } on AppException catch (e) {
      if (mounted) showErrorSnack(context, e);
    } on FormatException {
      if (mounted) {
        showErrorSnack(context, ValidationException(l.invalidAmount));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    const moneyKeyboard = TextInputType.numberWithOptions(decimal: true);
    return UnsavedChangesGuard(
      dirty: _dirty && !_saving,
      child: Scaffold(
        appBar: BrandAppBar(
          title: Text(_isEdit ? l.editCustomer : l.addCustomer),
          // A create/edit form closes like the product form does.
          leading: IconButton(
            tooltip: l.close,
            icon: const Icon(Icons.close_rounded),
            onPressed: () => Navigator.maybePop(context),
          ),
        ),
        body: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : Form(
                key: _formKey,
                onChanged: () {
                  if (!_dirty) setState(() => _dirty = true);
                },
                child: ListView(
                  padding: const EdgeInsets.all(Spacing.md),
                  children: [
                    FieldLabel(
                      l.fullName,
                      requiredMark: true,
                      requiredLabel: l.required,
                      child: TextFormField(
                        key: const Key('customer-name'),
                        controller: _name,
                        autofocus: !_isEdit,
                        autocorrect: false,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          hintText: 'Juan Dela Cruz',
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? l.requiredField
                            : null,
                      ),
                    ),
                    FieldLabel(
                      l.phoneNumber,
                      child: TextFormField(
                        controller: _contact,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          hintText: '0917 123 4567',
                          prefixIcon: Icon(Icons.phone_outlined),
                        ),
                      ),
                    ),
                    FieldLabel(
                      l.creditLimit,
                      child: TextFormField(
                        controller: _limit,
                        keyboardType: moneyKeyboard,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          hintText: l.noLimit,
                          prefixIcon: const PesoPrefix(),
                          prefixIconConstraints: PesoPrefix.constraints,
                        ),
                        validator: (v) => _validateMoney(v, l),
                      ),
                    ),
                    if (!_isEdit) ...[
                      FieldLabel(
                        l.openingBalance,
                        child: TextFormField(
                          controller: _opening,
                          keyboardType: moneyKeyboard,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            hintText: '0.00',
                            prefixIcon: PesoPrefix(),
                            prefixIconConstraints: PesoPrefix.constraints,
                          ),
                          validator: (v) => _validateMoney(v, l),
                        ),
                      ),
                    ],
                    FieldLabel(
                      l.notesOptional,
                      child: TextFormField(
                        controller: _notes,
                        minLines: 3,
                        maxLines: 5,
                        textCapitalization: TextCapitalization.sentences,
                      ),
                    ),
                  ],
                ),
              ),
        bottomNavigationBar: BottomActionBar(
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 56,
                  child: OutlinedButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.maybePop(context),
                    child: Text(l.cancel),
                  ),
                ),
              ),
              const SizedBox(width: Spacing.sm),
              Expanded(
                child: PrimaryButton(
                  onPressed: _saving || !_loaded ? null : _save,
                  label: l.save,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
