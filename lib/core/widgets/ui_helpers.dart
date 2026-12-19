import 'package:material_ui/material_ui.dart';

import '../../app/localization/generated/app_localizations.dart';
import '../errors/app_exception.dart';

void showErrorSnack(BuildContext context, Object error) {
  final message = error is AppException
      ? error.message
      : AppLocalizations.of(context).errorGeneric;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final l = AppLocalizations.of(context);
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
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
  return result ?? false;
}

/// Disposes dialog controllers after the route's reverse transition finishes.
void disposeControllersLater(Iterable<TextEditingController> controllers) {
  Future<void>.delayed(const Duration(milliseconds: 400), () {
    for (final controller in controllers) {
      controller.dispose();
    }
  });
}
