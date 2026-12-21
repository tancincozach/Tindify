import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/widgets/brand.dart';
import '../../../app/providers.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/ui_helpers.dart';
import '../../../core/widgets/app_components.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _owner = TextEditingController();
  final _address = TextEditingController();
  final _openingCash = TextEditingController(text: '0');
  final _threshold = TextEditingController(text: '5');
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _owner.dispose();
    _address.dispose();
    _openingCash.dispose();
    _threshold.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      revealFirstFormError(context);
      return;
    }
    setState(() => _busy = true);
    try {
      final cash = parsePeso(_openingCash.text);
      final threshold = int.parse(_threshold.text.trim());
      await ref
          .read(onboardingServiceProvider)
          .completeOnboarding(
            name: _name.text,
            ownerName: _owner.text,
            address: _address.text,
            openingCashCentavos: cash.centavos,
            defaultLowStockBaseQty: threshold,
          );
    } on AppException catch (e) {
      if (mounted) showErrorSnack(context, e);
    } catch (_) {
      if (mounted) {
        showErrorSnack(context, const StorageException('Setup failed.'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: BrandAppBar(title: Text(l.onboardingTitle)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: TindifyLogo(markSize: 56, tagline: l.tagline)),
                const SizedBox(height: Spacing.md),
                Text(
                  l.setupSubtitle,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge
                      ?.copyWith(color: TindifyColors.textSecondary),
                ),
                const SizedBox(height: Spacing.lg),
                TextFormField(
                  controller: _name,
                  autocorrect: false,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: l.storeName,
                    prefixIcon: const Icon(Icons.storefront_outlined),
                  ),
                  textInputAction: TextInputAction.next,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? l.requiredField : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _owner,
                  autocorrect: false,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: l.ownerName,
                    prefixIcon: const Icon(Icons.person_outline),
                  ),
                  textInputAction: TextInputAction.next,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? l.requiredField : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _address,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: l.address,
                    prefixIcon: const Icon(Icons.place_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _openingCash,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: l.openingCash,
                    prefixText: '₱ ',
                    prefixIcon: const Icon(Icons.payments_outlined),
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return l.requiredField;
                    try {
                      if (parsePeso(v).isNegative) return l.invalidAmount;
                      return null;
                    } on FormatException {
                      return l.invalidAmount;
                    }
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _threshold,
                  decoration: InputDecoration(
                    labelText: l.lowStockThreshold,
                    prefixIcon: const Icon(Icons.warning_amber_rounded),
                  ),
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return l.requiredField;
                    final n = int.tryParse(v.trim());
                    if (n == null || n < 0) return l.invalidNumber;
                    return null;
                  },
                ),
                const SizedBox(height: 24),
                PrimaryButton(
                  icon: Icons.storefront_outlined,
                  onPressed: _busy ? null : _submit,
                  label: l.startUsingTindify,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
