import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/localization/generated/app_localizations.dart';
import '../../app/providers.dart';
import 'ui_helpers.dart';

/// Asks for the PIN when one is enabled; returns true when action may proceed.
Future<bool> requirePinIfEnabled(
  BuildContext context,
  WidgetRef ref, {
  String? title,
}) async {
  final security = ref.read(securityServiceProvider);
  if (!await security.isPinEnabled()) return true;
  if (!context.mounted) return false;
  final l = AppLocalizations.of(context);
  final controller = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title ?? l.enterPin),
      content: TextField(
        controller: controller,
        autofocus: true,
        obscureText: true,
        keyboardType: TextInputType.number,
        maxLength: 6,
        decoration: InputDecoration(labelText: l.pin),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(l.ok),
        ),
      ],
    ),
  );
  final pin = controller.text;
  disposeControllersLater([controller]);
  if (ok != true) return false;
  final valid = await security.verifyPin(pin);
  if (!valid && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(l.incorrectPin)));
  }
  return valid;
}
